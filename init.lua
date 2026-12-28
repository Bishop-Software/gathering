local mq = require('mq')
local fileUtils = require('util.fileutils')
local utils = require('util.utils')
local nav = require('util.navigation')
local spawns = require('util.spawns')

local version = "1.1.1"

local ground = mq.TLO.Ground
local zone = mq.TLO.Zone

local zone_spawns = {}
local invalid_spawns = {} -- id -> time the skip ends
local grab_failures = {}
local current_target = nil -- {id, name} of the spawn being gathered; cleared to abandon it
local stopped = false
local paused = false
local blocked_by = nil -- key into block_messages while auto-paused
local gathering = false
local session_counts = {}
local retry_wait = 10000 -- ms
local rescan = false -- set to end the wait between scans early
local no_path_announced = false
local max_distance = 0
local gather_coroutine = nil
local current_zone = nil

local max_grab_distance = 19 -- MQ refuses to click ground items 20 or more units away
local max_grab_failures = 3
local unreachable_skip_time = 3 * 60 * 1000 -- ms

local block_messages = {
    dead = {state = "\ar Dead", pause = "\ar You are dead — gathering paused.\ax", resume = "\ag No longer dead — resuming gathering.\ax"},
    combat = {state = "\ar In Combat", pause = "\ar In combat — gathering paused.\ax", resume = "\ag Combat ended — resuming gathering.\ax"},
    bags = {state = "\ay Bags Full", pause = "\ar Bags full — gathering paused until inventory space is available.\ax", resume = "\ag Inventory space available — resuming gathering.\ax"},
    cursor = {state = "\ay Item On Cursor", pause = "\ar Item on cursor — gathering paused until it is cleared.\ax", resume = "\ag Cursor cleared — resuming gathering.\ax"},
    mesh = {state = "\ar No Navmesh", pause = "\ar No navmesh is loaded for this zone — gathering paused.\ax", resume = "\ag Navmesh loaded — resuming gathering.\ax"},
}

local function apply_settings()
    local settings = fileUtils.load_settings()
    local grab_dist = settings.GrabDistance
    if grab_dist > max_grab_distance then
        print("\ay GrabDistance is above the maximum, using: \aw", max_grab_distance)
        grab_dist = max_grab_distance
    end
    nav.set_grab_distance(grab_dist)
    retry_wait = settings.RetryWait * 1000
    max_distance = settings.MaxDistance
end

-- Reads the lists from the file, so changes made by other characters are picked up too
local function refresh_zone_spawns()
    local global_list = fileUtils.load_spawns("global")
    local zone_list = fileUtils.load_spawns(zone.ShortName())
    zone_spawns = utils.merge_tables(zone_list, global_list)
    rescan = true
    return global_list, zone_list
end

local function load_ini()
    apply_settings()
    local global_list, zone_list = refresh_zone_spawns()
    print("\ag Current global spawn list: \aw", table.concat(global_list, ", "))
    if #zone_list > 0 then
        print("\ag Current zone spawn list: \aw", table.concat(zone_list, ", "))
    else
        print("\ay No spawns configured for zone: \aw", zone.ShortName())
    end
end

local function get_block_reason()
    if mq.TLO.Me.Dead() then return "dead" end
    -- Combat() is only auto-attack; CombatState also covers being attacked and casting
    if mq.TLO.Me.Combat() or mq.TLO.Me.CombatState() == "COMBAT" then return "combat" end
    if mq.TLO.Me.FreeInventory() == 0 then return "bags" end
    if spawns.cursor_occupied() then return "cursor" end
    if not nav.mesh_loaded() then return "mesh" end
    return nil
end

-- Re-checks the auto-pause conditions, announcing changes. Returns true while gathering must wait.
local function is_blocked()
    local reason = get_block_reason()
    if reason ~= blocked_by then
        if reason then
            nav.stop()
            print(block_messages[reason].pause)
        else
            print(block_messages[blocked_by].resume)
        end
        blocked_by = reason
    end
    return reason ~= nil
end

-- Skips a spawn for duration ms, or until zoning or /gather clear if omitted
local function skip_spawn(id, duration)
    invalid_spawns[id] = duration and mq.gettime() + duration or math.huge
    grab_failures[id] = nil
end

local function is_skipped(id)
    local skipped_until = invalid_spawns[id]
    return skipped_until ~= nil and mq.gettime() < skipped_until
end

local function grab_target(target, spawn)
    if spawns.grab_spawn(spawn) then
        session_counts[target.name] = (session_counts[target.name] or 0) + 1
        grab_failures[target.id] = nil
        return
    end
    -- Zoned, invalidated, or taken by someone else: not a failure of this spawn
    if current_target ~= target or not spawns.get_spawn(target.id) then return end

    local failures = (grab_failures[target.id] or 0) + 1
    grab_failures[target.id] = failures
    if failures >= max_grab_failures then
        skip_spawn(target.id)
        print("\ar Unable to pick up, skipping: \aw", target.name)
    end
end

-- Returns the spawn once in grab range, or nil and one of:
-- "no_path", "gone", "out_of_range", or "interrupted" (paused, blocked, stopped, or target cleared)
local function navigate_to_target(target, distance)
    local spawn = spawns.get_spawn(target.id)
    if not spawn then return nil, "gone" end
    if not nav.navigate(spawn.X(), spawn.Y(), spawn.Z(), distance) then
        return nil, "no_path"
    end

    while true do
        if current_target ~= target or paused or stopped or not gathering or is_blocked() then
            nav.stop()
            return nil, "interrupted"
        end
        spawn = spawns.get_spawn(target.id)
        if not spawn then
            nav.stop()
            return nil, "gone"
        end
        if not nav.nav_active() then break end
        coroutine.yield()
    end

    if spawn.Distance3D() > nav.get_grab_distance() then
        return nil, "out_of_range"
    end
    return spawn
end

local function gather_spawn(target)
    local spawn = spawns.get_spawn(target.id)
    if not spawn then return end

    local dist = spawn.Distance3D()
    print("\ay Going for spawn: \aw", target.name, "\ay at location: \aw",
        string.format("%.2f, %.2f, %.2f", spawn.X(), spawn.Y(), spawn.Z()),
        "\ay distance: \aw", string.format("%.2f", dist))

    if dist > nav.get_grab_distance() then
        local reason
        spawn, reason = navigate_to_target(target, nav.get_grab_distance())
        if reason == "out_of_range" then
            print("\ay Still out of range, retrying closer: \aw", target.name)
            spawn, reason = navigate_to_target(target, nav.get_grab_distance() / 2)
        end

        if reason == "out_of_range" then
            skip_spawn(target.id)
            print("\ar Can't get close enough to grab, skipping: \aw", target.name)
        elseif reason == "no_path" then
            skip_spawn(target.id, unreachable_skip_time)
            print("\ar Unable to navigate to ground spawn: \aw", target.name)
        elseif reason == "gone" then
            print("\ay Spawn is gone: \aw", target.name)
        end
    end

    if spawn then grab_target(target, spawn) end
end

-- Returns the ID of the next spawn to gather, or nil if there is none
local function choose_spawn()
    local id, unreachable = spawns.get_closest_spawn(zone_spawns, is_skipped, max_distance)
    if id then
        no_path_announced = false
        for _, spawn in ipairs(unreachable) do
            skip_spawn(spawn.id, unreachable_skip_time)
            print("\ay No path to spawn, skipping it for now: \aw", spawn.name)
        end
    elseif #unreachable > 0 and not no_path_announced then
        -- Nothing is reachable, so the character may be standing off the navmesh: don't blame the spawns
        no_path_announced = true
        print("\ar No path from here to any matching spawn — will keep checking.\ax")
    end
    return id
end

local function wait_for_rescan()
    local deadline = mq.gettime() + retry_wait
    repeat
        coroutine.yield()
    until mq.gettime() >= deadline or rescan or paused or stopped or not gathering or is_blocked()
end

local function collect_spawns_worker()
    while gathering and not stopped do
        -- Navigation can take a moment to stop, and a new path can't start until it has
        if paused or is_blocked() or nav.nav_active() then
            coroutine.yield()
        else
            rescan = false
            local closest_id = choose_spawn()
            local spawn = closest_id and spawns.get_spawn(closest_id)
            local name = spawn and spawn.DisplayName()
            if name then
                local target = {id = closest_id, name = utils.spawn_key(name)}
                current_target = target
                gather_spawn(target)
                if current_target == target then current_target = nil end
                coroutine.yield()
            else
                wait_for_rescan()
            end
        end
    end
end

local function print_help()
    print("\ag ============ Gathering Help ============")
    print("\ay  Gathering:")
    print("\aw    /gather                \ag Start gathering loop")
    print("\aw    /gather stop           \ag Stop gathering")
    print("\aw    /gather pause          \ag Pause gathering")
    print("\aw    /gather resume         \ag Resume gathering")
    print("\ay  Zone Config:")
    print("\aw    /gather add <name>     \ag Add spawn to current zone")
    print("\aw    /gather remove <name>  \ag Remove spawn from current zone")
    print("\ay  Global Config:")
    print("\aw    /gather addglobal <name>    \ag Add spawn to all zones")
    print("\aw    /gather removeglobal <name> \ag Remove spawn from all zones")
    print("\ay  Utility:")
    print("\aw    /gather status         \ag Show current gathering state")
    print("\aw    /gather invalidate     \ag Skip current spawn")
    print("\aw    /gather clear          \ag Clear skipped spawns")
    print("\aw    /gather reload         \ag Reload settings and spawn lists")
    print("\aw    /gather list           \ag List all ground spawns")
    print("\aw    /gather help           \ag Show this help")
    print("\ag ========================================")
end

local function stop_handler()
    gathering = false
    stopped = true
    if nav.nav_active() then
        nav.stop()
    end
    gather_coroutine = nil
    mq.unbind("/gather")
end

local list_commands = {
    add = {change = fileUtils.add_spawn},
    remove = {change = fileUtils.remove_spawn},
    addglobal = {change = fileUtils.add_spawn, global = true},
    removeglobal = {change = fileUtils.remove_spawn, global = true},
}

local function bind_gather(...)
    local arguments = {...}
    local command = table.remove(arguments, 1)
    local spawn_name = table.concat(arguments, " ")
    if command == nil then
        if gathering then
            print("\ar Gathering already in progress. Use /gather stop to stop.\ax")
        else
            gathering = true
            gather_coroutine = coroutine.create(collect_spawns_worker) -- resumed by the main loop
            print("\ag Started gathering...\ax")
        end
    elseif command == "help" then
        print_help()
    elseif command == "invalidate" then
        if current_target then
            skip_spawn(current_target.id)
            nav.stop()
            print("\ar Invalidated current spawn: \aw", current_target.name)
            current_target = nil
        else
            print("\ar No current spawn to invalidate.\ax")
        end
    elseif command == "clear" then
        invalid_spawns = {}
        grab_failures = {}
        rescan = true
        print("\ag Invalid spawns cleared.\ax")
    elseif command == "status" then
        local state = gathering and (paused and "\ay Paused" or blocked_by and block_messages[blocked_by].state or "\ag Running") or "\ar Stopped"
        print("\ag =========== Gathering Status ===========")
        print("\ay  Version:     \aw", version)
        print("\ay  State:       \aw", state)
        print("\ay  Zone:        \aw", current_zone)
        print("\ay  Spawn list:  \aw", #zone_spawns, "configured")
        local invalid_count = 0
        for id in pairs(invalid_spawns) do
            if is_skipped(id) then invalid_count = invalid_count + 1 end
        end
        print("\ay  Invalidated: \aw", invalid_count, "currently skipped")
        if current_target then
            local spawn = spawns.get_spawn(current_target.id)
            local dist = spawn and spawn.Distance3D()
            local dist_str = dist and string.format("%.2f", dist) or "unknown"
            print("\ay  Target:      \aw", current_target.name, "\ay dist: \aw", dist_str)
        else
            print("\ay  Target:      \aw none")
        end
        local total = 0
        for _, n in pairs(session_counts) do total = total + n end
        if total == 0 then
            print("\ay  Collected:   \aw nothing yet this session")
        else
            print("\ay  Collected:   \aw", total, "total this session")
            for name, count in pairs(session_counts) do
                print("\aw    ", name, "\ag x", count)
            end
        end
        print("\ag ========================================")
    elseif command == "reload" then
        load_ini()
        print("\ag Configuration reloaded.\ax")
    elseif command == "list" then
        spawns.get_spawn_list()
    elseif command == "stop" then
        stop_handler()
    elseif command == "pause" then
        paused = true
        if nav.nav_active() then
            nav.stop()
        end
        print("\ag Gathering paused.\ax")
    elseif command == "resume" then
        paused = false
        print("\ag Gathering resumed.\ax")
    elseif list_commands[command] then
        local list_command = list_commands[command]
        if spawn_name == "" then
            print("\ay Usage: \aw/gather " .. command .. " <name>")
        else
            list_command.change(list_command.global and "global" or zone.ShortName(), spawn_name)
            refresh_zone_spawns()
        end
    else
        print("\ar Unknown command: \aw" .. command .. "\ar. Use \aw/gather help\ar for the list.\ax")
    end
end

local function setup()
    if not mq.TLO.Plugin("MQ2Nav").IsLoaded() then
        mq.cmd('/plugin MQ2Nav load noauto')
        mq.delay(5000, function() return mq.TLO.Plugin("MQ2Nav").IsLoaded() == true end)
    end
    if not mq.TLO.Navigation then
        print("\ar MQ2Nav could not be loaded — gathering can't run without it.\ax")
        return false
    end
    mq.bind("/gather", bind_gather)
    return true
end

-- Runs the worker until it next yields. An error stops gathering so /gather can restart it.
local function resume_worker()
    local ok, err = coroutine.resume(gather_coroutine)
    if not ok then
        print("\ar Gathering stopped by an error: \aw", debug.traceback(gather_coroutine, tostring(err)))
        print("\ay Use /gather to start again.\ax")
        gathering = false
        blocked_by = nil
        current_target = nil
        gather_coroutine = nil
        nav.stop()
    end
end

if not setup() then return end
print("\ag Gathering v\aw" .. version)
print_help()
load_ini()
current_zone = zone.ShortName()
print("\ag Gathering ready for zone: \aw", current_zone)
while not stopped do
    mq.doevents()
    local new_zone = zone.ShortName()
    if new_zone and new_zone ~= current_zone then
        current_zone = new_zone
        invalid_spawns = {}
        grab_failures = {}
        no_path_announced = false
        current_target = nil
        nav.stop()
        load_ini()
        print("\ag Zone changed, now gathering in: \aw", current_zone)
    end
    if gather_coroutine and coroutine.status(gather_coroutine) == "suspended" then
        resume_worker()
    end
    mq.delay(1)
end
spawns.finish_grab()

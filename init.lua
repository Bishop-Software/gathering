local mq = require('mq')
local fileUtils = require('util.fileutils')
local utils = require('util.utils')
local nav = require('util.navigation')
local spawns = require('util.spawns')

local version = "1.0.0"

local ground = mq.TLO.Ground
local zone = mq.TLO.Zone

local spawn_config = {}
local zone_spawns = {}
local invalid_spawns = {}
local current_spawn = nil
local stopped = false
local paused = false
local bags_full = false
local combat_paused = false
local gathering = false
local session_counts = {}
local retry_wait = 200
local max_distance = 0
local gather_coroutine = nil
local current_zone = nil

local function apply_config()
    local grab_dist = tonumber(spawn_config.global.GrabDistance) or 18
    nav.set_grab_distance(grab_dist)
    local wait_secs = tonumber(spawn_config.global.RetryWait) or 10
    retry_wait = wait_secs * 20
    max_distance = tonumber(spawn_config.global.MaxDistance) or 0
end

local function refresh_zone_spawns()
    local global_spawn_table = utils.split(spawn_config.global.SpawnList, ",") or {}
    local zone_spawn_table = utils.split(spawn_config[zone.ShortName()].SpawnList, ",") or {}
    zone_spawns = utils.merge_tables(zone_spawn_table, global_spawn_table)
end

local function load_ini()
    spawn_config = fileUtils.load_ini_file()
    print("\ag Current global spawn list: \aw", spawn_config.global.SpawnList or "")
    if spawn_config[zone.ShortName()] then
        print("\ag Current zone spawn list: \aw", spawn_config[zone.ShortName()].SpawnList or "")
    else
        print("\ar No spawn configuration found for zone: \aw", zone.ShortName())
        fileUtils.add_zone_if_missing(spawn_config, zone.ShortName())
    end
    apply_config()
    refresh_zone_spawns()
end

local function collect_spawns_worker()
    while gathering and not stopped do
        -- Pause handling
        while paused and gathering and not stopped do
            coroutine.yield()
        end

        -- Inventory check — wait until a bag slot opens up
        if mq.TLO.Me.FreeInventory() == 0 then
            if not bags_full then
                bags_full = true
                print("\ar Bags full — gathering paused until inventory space is available.\ax")
            end
            coroutine.yield()
        elseif bags_full then
            bags_full = false
            print("\ag Inventory space available — resuming gathering.\ax")
        end

        -- Combat/death check — halt while in combat or dead, resume when safe
        if mq.TLO.Me.Dead() then
            if not combat_paused then
                combat_paused = true
                if nav.nav_active() then nav.stop() end
                print("\ar You are dead — gathering paused.\ax")
            end
            coroutine.yield()
        elseif mq.TLO.Me.Combat() then
            if not combat_paused then
                combat_paused = true
                if nav.nav_active() then nav.stop() end
                print("\ar In combat — gathering paused.\ax")
            end
            coroutine.yield()
        elseif combat_paused then
            combat_paused = false
            print("\ag Combat ended — resuming gathering.\ax")
        end

        local closest_id = spawns.get_closest_spawn(zone_spawns, invalid_spawns, max_distance)

        if not closest_id then
            -- No spawn found, wait before retrying (yield 200 times ~= 10 seconds at 50ms per cycle)
            for _ = 1, retry_wait do
                if not gathering or stopped or paused then break end
                coroutine.yield()
            end
        else
            current_spawn = ground.Search(tostring(closest_id))
            if not current_spawn then
                invalid_spawns[closest_id] = true
                coroutine.yield()
            else
                local dist = current_spawn.Distance3D()
                print("\ay Going for spawn: \aw", current_spawn.DisplayName(), "\ay at location: \aw",
                    string.format("%.2f, %.2f, %.2f", current_spawn.X(), current_spawn.Y(), current_spawn.Z()),
                    "\ay distance: \aw", string.format("%.2f", dist))
                if dist and dist <= nav.get_grab_distance() then
                    if not paused then
                        local name = current_spawn.DisplayName()
                        spawns.grab_spawn(current_spawn)
                        session_counts[name] = (session_counts[name] or 0) + 1
                    end
                    coroutine.yield()
                elseif dist and not paused then
                    -- Returns "grabbed", "taken", "gone", "out_of_range", or "no_path"
                    local function attempt_nav_and_grab(distance)
                        if not nav.navigate(current_spawn.X(), current_spawn.Y(), current_spawn.Z(), distance) then
                            return "no_path"
                        end
                        while nav.nav_active() and not stopped and gathering and not paused do
                            if not ground.Search(tostring(closest_id)) then
                                nav.stop()
                                print("\ay Spawn taken mid-navigation: \aw", current_spawn.DisplayName())
                                return "taken"
                            end
                            coroutine.yield()
                        end
                        if not paused and nav.nav_active() then nav.stop() end
                        if paused then return "paused" end
                        local live_spawn = ground.Search(tostring(closest_id))
                        if not live_spawn then
                            print("\ay Spawn gone before grab: \aw", current_spawn.DisplayName())
                            return "gone"
                        end
                        if live_spawn.Distance3D() > nav.get_grab_distance() then
                            return "out_of_range"
                        end
                        local name = live_spawn.DisplayName()
                        spawns.grab_spawn(live_spawn)
                        session_counts[name] = (session_counts[name] or 0) + 1
                        return "grabbed"
                    end

                    local result = attempt_nav_and_grab(nav.get_grab_distance())
                    if result == "out_of_range" then
                        print("\ay Still out of range, retrying closer: \aw", current_spawn.DisplayName())
                        result = attempt_nav_and_grab(nav.get_grab_distance() / 2)
                        if result == "out_of_range" then
                            invalid_spawns[tostring(current_spawn.ID())] = true
                            print("\ar Can't get close enough to grab, skipping: \aw", current_spawn.DisplayName())
                        end
                    elseif result == "no_path" then
                        invalid_spawns[tostring(current_spawn.ID())] = true
                        print("\ar Unable to navigate to ground spawn: \aw", current_spawn.DisplayName())
                    end
                end
            end
        end
    end
    gather_coroutine = nil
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

local function bind_gather(...)
    local arguments = {...}
    local command = table.remove(arguments, 1)
    local spawn_name = table.concat(arguments, " ")
    if command == nil then
        if gathering then
            print("\ar Gathering already in progress. Use /gather stop to stop.\ax")
        else
            gathering = true
            gather_coroutine = coroutine.create(collect_spawns_worker)
            coroutine.resume(gather_coroutine)
            print("\ag Started gathering...\ax")
        end
    elseif command == "help" then
        print_help()
    elseif command == "invalidate" then
        if current_spawn then
            invalid_spawns[tostring(current_spawn.ID())] = true
            if nav.nav_active() then
                nav.stop()
            end
            print("\ar Invalidated current spawn: \aw", current_spawn.DisplayName())
            current_spawn = nil
        else
            print("\ar No current spawn to invalidate.\ax")
        end
    elseif command == "clear" then
        invalid_spawns = {}
        print("\ag Invalid spawns cleared.\ax")
    elseif command == "status" then
        local state = gathering and (paused and "\ay Paused" or combat_paused and "\ar In Combat" or bags_full and "\ay Bags Full" or "\ag Running") or "\ar Stopped"
        print("\ag =========== Gathering Status ===========")
        print("\ay  Version:     \aw", version)
        print("\ay  State:       \aw", state)
        print("\ay  Zone:        \aw", current_zone)
        print("\ay  Spawn list:  \aw", #zone_spawns, "configured")
        local invalid_count = 0
        for _ in pairs(invalid_spawns) do invalid_count = invalid_count + 1 end
        print("\ay  Invalidated: \aw", invalid_count, "skipped this session")
        if current_spawn then
            local dist = current_spawn.Distance3D()
            local dist_str = dist and string.format("%.2f", dist) or "unknown"
            print("\ay  Target:      \aw", current_spawn.DisplayName(), "\ay dist: \aw", dist_str)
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
    elseif command == "add" and spawn_name ~= "" then
        spawn_config = fileUtils.add_spawn_to_config(spawn_config, zone.ShortName(), spawn_name)
        refresh_zone_spawns()
    elseif command == "remove" and spawn_name ~= "" then
        spawn_config = fileUtils.remove_spawn_from_config(spawn_config, zone.ShortName(), spawn_name)
        refresh_zone_spawns()
    elseif command == "addglobal" and spawn_name ~= "" then
        spawn_config = fileUtils.add_spawn_to_config(spawn_config, "global", spawn_name)
        refresh_zone_spawns()
    elseif command == "removeglobal" and spawn_name ~= "" then
        spawn_config = fileUtils.remove_spawn_from_config(spawn_config, "global", spawn_name)
        refresh_zone_spawns()
    end
end

local function setup()
    if not mq.TLO.Plugin("MQ2Nav").IsLoaded() then
        mq.cmd('/plugin MQ2Nav load noauto')
    end
    mq.bind("/gather", bind_gather)
end

setup()
print("\ag Gathering v\aw" .. version)
print_help()
load_ini()
current_zone = zone.ShortName()
print("\ag Gathering ready for zone: \aw", current_zone)
while not stopped do
    mq.doevents()
    local new_zone = zone.ShortName()
    if new_zone ~= current_zone then
        current_zone = new_zone
        invalid_spawns = {}
        load_ini()
        print("\ag Zone changed, now gathering in: \aw", current_zone)
    end
    if gather_coroutine and coroutine.status(gather_coroutine) == "suspended" then
        coroutine.resume(gather_coroutine)
    end
    mq.delay(1)
end
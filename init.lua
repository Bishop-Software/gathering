local mq = require('mq')
local fileUtils = require('util.fileutils')
local utils = require('util.utils')
local nav = require('util.navigation')
local spawns = require('util.spawns')

local ground = mq.TLO.Ground
local zone = mq.TLO.Zone

local spawn_config = {}
local zone_spawns = {}
local invalid_spawns = {}
local current_spawn = nil
local stopped = false

local function load_ini()
    spawn_config = fileUtils.load_ini_file()
    print("\ag Current global spawn list: \aw", spawn_config.global.SpawnList or "")
    if spawn_config[zone.ShortName()] then
        print("\ag Current zone spawn list: \aw", spawn_config[zone.ShortName()].SpawnList or "")
    else
        print("\ar No spawn configuration found for zone: \aw", zone.ShortName())
        fileUtils.add_zone_if_missing(spawn_config, zone.ShortName())
    end
end

local function initialize_zone_spawns()
    local global_spawn_table = utils.split(spawn_config.global.SpawnList, ",") or {}
    local zone_spawn_table = utils.split(spawn_config[zone.ShortName()].SpawnList, ",") or {}
    return utils.merge_tables(zone_spawn_table, global_spawn_table)
end

local function collect_spawns()
    while not stopped do
        zone_spawns = initialize_zone_spawns()
        local closest_id = spawns.get_closest_spawn(zone_spawns, invalid_spawns)
        if not closest_id then
            mq.delay('10s')
        else
            current_spawn = ground.Search(closest_id)
            local dist = current_spawn.Distance3D()
            if dist and dist <= nav.get_grab_distance() then
                spawns.grab_spawn(current_spawn)
            elseif dist then
                if nav.navigate(current_spawn.X(), current_spawn.Y(), current_spawn.Z()) then
                    while nav.nav_active() and not stopped do mq.delay(50) end
                    spawns.grab_spawn(current_spawn)
                else
                    table.insert(invalid_spawns, current_spawn.ID())
                    print("\ar Unable to navigate to ground spawn: \aw", current_spawn.DisplayName())
                end
            end
        end
    end
end

local function print_help()
    print("\ag ============ Gathering Help ============")
    print("\ay  Gathering:")
    print("\aw    /gather                \ag Start gathering loop")
    print("\aw    /gather stop           \ag Stop gathering")
    print("\ay  Zone Config:")
    print("\aw    /gather add <name>     \ag Add spawn to current zone")
    print("\aw    /gather remove <name>  \ag Remove spawn from current zone")
    print("\ay  Global Config:")
    print("\aw    /gather addglobal <name>    \ag Add spawn to all zones")
    print("\aw    /gather removeglobal <name> \ag Remove spawn from all zones")
    print("\ay  Utility:")
    print("\aw    /gather invalidate     \ag Skip current spawn")
    print("\aw    /gather clear          \ag Clear skipped spawns")
    print("\aw    /gather list           \ag List all ground spawns")
    print("\aw    /gather help           \ag Show this help")
    print("\ag ========================================")
end

local function stop_handler()
    stopped = true
    if nav.nav_active() then
        nav.stop()
    end
    mq.unbind("/gather")
end

local function bind_gather(...)
    local arguments = {...}
    local command = table.remove(arguments, 1)
    local spawn_name = table.concat(arguments, " ")
    if command == nil then
        collect_spawns()
    elseif command == "help" then
        print_help()
    elseif command == "invalidate" then
        if current_spawn then
            table.insert(invalid_spawns, current_spawn.ID())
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
    elseif command == "list" then
        spawns.get_spawn_list()
    elseif command == "stop" then
        stop_handler()
    elseif command == "add" and spawn_name ~= "" then
        spawn_config = fileUtils.add_spawn_to_config(spawn_config, zone.ShortName(), spawn_name)
    elseif command == "remove" and spawn_name ~= "" then
        spawn_config = fileUtils.remove_spawn_from_config(spawn_config, zone.ShortName(), spawn_name)
    elseif command == "addglobal" and spawn_name ~= "" then
        spawn_config = fileUtils.add_spawn_to_config(spawn_config, "global", spawn_name)
    elseif command == "removeglobal" and spawn_name ~= "" then
        spawn_config = fileUtils.remove_spawn_from_config(spawn_config, "global", spawn_name)
    end
end

local function setup()
    if not mq.TLO.Plugin("MQ2Nav").IsLoaded() then
        mq.cmd('/plugin MQ2Nav load noauto')
    end
    mq.bind("/gather", bind_gather)
end

setup()
load_ini()
print_help()
print("\ag Gathering ready for zone: \aw", zone.ShortName())
while not stopped do
    mq.doevents()
    mq.delay(1)
end
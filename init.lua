local mq = require('mq')
local fileUtils = require('util.fileUtils')
local nav = require('util.navigation')
local spawns = require('util.spawns')

local ground = mq.TLO.Ground
local zone = mq.TLO.Zone

local spawn_config = {}
local zone_spawns = {}
local invalid_spawns = {}
local exit = false

local function collect_spawns()
    while true do
        local closest_id = spawns.get_closest_spawn(zone_spawns, invalid_spawns)
        if not closest_id then
            mq.delay('10s')
        else
            local spawn = ground.Search(closest_id)
            local dist = spawn.Distance3D()
            if dist and dist <= nav.get_grab_distance() then
                spawns.grab_spawn(spawn)
            elseif dist then
                if nav.navigate(spawn.X(), spawn.Y(), spawn.Z()) then
                    while nav.nav_active() do mq.delay(50) end
                    spawns.grab_spawn(spawn)
                else
                    table.insert(invalid_spawns, spawn.ID())
                    print("Unable to navigate to ground spawn: ", spawn.DisplayName())
                end
            end
        end
    end
end

local function exit_handler()
    exit = true
    nav.stop()
    mq.unbind("/gather")
end

local function bind_gather(command)
    print("Gathering command received: ", command)
    if command == nil then
        collect_spawns()
    elseif command == "list" then
        spawns.get_spawn_list()
    elseif command == "stop" then
        exit_handler()
    end
end

local function setup()
    if not mq.TLO.Plugin("MQ2Nav").IsLoaded() then
        mq.cmd('/plugin MQ2Nav load noauto')
    end
    mq.bind("/gather", bind_gather)
end

setup()
spawn_config = fileUtils.load_ini_file()
print("Gathering in zone: ", zone.ShortName)

while not exit
 do
    mq.doevents()
    mq.delay(1)
end



local mq = require('mq')
local nav = require('util.navigation')
local spawns = require('util.spawns')

local ground = mq.TLO.Ground
local zone = mq.TLO.Zone

local spawn_types = {"Drop", "Glowing Globe", "Evergreen Leaf"}
local invalid_spawns = {}
local terminate = false

local function collect_spawns()
    while true do
        local closest_spawn = spawns.get_closest_spawn(spawn_types, invalid_spawns)
        if closest_spawn ~= nil
        then
            local spawn = ground.Search(closest_spawn)
            if spawn.Distance3D() and spawn.Distance3D() <= nav.get_grab_distance()
            then
                spawns.grab_spawn(spawn)
            elseif spawn.Distance3D() and spawn.Distance3D() > nav.get_grab_distance()
            then
                if nav.navigate(spawn.X(), spawn.Y(), spawn.Z())
                then
                    while nav.nav_active()
                    do
                        mq.delay(50)
                    end
                    spawns.grab_spawn(spawn)
                else
                    table.insert(invalid_spawns, spawn.ID())
                    print("Unable to navigate to ground spawn: ", spawn.DisplayName())
                end
            end
        else
            mq.delay('10s')
        end
    end
end

local function list_spawns()
    local all_spawn_names = {}
    all_spawn_names = spawns.get_spawn_list()
    for _, value in ipairs(all_spawn_names)
    do
        print("Ground spawn found: ", value)
    end
end

local function stop()
    terminate = true
end

if not mq.TLO.Plugin("MQ2Nav").IsLoaded()
then
    mq.cmd('/plugin MQ2Nav load noauto')
end

print(zone.ShortName)

mq.bind("/gather", collect_spawns)
mq.bind("/gatherlist", list_spawns)
mq.bind("/gatherstop", stop)

while not terminate
 do
    mq.doevents()
    mq.delay(1)
end



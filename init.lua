local mq = require('mq')
local nav = require('util.navigation')
local spawns = require('util.spawns')

local ground = mq.TLO.Ground

local spawn_types = {"Drop", "Evergreen Leaf"}
local invalid_spawns = {}


if not mq.TLO.Plugin("MQ2Nav").IsLoaded()
then
    mq.cmd('/plugin MQ2Nav load noauto')
end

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
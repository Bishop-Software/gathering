local mq = require('mq')
local nav = require('util.navigation')
local spawns = require('util.spawns')

local ground = mq.TLO.Ground

local spawn_type = "Drop"
local invalid_spawns = {}

local spawn = ground.Search(spawn_type)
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
        print("Unable to navigate to item ", spawn.DisplayName)
    end
end


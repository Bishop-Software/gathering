local mq = require("mq")
local ground = mq.TLO.Ground
local cursor = mq.TLO.Cursor

local spawns = {}

function spawns.grab_spawn(spawn)
    spawn.Grab()
    mq.delay(250)
    if cursor.ID()
    then
        mq.cmd("/autoinventory")
    end
end

function spawns.get_spawns(type)
    local all_spawns = {}
    local count = mq.TLO.GroundItemCount(type)
    local spawn_name = ground.First.DisplayName()
    print("total ground spawns: ", count)
    while spawn_name ~= nil
    do
        table.insert(all_spawns, spawn_name)
        spawn_name = ground.Next.DisplayName()
    end
    return all_spawns
end

return spawns
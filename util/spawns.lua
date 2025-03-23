local mq = require("mq")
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

return spawns
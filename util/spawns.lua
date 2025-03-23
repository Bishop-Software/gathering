local mq = require("mq")
local ground = mq.TLO.Ground
local cursor = mq.TLO.Cursor

local spawns = {}

local function get_spawn_count(type)
    local count = tostring(mq.TLO.GroundItemCount(type))
    return tonumber(count)
end

local function get_spawn_ids(type)
    local all_spawns = {}
    local count = get_spawn_count(type)
    local spawn_id = ground.First.ID()

    if count > 0
    then
        while spawn_id ~= nil
        do
            table.insert(all_spawns, spawn_id)
            spawn_id = ground.Next.ID()
        end
    end
    return all_spawns
end

local function is_invalid_spawn(invalid_spawns, value)
    for i, v in ipairs(invalid_spawns) do
        if v == value
        then
            return i
        end
    end
    return nil
end

function spawns.get_closest_spawn(type, invalid_spawns)
    local spawn_ids = get_spawn_ids(type)
    for i, value in pairs(spawn_ids)
    do
        if is_invalid_spawn(invalid_spawns, value) == nil
        then
            return spawn_ids[i]
        end
    end
    return nil
end

function spawns.grab_spawn(spawn)
    spawn.Grab()
    mq.delay("1s")
    if cursor.ID()
    then
        mq.cmd("/autoinventory")
    end
end

return spawns
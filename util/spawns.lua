local mq = require("mq")
local ground = mq.TLO.Ground
local cursor = mq.TLO.Cursor

local spawns = {}

local function get_spawn_count(type)
    local count = tostring(mq.TLO.GroundItemCount(type))
    return tonumber(count)
end

local function get_spawn_ids(type)
    local all_spawn_ids = {}
    local count = get_spawn_count(type)
    local spawn_id = ground.First.ID()
    if count > 0
    then
        while spawn_id ~= nil
        do
            table.insert(all_spawn_ids, spawn_id)
            spawn_id = ground.Next.ID()
        end
    end
    return all_spawn_ids
end

local function get_all_spawn_ids(types)
    local all_spawn_ids = {}
    for _, value in ipairs(types) do
        table.insert(all_spawn_ids, get_spawn_ids(value))
    end
    return all_spawn_ids
end

local function is_invalid_spawn_id(id, invalid_spawns)
    for _, invalid_id in pairs(invalid_spawns)
    do
        if invalid_id == id
        then
            return true
        end
    end
    return false
end

local function get_valid_spawn_id(spawn_ids, invalid_spawns)
    for _, id in ipairs(spawn_ids)
    do
        if not is_invalid_spawn_id(id, invalid_spawns)
        then
            return id
        end
    end
    return nil
end

local function determine_closest_spawn(all_spawn_ids, invalid_spawns)
    local valid_spawns = {}
    for _, spawn_ids in ipairs(all_spawn_ids)
    do
        local valid_spawn = get_valid_spawn_id(spawn_ids, invalid_spawns)
        if valid_spawn ~= nil
        then
            local valid_spawn_data = ground.Search(valid_spawn)
            local spawn_data = {spawn_id = valid_spawn_data.ID(), distance = valid_spawn_data.Distance3D()}
            table.insert(valid_spawns, spawn_data)
        end
    end
    table.sort(valid_spawns, function (a, b)
        return a["distance"] < b["distance"]
    end)
    if next(valid_spawns) ~=nil
    then
        return valid_spawns[1]["spawn_id"]
    else
        return nil
    end
end

function spawns.get_closest_spawn(types, invalid_spawns)
    local all_spawn_ids = get_all_spawn_ids(types)
    return determine_closest_spawn(all_spawn_ids, invalid_spawns)
end

function spawns.grab_spawn(spawn)
    spawn.Grab()
    mq.delay("1s")
    if cursor.ID()
    then
        mq.cmd("/autoinventory")
    end
end

function spawns.get_spawn_list()
    local all_spawn_names = {}
    local count = get_spawn_count('')
    local spawn_name = ground.First.DisplayName()
    if count > 0
    then
        while spawn_name ~= nil
        do
            table.insert(all_spawn_names, spawn_name)
            spawn_name = ground.Next.DisplayName()
        end
    end
    return all_spawn_names
end

return spawns
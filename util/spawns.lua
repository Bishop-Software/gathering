local mq = require("mq")
local ground = mq.TLO.Ground
local cursor = mq.TLO.Cursor

local spawns = {}

local function get_spawn_ids(type)
    local ids = {}
    local count = tonumber(tostring(mq.TLO.GroundItemCount(type)))
    local id = ground.First.ID()
    while count > 0 and id do
        table.insert(ids, id)
        id = ground.Next.ID()
    end
    return ids
end

local function get_all_spawn_ids(types)
    local all = {}
    for _, t in ipairs(types) do
        table.insert(all, get_spawn_ids(t))
    end
    return all
end

local function is_invalid(id, invalids)
    for _, invalid in ipairs(invalids) do
        if invalid == id then return true end
    end
    return false
end

local function first_valid(spawn_ids, invalids)
    for _, id in ipairs(spawn_ids) do
        if not is_invalid(id, invalids) then return id end
    end
end

local function closest_spawn(all_spawn_ids, invalids)
    local valid = {}
    for _, ids in ipairs(all_spawn_ids) do
        local id = first_valid(ids, invalids)
        if id then
            local data = ground.Search(id)
            table.insert(valid, {id = data.ID(), dist = data.Distance3D()})
        end
    end
    table.sort(valid, function(a, b) return a.dist < b.dist end)
    return valid[1] and valid[1].id or nil
end

function spawns.get_closest_spawn(types, invalids)
    return closest_spawn(get_all_spawn_ids(types), invalids)
end

function spawns.grab_spawn(spawn)
    spawn.Grab()
    mq.delay("1s")
    if cursor.ID() then mq.cmd("/autoinventory") end
end

function spawns.get_spawn_list()
    for _, id in ipairs(get_spawn_ids('')) do
        print("\ag Ground spawn found: \aw", ground.Search(id))
    end
end

return spawns
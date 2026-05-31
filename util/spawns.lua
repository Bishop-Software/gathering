local mq = require("mq")
local ground = mq.TLO.Ground
local cursor = mq.TLO.Cursor

local spawns = {}

local function get_spawn_ids(type)
    local ids = {}
    if mq.TLO.GroundItemCount(type)() == 0 then return ids end
    local id = ground.First.ID()
    while id do
        table.insert(ids, tostring(id))
        id = ground.Next.ID()
    end
    return ids
end

local function closest_spawn(types, invalid_set, max_distance)
    -- Build type lookup set for O(1) name matching
    local type_set = {}
    for _, t in ipairs(types) do
        type_set[t] = true
    end

    -- Phase 1: single pass over all ground items (ground.First/Next is unfiltered)
    local candidate_ids = {}
    for _, id in ipairs(get_spawn_ids('')) do
        if not invalid_set[id] then
            table.insert(candidate_ids, id)
        end
    end

    -- Phase 2: query name and distance, filter to configured types only
    local closest_id = nil
    local closest_dist = math.huge
    for _, id in ipairs(candidate_ids) do
        local data = ground.Search(id)
        if data then
            local name = data.DisplayName()
            if name and type_set[name] then
                local dist = data.Distance()
                if dist and dist < closest_dist and (max_distance == 0 or dist <= max_distance) then
                    closest_id = id
                    closest_dist = dist
                end
            end
        end
    end

    return closest_id
end

function spawns.get_closest_spawn(types, invalids, max_distance)
    return closest_spawn(types, invalids, max_distance or 0)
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
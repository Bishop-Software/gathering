local mq = require("mq")
local ground = mq.TLO.Ground
local cursor = mq.TLO.Cursor

local spawns = {}

local function get_spawn_ids(type)
    local ids = {}
    if mq.TLO.GroundItemCount(type)() == 0 then return ids end
    local id = ground.First.ID()
    while id do
        table.insert(ids, id)
        id = ground.Next.ID()
    end
    return ids
end

local function closest_spawn(types, invalids)
    -- Convert invalids to a set for O(1) lookup
    local invalid_set = {}
    for _, invalid in ipairs(invalids) do
        invalid_set[invalid] = true
    end
    
    local closest_id = nil
    local closest_dist = math.huge
    
    -- Single pass through all types, tracking minimum distance
    for _, t in ipairs(types) do
        if mq.TLO.GroundItemCount(t)() > 0 then
            local id = ground.First.ID()
            while id do
                if not invalid_set[id] then
                    local data = ground.Search(tostring(id))
                    if data then
                        local dist = data.Distance3D()
                        if dist and dist < closest_dist then
                            closest_id = id
                            closest_dist = dist
                        end
                    end
                end
                id = ground.Next.ID()
            end
        end
    end
    
    return closest_id
end

function spawns.get_closest_spawn(types, invalids)
    return closest_spawn(types, invalids)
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
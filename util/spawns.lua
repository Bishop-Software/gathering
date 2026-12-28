local mq = require("mq")
local ground = mq.TLO.Ground
local cursor = mq.TLO.Cursor
local grab_timeout = 2000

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

-- Returns the spawn, or nil if it no longer exists.
-- ground.Search always returns an object, so the ID has to be checked to know whether it found anything.
function spawns.get_spawn(id)
    local spawn = ground.Search(tostring(id))
    if spawn and spawn.ID() then return spawn end
    return nil
end

function spawns.cursor_occupied()
    return (cursor.ID() or 0) ~= 0
end

-- Yields to the main loop until condition() is true. Returns false on timeout.
local function wait_until(condition, timeout_ms)
    local deadline = mq.gettime() + timeout_ms
    while not condition() do
        if mq.gettime() >= deadline then return false end
        coroutine.yield()
    end
    return true
end

-- Must be called from a coroutine with an empty cursor. Returns true only if an item reached the cursor.
function spawns.grab_spawn(spawn)
    spawn.Grab()
    if not wait_until(spawns.cursor_occupied, grab_timeout) then return false end
    mq.cmd("/autoinventory")
    wait_until(function() return not spawns.cursor_occupied() end, grab_timeout)
    return true
end

function spawns.get_spawn_list()
    for _, id in ipairs(get_spawn_ids('')) do
        print("\ag Ground spawn found: \aw", ground.Search(id))
    end
end

return spawns
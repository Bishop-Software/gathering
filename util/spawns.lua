local mq = require("mq")
local navigation = require("util.navigation")
local utils = require("util.utils")
local ground = mq.TLO.Ground
local cursor = mq.TLO.Cursor
local grab_timeout = 2000
local awaiting_item = false -- an item was clicked and hasn't been put away yet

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

-- Finds the matching spawn with the shortest run. Returns its ID, or nil if none can be reached,
-- and a list of {id, name} for the spawns found to have no path.
-- is_skipped(id) excludes spawns. max_distance is horizontal; 0 means no limit.
function spawns.get_closest_spawn(types, is_skipped, max_distance)
    local type_set = {}
    for _, t in ipairs(types) do
        type_set[utils.spawn_key(t)] = true
    end

    local candidates = {}
    for _, id in ipairs(get_spawn_ids('')) do
        if not is_skipped(id) then
            local spawn = ground.Search(id)
            local display_name = spawn.DisplayName()
            local name = display_name and utils.spawn_key(display_name)
            if name and type_set[name] then
                local x, y, z = spawn.X(), spawn.Y(), spawn.Z()
                local horizontal, distance = spawn.Distance(), spawn.Distance3D()
                -- MQ can suspend the script at any point, so the spawn may vanish between these reads
                if x and y and z and horizontal and distance and (max_distance == 0 or horizontal <= max_distance) then
                    table.insert(candidates, {id = id, name = name, x = x, y = y, z = z, distance = distance})
                end
            end
        end
    end
    table.sort(candidates, function(a, b) return a.distance < b.distance end)

    -- Each path length is a full pathfind. A run is never shorter than the straight line,
    -- so stop once the remaining candidates can't beat the best run.
    local unreachable = {}
    local closest_id = nil
    local shortest = math.huge
    for _, candidate in ipairs(candidates) do
        if candidate.distance >= shortest then break end
        if candidate.distance <= navigation.get_grab_distance() then
            return candidate.id, unreachable -- can be grabbed from here
        end
        local length = navigation.path_length(candidate.x, candidate.y, candidate.z)
        if not length then
            table.insert(unreachable, {id = candidate.id, name = candidate.name})
        elseif length < shortest then
            closest_id = candidate.id
            shortest = length
        end
    end

    return closest_id, unreachable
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
    awaiting_item = true
    spawn.Grab()
    local grabbed = wait_until(spawns.cursor_occupied, grab_timeout)
    awaiting_item = false
    if not grabbed then return false end
    mq.cmd("/autoinventory")
    wait_until(function() return not spawns.cursor_occupied() end, grab_timeout)
    return true
end

-- Puts away an item that was still on its way to the cursor when the worker stopped.
-- Called from the main loop's thread, after the worker's last resume.
function spawns.finish_grab()
    if not awaiting_item then return end
    awaiting_item = false
    mq.delay(grab_timeout, spawns.cursor_occupied)
    if spawns.cursor_occupied() then mq.cmd("/autoinventory") end
end

function spawns.get_spawn_list()
    for _, id in ipairs(get_spawn_ids('')) do
        print("\ag Ground spawn found: \aw", ground.Search(id))
    end
end

return spawns
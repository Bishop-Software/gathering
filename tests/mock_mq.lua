-- A minimal stand-in for MacroQuest's mq module, driven by a small simulated world.
-- Each mq.delay() call from the main loop is one tick; world.on_tick(tick) scripts events.
local mock = {}

local tick_ms = 50
local max_ticks = 5000

function mock.new(options)
    options = options or {}
    local world = {
        items = {},          -- id -> {name, x, y, z, ungrabbable, path_length}
        me = {x = 0, y = 0, z = 0},
        zone = "testzone",
        dead = false,
        auto_attack = false,
        combat_state = "ACTIVE",
        free_inventory = 5,
        cursor = nil,
        grab_lag = 0,        -- ms before a grabbed item reaches the cursor
        incoming = nil,      -- {name, at} of a grabbed item on its way
        inventory = {},
        nav_loaded = options.nav_loaded ~= false,
        nav_loadable = options.nav_loadable ~= false,
        nav_target = nil,
        nav_speed = 10,      -- units per tick
        nav_starts = 0,
        no_path = false,
        mesh_loaded = true,
        pathfinds = 0,       -- PathLength calls
        grabs = 0,
        ticks = 0,
        now = 0,
        output = {},
        on_tick = nil,
        command = nil,       -- the bound /gather handler
    }

    local function distance(item, use_z)
        local dx, dy, dz = item.x - world.me.x, item.y - world.me.y, use_z and item.z - world.me.z or 0
        return math.sqrt(dx * dx + dy * dy + dz * dz)
    end

    local function deliver()
        if world.incoming and world.now >= world.incoming.at then
            world.cursor = world.incoming.name
            world.incoming = nil
        end
    end

    -- Like the real TLO: always an object, whose members return nil if the item doesn't exist
    local function ground_item(search)
        local id = assert(tonumber(search), "the mock only finds items by ID")
        local function member(get)
            return function()
                local item = world.items[id]
                if item then return get(item) end
                return nil
            end
        end
        return {
            ID = member(function() return id end),
            DisplayName = member(function(item) return item.name end),
            X = member(function(item) return item.x end),
            Y = member(function(item) return item.y end),
            Z = member(function(item) return item.z end),
            Distance = member(function(item) return distance(item, false) end),
            Distance3D = member(function(item) return distance(item, true) end),
            Grab = member(function(item)
                world.grabs = world.grabs + 1
                if item.ungrabbable or world.cursor or distance(item, true) >= 20 then return false end
                world.incoming = {name = item.name, at = world.now + world.grab_lag}
                deliver()
                world.items[id] = nil
                return true
            end),
        }
    end

    local results, position = {}, 1
    local function current_id() return results[position] end
    local ground = {
        Search = ground_item,
        First = {ID = function() position = 1; return current_id() end},
        Next = {ID = function() position = position + 1; return current_id() end},
    }

    -- An item's path_length overrides the straight line; -1 means no path
    local function path_length(destination)
        if world.no_path then return -1 end
        local x, y, z = destination:match("locxyz (%S+) (%S+) (%S+)")
        local point = {x = tonumber(x), y = tonumber(y), z = tonumber(z)}
        for _, item in pairs(world.items) do
            if item.path_length and item.x == point.x and item.y == point.y and item.z == point.z then
                return item.path_length
            end
        end
        return distance(point, true)
    end

    local navigation = {
        MeshLoaded = function() return world.mesh_loaded end,
        PathLength = function(destination)
            return function()
                world.pathfinds = world.pathfinds + 1
                return path_length(destination)
            end
        end,
        Active = function() return world.nav_target ~= nil end,
        PathExists = function(destination) return function() return path_length(destination) >= 0 end end,
    }

    local function run_command(command)
        if command:find("/nav stop", 1, true) then
            world.nav_target = nil
        elseif command:find("/nav locxyz", 1, true) then
            local x, y, z, dist = command:match("locxyz (%S+) (%S+) (%S+) | distance=(%S+)")
            world.nav_target = {x = tonumber(x), y = tonumber(y), z = tonumber(z), distance = tonumber(dist)}
            world.nav_starts = world.nav_starts + 1
        elseif command:find("/autoinventory", 1, true) then
            table.insert(world.inventory, world.cursor)
            world.cursor = nil
        elseif command:find("/plugin MQ2Nav load", 1, true) then
            world.nav_loaded = world.nav_loadable
        end
    end

    local function move()
        local target = world.nav_target
        if not target then return end
        local remaining = distance(target, true)
        local step = math.min(world.nav_speed, math.max(0, remaining - target.distance))
        if step > 0 then
            for _, axis in ipairs({"x", "y", "z"}) do
                world.me[axis] = world.me[axis] + (target[axis] - world.me[axis]) * step / remaining
            end
        end
        if remaining - step <= target.distance + 0.001 then world.nav_target = nil end
    end

    local tlo = {
        Ground = ground,
        GroundItemCount = function()
            return function()
                results = {}
                for id in pairs(world.items) do table.insert(results, id) end
                table.sort(results)
                return #results
            end
        end,
        Cursor = {ID = function() return world.cursor and 1 or nil end},
        EverQuest = {Server = function() return "mock.server" end},
        Zone = {ShortName = function() return world.zone end},
        Plugin = function() return {IsLoaded = function() return world.nav_loaded end} end,
        Me = {
            Dead = function() return world.dead end,
            Combat = function() return world.auto_attack end,
            CombatState = function() return world.combat_state end,
            FreeInventory = function() return world.free_inventory end,
        },
    }

    world.mq = {
        configDir = "mock",
        TLO = setmetatable(tlo, {__index = function(_, key)
            if key == "Navigation" and world.nav_loaded then return navigation end
            return nil
        end}),
        cmd = run_command,
        cmdf = function(format, ...) run_command(format:format(...)) end,
        gettime = function() return world.now end,
        doevents = function() end,
        bind = function(_, handler) world.command = handler end,
        unbind = function() world.command = nil end,
        delay = function(ms, condition)
            if condition then
                local deadline = world.now + ms
                while not condition() and world.now < deadline do
                    world.now = world.now + tick_ms
                    deliver()
                end
                return
            end
            world.ticks = world.ticks + 1
            world.now = world.now + tick_ms
            if world.ticks > max_ticks then error("test ran too long; it never called /gather stop") end
            deliver()
            move()
            if world.on_tick then world.on_tick(world.ticks) end
        end,
    }

    function world.printed(text)
        for _, line in ipairs(world.output) do
            if line:find(text, 1, true) then return true end
        end
        return false
    end

    return world
end

return mock

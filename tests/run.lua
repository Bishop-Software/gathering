-- Runs init.lua against a mocked mq module. From the repository root: luajit tests/run.lua
package.path = "./?.lua;" .. package.path

local mock = require("tests.mock_mq")

local function check(condition, message)
    if not condition then error(message, 2) end
end

local function equal(actual, expected, what)
    if actual ~= expected then
        error(("%s: expected %s, got %s"):format(what, tostring(expected), tostring(actual)), 2)
    end
end

-- Runs the script until on_tick calls /gather stop, or for `ticks` ticks if given
local function run(world, config, ticks)
    for _, name in ipairs({"util.fileutils", "util.navigation", "util.spawns", "util.utils"}) do
        package.loaded[name] = nil
    end
    package.loaded.mq = world.mq
    -- Replace the INI parser so tests never touch the disk
    package.loaded["lib.LIP"] = {load = function() return config end, save = function() end}
    config = config or {global = {SpawnList = "Herb"}}

    local on_tick = world.on_tick
    world.on_tick = function(tick)
        if tick == 1 then world.command() end
        if on_tick then on_tick(tick) end
        if ticks and tick >= ticks and world.command then world.command("stop") end
    end

    local real_print, real_open = print, io.open
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        table.insert(world.output, table.concat(parts, " "))
    end
    io.open = function() return {close = function() end} end
    local ok, err = xpcall(function() dofile("init.lua") end, debug.traceback)
    print, io.open = real_print, real_open
    if not ok then error(err, 0) end
end

local function herb(x, extra)
    local item = {name = "Herb", x = x, y = 0, z = 0}
    for key, value in pairs(extra or {}) do item[key] = value end
    return item
end

local tests = {}
local function test(name, body) table.insert(tests, {name = name, body = body}) end

test("gathers every configured item and ignores others", function()
    local world = mock.new()
    world.items = {[1] = herb(100), [2] = herb(5), [3] = {name = "Rock", x = 30, y = 0, z = 0}}
    run(world, nil, 100)
    equal(#world.inventory, 2, "items collected")
    check(world.items[3], "an unconfigured item was taken")
end)

test("moves on when the target is taken mid-run", function()
    local world = mock.new()
    world.items = {[1] = herb(200), [2] = herb(-300)}
    world.on_tick = function(tick)
        if tick == 5 then world.items[1] = nil end
        if tick == 8 then check(not world.nav_target or world.nav_target.x == -300, "still running to a taken item") end
    end
    run(world, nil, 200)
    equal(#world.inventory, 1, "items collected")
    check(not world.printed("stopped by an error"), "worker crashed")
end)

test("keeps gathering after zoning mid-run", function()
    local world = mock.new()
    world.items = {[1] = herb(200)}
    world.on_tick = function(tick)
        if tick == 5 then
            world.zone = "otherzone"
            -- Same ID, different item: the old target must not carry over
            world.items = {[1] = {name = "Rock", x = 200, y = 0, z = 0}, [2] = herb(400)}
        end
    end
    run(world, nil, 200)
    equal(#world.inventory, 1, "items collected")
    check(world.items[1], "grabbed the item that reused the old target's ID")
end)

test("invalidate mid-run skips the target and continues", function()
    local world = mock.new()
    world.items = {[1] = herb(200), [2] = herb(-300)}
    world.on_tick = function(tick)
        if tick == 5 then world.command("invalidate") end
    end
    run(world, nil, 200)
    equal(#world.inventory, 1, "items collected")
    check(world.items[1], "invalidated item was gathered")
end)

local blockers = {
    {"auto-attack", function(w, on) w.auto_attack = on end},
    {"being attacked", function(w, on) w.combat_state = on and "COMBAT" or "ACTIVE" end},
    {"death", function(w, on) w.dead = on end},
    {"full bags", function(w, on) w.free_inventory = on and 0 or 5 end},
    {"an item on the cursor", function(w, on) w.cursor = on and "Sword" or nil end},
    {"a missing navmesh", function(w, on) w.mesh_loaded = not on end},
}
for _, blocker in ipairs(blockers) do
    local name, set = blocker[1], blocker[2]

    test("does not start while blocked by " .. name, function()
        local world = mock.new()
        world.items = {[1] = herb(100)}
        set(world, true)
        world.on_tick = function(tick)
            if tick == 50 then
                equal(world.nav_starts, 0, "runs started while blocked")
                equal(world.grabs, 0, "grabs while blocked")
                set(world, false)
            end
        end
        run(world, nil, 150)
        equal(#world.inventory, 1, "items collected after unblocking")
    end)

    test("stops a run when blocked by " .. name, function()
        local world = mock.new()
        world.items = {[1] = herb(200)}
        world.on_tick = function(tick)
            if tick == 5 then set(world, true) end
            if tick == 7 then check(not world.nav_target, "still running while blocked") end
            if tick == 50 then
                equal(world.nav_starts, 1, "runs started")
                set(world, false)
            end
        end
        run(world, nil, 150)
        equal(#world.inventory, 1, "items collected after unblocking")
    end)
end

test("pause stops the run and resume finishes it", function()
    local world = mock.new()
    world.items = {[1] = herb(200)}
    world.on_tick = function(tick)
        if tick == 5 then world.command("pause") end
        if tick == 50 then
            check(not world.nav_target, "still running while paused")
            equal(world.nav_starts, 1, "runs started")
            world.command("resume")
        end
    end
    run(world, nil, 150)
    equal(#world.inventory, 1, "items collected")
end)

test("skips an item that can't be picked up, without counting it", function()
    local world = mock.new()
    world.items = {[1] = herb(5, {ungrabbable = true}), [2] = herb(100)}
    world.on_tick = function(tick)
        if tick == 299 then world.command("status") end
    end
    run(world, nil, 300)
    equal(world.grabs, 4, "grab attempts")
    equal(#world.inventory, 1, "items collected")
    check(world.printed("1 total this session"), "failed grabs were counted")
end)

test("caps GrabDistance below the click limit", function()
    local world = mock.new()
    world.items = {[1] = herb(100)}
    run(world, {global = {SpawnList = "Herb", GrabDistance = 50}}, 150)
    equal(#world.inventory, 1, "items collected")
end)

-- Records the x position of each run's destination
local function record_runs(world)
    local runs = {}
    local last = 0
    world.on_tick = function()
        if world.nav_starts > last then
            last = world.nav_starts
            table.insert(runs, world.nav_target and world.nav_target.x)
        end
    end
    return runs
end

test("prefers the shorter run over the shorter straight line", function()
    local world = mock.new()
    world.items = {[1] = herb(50, {path_length = 600}), [2] = herb(-80)}
    local runs = record_runs(world)
    run(world, nil, 100)
    equal(runs[1], -80, "first destination")
    equal(#world.inventory, 2, "items collected")
end)

test("takes height into account", function()
    local world = mock.new()
    world.items = {[1] = herb(30, {z = 300}), [2] = herb(-100)}
    local runs = record_runs(world)
    run(world, nil, 150)
    equal(runs[1], -100, "first destination")
end)

test("doesn't pathfind to items that can't be closer", function()
    local world = mock.new()
    for id = 1, 20 do world.items[id] = herb(id * 100) end
    run(world, nil, 2)
    equal(world.pathfinds, 1, "pathfinds in the first scan")
end)

test("survives an item vanishing during a scan", function()
    local world = mock.new()
    world.items = {[1] = herb(100), [2] = herb(200)}
    local search = world.mq.TLO.Ground.Search
    world.mq.TLO.Ground.Search = function(id)
        local spawn = search(id)
        local name = spawn.DisplayName
        spawn.DisplayName = function()
            local result = name()
            if tonumber(id) == 1 then world.items[1] = nil end
            return result
        end
        return spawn
    end
    run(world, nil, 100)
    check(not world.printed("stopped by an error"), "worker crashed")
    equal(#world.inventory, 1, "items collected")
end)

test("grabs an item in reach without pathfinding", function()
    local world = mock.new()
    world.no_path = true
    world.items = {[1] = herb(5)}
    run(world, nil, 20)
    equal(#world.inventory, 1, "items collected")
    equal(world.pathfinds, 0, "pathfinds")
end)

test("skips an unreachable item for 3 minutes, then retries it", function()
    local world = mock.new()
    world.items = {[1] = herb(50, {path_length = -1}), [2] = herb(-100)}
    world.on_tick = function(tick)
        if tick == 100 then
            equal(#world.inventory, 1, "items collected while one is unreachable")
            check(world.printed("skipping it for now"), "no message for the skipped item")
            world.items[1].path_length = nil
        end
        if tick * 50 == 170000 then equal(#world.inventory, 1, "items collected before the skip ended") end
    end
    run(world, nil, 4000)
    equal(#world.inventory, 2, "items collected after the skip ended")
end)

test("keeps checking, without skipping, when nothing is reachable", function()
    local world = mock.new()
    world.no_path = true
    world.items = {[1] = herb(100)}
    world.on_tick = function(tick)
        if tick == 100 then
            equal(world.nav_starts, 0, "runs started")
            check(world.printed("No path from here"), "no message")
            world.no_path = false
        end
    end
    run(world, nil, 300)
    equal(#world.inventory, 1, "items collected once reachable")
end)

test("waits RetryWait seconds between scans", function()
    local world = mock.new()
    world.on_tick = function(tick)
        if tick == 10 then world.items = {[1] = herb(5)} end
        if tick == 95 then equal(world.grabs, 0, "grabs before 5 seconds") end
    end
    run(world, {global = {SpawnList = "Herb", RetryWait = 5}}, 110)
    equal(#world.inventory, 1, "items collected after 5 seconds")
end)

test("adding a spawn ends the wait early", function()
    local world = mock.new()
    world.items = {[1] = {name = "Rock", x = 5, y = 0, z = 0}}
    world.on_tick = function(tick)
        if tick == 10 then world.command("add", "Rock") end
    end
    run(world, nil, 20)
    equal(#world.inventory, 1, "items collected")
end)

test("loads MQ2Nav when it isn't loaded", function()
    local world = mock.new({nav_loaded = false})
    world.items = {[1] = herb(100)}
    run(world, nil, 100)
    equal(#world.inventory, 1, "items collected")
end)

test("exits with a message when MQ2Nav can't be loaded", function()
    local world = mock.new({nav_loaded = false, nav_loadable = false})
    run(world, nil, 10)
    check(world.printed("MQ2Nav could not be loaded"), "no message")
    equal(world.ticks, 0, "ticks run")
end)

test("reports a worker error and can be restarted", function()
    local world = mock.new()
    world.items = {[1] = herb(100)}
    local free_inventory = world.mq.TLO.Me.FreeInventory
    world.mq.TLO.Me.FreeInventory = function() error("boom") end
    world.on_tick = function(tick)
        if tick == 5 then
            check(world.printed("boom"), "error was not printed")
            world.mq.TLO.Me.FreeInventory = free_inventory
            world.command()
        end
    end
    run(world, nil, 100)
    equal(#world.inventory, 1, "items collected after restart")
end)

local failed = 0
for _, case in ipairs(tests) do
    local ok, err = pcall(case.body)
    print((ok and "PASS  " or "FAIL  ") .. case.name)
    if not ok then
        failed = failed + 1
        print("      " .. tostring(err))
    end
end
print(("%d passed, %d failed"):format(#tests - failed, failed))
os.exit(failed == 0 and 0 or 1)

local mq = require('mq')
local ini = require('util.ini')
local utils = require('util.utils')

local fileutils = {
    ini_file = ('%s/gathering_%s.ini'):format(
        mq.configDir,
        mq.TLO.EverQuest.Server():gsub('%.', '_')
    )
}

local default_settings = {GrabDistance = 18, RetryWait = 10, MaxDistance = 0}

local function save(section, key, value)
    if ini.write(fileutils.ini_file, section, key, value) then return true end
    print("\ar Could not save to: \aw", fileutils.ini_file)
    return false
end

-- Returns the global settings as numbers, adding any missing keys to the file
function fileutils.load_settings()
    if ini.read(fileutils.ini_file, "global", "SpawnList") == nil then
        save("global", "SpawnList", "")
    end
    local settings = {}
    for key, default in pairs(default_settings) do
        local value = ini.read(fileutils.ini_file, "global", key)
        if value == nil then save("global", key, default) end
        settings[key] = tonumber(value) or default
    end
    return settings
end

-- Section is "global" or a zone's short name
function fileutils.load_spawns(section)
    return utils.split(ini.read(fileutils.ini_file, section, "SpawnList"), ",")
end

local function index_of(list, spawn_name)
    for i, v in ipairs(list) do
        if utils.spawn_key(v) == spawn_name then return i end
    end
    return nil
end

function fileutils.add_spawn(section, spawn_name)
    spawn_name = utils.spawn_key(spawn_name)
    local list = fileutils.load_spawns(section)
    if index_of(list, spawn_name) then
        print("\ar Spawn already exists in: \aw", section, "\ar configuration: \aw", spawn_name)
        return
    end
    table.insert(list, spawn_name)
    if save(section, "SpawnList", table.concat(list, ",")) then
        print("\ag Added spawn to: \aw", section, "\ag configuration: \aw", spawn_name)
    end
end

function fileutils.remove_spawn(section, spawn_name)
    spawn_name = utils.spawn_key(spawn_name)
    local list = fileutils.load_spawns(section)
    local index = index_of(list, spawn_name)
    if not index then
        print("\ar Spawn not found in: \aw", section, "\ar configuration: \aw", spawn_name)
        return
    end
    while index do
        table.remove(list, index)
        index = index_of(list, spawn_name)
    end
    if save(section, "SpawnList", table.concat(list, ",")) then
        print("\ag Removed spawn from: \aw", section, "\ag configuration: \aw", spawn_name)
    end
end

return fileutils

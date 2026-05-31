local mq = require('mq')
local lip = require('lib.LIP')
local utils = require('util.utils')

local fileutils = {
    ini_file = ('%s/gathering_%s.ini'):format(
        mq.configDir,
        mq.TLO.EverQuest.Server():gsub('%.', '_')
    )
}

local function table_to_set(table)
    local set = {}
    for _, v in ipairs(table) do
        set[v] = true
    end
    return set
end

function fileutils.file_exists(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

local global_defaults = {SpawnList = "", GrabDistance = 18, RetryWait = 10, MaxDistance = 0}

local function ensure_global_defaults(config)
    local changed = false
    for key, value in pairs(global_defaults) do
        if config.global[key] == nil then
            config.global[key] = value
            changed = true
        end
    end
    if changed then
        lip.save(fileutils.ini_file, config)
    end
end

function fileutils.load_ini_file()
    if fileutils.file_exists(fileutils.ini_file) then
        local config = lip.load(fileutils.ini_file)
        ensure_global_defaults(config)
        return config
    else
        print("\ar No file found, creating default configuration.\ax")
        local default_config = {global = {SpawnList = "", GrabDistance = 18, RetryWait = 10}}
        lip.save(fileutils.ini_file, default_config)
        return default_config
    end
end

function fileutils.add_zone_if_missing(spawn_config, zone_name)
    if not spawn_config[zone_name] then
        spawn_config[zone_name] = {SpawnList = ""}
        lip.save(fileutils.ini_file, spawn_config)
        print("\ag Added missing zone to configuration: \aw", zone_name)
    end
end

function fileutils.add_spawn_to_config(spawn_config, zone_name, spawn_name)
    if not spawn_config[zone_name] then
        spawn_config[zone_name] = {SpawnList = spawn_name}
        lip.save(fileutils.ini_file, spawn_config)
        print("\ag Added spawn to: \aw", zone_name, "\ag configuration: \aw", spawn_name)
    else
        local zone_table = utils.split(spawn_config[zone_name].SpawnList or "", ",")
        local zone_set = table_to_set(zone_table)
        if not zone_set[spawn_name] then
            table.insert(zone_table, spawn_name)
            spawn_config[zone_name].SpawnList = table.concat(zone_table, ",")
            lip.save(fileutils.ini_file, spawn_config)
            print("\ag Added spawn to: \aw", zone_name, "\ag configuration: \aw", spawn_name)
        else
            print("\ar Spawn already exists in: \aw", zone_name, "\ar configuration: \aw", spawn_name)
        end
    end
    return spawn_config
end

function fileutils.remove_spawn_from_config(spawn_config, zone_name, spawn_name)
    if spawn_config[zone_name] then
        local zone_table = utils.split(spawn_config[zone_name].SpawnList or "", ",")
        local zone_set = table_to_set(zone_table)
        if zone_set[spawn_name] then
            local new_table = {}
            for _, v in ipairs(zone_table) do
                if v ~= spawn_name then
                    table.insert(new_table, v)
                end
            end
            spawn_config[zone_name].SpawnList = table.concat(new_table, ",")
            lip.save(fileutils.ini_file, spawn_config)
            print("\ag Removed spawn from: \aw", zone_name, "\ag configuration: \aw", spawn_name)
        else
            print("\ar Spawn not found in: \aw", zone_name, "\ar configuration: \aw", spawn_name)
        end
    else
        print("\ar No configuration found for zone: \aw", zone_name)
    end
    return spawn_config
end

return fileutils

local mq = require('mq')
local lip = require('lib.LIP')

local fileUtils = {
    ini_file = ('%s/gathering_%s_%s.ini'):format(mq.configDir, mq.TLO.EverQuest.Server(), mq.TLO.Me.CleanName())
}

local function table_has_value(table, value)
    for _, v in ipairs(table) do
        if v == value then
            return true
        end
    end
    return false
end

function fileUtils.file_exists(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

function fileUtils.load_ini_file()
    if fileUtils.file_exists(fileUtils.ini_file) then
        return lip.load(fileUtils.ini_file)
    else
        print("No file found, creating default configuration.")
        local default_config = {global = {SpawnList = ""}}
        lip.save(fileUtils.ini_file, default_config)
        return default_config
    end
end

function fileUtils.add_spawn_to_config(zone_spawn_config, zone, spawn_name)
    if not zone_spawn_config[zone] then
        zone_spawn_config[zone] = {spawn_name}
    elseif not table_has_value(zone_spawn_config[zone], spawn_name) then
        table.insert(zone_spawn_config[zone], spawn_name)
    else
        print("Spawn already exists in configuration: ", spawn_name)
        return zone_spawn_config
    end
    lip.save(fileUtils.ini_file, zone_spawn_config)
    print("Spawn added to configuration: ", spawn_name)
    return zone_spawn_config
end

return fileUtils
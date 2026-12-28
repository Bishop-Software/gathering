local utils = {}

-- Splits on the delimiter, trimming spaces around each part and dropping empty ones
function utils.split(input, delimiter)
    if input == nil or input == "" then
        return {}
    end
    local result = {}
    local regex = ("([^%s]+)"):format(delimiter)
    for each in input:gmatch(regex) do
        local trimmed = each:match("^%s*(.-)%s*$")
        if trimmed ~= "" then table.insert(result, trimmed) end
    end
    return result
end

-- MQ calls an item it has no name for "Drop<item number>/<number of that one spawn>".
-- Reduces "Drop12539/18", "Drop12539" and "12539" to "Drop12539"; other names are returned unchanged.
function utils.spawn_key(name)
    local number = name:match("^Drop(%d+)$") or name:match("^Drop(%d+)/%d+$") or name:match("^(%d+)$")
    if number then return ("Drop%05d"):format(tonumber(number)) end
    return name
end

function utils.merge_tables(t1, t2)
    local result = {}
    for _, v in ipairs(t1) do table.insert(result, v) end
    for _, v in ipairs(t2) do table.insert(result, v) end
    return result
end

return utils
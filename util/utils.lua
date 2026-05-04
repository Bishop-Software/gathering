local mq = require('mq')

local utils = {}

function utils.split(input, delimiter)
    if input == nil or input == "" then
        return {}
    end
    local result = {}
    local regex = ("([^%s]+)"):format(delimiter)
    for each in input:gmatch(regex) do
        table.insert(result, each)
    end
    return result
end

function utils.merge_tables(t1, t2)
    for _, v in ipairs(t2) do
        table.insert(t1, v)
    end
    return t1
end

return utils
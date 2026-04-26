local mq = require('mq')

local utils = {}

function utils.split(input, delimiter)
   local result = {}
   local regex = ("([^%s]+)"):format(delimiter)
    if input == nil or input == "" then
        return result
    else
        for each in input:gmatch(regex) do
            table.insert(result, each)
        end
    end
   return result
end

function utils.merge_tables(t1, t2)
    for k, v in pairs(t2) do
        table.insert(t1, v)
    end
    return t1
end

return utils
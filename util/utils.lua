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
    local result = {}
    for _, v in ipairs(t1) do table.insert(result, v) end
    for _, v in ipairs(t2) do table.insert(result, v) end
    return result
end

return utils
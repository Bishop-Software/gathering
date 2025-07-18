local mq = require('mq')

local fileUtils = {}

function fileUtils.file_exists(path)
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

return fileUtils
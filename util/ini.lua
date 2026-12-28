-- INI access through the Windows functions MacroQuest itself uses.
-- They change one key at a time and are safe when several characters write the same file at once,
-- which rewriting the whole file is not.
local ffi = require("ffi")

-- Declaring the same function twice is harmless, but another script may have declared it differently
pcall(ffi.cdef, [[
    int WritePrivateProfileStringA(const char* section, const char* key, const char* value, const char* file);
    unsigned long GetPrivateProfileStringA(const char* section, const char* key, const char* default_value,
        char* buffer, unsigned long size, const char* file);
]])

local buffer_size = 65536
local missing = "\1"

local ini = {}

-- Returns the value as a string, or nil if the key doesn't exist
function ini.read(file, section, key)
    local buffer = ffi.new("char[?]", buffer_size)
    local length = ffi.C.GetPrivateProfileStringA(section, key, missing, buffer, buffer_size, file)
    local value = ffi.string(buffer, length)
    if value == missing then return nil end
    return value
end

-- Returns false if the file could not be written
function ini.write(file, section, key, value)
    return ffi.C.WritePrivateProfileStringA(section, key, tostring(value), file) ~= 0
end

return ini

local mq = require('mq')

local nav = mq.TLO.Navigation
local grab_distance = 18

local navigation = {}

local function string_to_boolean(value)
    return string.lower(value) == "true" and true or false
end

function navigation.get_grab_distance()
    return grab_distance
end

function navigation.nav_active()
    return nav.Active()
end

function navigation.navigate(X, Y, Z)
    local coordinates = string.format("%d %d %d", X, Y, Z)
    local path_exists = tostring(nav.PathExists(string.format("locxyz %s", coordinates)))
    if not nav.Active() and string_to_boolean(path_exists)
    then
        mq.cmdf("/squelch /nav locxyz %s | distance=%s", coordinates, grab_distance)
        return true
    end
    return false
end

return navigation


local mq = require('mq')
local nav = mq.TLO.Navigation
local grab_distance = 18

local navigation = {}

function navigation.get_grab_distance()
    return grab_distance
end

function navigation.set_grab_distance(d)
    grab_distance = d
end

function navigation.nav_active()
    return nav.Active()
end

function navigation.navigate(X, Y, Z, distance)
    distance = distance or grab_distance
    local coordinates = string.format("%.4f %.4f %.4f", X, Y, Z)
    if not nav.Active() and nav.PathExists(string.format("locxyz %s", coordinates))() then
        mq.cmdf("/squelch /nav locxyz %s | distance=%s", coordinates, distance)
        return true
    end
    return false
end

function navigation.stop()
    if nav.Active() then
        mq.cmd("/squelch /nav stop")
    end
end

return navigation
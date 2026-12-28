local mq = require('mq')
local grab_distance = 18

-- Looked up on every use: the TLO is nil until MQ2Nav is loaded, which may happen after this module is required
local function nav_tlo()
    return mq.TLO.Navigation
end

local navigation = {}

function navigation.get_grab_distance()
    return grab_distance
end

function navigation.set_grab_distance(d)
    grab_distance = d
end

function navigation.nav_active()
    local nav = nav_tlo()
    return nav ~= nil and nav.Active() == true
end

function navigation.navigate(X, Y, Z, distance)
    distance = distance or grab_distance
    local coordinates = string.format("%.4f %.4f %.4f", X, Y, Z)
    local nav = nav_tlo()
    if nav and not nav.Active() and nav.PathExists(string.format("locxyz %s", coordinates))() then
        mq.cmdf("/squelch /nav locxyz %s | distance=%s", coordinates, distance)
        return true
    end
    return false
end

function navigation.stop()
    if navigation.nav_active() then
        mq.cmd("/squelch /nav stop")
    end
end

return navigation
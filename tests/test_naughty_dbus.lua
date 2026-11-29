-- Guard: no config module may load the full `naughty` (it grabs the
-- org.freedesktop.Notifications DBus name and starves dunst). Use
-- `naughty.core` instead.
-- Run from the config dir:  lua tests/test_naughty_dbus.lua

package.path = "./?.lua;" .. package.path
local T = require("tests.helper")
local test, eq = T.test, T.eq

test("no module requires bare naughty", function()
    local p = io.popen("ls *.lua themes/*/*.lua")
    local bad = {}
    for f in p:lines() do
        local h = io.open(f)
        local n = 0
        for line in h:lines() do
            n = n + 1
            if line:match("^%s*[^-]*require%s*%(?%s*[\"']naughty[\"']") then
                bad[#bad + 1] = f .. ":" .. n
            end
        end
        h:close()
    end
    p:close()
    eq(table.concat(bad, ","), "")
end)

T.done()

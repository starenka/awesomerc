-- Tests for battery.lua via the `acpi` backend (stubbed command output) and
-- the widget update path. Run: just test-one battery
package.path = "./?.lua;" .. package.path
local T = require("tests.helper")
T.install_stubs()

local test, eq, contains, not_contains = T.test, T.eq, T.contains, T.not_contains

local FG, WARN, CRIT = "#ffffff", "#ffff00", "#ff0000" -- from the beautiful stub

-- Fresh battery + blinker modules; script `acpi -b` / `acpi -a` output.
local function setup(bat_out, ac_out)
    T.reset()
    package.loaded["blinker"] = nil
    local battery = T.fresh("battery")
    battery.settings.method = "acpi"
    T.state.outputs["acpi -b"] = bat_out
    T.state.outputs["acpi -a"] = ac_out or "Adapter 0: off-line\n"
    return battery
end

-- Run get_info and return its three results.
local function info(battery)
    local crit, blank, markup
    battery.get_info(function(c, b, m) crit, blank, markup = c, b, m end)
    return crit, blank, markup
end

test("discharging: minus sign, hh:mm remaining, normal colour", function()
    local b = setup("Battery 0: Discharging, 50%, 01:30:00 remaining\n")
    local crit, _, m = info(b)
    eq(crit, false)
    contains(m, "-50%")
    contains(m, "1:30")
    contains(m, "(b0)")
    contains(m, 'color="' .. FG .. '"')
    not_contains(m, "↯")
end)

test("charging on AC: lightning + plus sign, time until charged", function()
    local b = setup("Battery 0: Charging, 40%, 00:45:00 until charged\n",
                    "Adapter 0: on-line\n")
    local _, _, m = info(b)
    contains(m, "↯ +40%")
    contains(m, "0:45")
end)

test("full on AC: lightning, no sign, no time", function()
    local b = setup("Battery 0: Full, 100%\n", "Adapter 0: on-line\n")
    local _, _, m = info(b)
    contains(m, "↯ 100%")
    not_contains(m, "+100%")
    not_contains(m, "-100%")
end)

test("minutes are zero padded", function()
    local b = setup("Battery 0: Discharging, 60%, 02:05:00 remaining\n")
    local _, _, m = info(b)
    contains(m, "2:05")
end)

test("warning level uses the warning colour and does not blink", function()
    local b = setup("Battery 0: Discharging, 30%, 00:40:00 remaining\n")
    local crit, _, m = info(b)
    eq(crit, false)
    contains(m, 'color="' .. WARN .. '"')
end)

test("just above warning level stays normal", function()
    local b = setup("Battery 0: Discharging, 31%, 00:40:00 remaining\n")
    local _, _, m = info(b)
    contains(m, 'color="' .. FG .. '"')
end)

test("critical level: critical colour and blink flag", function()
    local b = setup("Battery 0: Discharging, 15%, 00:10:00 remaining\n")
    local crit, _, m = info(b)
    eq(crit, true)
    contains(m, 'color="' .. CRIT .. '"')
end)

test("blank frame has the same text but is transparent (stable width)", function()
    local b = setup("Battery 0: Discharging, 10%, 00:10:00 remaining\n")
    local _, blank, m = info(b)
    contains(blank, 'alpha="1"')
    contains(blank, "-10%")
    not_contains(blank, "color=")
    contains(m, "-10%")
end)

test("critical also applies while charging", function()
    local b = setup("Battery 0: Charging, 5%, 01:00:00 until charged\n",
                    "Adapter 0: on-line\n")
    local crit, _, m = info(b)
    eq(crit, true)
    contains(m, 'color="' .. CRIT .. '"')
    contains(m, "+5%")
end)

test("custom thresholds from settings are honoured", function()
    local b = setup("Battery 0: Discharging, 40%, 01:00:00 remaining\n")
    b.settings.warning.level = 50
    local _, _, m = info(b)
    contains(m, 'color="' .. WARN .. '"')
end)

test("two batteries: shows the one that is actually in use", function()
    local b = setup("Battery 0: Discharging, 60%, 02:00:00 remaining\n" ..
                    "Battery 1: Full, 100%\n")
    local _, _, m = info(b)
    contains(m, "(b0)")
    contains(m, "60%")
end)

test("no batteries reported: falls back to 0% (and so counts as critical)", function()
    -- Documents current behaviour: an empty `acpi -b` looks like a dead battery.
    local b = setup("")
    local crit, _, m = info(b)
    eq(crit, true)
    contains(m, "0%")
end)

test("update(): critical starts blinking, healthy again stops it", function()
    local b = setup("Battery 0: Discharging, 10%, 00:10:00 remaining\n")
    local blinker = require("blinker")
    local w = T.textbox()
    b.update(w)
    eq(type(blinker.blinkers[w]), "table", "should be blinking")
    T.state.outputs["acpi -b"] = "Battery 0: Discharging, 80%, 03:00:00 remaining\n"
    b.update(w)
    eq(blinker.blinkers[w], nil, "should have stopped")
    contains(w.markup, "-80%")
end)

test("update(): non-critical sets markup and never blinks", function()
    local b = setup("Battery 0: Discharging, 80%, 03:00:00 remaining\n")
    local blinker = require("blinker")
    local w = T.textbox()
    b.update(w)
    contains(w.markup, "-80%")
    eq(blinker.blinkers[w], nil)
end)

T.done()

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

-- Low-battery toast (dunst, via notify-send): sticky, with a progress bar.
local function notify_cmds()
    local out = {}
    for _, c in ipairs(T.state.spawned) do
        if c:match("^notify%-send") then out[#out + 1] = c end
    end
    return out
end

local function toast_setup(bat_out, ac_out)
    local b = setup(bat_out, ac_out)
    setmetatable(T.state.outputs, { __index = function(_, k)
        if k:match("^notify%-send") then return "42\n" end
    end })
    return b
end

test("toast: critical + discharging sends a sticky notification with progress bar", function()
    local b = toast_setup("Battery 0: Discharging, 10%, 00:10:00 remaining\n")
    b.update(T.textbox())
    local n = notify_cmds()
    eq(#n, 1)
    contains(n[1], "-t 0")
    contains(n[1], "-u critical")
    contains(n[1], "int:value:10")
    contains(n[1], "x-dunst-stack-tag:battery")
    contains(n[1], "-p")
    contains(n[1], "string:bgcolor:" .. CRIT)
    contains(n[1], "string:fgcolor:#000000")
    contains(n[1], "string:hlcolor:#000000")
end)

test("toast: warning level sends a normal toast that expires after 15s, in the warning colour", function()
    local b = toast_setup("Battery 0: Discharging, 25%, 00:40:00 remaining\n")
    b.update(T.textbox())
    local n = notify_cmds()
    eq(#n, 1)
    contains(n[1], "-t 15000")
    contains(n[1], "-u normal")
    contains(n[1], "int:value:25")
    contains(n[1], "string:bgcolor:" .. WARN)
    contains(n[1], "string:fgcolor:#000000")
    contains(n[1], "x-dunst-stack-tag:battery")
    not_contains(n[1], "-t 0")
end)

test("toast: warning is sent once; crossing into critical replaces it with a sticky one", function()
    local b = toast_setup("Battery 0: Discharging, 25%, 00:40:00 remaining\n")
    local w = T.textbox()
    b.update(w); b.update(w)
    eq(#notify_cmds(), 1)
    T.state.outputs["acpi -b"] = "Battery 0: Discharging, 15%, 00:20:00 remaining\n"
    b.update(w); b.update(w)
    local n = notify_cmds()
    eq(#n, 2)
    contains(n[2], "-t 0")
    contains(n[2], "int:value:15")
    contains(n[2], "string:bgcolor:" .. CRIT)
end)

test("toast: warning toast is closed when plugged in", function()
    local b = toast_setup("Battery 0: Discharging, 25%, 00:40:00 remaining\n")
    local w = T.textbox()
    b.update(w)
    T.state.outputs["acpi -b"] = "Battery 0: Charging, 26%, 01:00:00 until charged\n"
    T.state.outputs["acpi -a"] = "Adapter 0: on-line\n"
    b.update(w)
    local closed = false
    for _, c in ipairs(T.state.spawned) do
        if c:match("CloseNotification") then closed = true end
    end
    eq(closed, true)
end)

test("toast: sent once, not on every poll", function()
    local b = toast_setup("Battery 0: Discharging, 10%, 00:10:00 remaining\n")
    local w = T.textbox()
    b.update(w); b.update(w); b.update(w)
    eq(#notify_cmds(), 1)
end)

test("toast: not sent while charging or above the warning level", function()
    local b = toast_setup("Battery 0: Charging, 10%, 01:00:00 until charged\n",
                          "Adapter 0: on-line\n")
    b.update(T.textbox())
    T.state.outputs["acpi -b"] = "Battery 0: Discharging, 31%, 00:30:00 remaining\n"
    b.update(T.textbox())
    eq(#notify_cmds(), 0)
end)

test("toast: no battery at all (0% fallback) does not toast", function()
    local b = toast_setup("")
    b.update(T.textbox())
    eq(#notify_cmds(), 0)
end)

test("toast: closed by id once plugged in, and re-armed afterwards", function()
    local b = toast_setup("Battery 0: Discharging, 10%, 00:10:00 remaining\n")
    local w = T.textbox()
    b.update(w)
    T.state.outputs["acpi -b"] = "Battery 0: Charging, 11%, 01:00:00 until charged\n"
    T.state.outputs["acpi -a"] = "Adapter 0: on-line\n"
    b.update(w)
    local closes = {}
    for _, c in ipairs(T.state.spawned) do
        if c:match("CloseNotification") then closes[#closes + 1] = c end
    end
    eq(#closes, 1)
    contains(closes[1], " 42")
    -- unplugged and still low: toast again
    T.state.outputs["acpi -b"] = "Battery 0: Discharging, 10%, 00:10:00 remaining\n"
    T.state.outputs["acpi -a"] = "Adapter 0: off-line\n"
    b.update(w)
    eq(#notify_cmds(), 2)
end)

local HISTORY_WITH_42 = '{ "data" : [ [ { "id" : {\n\t"type" : "i",\n\t"data" : 42 } } ] ] }'

test("toast: percentage drop updates the open toast in place (-r id)", function()
    local b = toast_setup("Battery 0: Discharging, 15%, 00:20:00 remaining\n")
    local w = T.textbox()
    b.update(w)
    T.state.outputs["acpi -b"] = "Battery 0: Discharging, 14%, 00:18:00 remaining\n"
    b.update(w)
    local n = notify_cmds()
    eq(#n, 2)
    contains(n[2], "-r 42")
    contains(n[2], "int:value:14")
    contains(n[2], "14% remaining")
    contains(n[2], "-t 0")
    -- and again: keeps replacing the same id
    T.state.outputs["acpi -b"] = "Battery 0: Discharging, 13%, 00:16:00 remaining\n"
    b.update(w)
    contains(notify_cmds()[3], "-r 42")
end)

test("toast: same percentage does not resend", function()
    local b = toast_setup("Battery 0: Discharging, 15%, 00:20:00 remaining\n")
    local w = T.textbox()
    b.update(w); b.update(w)
    eq(#notify_cmds(), 1)
end)

test("toast: once dismissed (id in dunst history) it is not resurrected", function()
    local b = toast_setup("Battery 0: Discharging, 15%, 00:20:00 remaining\n")
    local w = T.textbox()
    b.update(w)
    T.state.outputs["dunstctl history"] = HISTORY_WITH_42
    T.state.outputs["acpi -b"] = "Battery 0: Discharging, 14%, 00:18:00 remaining\n"
    b.update(w)
    T.state.outputs["acpi -b"] = "Battery 0: Discharging, 13%, 00:16:00 remaining\n"
    b.update(w)
    eq(#notify_cmds(), 1)
end)

test("toast: dismissed warning does not block the critical toast", function()
    local b = toast_setup("Battery 0: Discharging, 20%, 00:30:00 remaining\n")
    local w = T.textbox()
    b.update(w)
    T.state.outputs["dunstctl history"] = HISTORY_WITH_42
    T.state.outputs["acpi -b"] = "Battery 0: Discharging, 19%, 00:28:00 remaining\n"
    b.update(w)
    T.state.outputs["acpi -b"] = "Battery 0: Discharging, 15%, 00:20:00 remaining\n"
    b.update(w)
    local n = notify_cmds()
    eq(#n, 2)
    contains(n[2], "-u critical")
    not_contains(n[2], "-r ")
end)

T.done()

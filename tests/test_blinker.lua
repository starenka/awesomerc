-- Tests for blinker.lua (timer-driven markup toggling). Run: just test-one blinker
package.path = "./?.lua;" .. package.path
local T = require("tests.helper")
T.install_stubs()

local test, eq = T.test, T.eq

-- Fresh module + fresh stub state for every test.
local function setup()
    T.reset()
    return T.fresh("blinker"), T.textbox()
end

test("nil textbox is a no-op", function()
    local b = setup()
    b.blinking(nil, 1, "F", "E")
    eq(#T.state.timers, 0)
end)

test("blinking creates and starts one timer with the given interval", function()
    local b, tb = setup()
    b.blinking(tb, 0.4, "F", "E")
    eq(#T.state.timers, 1)
    eq(T.state.timers[1].timeout, 0.4)
    eq(T.state.timers[1].running, true)
end)

test("interval defaults to 1s", function()
    local b, tb = setup()
    b.blinking(tb, nil, "F", "E")
    eq(T.state.timers[1].timeout, 1)
end)

test("ticks alternate empty / full markup", function()
    local b, tb = setup()
    b.blinking(tb, 1, "FULL", "EMPTY")
    local t = T.state.timers[1]
    t:fire(); eq(tb.markup, "EMPTY")
    t:fire(); eq(tb.markup, "FULL")
    t:fire(); eq(tb.markup, "EMPTY")
end)

test("empty markup defaults to the empty string", function()
    local b, tb = setup()
    b.blinking(tb, 1, "FULL")
    T.state.timers[1]:fire()
    eq(tb.markup, "")
end)

test("calling again updates markup without creating another timer", function()
    local b, tb = setup()
    b.blinking(tb, 1, "F1", "E1")
    b.blinking(tb, 1, "F2", "E2")
    eq(#T.state.timers, 1)
    local t = T.state.timers[1]
    t:fire(); eq(tb.markup, "E2")
    t:fire(); eq(tb.markup, "F2")
end)

test("different textboxes get independent timers", function()
    local b, tb1 = setup()
    local tb2 = T.textbox()
    b.blinking(tb1, 1, "A", "a")
    b.blinking(tb2, 1, "B", "b")
    eq(#T.state.timers, 2)
    T.state.timers[1]:fire()
    eq(tb1.markup, "a")
    eq(tb2.markup, nil)
end)

test("stop restores full markup, stops the timer and forgets the textbox", function()
    local b, tb = setup()
    b.blinking(tb, 1, "FULL", "EMPTY")
    local t = T.state.timers[1]
    t:fire() -- currently showing EMPTY
    b.stop(tb)
    eq(tb.markup, "FULL")
    eq(t.running, false)
    eq(b.blinkers[tb], nil)
end)

test("a stray tick after stop does nothing", function()
    local b, tb = setup()
    b.blinking(tb, 1, "FULL", "EMPTY")
    local t = T.state.timers[1]
    b.stop(tb)
    tb.markup = "UNTOUCHED"
    t:fire()
    eq(tb.markup, "UNTOUCHED")
end)

test("stop on an unknown textbox is a no-op", function()
    local b, tb = setup()
    b.stop(tb)
    eq(tb.markup, nil)
end)

test("can blink again after stop (fresh timer)", function()
    local b, tb = setup()
    b.blinking(tb, 1, "F", "E")
    b.stop(tb)
    b.blinking(tb, 1, "F", "E")
    eq(#T.state.timers, 2)
end)

T.done()

-- Tiny dependency-free test harness + stubs for the awesome libraries, so the
-- pure-Lua parts of this config can be tested with a plain `lua` interpreter.
--
-- Usage in a test file (run from the config root, see the justfile):
--   package.path = "./?.lua;" .. package.path
--   local T = require("tests.helper")
--   T.install_stubs()
--   local blinker = T.fresh("blinker")
--   T.test("does a thing", function() T.eq(1, 1) end)
--   T.done()

local T = {}

local passed, failed = 0, 0

-- Register and immediately run one test; failures are reported, not fatal.
function T.test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        print("ok   " .. name)
    else
        failed = failed + 1
        print("FAIL " .. name .. "\n     " .. tostring(err))
    end
end

function T.eq(actual, expected, msg)
    if actual ~= expected then
        error(string.format("%sexpected %s, got %s", msg and (msg .. ": ") or "",
                            tostring(expected), tostring(actual)), 2)
    end
end

-- Assert that `s` contains the plain (non-pattern) substring `sub`.
function T.contains(s, sub, msg)
    if not tostring(s):find(sub, 1, true) then
        error(string.format("%s%q does not contain %q", msg and (msg .. ": ") or "",
                            tostring(s), sub), 2)
    end
end

function T.not_contains(s, sub, msg)
    if tostring(s):find(sub, 1, true) then
        error(string.format("%s%q unexpectedly contains %q", msg and (msg .. ": ") or "",
                            tostring(s), sub), 2)
    end
end

-- Print the summary and exit non-zero on any failure. Call last.
function T.done()
    print(("\n%d passed, %d failed"):format(passed, failed))
    os.exit(failed == 0 and 0 or 1)
end

-- Re-require a module from scratch (drops its cached module state).
function T.fresh(name)
    package.loaded[name] = nil
    return require(name)
end

-- ---------------------------------------------------------------------------
-- Stubs. Controllable state lives in T.state and is cleared by T.reset().
-- ---------------------------------------------------------------------------

T.state = {}

function T.reset()
    T.state = {
        timers = {},  -- every gears.timer created, in order
        spawned = {}, -- every command passed to awful.spawn.easy_async
        outputs = {}, -- cmd -> stdout returned to the easy_async callback
    }
end
T.reset()

-- A fake wibox textbox that records the last markup it was given.
function T.textbox()
    return {
        markup = nil,
        set_markup = function(self, m) self.markup = m end,
    }
end

-- Install package.preload stubs for awful, gears, naughty and beautiful.
function T.install_stubs()
    package.preload["gears"] = function()
        local function timer(args)
            local t = { timeout = args and args.timeout, running = false, handlers = {} }
            function t:start() self.running = true end
            function t:stop() self.running = false end
            function t:connect_signal(_, fn) self.handlers[#self.handlers + 1] = fn end
            -- Test helper: simulate one tick of the timer.
            function t:fire() for _, h in ipairs(self.handlers) do h() end end
            T.state.timers[#T.state.timers + 1] = t
            return t
        end
        return {
            timer = timer,
            filesystem = { get_cache_dir = function() return "/tmp/" end },
        }
    end

    package.preload["awful"] = function()
        return {
            spawn = {
                -- Returns a fake pid, like the real thing on success.
                with_shell = function() return 1 end,
                -- Synchronously "runs" the command: calls back with whatever
                -- T.state.outputs[cmd] holds ("" if unset).
                easy_async = function(cmd, cb)
                    -- argv tables are recorded/looked up as the joined string
                    if type(cmd) == "table" then cmd = table.concat(cmd, " ") end
                    T.state.spawned[#T.state.spawned + 1] = cmd
                    cb(T.state.outputs[cmd] or "", "", "exit", 0)
                    return 1
                end,
            },
        }
    end

    local naughty_stub = function() return { notify = function() end } end
    package.preload["naughty"] = naughty_stub
    package.preload["naughty.core"] = naughty_stub

    package.preload["beautiful"] = function()
        return {
            fg_normal = "#ffffff",
            widget_warning = "#ffff00",
            widget_critical = "#ff0000",
        }
    end
end

return T

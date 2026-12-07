local awful = require("awful")
local gears = require("gears")
local wibox = require("wibox")
local beautiful = require("beautiful")
local cjson = require("cjson")

local M = {
   settings = {
      -- full path, not a bare "weather": awesome's own process PATH (inherited
      -- from sddm, not the interactive shell) doesn't include ~/bin, so a bare
      -- name fails to spawn - and silently, since easy_async's callback never
      -- fires on a synchronous spawn failure (see the check in refresh() below).
      cmd = string.format("%s/bin/weather", os.getenv("HOME")),
      interval = 300, -- 5 min; per-provider rate limits are enforced by the weather script itself
      providers = { "open-meteo", "meteosource", "aladin" }, -- right-click cycle order
      width = 70, -- px; keeps the right-side wibar from shifting as values change
   },
}
-- you can override settings in rc.lua, e.g. weather.settings.interval = 600

local tooltip_text = "…"

-- lua-cjson decodes JSON null as the cjson.null userdata sentinel, not Lua
-- nil, so truthy-checks like `if not prob` don't catch it. Scrub it out
-- recursively right after decoding instead of special-casing every read site.
local function strip_null(t)
   if type(t) ~= "table" then return t end
   for k, v in pairs(t) do
      if v == cjson.null then
         t[k] = nil
      elseif type(v) == "table" then
         strip_null(v)
      end
   end
   return t
end

local function rain_color(amount)
   amount = tonumber(amount) or 0
   -- Rain matters for skating even at a trace: yellow for >0–<0.5 mm/h,
   -- orange for 0.5–<2, and red for 2+ mm/h. This works for every provider,
   -- unlike precipitation probability (which Meteosource and ALADIN omit).
   if amount >= 2 then return "#ff0000" end
   if amount >= 0.5 then return beautiful.widget_critical or beautiful.fg_normal end
   if amount > 0 then return beautiful.widget_warning or beautiful.fg_normal end
   return beautiful.fg_normal
end

-- The compact widget color encodes rain intensity, not probability, because
-- probability is unavailable from Meteosource and ALADIN.
local function make_text(data)
   local c = data.current
   local temp = c.temp_c and string.format("%.0f°", c.temp_c) or "?"
   local snow = (c.snow_mm or 0) > 0 and "*" or "" -- * = part of it is snow
   local rain = string.format('<span color="%s">%.1fmm%s</span>', rain_color(c.precip_mm), c.precip_mm or 0, snow)
   local stale_mark = data.stale and string.format(' <span color="%s">~</span>', beautiful.widget_warning or beautiful.fg_normal) or ""
   return string.format(' <span font-size="small">%s %s%s</span> ', temp, rain, stale_mark)
end

local function make_tooltip_text(data)
   local lines = {}
   if data.stale then
      table.insert(lines, string.format("STALE — network unreachable, showing data from %s", data.stale_since))
      table.insert(lines, "")
   end
   table.insert(lines, data.place)
   table.insert(lines, string.format("updated %s, %s", data.updated_at, data.provider))
   table.insert(lines, "")
   for _, h in ipairs(data.hourly or {}) do
      local prob = h.precip_prob_pct and string.format("%3d%%", h.precip_prob_pct) or "  - "
      local snow = (h.snow_mm or 0) > 0 and "snow" or ""
      local line = string.format("%s  %4.0f°C  %4.1fmm  %s  %s", h.time, h.temp_c, h.precip_mm or 0, prob, snow)
      table.insert(lines, string.format('<span color="%s">%s</span>', rain_color(h.precip_mm), line))
   end
   return table.concat(lines, "\n")
end

local spinner_frames = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

function M.new()
   local widget = wibox.widget.textbox()
   widget:set_markup(' <span font-size="small">…</span> ')
   local container = wibox.container.constraint(widget, "exact", M.settings.width)

   local tooltip = awful.tooltip({
      objects = { widget },
      align = "right",
      font = "monospace 8",
      timer_function = function() return tooltip_text end,
   })
   tooltip:set_mode("outside") -- anchor to the widget instead of following the cursor

   local busy = false
   local last_fetch_time = 0
   local spinner_idx = 0
   local spinner_timer = gears.timer({ timeout = 0.1 })
   spinner_timer:connect_signal("timeout", function()
      spinner_idx = (spinner_idx % #spinner_frames) + 1
      widget:set_markup(string.format(' <span font-size="small">%s</span> ', spinner_frames[spinner_idx]))
   end)

   local function refresh(force)
      if busy then return end
      busy = true
      spinner_timer:start()
      local cmd = force and (M.settings.cmd .. " --force") or M.settings.cmd
      -- awful.spawn.easy_async's completion callback never fires if the spawn
      -- itself fails synchronously (bad path, ENOENT, ...) - it just returns
      -- the error as a string instead of a pid. Without this check, a broken
      -- cmd leaves busy/the spinner stuck forever with no way to recover.
      local spawn_result = awful.spawn.easy_async(cmd, function(stdout, _, _, code)
         spinner_timer:stop()
         busy = false
         last_fetch_time = os.time()
         if code ~= 0 or stdout == "" then
            widget:set_markup(' <span font-size="small">err</span> ')
            tooltip_text = "weather fetch failed (exit " .. tostring(code) .. ")"
            return
         end
         local ok, data = pcall(cjson.decode, stdout)
         if not ok then
            widget:set_markup(' <span font-size="small">err</span> ')
            tooltip_text = "weather: invalid response"
            return
         end
         data = strip_null(data)
         local render_ok, text, ttip = pcall(function()
            return make_text(data), make_tooltip_text(data)
         end)
         if not render_ok then
            widget:set_markup(' <span font-size="small">err</span> ')
            tooltip_text = "weather: render error: " .. tostring(text)
            return
         end
         widget:set_markup(text)
         tooltip_text = ttip
      end)
      if type(spawn_result) == "string" then
         spinner_timer:stop()
         busy = false
         last_fetch_time = os.time()
         widget:set_markup(' <span font-size="small">err</span> ')
         tooltip_text = "weather: spawn failed: " .. spawn_result
      end
   end

   local function cycle_provider()
      if busy then return end
      awful.spawn.easy_async(M.settings.cmd .. " provider", function(current_out)
         local current = current_out:gsub("%s+$", "")
         local idx = 0
         for i, p in ipairs(M.settings.providers) do
            if p == current then idx = i end
         end
         local next_provider = M.settings.providers[(idx % #M.settings.providers) + 1]
         awful.spawn.easy_async(M.settings.cmd .. " provider " .. next_provider, function()
            refresh()
         end)
      end)
   end

   widget:buttons(gears.table.join(
      awful.button({}, 1, cycle_provider), -- left click: cycle provider, respecting its cache
      awful.button({}, 3, function() refresh(true) end) -- right click: force a live refresh
   ))

   -- Catch up if the periodic timer's tick was missed (e.g. the machine was
   -- suspended through it) instead of silently showing stale data until the
   -- next tick happens to land - but only once we're actually overdue, so
   -- hovering repeatedly doesn't spam extra fetches against provider rate limits.
   widget:connect_signal("mouse::enter", function()
      if os.time() - last_fetch_time >= M.settings.interval then
         refresh()
      end
   end)

   local timer = gears.timer({ timeout = M.settings.interval })
   timer:connect_signal("timeout", function() refresh() end)
   timer:start()
   refresh()

   return container
end

return M

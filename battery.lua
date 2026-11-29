local awful = require("awful")
local beautiful = require("beautiful")
local blinker = require("blinker")

local M = { settings = { method = 'acpi',
             battery = 'BAT0',
             warning = { level = 30 },
             critical = { level = 15 } }
}
-- you can override settings in rc.lua

local function mins_to_hm_str(mins)
   return math.floor(mins/60) .. ':' .. string.format('%02d', mins%60)
end

local function make_text(stats, settings)
   local spacer = ' '
   local color = beautiful.fg_normal
   local rtime

   local sign = ''
   if stats.state == 0 then
      sign, rtime = '-', stats.rem_time
   elseif stats.state == 1 then
      sign, rtime = '+', stats.rem_chtime
   end
   -- lightning whenever plugged in, then a space, then +/- next to the number
   local dir = (stats.ac and '↯ ' or '') .. sign

   -- colour/blink on low charge regardless of charging state
   if stats.rem_perc <= settings.critical.level then
      color = beautiful.widget_critical
   elseif stats.rem_perc <= settings.warning.level then
      color = beautiful.widget_warning
   end

   local time = rtime and (' ' .. mins_to_hm_str(rtime)) or ''
   local text = dir .. stats.rem_perc .. "%"
   local tail = '<span font-size="small">' .. time .. ' (b' .. stats.nr .. ')</span>'
   local is_critical = stats.rem_perc <= settings.critical.level
   -- off-frame: same content, fully transparent, so the width stays identical
   local blank = spacer .. '<span alpha="1">' .. text .. tail .. '</span>'
   local markup = spacer .. '<span color="' .. color .. '">' .. text .. tail .. '</span>'
   return is_critical, blank, markup
end

local backends = {
   generic = function(battery, callback)
      local cur = io.open('/sys/class/power_supply/' .. battery .. '/energy_now')
      local cap = io.open('/sys/class/power_supply/' .. battery .. '/energy_full')
      local sta = io.open('/sys/class/power_supply/' .. battery .. '/status')
      local acf = io.open('/sys/class/power_supply/AC/online')
      if not (cur and cap and sta and acf) then
         callback({ rem_perc=0, rem_time=0, rem_chtime=0, state=2, ac=false, nr=0 })
         return
      end
      local cur_v = cur:read(); cur:close()
      local cap_v = cap:read(); cap:close()
      local sta_v = sta:read(); sta:close()
      local ac_v  = acf:read(); acf:close()

      local remaining = math.floor(tonumber(cur_v) * 100 / tonumber(cap_v))
      local state = 2
      if sta_v:match('Discharging') then state = 0
      elseif sta_v:match('Charging') then state = 1
      end
      callback({ rem_perc=remaining, rem_time=nil, rem_chtime=nil,
                 state=state, ac=ac_v:match('1') ~= nil, nr=0 })
   end,

   acpi = function(_, callback)
      awful.spawn.easy_async("acpi -b", function(bat_out)
         awful.spawn.easy_async("acpi -a", function(ac_out)
            local stats, nrs = {}, {}
            for l in bat_out:gmatch("[^\n]+") do
               local nr = tonumber(l:match('Battery (%d)'))
               if nr then
                  table.insert(nrs, nr)
                  local state = 2
                  if l:match('Charging') then state = 1
                  elseif l:match('Discharging') then state = 0
                  end
                  local hours, mins = l:match(', (%d%d):(%d%d)')
                  local rem_mins = hours and (tonumber(hours)*60 + tonumber(mins)) or 0
                  stats[nr] = { nr=nr, rem_perc=tonumber(l:match('(%d+)%%')),
                                rem_time=rem_mins,
                                rem_chtime=state == 1 and rem_mins or 0,
                                state=state }
               end
            end
            if #nrs == 0 then
               callback({ rem_perc=0, rem_time=0, rem_chtime=0, state=2, ac=false, nr=0 })
               return
            end
            local to_show = stats[nrs[#nrs]]
            for _, v in pairs(stats) do
               if v.rem_time > 0 or v.rem_chtime > 0 then to_show = v end
            end
            to_show.ac = not ac_out:match('off')
            callback(to_show)
         end)
      end)
   end
}

function M.get_info(callback)
   backends[M.settings.method](M.settings.battery, function(stats)
      local is_critical, blank, markup = make_text(stats, M.settings)
      callback(is_critical, blank, markup, stats)
   end)
end

-- Low-battery toasts via dunst (notify-send). Two tiers, both with a progress
-- bar showing the charge, on a background in the statusbar widget colour with
-- black text:
--   warning:  normal urgency, disappears after 15s
--   critical: critical urgency, sticky until clicked
-- Sent once per tier (all share one stack tag, so critical replaces warning).
-- The notification id is kept so the toast can be closed again when the
-- charger is plugged in.
local toast_tier, toast_id, toast_perc, toast_dismissed, toast_checking

local function tier_of(stats, settings)
   if stats.state ~= 0 then return nil end -- only while discharging
   if stats.rem_perc <= settings.critical.level then return "critical" end
   if stats.rem_perc <= settings.warning.level then return "warning" end
end

-- Send the toast; with `replace_id`, update that notification in place instead.
local function toast(tier, stats, replace_id)
   local crit = tier == "critical"
   local color = crit and beautiful.widget_critical or beautiful.widget_warning
   -- set first so a slow reply can't double-send
   toast_tier, toast_perc = tier, stats.rem_perc
   toast_id = replace_id or true
   if not replace_id then toast_dismissed = false end
   local cmd = { "notify-send", "-p" }
   if replace_id then
      cmd[#cmd + 1] = "-r"
      cmd[#cmd + 1] = tostring(replace_id)
   end
   local args = {
      "-u", crit and "critical" or "normal",
      "-t", crit and "0" or "15000",
      "-h", "int:value:" .. stats.rem_perc,
      "-h", "string:bgcolor:" .. color,
      "-h", "string:fgcolor:#000000",
      "-h", "string:hlcolor:#000000", -- progress bar fill, black on the coloured bg
      "-h", "string:frcolor:#000000",
      "-h", "string:x-dunst-stack-tag:battery",
      crit and "Battery low" or "Battery getting low",
      stats.rem_perc .. "% remaining" .. (crit and " – plug in the charger" or "") }
   for _, a in ipairs(args) do cmd[#cmd + 1] = a end
   awful.spawn.easy_async(cmd, function(out)
      toast_id = tonumber(out:match("%d+")) or true
   end)
end

-- The charge changed while a toast of the same tier is up: refresh its bar and
-- text in place, unless it was dismissed/expired (then its id is in dunst's
-- history and replacing it would just resurrect it).
local function refresh_toast(tier, stats)
   if toast_dismissed or toast_checking or type(toast_id) ~= "number" then return end
   toast_checking = true
   local id = toast_id
   awful.spawn.easy_async({ "dunstctl", "history" }, function(out)
      toast_checking = false
      if toast_id ~= id then return end -- replaced/closed meanwhile
      for n in out:gmatch('"id"%s*:%s*{%s*"type"%s*:%s*"i"%s*,%s*"data"%s*:%s*(%d+)') do
         if tonumber(n) == id then
            toast_dismissed = true
            return
         end
      end
      toast(tier, stats, id)
   end)
end

local function untoast()
   local id = toast_id
   toast_tier, toast_id, toast_perc, toast_dismissed = nil, nil, nil, false
   if type(id) == "number" then
      awful.spawn.easy_async({ "gdbus", "call", "--session",
         "--dest", "org.freedesktop.Notifications",
         "--object-path", "/org/freedesktop/Notifications",
         "--method", "org.freedesktop.Notifications.CloseNotification",
         tostring(id) }, function() end)
   end
end

function M.update(widget)
   M.get_info(function(is_critical, blank_text, text, stats)
      local tier = tier_of(stats, M.settings)
      if tier ~= toast_tier then
         if tier then toast(tier, stats) else untoast() end
      elseif tier and stats.rem_perc ~= toast_perc then
         refresh_toast(tier, stats)
      end
      if is_critical then
         widget:set_markup(text)
         blinker.blinking(widget, 0.4, text, blank_text)
      else
         -- stop first: it restores the *old* "full" markup, which would
         -- otherwise overwrite the fresh text we set right after
         blinker.stop(widget)
         widget:set_markup(text)
      end
   end)
end

return M

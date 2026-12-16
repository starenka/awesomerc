-- Standard awesome library
local gears = require("gears")
awful = require("awful") -- need to be global in order to be used by awesome-client
require("awful.autofocus")
-- Widget and layout library
local wibox = require("wibox")
local vicious = require("vicious") -- apt install awesome-extra
-- Theme handling library
local beautiful = require("beautiful")
-- Internal Awesome notifications only; leave Freedesktop notifications to dunst.
-- apt install dunst
local naughty = require("naughty.core")
local hotkeys_popup = require("awful.hotkeys_popup")

require("awful.remote") -- awesome-client
local volume = require("volume")
require("blinker")

-- {{{ Error handling
-- Check if awesome encountered an error during startup and fell back to
-- another config (This code will only ever execute for the fallback config)
if awesome.startup_errors then
    naughty.notify({
            preset = naughty.config.presets.critical,
            title = "Oops, there were errors during startup!",
            text = awesome.startup_errors
    })
end

-- Handle runtime errors after startup
do
    local in_error = false
    awesome.connect_signal(
        "debug::error",
        function(err)
            -- Make sure we don't go into an endless error loop
            if in_error then
                return
            end
            in_error = true

            naughty.notify(
                {
                    preset = naughty.config.presets.critical,
                    title = "Oops, an error happened!",
                    text = tostring(err)
                }
            )
            in_error = false
        end
    )
end
-- }}}

-- {{{ Variable definitions
local HOME = os.getenv("HOME")
local function home(path)
   return string.format("%s/%s", HOME, path)
end

-- Themes define colours, icons, font and wallpapers.
-- beautiful.init(awful.util.get_themes_dir() .. "default/theme.lua")
beautiful.init(home(".config/awesome/themes/starenka/theme.lua"))
beautiful.notification_icon_size = 40

-- stock launcher
-- local launcher = function()
--    awful.screen.focused().mypromptbox:run()
-- end

-- fancy launcher
local launcher = function()
  awful.spawn("rofi -show combi -theme " .. home(".config/awesome/themes/starenka/rofi.rasi"))
end



-- these tools (from ~/prac/letools, symlinked into ~/bin) are invoked by
-- absolute path rather than bare name: awesome's own process PATH (inherited
-- from sddm, not the interactive shell) doesn't include ~/bin, so a bare
-- name fails to spawn - confirmed via /proc/<awesome-pid>/environ.
local cmd_player_playpause = home("bin/player playpause")
local cmd_player_next = home("bin/player next")
local cmd_player_prev = home("bin/player prev")
local cmd_player_stop = home("bin/player stop")
local cmd_player_volup = home("bin/player volume-up")
local cmd_player_voldown = home("bin/player volume-down")
local cmd_vol_mute = home("bin/volume mute")
local cmd_vol_raise = home("bin/volume up")
local cmd_vol_lower = home("bin/volume down")

local cmd_disp_external_on = home("bin/monitor don")
local cmd_disp_external_off = home("bin/monitor doff")
local cmd_disp_builtin_on = home("bin/monitor integrated")
local cmd_disp_brightness_down = home("bin/brightness down")
local cmd_disp_brightness_up = home("bin/brightness up")
local cmd_lock = home("bin/xtrlock-pam")

-- This is used later as the default terminal and editor to run.
-- "kitty" resolves to ~/.local/bin/kitty (wrapper: sets PYTHONPYCACHEPREFIX for fast startup)
local terminal = "kitty"
local editor = os.getenv("EDITOR") or "editor"
local editor_cmd = terminal .. " -e " .. editor

-- Default modkey.
-- Usually, Mod4 is the key with a logo between Control and Alt.
-- If you do not like this or do not have such a key,
-- I suggest you to remap Mod4 to another key using xmodmap or other tools.
-- However, you can use another modifier like Mod1, but it may interact with others.
local modkey = "Mod4"
local altkey = "Mod1"
local ctrlkey = "Control"
local shiftkey = "Shift"

local tags = {"$", "dev", "dev:www", "[www]", "#", "d{-_-}b", "/tmp"}

-- Table of layouts to cover with awful.layout.inc, order matters.
awful.layout.layouts = {
    awful.layout.suit.floating,
    -- awful.layout.suit.tile,
    awful.layout.suit.tile.left,
    -- awful.layout.suit.tile.bottom,
    -- awful.layout.suit.tile.top,
    -- awful.layout.suit.fair,
    -- awful.layout.suit.fair.horizontal,
    -- awful.layout.suit.spiral,
    -- awful.layout.suit.spiral.dwindle,
    awful.layout.suit.max,
    awful.layout.suit.max.fullscreen
    -- awful.layout.suit.magnifier,
    -- awful.layout.suit.corner.nw,
    -- awful.layout.suit.corner.ne,
    -- awful.layout.suit.corner.sw,
    -- awful.layout.suit.corner.se,
}
-- }}}

-- {{{ Helper functions
local function client_menu_toggle_fn()
    local instance = nil

    return function()
        if instance and instance.wibox.visible then
            instance:hide()
            instance = nil
        else
            instance = awful.menu.clients({theme = {width = 250}})
        end
    end
end
-- }}}

-- {{{ Menu
-- Create a launcher widget and a main menu
local myawesomemenu = {
    {"hotkeys", function() return false, hotkeys_popup.show_help end},
    {"manual", terminal .. " -e man awesome"},
    {"edit config", editor_cmd .. " " .. awesome.conffile},
    {"restart", awesome.restart},
    {"quit", function() awesome.quit() end}
}

local mymainmenu = awful.menu({
      items = {
         {"awesome", myawesomemenu, beautiful.awesome_icon},
         {"open terminal", terminal}
}})

local mylauncher = awful.widget.launcher({
        image = beautiful.awesome_icon,
        menu = mymainmenu
    })

-- }}}

-- {{{ Wibar
-- Create a textclock widget
local mytextclock = wibox.widget.textclock(" %b %d %H:%M ")

-- {{ Widgets

-- widget separator widget
local function widget_sep() local w = wibox.widget.textbox(); w:set_text("|"); return w end
local function spacer()     local w = wibox.widget.textbox(); w:set_text(" "); return w end

-- Keyboard layout switching
local kbdcfg = {
    cmd = "setxkbmap",
    layout = {"us", "cz -variant qwerty"},
    current = 1,
    widget = wibox.widget.textbox()
}
kbdcfg.switch = function()
    kbdcfg.current = kbdcfg.current % #(kbdcfg.layout) + 1
    local t = " " .. kbdcfg.layout[kbdcfg.current] .. " "
    kbdcfg.widget:set_text(t:gsub("%s%-variant%s", ":"))
    -- keep caps->ctrl remap across layout switches
    awful.spawn(kbdcfg.cmd .. t .. "-option ctrl:nocaps")
end
kbdcfg.widget:set_text(" " .. kbdcfg.layout[kbdcfg.current] .. " ")

-- Mouse bindings
kbdcfg.widget:buttons(gears.table.join(awful.button({}, 1, function() kbdcfg.switch() end)))

-- Battery
local battery = require("battery")

-- you can override default battery settings here
-- battery.settings={method='generic', color='#dcdccc', battery='BAT0', warning={ color='#fecf35', level=30}, critical={color='red', level=15}}
local batterywidget = {
    widget = wibox.widget.textbox(),
    timer = gears.timer({timeout = 5})
}
batterywidget.widget:set_text(" […] ")
batterywidget.timer:connect_signal("timeout", function() battery.update(batterywidget.widget) end)
batterywidget.timer:start()

-- Weather
local weather = require("weather")
local weatherwidget = weather.new()

-- Calendar
local cal = awful.widget.calendar_popup.month()
cal:attach(mytextclock, "tr")
mytextclock:buttons(gears.table.join(
    awful.button({},        1, function() cal:call_calendar(1)   end),
    awful.button({},        3, function() cal:call_calendar(-1)  end),
    awful.button({},        4, function() cal:call_calendar(-1)  end),
    awful.button({},        5, function() cal:call_calendar(1)   end),
    awful.button({"Shift"}, 1, function() cal:call_calendar(-12) end),
    awful.button({"Shift"}, 3, function() cal:call_calendar(12)  end),
    awful.button({"Shift"}, 4, function() cal:call_calendar(-12) end),
    awful.button({"Shift"}, 5, function() cal:call_calendar(12)  end)
))

local cpuwidget = wibox.widget.textbox()
vicious.cache(vicious.widgets.cpu)
vicious.register(cpuwidget,
                 vicious.widgets.cpu,
                 function(widget, args)
                    return (' <span font-size="small">CPU %02d%%</span>'):format(args[1])
                 end,
                 5)

local memwidget = wibox.widget.textbox()
vicious.cache(vicious.widgets.mem)
vicious.register(memwidget, vicious.widgets.mem,
   function(widget, args)
      local color = beautiful.fg_normal
      if args[1] >= 85 then color = beautiful.widget_critical
      elseif args[1] >= 75 then color = beautiful.widget_warning
      end
      return (' <span font-size="small" color="%s">MEM %dMB</span> '):format(color, args[2])
   end, 7)

-- Create a wibox for each screen and add it
local taglist_buttons = gears.table.join(
   awful.button({}, 1, function(t) t:view_only() end),
   awful.button({modkey}, 1,
      function(t)
         if client.focus then client.focus:move_to_tag(t) end
   end),
   awful.button({}, 3, awful.tag.viewtoggle),
   awful.button({modkey}, 3,
      function(t)
         if client.focus then client.focus:toggle_tag(t) end
      end
   ),
   awful.button({}, 4, function(t) awful.tag.viewnext(t.screen) end),
   awful.button({}, 5, function(t) awful.tag.viewprev(t.screen) end)
)

local tasklist_buttons = gears.table.join(
    awful.button({}, 1,
        function(c)
            if c == client.focus then
                c.minimized = true
            else
                -- Without this, the following
                -- :isvisible() makes no sense
                c.minimized = false
                if not c:isvisible() and c.first_tag then
                    c.first_tag:view_only()
                end
                -- This will also un-minimize
                -- the client, if needed
                client.focus = c
                c:raise()
            end
        end
    ),
    awful.button({}, 3, client_menu_toggle_fn()),
    awful.button({}, 4, function() awful.client.focus.byidx(1) end),
    awful.button({}, 5, function() awful.client.focus.byidx(-1) end)
)

local function set_wallpaper(s)
    -- Wallpaper
    if beautiful.wallpaper then
        local wallpaper = beautiful.wallpaper
        -- If wallpaper is a function, call it with the screen
        if type(wallpaper) == "function" then
            wallpaper = wallpaper(s)
        end
        gears.wallpaper.maximized(wallpaper, s, true)
    end
end

-- Re-set wallpaper when a screen's geometry changes (e.g. different resolution)
screen.connect_signal("property::geometry", set_wallpaper)

awful.screen.connect_for_each_screen(
    function(s)
        -- Wallpaper
        set_wallpaper(s)
        -- Create a promptbox for each screen
        s.mypromptbox = awful.widget.prompt({with_shell=true})
        -- Each screen has its own tag table.
        awful.tag(tags, s, awful.layout.layouts[1])
        -- Create an imagebox widget which will contains an icon indicating which layout we're using.
        -- We need one layoutbox per screen.
        s.mylayoutbox = awful.widget.layoutbox(s)
        s.mylayoutbox:buttons(gears.table.join(
                awful.button({}, 1, function() awful.layout.inc(1) end),
                awful.button({}, 3, function() awful.layout.inc(-1) end),
                awful.button({}, 4, function() awful.layout.inc(1) end),
                awful.button({}, 5, function() awful.layout.inc(-1) end)
            )
        )
        -- Create a taglist widget
        s.mytaglist = awful.widget.taglist(s, awful.widget.taglist.filter.all, taglist_buttons)
        -- Create a tasklist widget
        s.mytasklist = awful.widget.tasklist(s, awful.widget.tasklist.filter.currenttags, tasklist_buttons)
        -- Create the wibox
        s.mywibox = awful.wibar({position = "top", screen = s})
        -- Add widgets to the wibox
        s.mywibox:setup {
            layout = wibox.layout.align.horizontal,
            {
                -- Left widgets
                layout = wibox.layout.fixed.horizontal,
                mylauncher,
                s.mypromptbox,
                s.mytaglist,
                widget_sep()
            },
            s.mytasklist, -- Middle widget
            {
                -- Right widgets
                layout = wibox.layout.fixed.horizontal,
                wibox.container.margin(wibox.widget.systray(), 1, 1, 2, 2),
                spacer(),
                widget_sep(),
                spacer(),
                batterywidget.widget,
                cpuwidget,
                memwidget,
                volume.widget,
                kbdcfg.widget,
                widget_sep(),
                weatherwidget,
                mytextclock,
                s.mylayoutbox
            }
        }
    end
)
-- }}}

-- {{{ Mouse bindings
root.buttons(
    gears.table.join(
        awful.button({}, 3, function() mymainmenu:toggle() end),
        awful.button({}, 4, awful.tag.viewnext),
        awful.button({}, 5, awful.tag.viewprev)
    )
)
-- }}}

-- {{{ Key bindings
local globalkeys =
    gears.table.join(
    --awful.key({ modkey, }, "s", hotkeys_popup.show_help,
    --           {description="show help", group="awesome"}),
    awful.key({modkey}, "Left", awful.tag.viewprev),
    --awful.key({ modkey, }, ",", awful.tag.viewprev),
    awful.key({modkey}, "Right", awful.tag.viewnext),
    --awful.key({ modkey, }, ".", awful.tag.viewnext),
    awful.key({modkey, altkey}, "space", awful.tag.history.restore),
    awful.key({modkey}, "Up", awful.tag.history.restore),
    awful.key({modkey}, "Down", awful.tag.history.restore), -- both Up and Down do the same
    -- shortcut for tags
    awful.key({modkey}, "d", function() awful.screen.focused().tags[2]:view_only() end, {}), --dev
    awful.key({modkey}, "b", function() awful.screen.focused().tags[4]:view_only() end, {}), --[www]
    awful.key({modkey}, "v", function() awful.screen.focused().tags[3]:view_only() end, {}), --dev:www
    awful.key({modkey}, "c", function() awful.screen.focused().tags[5]:view_only() end, {}), --irc
    awful.key({modkey}, "/", function() awful.screen.focused().tags[1]:view_only() end, {}), --terminals
    -- misc
    awful.key({}, "Print", function() awful.spawn("spectacle") end ), -- screenshot
    awful.key({ctrlkey}, "Escape", function() awful.spawn("gnome-system-monitor") end ), -- "ktop"
    awful.key({ctrlkey, altkey}, "k", function() kbdcfg.switch() end ), -- change kb layout
    awful.key({modkey}, "k", function() awful.spawn("xkill") end ), -- xkill
    awful.key({}, "F1", function() awful.spawn(cmd_lock) end ), -- lockscreen (xtrlock + fingerprint, see letools)
    awful.key({modkey, shiftkey}, "x", function() awful.spawn("uxterm -e /home/starenka/.local/bin/ipython") end ), -- term w/ python
    awful.key({modkey, shiftkey}, "z", function() awful.spawn("uxterm -e 'lua -i'") end ), --term w/ lua
    -- volume
    awful.key({}, "XF86AudioMute",        function() awful.spawn.easy_async(cmd_vol_mute,  volume.update) end),
    awful.key({}, "XF86Launch1",          function() awful.spawn.easy_async(cmd_vol_mute,  volume.update) end),
    awful.key({}, "XF86AudioRaiseVolume", function() awful.spawn.easy_async(cmd_vol_raise, volume.update) end),
    awful.key({}, "XF86AudioLowerVolume", function() awful.spawn.easy_async(cmd_vol_lower, volume.update) end),
    awful.key({}, "F11",                  function() awful.spawn.easy_async(cmd_vol_lower, volume.update) end),
    awful.key({}, "F12",                  function() awful.spawn.easy_async(cmd_vol_raise, volume.update) end),
    awful.key({shiftkey}, "F11", function() awful.spawn(cmd_player_voldown) end ),
    awful.key({shiftkey}, "F12", function() awful.spawn(cmd_player_volup) end ),
    -- audioplayer
    awful.key({modkey, shiftkey}, "Left", function() awful.spawn(cmd_player_prev) end ),
    awful.key({modkey, shiftkey}, "Right", function() awful.spawn(cmd_player_next) end ),
    awful.key({modkey, shiftkey}, "Up", function() awful.spawn(cmd_player_stop) end ),
    awful.key({modkey, shiftkey}, "Down", function() awful.spawn(cmd_player_playpause) end ), -- brightness
    awful.key({}, "XF86MonBrightnessDown", function() awful.spawn(cmd_disp_brightness_down) end ), -- brightness
    awful.key({}, "XF86MonBrightnessUp", function() awful.spawn(cmd_disp_brightness_up) end ), -- monitors
    awful.key({modkey}, "F11", function() awful.spawn(cmd_disp_external_off) end ),
    awful.key({modkey, shiftkey}, "F11", function() awful.spawn(cmd_disp_builtin_on) end ),
    awful.key({modkey}, "F12", function() awful.spawn(cmd_disp_external_on) end ),
    awful.key({modkey}, "Tab",
       function()
          awful.client.focus.history.previous()
          if client.focus then client.focus:raise() end
       end, {description = "go back", group = "client"}),
    -- cycle through all clients on the visible tag(s) (Mod4+Tab only toggles the last two)
    awful.key({altkey}, "Tab",
       function()
          awful.client.focus.byidx(1)
          if client.focus then client.focus:raise() end
       end, {description = "focus next client", group = "client"}),
    awful.key({altkey, shiftkey}, "Tab",
       function()
          awful.client.focus.byidx(-1)
          if client.focus then client.focus:raise() end
       end, {description = "focus previous client", group = "client"}),
    -- }}}

    -- Standard program
    awful.key({modkey}, "Return",
       function() awful.spawn("uxterm") end,
       {description = "open a floating terminal (uxterm)", group = "launcher"}),
    awful.key({modkey, "Control"}, "r", awesome.restart, {description = "reload awesome", group = "awesome"}),
    awful.key({modkey, "Control"}, "n",
        function()
            local c = awful.client.restore()
            -- Focus restored client
            if c then
                client.focus = c
                c:raise()
            end
        end,
        {description = "restore minimized", group = "client"}
    ),
    -- Prompt
    awful.key({altkey}, "space",
        function()
           launcher()
        end,
       {description = "run prompt", group = "launcher"}
    )
)

local clientkeys =
    gears.table.join(
    awful.key({modkey}, "f",
        function(c)
            c.fullscreen = not c.fullscreen
            c:raise()
        end,
        {description = "toggle fullscreen", group = "client"}
    ),
    awful.key({modkey, "Shift"}, "c",
        function(c)
            c:kill()
        end,
        {description = "close", group = "client"}
    ),
    awful.key({modkey, "Control"}, "space",
        awful.client.floating.toggle,
        {description = "toggle floating", group = "client"}
    ),
    awful.key({modkey, "Control"}, "Return",
        function(c)
            c:swap(awful.client.getmaster())
        end,
        {description = "move to master", group = "client"}
    ),
    awful.key({modkey}, "o",
        function(c)
            c:move_to_screen()
        end,
        {description = "move to screen", group = "client"}
    ),
    awful.key({modkey}, "t",
        function(c)
            c.ontop = not c.ontop
        end,
        {description = "toggle keep on top", group = "client"}
    ),
    awful.key({modkey, "Shift"}, "d",
        function(c)
            awful.titlebar.toggle(c)
        end,
        {description = "toggle titlebar", group = "client"}
    ),
    awful.key({modkey}, "n",
        function(c)
            -- The client currently has the input focus, so it cannot be
            -- minimized, since minimized clients can't have the focus.
            c.minimized = true
        end,
        {description = "minimize", group = "client"}
    ),
    awful.key({modkey}, "m",
        function(c)
            c.maximized = not c.maximized
            c:raise()
        end,
        {description = "maximize", group = "client"}
    )
)

-- Bind all key numbers to tags.
-- Be careful: we use keycodes to make it works on any keyboard layout.
-- This should map on the top row of your keyboard, usually 1 to 9.
for i = 1, 9 do
    globalkeys =
        gears.table.join(
        globalkeys,
        -- View tag only.
        awful.key(
            {modkey},
            "#" .. i + 9,
            function()
                local screen = awful.screen.focused()
                local tag = screen.tags[i]
                if tag then
                    tag:view_only()
                end
            end,
            {description = "view tag #" .. i, group = "tag"}
        ),
        -- Toggle tag display.
        awful.key(
            {modkey, "Control"},
            "#" .. i + 9,
            function()
                local screen = awful.screen.focused()
                local tag = screen.tags[i]
                if tag then
                    awful.tag.viewtoggle(tag)
                end
            end,
            {description = "toggle tag #" .. i, group = "tag"}
        ),
        -- Move client to tag.
        awful.key(
            {modkey, "Shift"},
            "#" .. i + 9,
            function()
                if client.focus then
                    local tag = client.focus.screen.tags[i]
                    if tag then
                        client.focus:move_to_tag(tag)
                    end
                end
            end,
            {description = "move focused client to tag #" .. i, group = "tag"}
        ),
        -- Toggle tag on focused client.
        awful.key(
            {modkey, "Control", "Shift"},
            "#" .. i + 9,
            function()
                if client.focus then
                    local tag = client.focus.screen.tags[i]
                    if tag then
                        client.focus:toggle_tag(tag)
                    end
                end
            end,
            {description = "toggle focused client on tag #" .. i, group = "tag"}
        )
    )
end

local clientbuttons =
    gears.table.join(
      awful.button( {}, 1,
         function(c)
            client.focus = c
            c:raise()
        end
    ),
    awful.button({modkey}, 1, awful.mouse.client.move),
    awful.button({modkey}, 3, awful.mouse.client.resize)
)

-- Set keys
root.keys(globalkeys)
-- }}}

-- {{{ Rules
-- Rules to apply to new clients (through the "manage" signal).
awful.rules.rules = {
    -- All clients will match this rule.
    {rule = {},
        properties = {
            border_width = beautiful.border_width,
            border_color = beautiful.border_normal,
            focus = awful.client.focus.filter,
            raise = true,
            keys = clientkeys,
            buttons = clientbuttons,
            screen = awful.screen.preferred,
            placement = awful.placement.no_overlap + awful.placement.no_offscreen
        }
    },
    -- Floating clients.
    {rule_any = {
            instance = {
                "copyq" -- Includes session name in class.
            },
            class = {
                "Gpick",
                "pinentry",
                "xtightvncviewer"
            },
            name = {
                "Event Tester" -- xev.
            },
            role = {
                "pop-up" -- e.g. Google Chrome's (detached) Developer Tools.
            }
        },
        properties = {floating = true}
    },
    -- pavucontrol: fixed compact size (its saved 500px width clips the content)
    {rule = {class = "pavucontrol"},
     properties = {
        floating = true,
        width = 700,
        height = 380,
        placement = awful.placement.centered
     }
    },
    {rule = {class = "Blueman-manager"},
     properties = {
        floating = true,
        width = 560,
        height = 320,
        placement = awful.placement.centered
     }
    },
    -- Add titlebars to normal clients and dialogs.
    -- Always create the titlebar (so it can be toggled at runtime with
    -- modkey+Shift+d), but hide it by default -- see request::titlebars below.
    {rule_any = {type = {"normal", "dialog"}},
     properties = {titlebars_enabled = true}
    },
    -- default apps -> tags, use xprop | grep WM_CLAS to determine window props (second item)
    -- terms
    {rule = {class = "kitty"}, properties = {screen = screen.primary, tag = tags[1]}},
    -- uxterm (Win+Enter): floating, stays on the tag it was spawned from
    {rule = {class = "UXTerm"}, properties = {floating = true}},

    -- dev
    {rule = {class = "Emacs"},
     properties = {
        screen = screen.primary,
        tag = tags[2],
        -- Emacs advertises size hints based on character cells. Honoring them
        -- can leave a small unused border even when Emacs asks to maximize, so
        -- force a real WM maximize and ignore the hints for this client.
        size_hints_honor = false,
        maximized_vertical = true,
        maximized_horizontal = true
     }
    },
    -- llm-offtopic side frame (see sta:llm-offtopic in emacs defuns.el): must
    -- come after the Emacs rule above so it can undo the forced maximize
    {rule = {class = "Emacs", instance = "llm-offtopic"},
     properties = {
        maximized_vertical = false,
        maximized_horizontal = false,
        maximized = false,
        floating = true,
        size_hints_honor = true
     }
    },
    -- dev:www
    {rule_any = {class = {
        "firefox",
        "Google-chrome",
        "Chromium",
    }}, properties = {screen = screen.primary, tag = tags[3]}},
    -- [www]
    {rule_any = {class = {
        "[Vv]ivaldi",
        "KeePassXC",
    }}, properties = {screen = screen.primary, tag = tags[4]}},
    -- #
    {rule_any = {class = {
        "[sS]lack",
    }}, properties = {screen = screen.primary, tag = tags[5]}},
    -- d{-_-}b
    {rule_any = {class = {
        "Cantata",
        "Spotify",
        "Audacity",
        "Vlc",
        "Qjackctl",
        "Qsynth",
    }}, properties = {screen = screen.primary, tag = tags[6]}},
    -- /tmp
    {rule_any = {class = {
        "krusader",
        "VirtualBox",
        "vox",
        "[Tt]ransmission%-[gq]t",
        "[Tt]ransmission",
        "Nicotine",
        "Okular",
        "md.obsidian.Obsidian",
        "Wireshark",
        "dosbox",
        "Kcachegrind",
        "Blueman%-manager",
        "Pavucontrol",
        "Elasticvue",
        "MQTTX",
        "jadx%-gui%-JadxGUI",
        "filezilla",
        "krdc",
        "[Ss]team",
        "Unciv",
        "Civ5XP",
        "TuxPaint",
        "DBeaver",
        "PrusaSlicer",
        "Tor Browser",
    }}, properties = {screen = screen.primary, tag = tags[7]}},
}
-- }}}

-- {{{ Signals
-- Signal function to execute when a new client appears.
client.connect_signal(
    "manage",
    function(c)
        -- Set the windows at the slave,
        -- i.e. put it at the end of others instead of setting it master.
        -- if not awesome.startup then awful.client.setslave(c) end

        if awesome.startup and not c.size_hints.user_position and not c.size_hints.program_position then
            -- Prevent clients from being unreachable after screen count changes.
            awful.placement.no_offscreen(c)
        end
    end
)

-- Add a titlebar if titlebars_enabled is set to true in the rules.
client.connect_signal(
    "request::titlebars",
    function(c)
        -- buttons for the titlebar
        local buttons = gears.table.join(
            awful.button({}, 1,
                function()
                    client.focus = c
                    c:raise()
                    awful.mouse.client.move(c)
                end
            ),
            awful.button({}, 3,
                function()
                    client.focus = c
                    c:raise()
                    awful.mouse.client.resize(c)
                end
            )
        )

        awful.titlebar(c):setup {
            {
                -- Left
                awful.titlebar.widget.iconwidget(c),
                buttons = buttons,
                layout = wibox.layout.fixed.horizontal
            },
            {
                -- Middle
                {
                    -- Title
                    align = "center",
                    widget = awful.titlebar.widget.titlewidget(c)
                },
                buttons = buttons,
                layout = wibox.layout.flex.horizontal
            },
            {
                -- Right
                awful.titlebar.widget.floatingbutton(c),
                awful.titlebar.widget.maximizedbutton(c),
                awful.titlebar.widget.stickybutton(c),
                awful.titlebar.widget.ontopbutton(c),
                awful.titlebar.widget.closebutton(c),
                layout = wibox.layout.fixed.horizontal
            },
            layout = wibox.layout.align.horizontal
        }

        -- hidden by default; toggle with modkey+Shift+t
        awful.titlebar.hide(c)
    end
)

-- Enable sloppy focus, so that focus follows mouse.
client.connect_signal("mouse::enter",
    function(c)
        if awful.layout.get(c.screen) ~= awful.layout.suit.magnifier and awful.client.focus.filter(c) then
            client.focus = c
        end
    end
)

client.connect_signal("focus", function(c) c.border_color = beautiful.border_focus end)
client.connect_signal("unfocus", function(c) c.border_color = beautiful.border_normal end)
-- }}}

-- autostart items (won't run on awesome restart)
-- {{{
local run_once = require("runonce")

-- Headless/tray daemons that should always be running live in systemd user
-- services instead (restart on failure, proper ordering), see systemd/:
--   redshift.service          (colour temperature)
--   polkit-gnome-agent.service (polkit agent, fingerprint pam)
--   snixembed.service         (SNI -> XEmbed tray bridge; starts before nm-applet)
--   nm-applet.service         (needs snixembed; own GTK settings via XDG_CONFIG_HOME)
-- What stays here are one-shots and GUI apps that may be closed on purpose.
local autorun_items = {
    "ogg123 -q ~/.config/awesome/themes/starenka/login.ogg",
    "kitty --start-as maximized $HOME/bin/startup",
    "$HOME/bin/monitor doff",
    "$HOME/bin/monitor watch", -- auto don/doff on dock/undock (udev DRM events)
    "~/.dropbox-dist/dropboxd", -- tray icon needs snixembed.service (started at login, before awesome)
    "nicotine",
    "slack",
    "cantata",
    "emacsclient -t",
    "vivaldi",
    --"blueman-applet",
    --"pavucontrol"
}

for _, item in ipairs(autorun_items) do run_once.run(item) end

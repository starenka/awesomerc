-- Tests for look/ (GTK/Qt/tray theming kept in this repo): assets + installer.
-- Run from the config dir:  lua tests/test_look.lua

package.path = "./?.lua;" .. package.path
local T = require("tests.helper")
local test, eq = T.test, T.eq

local function sh(cmd)
    local p = io.popen(cmd .. " 2>&1")
    local out = p:read("*a")
    local ok = p:close()
    return out, ok
end

local function read(path)
    local f = assert(io.open(path))
    local s = f:read("*a")
    f:close()
    return s
end

local function exists(path) return select(2, sh("test -e '" .. path .. "'")) and true or false end

local H = "themes/starenka/look/home/"

test("tracked config files are present", function()
    for _, p in ipairs {
        ".gtkrc-2.0", ".config/gtk-3.0/settings.ini", ".config/gtk-3.0/gtk.css",
        ".config/gtk-4.0/settings.ini", ".config/gtk-4.0/gtk.css",
        ".config/qt5ct/qt5ct.conf", ".config/qt6ct/qt6ct.conf",
        ".config/xsettingsd/xsettingsd.conf",
        ".config/snixembed-xdg/gtk-3.0/settings.ini",
        ".local/share/icons/breeze-tray/index.theme",
    } do
        assert(exists(H .. p), "missing " .. p)
    end
end)

test("xsettingsd names the tray icon theme (it overrides per-app settings.ini)", function()
    T.contains(read(H .. ".config/xsettingsd/xsettingsd.conf"), 'Net/IconThemeName "breeze-tray"')
end)

test("breeze-tray inherits breeze", function()
    local s = read(H .. ".local/share/icons/breeze-tray/index.theme")
    T.contains(s, "Name=breeze-tray")
    T.contains(s, "Inherits=breeze")
end)

test("nm icons are real files with an explicit white fill", function()
    local d = H .. ".local/share/icons/breeze-tray/nm"
    eq(tonumber((sh("find " .. d .. " -type l | wc -l"))), 0, "symlinks in nm/")
    local n = tonumber((sh("ls " .. d .. "/*.svg | wc -l")))
    assert(n >= 40, "expected the nm-* set, got " .. n)
    eq(sh("grep -l currentColor " .. d .. "/*.svg"), "", "svgs still using currentColor")
    T.contains(read(d .. "/nm-signal-75.svg"), "#fcfcfc")
end)

test("installer symlinks into HOME, is idempotent and backs up differing files", function()
    local home = sh("mktemp -d"):gsub("%s+$", "")
    sh("mkdir -p " .. home .. "/.config/gtk-3.0")
    local f = assert(io.open(home .. "/.config/gtk-3.0/gtk.css", "w"))
    f:write("old"); f:close()
    for _ = 1, 2 do
        local out, ok = sh("HOME=" .. home .. " LOOK_NO_RELOAD=1 themes/starenka/look/install.sh")
        assert(ok, out)
    end
    local link = sh("readlink " .. home .. "/.config/gtk-3.0/gtk.css"):gsub("%s+$", "")
    T.contains(link, "themes/starenka/look/home/.config/gtk-3.0/gtk.css")
    eq(sh("ls " .. home .. "/.config/gtk-3.0/ | grep -c 'gtk.css.bak'"):gsub("%s+$", ""), "1", "one backup")
    assert(exists(home .. "/.local/share/icons/breeze-tray/nm/nm-signal-75.svg"), "icon not linked")
    sh("rm -rf " .. home)
end)

test("installer replaces dangling symlinks without leaving backups", function()
    local home = sh("mktemp -d"):gsub("%s+$", "")
    sh("mkdir -p " .. home .. "/.config/gtk-3.0 && ln -s /nonexistent/old " .. home .. "/.config/gtk-3.0/gtk.css")
    local out, ok = sh("HOME=" .. home .. " LOOK_NO_RELOAD=1 themes/starenka/look/install.sh")
    assert(ok, out)
    eq(sh("ls " .. home .. "/.config/gtk-3.0/ | grep -c bak"):gsub("%s+$", ""), "0", "backups")
    T.contains(sh("readlink " .. home .. "/.config/gtk-3.0/gtk.css"), "look/home/.config/gtk-3.0/gtk.css")
    sh("rm -rf " .. home)
end)

T.done()

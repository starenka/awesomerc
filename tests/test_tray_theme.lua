-- Tests for the light tray icon theme (tray/): assets + install script.
-- Run from the config dir:  lua tests/test_tray_theme.lua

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

test("index.theme declares breeze-tray inheriting breeze", function()
    local s = read("tray/breeze-tray/index.theme")
    T.contains(s, "Name=breeze-tray")
    T.contains(s, "Inherits=breeze")
end)

test("nm icons are real files with an explicit white fill", function()
    local out = sh("find tray/breeze-tray/nm -type l | wc -l")
    eq(tonumber(out), 0, "symlinks in nm/")
    local n = tonumber((sh("ls tray/breeze-tray/nm/*.svg | wc -l")))
    assert(n >= 40, "expected the nm-* set, got " .. n)
    local bad = sh("grep -l currentColor tray/breeze-tray/nm/*.svg")
    eq(bad, "", "svgs still using currentColor")
    T.contains(read("tray/breeze-tray/nm/nm-signal-75.svg"), "#fcfcfc")
end)

test("install script sets xsettingsd icon theme and is idempotent", function()
    local conf = os.tmpname()
    local f = assert(io.open(conf, "w"))
    f:write('Gtk/FontName "x"\nNet/IconThemeName "breeze"\nNet/ThemeName "Breeze"\n')
    f:close()
    for _ = 1, 2 do
        local out, ok = sh("XSETTINGSD_CONF=" .. conf .. " tray/install.sh --xsettings-only")
        assert(ok, out)
    end
    local s = read(conf)
    T.contains(s, 'Net/IconThemeName "breeze-tray"')
    T.not_contains(s, 'IconThemeName "breeze"\n')
    T.contains(s, 'Net/ThemeName "Breeze"')
    os.remove(conf)
end)

test("install script appends the key when missing", function()
    local conf = os.tmpname()
    local f = assert(io.open(conf, "w"))
    f:write('Gtk/FontName "x"\n')
    f:close()
    local out, ok = sh("XSETTINGSD_CONF=" .. conf .. " tray/install.sh --xsettings-only")
    assert(ok, out)
    T.contains(read(conf), 'Net/IconThemeName "breeze-tray"')
    os.remove(conf)
end)

T.done()

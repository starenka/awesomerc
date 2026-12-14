#!/usr/bin/env bash
# Install the light tray icon theme (see tray/README.md).
#   tray/install.sh                  full install
#   tray/install.sh --xsettings-only only set Net/IconThemeName (used by tests)
set -eu
here=$(cd "$(dirname "$0")" && pwd)
conf=${XSETTINGSD_CONF:-$HOME/.config/xsettingsd/xsettingsd.conf}

set_xsettings() {
    mkdir -p "$(dirname "$conf")"
    touch "$conf"
    if grep -q '^Net/IconThemeName ' "$conf"; then
        sed -i 's|^Net/IconThemeName .*|Net/IconThemeName "breeze-tray"|' "$conf"
    else
        echo 'Net/IconThemeName "breeze-tray"' >> "$conf"
    fi
}

if [ "${1:-}" = "--xsettings-only" ]; then
    set_xsettings
    exit 0
fi

# icon theme (symlinked, so edits in the repo apply directly)
mkdir -p "$HOME/.local/share/icons"
dst="$HOME/.local/share/icons/breeze-tray"
if [ -d "$dst" ] && [ ! -L "$dst" ]; then mv "$dst" "$dst.bak.$(date +%s)"; fi
ln -sfn "$here/breeze-tray" "$dst"
gtk-update-icon-cache -f "$here/breeze-tray" >/dev/null 2>&1 || true

# GTK settings used by snixembed.service / nm-applet.service (XDG_CONFIG_HOME)
mkdir -p "$HOME/.config/snixembed-xdg/gtk-3.0"
ln -sf "$here/snixembed-gtk3-settings.ini" "$HOME/.config/snixembed-xdg/gtk-3.0/settings.ini"

# xsettingsd overrides per-app settings.ini, so it must name the theme too
set_xsettings
pkill -HUP -x xsettingsd 2>/dev/null || true
echo "done; restart tray apps: systemctl --user restart snixembed nm-applet (then dropbox)"

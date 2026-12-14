#!/usr/bin/env bash
# Symlink everything under look/home/ into $HOME (see look/README.md).
# Existing differing files are moved to <name>.bak.<timestamp>. Idempotent.
# LOOK_NO_RELOAD=1 skips the icon-cache / xsettingsd reload (used by tests).
set -eu
here=$(cd "$(dirname "$0")" && pwd)/home
ts=$(date +%s)

cd "$here"
find . \( -type f -o -type l \) | sed 's|^\./||' | while read -r rel; do
    src="$here/$rel"
    dst="$HOME/$rel"
    mkdir -p "$(dirname "$dst")"
    if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then continue; fi
    if [ -L "$dst" ] && [ ! -e "$dst" ]; then rm "$dst"; fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then mv "$dst" "$dst.bak.$ts"; fi
    ln -s "$src" "$dst"
    echo "linked ~/$rel"
done

if [ -z "${LOOK_NO_RELOAD:-}" ]; then
    gtk-update-icon-cache -f "$HOME/.local/share/icons/breeze-tray" >/dev/null 2>&1 || true
    pkill -HUP -x xsettingsd 2>/dev/null || true
    echo "restart tray apps: systemctl --user restart snixembed nm-applet (then dropbox)"
fi

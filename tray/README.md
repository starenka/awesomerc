# Light tray icons

Tray icons (nm-applet, dropbox, ...) must be light on the dark bar.

- `breeze-tray/` — icon theme inheriting `breeze`; Status icons from breeze-dark,
  `nm/` = nm-* aliases as real SVGs with an explicit `#fcfcfc` fill (no `currentColor`,
  which rendered dark).
- `snixembed-gtk3-settings.ini` — GTK settings for the tray apps' `XDG_CONFIG_HOME`.
- **xsettingsd** pushes `Net/IconThemeName` to all GTK apps and overrides the per-app
  `settings.ini`; with `breeze` there nm-applet loaded dark icons from `/usr/share/icons/breeze`.
  `install.sh` sets it to `breeze-tray`.

Install: `just tray-theme`, then `systemctl --user restart snixembed nm-applet` and
restart dropbox. Not managed by the home repo (its `.gitignore` ignores `~/.config`).

# Power Tab

A hidden power rail for the [Omarchy](https://omarchy.org) desktop: hold Super
for 3 seconds or tap Super 3 times to slide out Shutdown, Reboot, Lock, Logout,
and Suspend on every monitor.

![Power Tab preview](preview.png)

## Features

- **Summon from anywhere:** hold Super for 3 seconds, or tap Super 3 times
  within the triple-tap window. Super chords (`Super + key`), mouse buttons,
  and scrolling cancel a pending hold or tap instead of opening the rail.
- **Keyboard and pointer:** hover or use Up/Down to move the accent highlight
  (wrapping at both ends), then press Enter or click to run an action. Esc,
  clicking outside the rail, or a single Super tap closes it.
- **Five actions in fixed order:** Shutdown, Reboot, Lock, Logout, Suspend.
  Actions run immediately without a confirmation dialog. Hibernate is not
  included. Suspend respects Omarchy's suspend toggle and sleep-disabled check.
- **Every monitor:** the rail opens on all screens at once, anchored to the
  right edge (left edge in right-to-left locales) with a matching tooltip label.
- **Theme-adaptive and motion-safe:** colors, type, spacing, borders, and
  shadows come from the active Omarchy theme. Open and close motion follows the
  shell's duration and easing tokens, including reduced motion when disabled.
- **No settings:** the plugin stores no configuration file, and the rail stays
  invisible until summoned. Events are ignored while the session is locked.

## Requirements and dependencies

Built for the Omarchy shell plugin API (Quickshell) and Omarchy's Hyprland Lua
configuration. It needs nothing beyond a stock Omarchy install:

- Omarchy's shell plugin host (`qs.Commons`, `qs.Ui`, `PanelWindow`,
  `GlobalShortcut`, and the built-in translation/theme/style tokens).
- Hyprland with Lua bindings in `~/.config/hypr/bindings.lua`, where
  `setup.sh` installs the Super trigger block.
- Stock Omarchy commands used by the plugin and setup script:
  `omarchy-system` (shutdown, reboot, logout), `omarchy-system-lock`,
  `omarchy-toggle-enabled`, `omarchy-sleep-disabled`,
  `omarchy-notification-send`, `hyprctl`, `jq`, `awk`, `mktemp`, and `cmp`.
- `busctl`/logind's `org.freedesktop.login1.Manager.Suspend` for Suspend.
- No extra packages, no compiled binaries, and no bundled third-party code or
  assets. `setup.sh` runs as your user without privilege escalation and contacts
  GitHub only through `omarchy plugin add` if the plugin is not installed yet.

## Install

Power Tab's trigger lives in Hyprland's configuration, so Omarchy's standard
plugin install is followed by one terminal setup command. Run both in a
terminal:

```bash
omarchy plugin add https://github.com/yuiitsu0/omarchy-power-tab.git --enable --yes
~/.config/omarchy/plugins/io.github.yuiitsu0.power-tab/setup.sh
```

The first command clones, validates, and enables the shell plugin. `setup.sh`:

1. Installs and enables the plugin if it is not present yet.
2. Appends or updates a marked Power Tab block in
   `~/.config/hypr/bindings.lua` without touching any other bindings. An
   existing `bindings.lua` is backed up first as `bindings.lua.bak.<timestamp>`;
   if the marked block is already current, nothing is rewritten.
3. Reloads Hyprland and checks `hyprctl configerrors`.
4. Sends the **Power Tab** notification confirming the plugin has been set up
   and explaining how to open it.

If you prefer to configure it by hand, the marked block is in
[`power-tab.lua`](power-tab.lua). Copy its contents into
`~/.config/hypr/bindings.lua`, run `hyprctl reload`, and enable the plugin with
`omarchy plugin enable io.github.yuiitsu0.power-tab`.

## Usage

- **Open:** hold Super for 3 seconds, or press and release Super 3 times
  quickly.
- **Navigate:** move the pointer over the rail, or press Up/Down; the highlight
  and tooltip wrap around the five actions.
- **Activate:** click an action or press Enter. The action runs immediately.
- **Close:** press Esc, click outside the rail, or tap Super once. Hold/tap
  triggers are ignored while the screen is locked.
- **Disable:** `omarchy plugin disable io.github.yuiitsu0.power-tab` unloads the
  plugin and unregisters its shortcuts, leaving the trigger block harmless.

## Remove

From a terminal, remove the trigger block and reload Hyprland first, then
remove the plugin:

```bash
~/.config/omarchy/plugins/io.github.yuiitsu0.power-tab/setup.sh --uninstall
omarchy plugin remove io.github.yuiitsu0.power-tab --yes
```

`--uninstall` backs up `bindings.lua` and removes only the lines between the
`-- >>> io.github.yuiitsu0.power-tab >>>` and
`-- <<< io.github.yuiitsu0.power-tab <<<` markers. If the plugin directory is
already gone, delete that marked block from `~/.config/hypr/bindings.lua` by
hand and run `hyprctl reload`. This deletes the plugin and its `shell.json`
entry.

## License

[MIT](LICENSE) © 2026 farid. No external dependencies are bundled; all runtime
commands are stock Omarchy, Hyprland, and systemd/logind components listed under
[Requirements and dependencies](#requirements-and-dependencies).

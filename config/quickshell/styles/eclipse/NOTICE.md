# Eclipse, based on minflair

The Eclipse desktop style is based on the Quickshell shell of
[t4lentles5/minflair](https://github.com/t4lentles5/minflair) (commit
`67046250c8a56d2391c531d2c0233f90732dfbb4`, version 2.2.0, 2026-11-10),
licensed under the GNU GPL version 3, as this repository is (see `LICENSE`).

Modified for auchlinux in November and December 2026; the changes are marked
`auchlinux:` in the files. In short:

- Renamed to Eclipse and run inside the desktop shell: its `shell.qml` is
  `Chrome.qml`, loaded while the style is on.
- Its lock screen, launcher, clipboard, power menu, screenshot card, keybind
  sheet, Pomodoro, control centre, music panel, system usage and calendar are
  the desktop's own (`CardHost.qml`, `Core/Services/AppState.qml`).
- It themes only its own panels and Hyprland's window colours; the cursor,
  font, wallpapers, night light and app colours are the desktop's.
- Removed: its package manager (AUR), cava, theme appliers and unused
  scripts. Added: the bar's centre widgets (pet, weather, Pomodoro,
  recording) and VS Code pictures.
- Small parts are inline components and the scripts are one per job.
- Its settings and cache are in `~/.local/state/auch/eclipse` and
  `~/.cache/auch/eclipse`.

Not included: minflair's installer, CLI, Hyprland config, other dotfiles and
wallpapers.

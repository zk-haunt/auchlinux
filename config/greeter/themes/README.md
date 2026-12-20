# The login screen's other looks

SDDM themes, running in the auch greeter (`../shell.qml`) on `../ThemeBridge.qml`,
which gives them what SDDM did: signing in, the user and session lists, the
power buttons, Caps Lock and their `theme.conf`. Pick one with
`./install-greeter.sh look NAME` (onmeds, the greeter's own, is the default).

| look | from | licence |
| --- | --- | --- |
| corners | HyDE's `Sddm_Corners.tar.gz` (HyDE-Project/HyDE at b8cc6472, `Source/arcs/`) | GPL-3.0 |
| candy | HyDE's `Sddm_Candy.tar.gz` (same commit) | GPL-3.0 |
| winter | qylock's `themes/winter` (Darkkal44/qylock at c2933f27) | GPL-3.0; its font Orbitron OFL-1.1 (`font/OFL.txt`) |

Changed for the auch greeter, December 2026, in every file:

- `sddm.X`, `userModel`, `sessionModel`, `keyboard.X`, `config.X` and
  `textConstants.X` became `ThemeBridge.X`, `ThemeBridge.userModel`, `ThemeBridge.sessionModel`,
  `ThemeBridge.keyboard.X`, `ThemeBridge.config.X` and `ThemeBridge.text.X`, with `import qs`.
- `import QtGraphicalEffects` became `import Qt5Compat.GraphicalEffects`
  (Qt 6); `import SddmComponents` and Candy's `SDDM.TextConstants` went.
- The folder imports (`import "components"`) name their module
  (`import qs.themes.corners.components`), as Quickshell needs.
- Candy's virtual keyboard button is hidden (`ForceHideVirtualKeyboardButton`):
  the greeter has no on-screen keyboard. HyDE's `the_hyde_project.conf` (an
  sddm.conf snippet) and Candy's `.idea` folder were left out.

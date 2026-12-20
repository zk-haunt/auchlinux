# auchlinux

Arch Linux with Hyprland and a desktop shell made in [Quickshell](https://quickshell.org/).

> [!WARNING]
> `install.sh` wipes the disk you choose (LUKS, systemd-boot). Try it in a VM first.

```bash
# 1. The base system, from the Arch ISO
curl -fsSL https://raw.githubusercontent.com/zk-haunt/auchlinux/main/install.sh | bash
```

```bash
# 2. After the reboot
git clone https://github.com/zk-haunt/auchlinux.git ~/auchlinux && cd ~/auchlinux
./install-dev-utils.sh       # Rust, Go, Node (before the packages)
./install-pac-nsetup.sh        # the packages, then the configs
./install-term-n-font.sh     # zsh, fonts, prompt
./install-greeter.sh         # login screen: greetd and the auch greeter
./install-aur-aka-paru.sh    # optional: paru, for the AUR
```

Reboot into Hyprland. `Super + /` lists every keybind; wallpapers go in
`~/Pictures/wallpapers` (`Super + Shift + W`).

## Styles

`Ctrl + Alt + W` switches the whole desktop between seven styles: **onmeds**, my own design;
**Eclipse**, curved frames and floating islands; **Cypher**, cyberpunk; and four after other systems' looks:
**Pacman** (Nothing OS), **Aluminium** (Googlebook), **Tahoe** (macOS Tahoe) and **Spyms** (Windows 11).
auchlinux isn't affiliated with any of them.

Last tested on Hyprland 0.57.2, Quickshell 0.3.2 and linux-zen 7.3. Arch moves fast: expect breakage.

[GPL-3.0-or-later](LICENSE) · [Credits](CREDITS.md)

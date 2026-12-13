# zshcmds: the commands and keys this zsh setup adds, by group.
# Keep it in step when adding an alias or a function.
function zshcmds() {
    local b=$'\e[1m' d=$'\e[2m' r=$'\e[0m'
    _zc() { printf '  %-22s %s\n' "$1" "$2"; }
    _zh() { printf '\n%s%s%s\n' "$b" "$1" "$r"; }

    _zh "Desktop"
    _zc "zsh-theme [style]"  "prompt style: onmeds eclipse prompt dash cypher (cycle, status)"
    _zc "hyprbars [cmd]"     "tahoe's title bars: build, on, off, --status"
    _zc "changetheme"        "GTK, icon and cursor theme, and font"
    _zc "changecursor"       "the cursor theme"
    _zc "resetportal"        "restart the screen-share portals when sharing breaks"
    _zc "secscan"            "security scan: installed packages against known CVEs"
    _zc "sandbox CMD"        "run something you don't trust in a throwaway box"
    _zc "dictate [setup]"    "talk and it's typed (Super+Alt+V); setup once"

    _zh "Files and folders"
    _zc "l  ll  ld  lt"      "list (eza): long, all, folders only, tree"
    _zc "y"                  "yazi, and cd to where you left it"
    _zc "..  ...  .3  .4  .5" "up one to five folders"
    _zc "ffcd"               "fuzzy-find a folder and go there"
    _zc "ffe  ffec"          "fuzzy-find a file by name / by content, and edit it"
    _zc "cat  df"            "bat (highlighted) and duf (disks), when installed"

    _zh "Packages"
    _zc "in  un  up"         "install, remove, upgrade"
    _zc "pl  pa"             "search installed / all packages"

    _zh "Other"
    _zc "c"                  "clear"
    _zc "vc"                 "VS Code (code)"
    _zc "ffch"               "fuzzy-search your command history"
    _zc "fastfetch"          "with pictures in kitty"

    _zh "Keys"
    _zc "?"                  "on a command: run it with --help"
    _zc "Alt+1 … Alt+9"      "insert the command from that many back"
    _zc "Ctrl+R  Ctrl+T"     "fzf: history, files"

    printf '\n%s%s%s\n' "$d" "Safer defaults: rm asks before 3+ files, cp/mv ask before overwriting, mkdir -p, ping stops after 4. \\cmd skips an alias." "$r"
    unfunction _zc _zh
}

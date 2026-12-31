# Small wrappers for command-line tools, each only when the tool is there.

# cat and every --help through bat, highlighted
if command -v "bat" &>/dev/null; then
    alias -g -- --help='--help 2>&1 | bat --language=help --style=plain --paging=never --color always'
    alias cat='bat --style=plain --paging=never --color auto'
fi

# l ll ld lt: eza listings (long, all, folders only, tree)
if command -v "eza" &>/dev/null; then
    alias l='eza -lh --icons=auto' \
        ll='eza -lha --icons=auto --sort=name --group-directories-first' \
        ld='eza -lhD --icons=auto' \
        lt='eza --icons=auto --tree'
fi

# df as duf's disk table (for a path given last, that disk only)
_df() {
    if [[ $# -ge 1 && -e "${@: -1}" ]]; then
        duf "${@: -1}"
    else
        duf
    fi
}

if command -v "duf" &>/dev/null; then
    alias df='_df'
fi

# y: yazi, and the shell ends up where you quit it (Q quits without moving)
function y() {
    local tmp cwd
    tmp="$(mktemp -t "yazi-cwd.XXXXXX")" || return
    yazi "$@" --cwd-file="$tmp"
    IFS= read -r -d '' cwd < "$tmp"
    [[ -n "$cwd" && "$cwd" != "$PWD" ]] && builtin cd -- "$cwd"
    rm -f -- "$tmp"
}

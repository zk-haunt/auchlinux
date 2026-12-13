# l ll ld lt: eza listings (long, all, folders only, tree)
if command -v "eza" &>/dev/null; then
    alias l='eza -lh --icons=auto' \
        ll='eza -lha --icons=auto --sort=name --group-directories-first' \
        ld='eza -lhD --icons=auto' \
        lt='eza --icons=auto --tree'
fi

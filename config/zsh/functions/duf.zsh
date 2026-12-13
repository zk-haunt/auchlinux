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

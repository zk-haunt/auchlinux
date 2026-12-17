# A picture in kitty's bottom-right corner, under the text: Settings →
# Terminal → Background (hypr/scripts/look/term-bg.sh corner). Drawn with kitty's
# image protocol at every prompt: output that scrolls carries it up for a
# moment, and the next prompt puts it back. A new choice shows at the next
# prompt in every open terminal.
#
# .zshenv sources conf.d for every zsh, scripts too: only an interactive zsh
# in kitty goes on.
[[ -o interactive && -n ${KITTY_WINDOW_ID:-} && ${TERM:-} == xterm-kitty ]] || return 0

typeset -g _auch_corner_file="${XDG_STATE_HOME:-$HOME/.local/state}/auch/term-corner"
typeset -g _auch_corner_read="" _auch_corner_b64="" _auch_corner_aspect=1
typeset -gi _auch_corner_rows=0
# a cell's height over its width, asked of kitty once
typeset -g _auch_corner_cell=""

_auch_corner_draw() {
    emulate -L zsh
    local s="" img rows c r
    [[ -r $_auch_corner_file ]] && s=$(<$_auch_corner_file)
    if [[ $s != "$_auch_corner_read" ]]; then
        _auch_corner_read=$s
        img=${${(M)${(f)s}:#image=*}#image=}
        rows=${${(M)${(f)s}:#rows=*}#rows=}
        if [[ -z $img || ! -r $img ]]; then
            [[ -n $_auch_corner_b64 ]] && printf '\e_Ga=d,d=I,i=7741,q=2\e\\'
            _auch_corner_b64=""
            return 0
        fi
        _auch_corner_b64=$(print -rn -- $img | base64 -w0)
        _auch_corner_rows=${rows:-14}
        # the picture's width over its height (a PNG says so at bytes 16-23)
        local wh
        wh=$(od -An -tu1 -j16 -N8 -- $img 2>/dev/null)
        local -a b=(${=wh})
        if (( ${#b} == 8 )); then
            local w=$(( (b[1] << 24) + (b[2] << 16) + (b[3] << 8) + b[4] ))
            local h=$(( (b[5] << 24) + (b[6] << 16) + (b[7] << 8) + b[8] ))
            (( h > 0 )) && _auch_corner_aspect=$(( w * 1.0 / h ))
        fi
    fi
    [[ -n $_auch_corner_b64 ]] || return 0
    if [[ -z $_auch_corner_cell ]]; then
        local px
        px=$(kitten icat --print-window-size 2>/dev/null)
        if [[ $px == <->x<-> ]] && (( COLUMNS > 0 && LINES > 0 )); then
            _auch_corner_cell=$(( (${px#*x} * 1.0 / LINES) / (${px%x*} * 1.0 / COLUMNS) ))
        else
            _auch_corner_cell=2.1
        fi
    fi
    r=$_auch_corner_rows
    c=$(( int(rint(r * _auch_corner_cell * _auch_corner_aspect)) ))
    # too small a window for it: none
    if (( LINES < r + 4 || COLUMNS < c + 20 )); then
        printf '\e_Ga=d,d=i,i=7741,q=2\e\\'
        return 0
    fi
    # load it (again: a clear screen can drop it), then place it, the cursor
    # kept where it was
    printf '\e7\e[%d;%dH\e_Ga=T,f=100,t=f,i=7741,p=1,c=%d,r=%d,C=1,z=-1,q=2;%s\e\\\e8' \
        $(( LINES - r + 1 )) $(( COLUMNS - c + 1 )) $c $r $_auch_corner_b64
}

zmodload zsh/mathfunc 2>/dev/null
autoload -Uz add-zsh-hook
add-zsh-hook precmd _auch_corner_draw
# a resized window: put it back in the new corner at once
(( $+functions[TRAPWINCH] )) || TRAPWINCH() { _auch_corner_draw }

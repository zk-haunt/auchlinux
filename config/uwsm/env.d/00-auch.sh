#!/usr/bin/env sh
# For every app: ~/.local/bin first on PATH, tidy history and config paths.
PATH="$HOME/.local/bin:$PATH"

# less's history in your state folder (not /tmp, where anyone could make it)
LESSHISTFILE="${LESSHISTFILE:-${XDG_STATE_HOME:-$HOME/.local/state}/less/history}"
mkdir -p "${LESSHISTFILE%/*}" 2>/dev/null

PARALLEL_HOME="$XDG_CONFIG_HOME/parallel"
SCREENRC="$XDG_CONFIG_HOME/screen/screenrc"
export PATH LESSHISTFILE PARALLEL_HOME SCREENRC

#!/usr/bin/env bash
# Translate for the launcher's "tr " and the magic pen: Ollama here if it
# runs, else translate-shell (Google; never offline).
#   translate.sh [--online] CODE NAME TEXT   e.g. hi Hindi "text"
#   translate.sh engines                     "local MODEL", "online"
set -uo pipefail

state="${XDG_STATE_HOME:-$HOME/.local/state}/auch"
ollama=http://127.0.0.1:11434
here=$(dirname -- "${BASH_SOURCE[0]}")

local_model() {
    curl -s --max-time 2 "$ollama/api/tags" 2>/dev/null | jq -r '.models[0].name // empty' 2>/dev/null
}
can_online() { command -v trans >/dev/null && [[ ! -e $state/offline ]]; }

engines() {
    local m; m=$(local_model)
    [[ -n $m ]] && echo "local $m"
    can_online && echo online
    true
}

by_model() {   # MODEL CODE NAME TEXT
    jq -cn --arg m "$1" --arg name "$3" --arg text "$4" '{provider: "ollama", model: $m, temperature: 0.2,
        system: ("Translate what the user gives you into " + $name + ". Reply with the translation only, keeping its line breaks. If it is already " + $name + ", reply with it unchanged."),
        messages: [{role: "user", content: $text}]}' |
        python3 "$here/ai-chat.py" chat | jq -rj 'select(.text) | .text' 2>/dev/null
}

by_trans() {   # CODE TEXT
    trans -brief -no-autocorrect -no-ansi ":$1" "$2" 2>/dev/null
}

online_only=0
[[ ${1:-} == --online ]] && { online_only=1; shift; }

case ${1:-} in
    engines) engines; exit 0 ;;
    "" | -h | --help) sed -n '2,/^set /s/^# \{0,1\}//p' "$0" | sed '$d' >&2; exit 2 ;;
esac

code=$1 name=${2:-$1} text=${3:-}
[[ $code =~ ^[a-z]{2,3}(-[A-Za-z]{2,4})?$ ]] || { echo "Not a language code: $code" >&2; exit 2; }
[[ -n ${text//[[:space:]]/} ]] || { echo "Nothing to translate" >&2; exit 2; }

if (( ! online_only )); then
    model=$(local_model)
    if [[ -n $model ]]; then
        out=$(by_model "$model" "$code" "$name" "$text")
        [[ -n ${out//[[:space:]]/} ]] && { printf '%s\n' "$out"; exit 0; }
    fi
fi
if can_online; then
    out=$(by_trans "$code" "$text")
    [[ -n ${out//[[:space:]]/} ]] && { printf '%s\n' "$out"; exit 0; }
    echo "Google Translate didn't answer (translate-shell)" >&2
    exit 1
fi
if [[ -e $state/offline ]]; then
    echo "Offline mode is on, and Ollama isn't running: start it (sudo systemctl start ollama) to translate here" >&2
else
    echo "Nothing to translate with: start Ollama (sudo systemctl start ollama, then ollama pull gemma3:4b), or install translate-shell (sudo pacman -S translate-shell)" >&2
fi
exit 1

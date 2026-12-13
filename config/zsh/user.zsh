#  Startup & Theme Toggle 

if [[ $- == *i* ]]; then
    # The prompt style (zsh-theme.lua writes it; Super+Alt+T, Settings →
    # Terminal): onmeds, eclipse, prompt, dash or cypher, each a
    # starship_<style>.toml; onmeds when it's missing or unknown
    theme_mode="onmeds"
    if [[ -f "$HOME/.config/zsh/zsh_theme_mode" ]]; then
        theme_mode=$(tr -d '[:space:]' < "$HOME/.config/zsh/zsh_theme_mode")
    fi
    [[ -f "$HOME/.config/starship/starship_${theme_mode}.toml" ]] || theme_mode="onmeds"
    export STARSHIP_CONFIG="$HOME/.config/starship/starship_${theme_mode}.toml"
    if command -v fastfetch >/dev/null; then
        fastfetch
    fi
fi

if [[ ${AUCH_ZSH_NO_PLUGINS} != "1" ]]; then
    #  OMZ Plugins 
    # manually add your oh-my-zsh plugins here
    plugins=(
        "sudo"
    )
fi

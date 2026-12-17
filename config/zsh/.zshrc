# Add user configurations here
# For Zsh to load your beloved configurations,
# we loaded a config file for you to customize shell settings before loading zshrc
# Edit $ZDOTDIR/user.zsh to customize settings before loading zshrc

#  Plugins 
# oh-my-zsh plugins are loaded  in $ZDOTDIR/.user.zsh file, see the file for more information

#  Aliases 
# Override aliases here in '$ZDOTDIR/.zshrc' (already set in .zshenv)
alias resetportal="~/.config/hypr/scripts/system/reset-portal.sh"
alias secscan="$HOME/.config/hypr/scripts/security/malware-scanner.sh"
alias hyprbars="$HOME/.config/hypr/scripts/look/hyprbars.sh"
alias changecursor="~/.config/hypr/scripts/look/gtk-theme-picker.sh cursor"
alias changetheme="~/.config/hypr/scripts/look/gtk-theme-picker.sh"
# run something you don't trust yet in a throwaway box (sandbox --help)
alias sandbox="$HOME/.config/hypr/scripts/security/sandbox.sh"
# talk and it's typed (Super+Alt+V); `dictate setup` once
alias dictate="$HOME/.config/hypr/scripts/audio/dictate.sh"

#  everyday command defaults, interactive shells only. scripts get the plain
# commands. \cmd or `command cmd` skips an alias once.
# --color=auto, not always: "always" also sends colour codes into pipes and
# files (ls | grep …, ls > list.txt). Replaces oh-my-zsh's ls --color=tty.
alias ls='ls -alh --color=auto --group-directories-first'
alias rm='rm -I --preserve-root'   # asks once before deleting 3+ files or a folder (rm -f/-rf still won't ask)
alias cp='cp -i'                   # asks before overwriting; cp -f to skip
alias mv='mv -i'                   # asks before overwriting; mv -f to skip
alias mkdir='mkdir -p'             # makes missing parents, no error if it exists
alias ping='ping -c 4'             # four pings, then stops; ping -c 100 … for more

#  autosuggestions: make them visible (the default fg=8 disappears on dark backgrounds)
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=#888888,underline"

#  theme switcher: change the zsh theme from the terminal
# Usage: zsh-theme         (helper menu / show available themes)
#        zsh-theme cycle   (cycle to next theme)
#        zsh-theme <name>  (switch to specific theme)
#        zsh-theme status  (show current theme)
zsh-theme() {
    lua ~/.config/hypr/scripts/look/zsh-theme.lua "$@"
}

#  This is your file 
# Add your configurations here
export EDITOR=code


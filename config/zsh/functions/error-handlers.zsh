# a command that isn't installed: which package provides it (pacman -F)
function command_not_found_handler {
    local cmd="$1"
    local purple='\e[1;35m' bright='\e[0;1m' green='\e[1;32m' yellow='\e[1;33m' reset='\e[0m'

    printf "${green}zsh${reset}: command ${purple}not found${reset}: ${bright}'%s'${reset}\n" "$cmd"

    if command -v pacman &>/dev/null; then
        printf "${yellow}󰍉 Searching packages that provide '${bright}%s${yellow}'...${reset}\n" "$cmd"
        local results
        results=$(pacman -F "/usr/bin/$cmd" 2>/dev/null)
        if [[ -n "$results" ]]; then
            printf "${green} Found in:${reset}\n"
            echo "$results" | while IFS= read -r line; do
                printf "   ${bright}%s${reset}\n" "$line"
            done
            printf "${yellow}  → Install with: ${bright}sudo pacman -S <package>${reset}\n"
        else
            printf "${purple} No package found that provides '${bright}%s${purple}'.${reset}\n" "$cmd"
        fi
    fi

    return 127
}

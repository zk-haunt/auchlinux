#!/usr/bin/env zsh

# fzf in the terminal's own 16 colours (kitty's, which follow the wallpaper)
# instead of fzf's built-in palette. Everything that runs fzf
# starts from this: Ctrl+R's history search, the finders in functions/fzf.zsh,
# plain `fzf`. (fzf-tab keeps its own look: it ignores FZF_DEFAULT_OPTS.)
export FZF_DEFAULT_OPTS="--color=16"

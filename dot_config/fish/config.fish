set -g fish_greeting
if status is-interactive
    # Commands to run in interactive sessions can go here
    zoxide init fish | source
end

# bun
set --export BUN_INSTALL "$HOME/.bun"
set --export PATH $BUN_INSTALL/bin $PATH
source "$HOME/.basilica/env.fish"


# mise - tool version manager
mise activate fish | source

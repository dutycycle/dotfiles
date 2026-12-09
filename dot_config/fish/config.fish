set -g fish_greeting

# User local bin (uv, mise, chezmoi, agents)
fish_add_path "$HOME/.local/bin"

if status is-interactive
    # Commands to run in interactive sessions can go here
    if type -q zoxide
        zoxide init fish | source
    end
end

# mise - tool version manager
if type -q mise
    mise activate fish | source
end

# Keep Rex's matching CLI at the front of PATH
if set -q REX_BIN_DIR
    fish_add_path --path --prepend --move $REX_BIN_DIR
end

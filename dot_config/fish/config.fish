set -g fish_greeting
if status is-interactive
    # Commands to run in interactive sessions can go here
    zoxide init fish | source
end


# mise - tool version manager
mise activate fish | source

# uv
fish_add_path "/Users/kai/.local/bin"

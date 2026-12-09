function _review_run --description 'Internal runner for review worktree sessions'
    set -l agent $argv[1]
    set -l repo_root $argv[2]
    set -l wt_dir $argv[3]
    set -l in_rex_tab $argv[4]
    set -l prompt $argv[5]
    set -l extra_args $argv[6..]

    set -l orig_pwd $PWD
    cd "$wt_dir"; or return 1

    switch $agent
        case claude
            claude --dangerously-skip-permissions $extra_args "$prompt"
        case codex
            codex --dangerously-bypass-approvals-and-sandbox $extra_args "$prompt"
        case agy
            agy --dangerously-skip-permissions $extra_args -i "$prompt"
        case '*'
            echo "review: unsupported agent '$agent' (expected: claude, codex, or agy)" >&2
            return 1
    end

    set -l agent_status $status
    echo ""

    set -l dirty (git -C "$wt_dir" status --porcelain 2>/dev/null)
    if test -n "$dirty"
        echo "Uncommitted changes in $wt_dir:"
        git -C "$wt_dir" status --short
        echo ""
    end

    read -l -P "Remove review worktree '$wt_dir'? [y/N] " reply
    if string match -qi -r '^y(es)?$' -- "$reply"
        cd "$repo_root"; or cd "$orig_pwd"
        if git -C "$repo_root" worktree remove "$wt_dir" 2>/dev/null
            echo "Removed worktree $wt_dir"
        else
            read -l -P "Worktree has uncommitted changes or untracked files. Force remove? [y/N] " force_reply
            if string match -qi -r '^y(es)?$' -- "$force_reply"
                git -C "$repo_root" worktree remove --force "$wt_dir"
                and echo "Removed worktree $wt_dir"
            else
                echo "Kept worktree at $wt_dir"
                if test "$in_rex_tab" = 1
                    cd "$wt_dir"
                    exec fish
                end
            end
        end
        if test "$in_rex_tab" != 1
            cd "$orig_pwd" 2>/dev/null; or cd "$repo_root"
        end
    else
        echo "Kept worktree at $wt_dir"
        if test "$in_rex_tab" = 1
            exec fish
        else
            cd "$orig_pwd" 2>/dev/null; or cd "$repo_root"
        end
    end

    return $agent_status
end

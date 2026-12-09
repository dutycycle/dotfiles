function review --description 'Create a git worktree for a branch and launch an interactive code review agent'
    set -l review_args
    set -l agent_args
    set -l seen_sep 0

    for arg in $argv
        if test $seen_sep -eq 0; and string match -q -- "--" "$arg"
            set seen_sep 1
            continue
        end
        if test $seen_sep -eq 0
            set -a review_args $arg
        else
            set -a agent_args $arg
        end
    end

    argparse -n review 'h/help' 'a/agent=' 'b/base=' 'p/prompt=' 'no-rex' -- $review_args
    or return 1

    if set -q _flag_help
        echo "Usage: review [branch] -a <claude|codex|agy> [options] [-- <agent-args...>]"
        echo ""
        echo "Create a review worktree at ../<repo>-review-<branch> and launch an"
        echo "interactive review agent (in a new Rex tab when inside Rex)."
        echo ""
        echo "Options:"
        echo "  -a, --agent <name>    Agent to launch: claude, codex, or agy (required)"
        echo "  -b, --base <branch>   Base branch to diff against (default: repo default branch)"
        echo "  -p, --prompt <text>   Additional review instructions to append"
        echo "      --no-rex          Run in the current terminal instead of opening a Rex tab"
        echo "  -h, --help            Show this help"
        echo ""
        echo "Examples:"
        echo "  review feat/auth -a claude"
        echo "  review feat/auth -a codex -b main -p 'focus on concurrency'"
        echo "  review -a agy          # pick branch with fzf"
        echo "  review feat/auth -a claude -- --model opus"
        return 0
    end

    if not set -q _flag_agent
        echo "review: -a/--agent is required (claude, codex, or agy)" >&2
        echo "Run 'review --help' for usage." >&2
        return 1
    end

    set -l agent $_flag_agent
    switch $agent
        case claude codex agy
            # valid
        case '*'
            echo "review: unsupported agent '$agent' (expected: claude, codex, or agy)" >&2
            return 1
    end

    if not type -q $agent
        echo "review: agent '$agent' not found in PATH" >&2
        return 1
    end

    set -l git_common_dir (git rev-parse --git-common-dir 2>/dev/null)
    if test $status -ne 0 -o -z "$git_common_dir"
        echo "review: not inside a git repository" >&2
        return 1
    end

    set -l common_abs (realpath "$git_common_dir")
    set -l repo_root (dirname "$common_abs")
    set -l repo_parent (dirname "$repo_root")
    set -l repo_name (basename "$repo_root")

    set -l branch ""
    if test (count $argv) -gt 1
        echo "review: expected at most one branch argument (pass extra agent flags after '--')" >&2
        return 1
    else if test (count $argv) -eq 1
        set branch $argv[1]
    else
        if not type -q fzf
            echo "review: missing branch argument (install fzf for interactive picking)" >&2
            return 1
        end
        set -l branches (git -C "$repo_root" for-each-ref --sort=-committerdate --format='%(refname:short)' refs/heads refs/remotes/origin | string match -v 'origin/HEAD' | string match -v 'origin')
        if test (count $branches) -eq 0
            echo "review: no branches found" >&2
            return 1
        end
        set branch (printf '%s\n' $branches | fzf --prompt="review branch> ")
        if test $status -ne 0 -o -z "$branch"
            return 1
        end
    end

    # Determine base branch if not explicitly given
    set -l base ""
    if set -q _flag_base
        set base $_flag_base
    else
        set -l origin_head (git -C "$repo_root" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
        if test -n "$origin_head"
            set base (string replace -r '^origin/' '' -- "$origin_head")
        else if git -C "$repo_root" show-ref --verify --quiet refs/heads/main
            set base main
        else if git -C "$repo_root" show-ref --verify --quiet refs/heads/master
            set base master
        else
            set base main
        end
    end

    # Pick a diff ref for base that actually exists locally
    set -l base_ref $base
    if not git -C "$repo_root" rev-parse --verify --quiet "$base_ref^{commit}" >/dev/null
        if git -C "$repo_root" rev-parse --verify --quiet "origin/$base^{commit}" >/dev/null
            set base_ref "origin/$base"
        end
    end

    # Compute sanitized worktree directory path: ../<repo>-review-<branch>
    set -l display_branch (string replace -r '^origin/' '' -- "$branch")
    set -l safe_branch (string replace -a '/' '-' -- "$display_branch" | string replace -r -a '[^A-Za-z0-9._-]+' '-')
    set -l wt_dir "$repo_parent/$repo_name-review-$safe_branch"

    # Create worktree if it doesn't already exist
    if test -d "$wt_dir"
        echo "Reusing existing worktree at $wt_dir"
    else
        set -l created 0
        if git -C "$repo_root" show-ref --verify --quiet "refs/heads/$branch"
            set -l branch_pat "^branch refs/heads/"(string escape --style=regex -- "$branch")'$'
            set -l in_use (git -C "$repo_root" worktree list --porcelain | string match -r -- "$branch_pat")
            if test -n "$in_use"
                echo "Branch '$branch' is checked out in another worktree; creating detached review worktree at $wt_dir"
                git -C "$repo_root" worktree add --detach "$wt_dir" "$branch"; or return 1
            else
                git -C "$repo_root" worktree add "$wt_dir" "$branch"; or return 1
            end
            set created 1
        else if git -C "$repo_root" show-ref --verify --quiet "refs/remotes/$branch"
            git -C "$repo_root" worktree add --detach "$wt_dir" "$branch"; or return 1
            set created 1
        else if git -C "$repo_root" show-ref --verify --quiet "refs/remotes/origin/$branch"
            git -C "$repo_root" worktree add --detach "$wt_dir" "origin/$branch"; or return 1
            set created 1
        else
            echo "Branch '$branch' not found locally; fetching from origin..."
            if git -C "$repo_root" fetch origin "$branch" 2>/dev/null
                if git -C "$repo_root" show-ref --verify --quiet "refs/remotes/origin/$branch"
                    git -C "$repo_root" worktree add --detach "$wt_dir" "origin/$branch"; or return 1
                    set created 1
                else
                    git -C "$repo_root" worktree add --detach "$wt_dir" FETCH_HEAD; or return 1
                    set created 1
                end
            end
        end

        if test $created -eq 0
            echo "review: could not find branch '$branch' locally or on origin" >&2
            return 1
        end
    end

    # Build review prompt
    set -l review_prompt "Review the changes on branch '$display_branch' compared to '$base_ref'.

Start by inspecting `git log $base_ref..HEAD --oneline` and `git diff $base_ref...HEAD`.
Focus on correctness, bugs, edge cases, security/concurrency issues, and maintainability.
Group findings by severity with specific file paths and line references, and distinguish blocking issues from nits."

    if set -q _flag_prompt
        set review_prompt "$review_prompt

Additional review instructions:
$_flag_prompt"
    end

    # Launch in a new Rex tab when inside Rex (unless --no-rex)
    if not set -q _flag_no_rex; and set -q REX_BLOCK; and type -q rex
        set -l tab_label "review:$display_branch"
        rex window new "$tab_label" -c "$wt_dir" -- fish -l -c '_review_run $argv' -- "$agent" "$repo_root" "$wt_dir" 1 "$review_prompt" $agent_args
    else
        _review_run "$agent" "$repo_root" "$wt_dir" 0 "$review_prompt" $agent_args
    end
end

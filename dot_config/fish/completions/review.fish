# Completions for the review branch-worktree function
function __fish_review_branches
    git for-each-ref --sort=-committerdate --format='%(refname:short)' refs/heads refs/remotes/origin 2>/dev/null | string match -v 'origin/HEAD' | string match -v 'origin'
end

complete -c review -f
complete -c review -s h -l help -d 'Show help'
complete -c review -s a -l agent -r -a 'claude codex agy' -d 'Review agent to launch (required)'
complete -c review -s b -l base -r -a '(__fish_review_branches)' -d 'Base branch to diff against'
complete -c review -s p -l prompt -r -d 'Additional review instructions'
complete -c review -l no-rex -d 'Run in current terminal instead of a new Rex tab'
complete -c review -n 'not __fish_seen_argument -s h -l help' -a '(__fish_review_branches)' -d 'Branch to review'

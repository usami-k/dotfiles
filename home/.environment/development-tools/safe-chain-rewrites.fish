function __safe_chain_rewrite_only --argument-names castle file
    set -l removed
    set -l added
    set -l in_header true
    for line in (git -C "$castle" diff --no-color --no-ext-diff -U0 HEAD -- $file)
        if test $in_header = true
            switch $line
                case '@@ *'
                    set in_header false
                case 'diff --git *' 'index *' '--- *' '+++ *'
                case '*'
                    return 1
            end
            continue
        end
        if test (string sub --length 1 -- $line) = '\\'
            continue
        end
        switch $line
            case '@@ *'
            case '-*'
                set -a removed (string sub --start 2 -- $line)
            case '+*'
                set -l text (string sub --start 2 -- $line)
                test -n "$text"; and set -a added $text
            case '*'
                return 1
        end
    end

    test (count $removed) -gt 0; or return 1
    for line in $removed
        string match --quiet --regex '^source ~/\.safe-chain/scripts/init-(posix\.sh|fish\.fish)( |$)' -- $line
        or return 1
    end
    set -l expected (string replace -- 'source ~/.safe-chain/' "source $HOME/.safe-chain/" $removed | sort)
    test "$(printf '%s\n' $added | sort)" = "$(printf '%s\n' $expected)"
end

# Revert only the known rewrite by `safe-chain setup`: `~/.safe-chain` becomes an absolute path, plus blank lines.
function eupdate_restore_safe_chain_rewrites --argument-names castle
    set -l files home/.bashrc home/.zshrc home/.config/fish/config.fish
    if not test -e "$castle/.git"
        echo "safe-chain: skip shell config check: no git castle at $castle"
        return 0
    end
    set -l changed (git -C "$castle" diff --name-only HEAD -- $files)
    or return 1
    if test (count $changed) -eq 0
        echo 'safe-chain: shell config in dotfiles unchanged'
        return 0
    end

    set -l rewritten
    set -l unexpected
    for file in $changed
        if __safe_chain_rewrite_only "$castle" $file
            set -a rewritten $file
        else
            set -a unexpected $file
        end
    end
    if test (count $rewritten) -gt 0
        git -C "$castle" restore --source=HEAD --staged --worktree -- $rewritten
        or return 1
        printf 'safe-chain: restored setup rewrite in dotfiles: %s\n' (string join ' ' -- $rewritten)
    end
    if test (count $unexpected) -gt 0
        printf 'eupdate: safe-chain: left dotfiles changes other than the setup rewrite: %s\n' (string join ' ' -- $unexpected) >&2
    end
end

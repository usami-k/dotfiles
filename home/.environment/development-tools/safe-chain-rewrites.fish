function __safe_chain_rewrite_only --argument-names castle before file
    # Safe Chain setup removes the managed line, then appends it with an absolute path.
    command git -C "$castle" cat-file blob "$before:$file" | /usr/bin/perl -e '
        use strict;
        use warnings;
        local $/;
        my ($home, $path) = @ARGV;
        my $before = <STDIN> // "";
        open my $profile, "<:raw", $path or die "$path: $!";
        my $after = <$profile> // "";

        my @lines = split /\n/, $before, -1;
        my @managed = grep {
            /^source ~\/\.safe-chain\/scripts\/init-(?:posix\.sh|fish\.fish) # Safe-chain (?:bash|Zsh|Fish) initialization script$/
        } @lines;
        exit 1 unless @managed == 1;

        my $relative = $managed[0];
        (my $absolute = $relative) =~ s{^source ~/}{source $home/};
        my $expected = join "\n", grep { $_ ne $relative } @lines;
        $expected .= "\n" unless $expected =~ /\n\z/;
        $expected .= "$absolute\n";
        exit($after eq $expected ? 0 : 1);
    ' "$HOME" "$castle/$file"
    set -l result $pipestatus
    test "$result[1]" -eq 0; or return 2
    return "$result[2]"
end

function __safe_chain_restore_profiles --argument-names castle before
    set -l current (command git -C "$castle" rev-parse --verify HEAD)
    or return 1
    if test "$current" != "$before"
        echo 'safe-chain: skipping restore because the dotfiles checkout changed' >&2
        return 0
    end

    for file in $argv[3..]
        set -l changes (command git -C "$castle" status --porcelain=v1 --untracked-files=all -- "$file")
        or return 1
        test -n "$changes"; or continue
        set -l mode_changes (command git -C "$castle" diff --summary "$before" -- "$file")
        or return 1
        if test "$changes" != " M $file"; or test -n "$mode_changes"; or test -L "$castle/$file"
            printf 'safe-chain: leaving staged or structural changes in dotfiles: %s\n' "$file" >&2
            continue
        end

        __safe_chain_rewrite_only "$castle" "$before" "$file"
        switch $status
            case 0
                command git -C "$castle" restore --source="$before" --worktree -- "$file"
                or return 1
                printf 'safe-chain: restored setup rewrite in dotfiles: %s\n' "$file"
            case 1
                printf 'safe-chain: leaving unexpected shell config changes in dotfiles: %s\n' "$file" >&2
            case '*'
                return 1
        end
    end
end

function eupdate_install_safe_chain --argument-names castle installer
    set -l before
    set -l profiles
    if test -e "$castle/.git"
        set before (eupdate_run command git -C "$castle" rev-parse --verify HEAD)
    end
    if test -n "$before"
        for file in home/.bashrc home/.zshrc home/.config/fish/config.fish
            set -l target "$castle/$file"
            set -l startup "$HOME/"(string replace 'home/' '' -- "$file")
            test -L "$startup"; and test -f "$target"; and not test -L "$target"; or continue
            test "$(path resolve "$startup")" = "$(path resolve "$target")"; or continue

            set -l changes (eupdate_run command git -C "$castle" status --porcelain=v1 --untracked-files=all -- "$file")
            or continue
            if test -n "$changes"
                printf 'safe-chain: skipping restore for pre-existing changes: %s\n' "$file" >&2
                continue
            end

            command git -C "$castle" cat-file blob "$before:$file" | command cmp -s "$target" -
            set -l result $pipestatus
            if test "$result[1]" -eq 0; and test "$result[2]" -eq 0
                set -a profiles "$file"
            else
                printf 'safe-chain: skipping restore because profile differs from its tracked contents: %s\n' "$file" >&2
            end
        end
    end

    eupdate_run sh "$installer"
    if set -q profiles[1]
        eupdate_run __safe_chain_restore_profiles "$castle" "$before" $profiles
    end
end

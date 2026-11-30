#!/usr/bin/env fish

set -l helper (path resolve $argv[1])
source (path dirname "$helper")/../functions.fish; or exit
source "$helper"; or exit
set -g fixture (mktemp -d); or exit
set -g passed 0
function cleanup --on-event fish_exit
    command rm -rf -- "$fixture"
end

set -gx HOME "$fixture/home with spaces"
set -gx GIT_CONFIG_GLOBAL /dev/null
set -gx GIT_CONFIG_NOSYSTEM 1
set -g castle "$HOME/.homesick/repos/dotfiles"
set -g zsh_profile "$castle/home/.zshrc"
set -g relative_source 'source ~/.safe-chain/scripts/init-posix.sh # Safe-chain Zsh initialization script'
set -g absolute_source (string replace '~/' "$HOME/" -- "$relative_source")

function fail
    echo "FAIL: $argv" >&2
    cat "$fixture/output" >&2
    exit 1
end

function make_castle
    command rm -rf -- "$HOME"
    mkdir -p "$castle/home/.config/fish" "$HOME/.config/fish"; or exit 1
    printf '%s\n' 'source ~/.safe-chain/scripts/init-posix.sh # Safe-chain bash initialization script' >"$castle/home/.bashrc"
    printf '%s\n' "$relative_source" >"$zsh_profile"
    printf '%s\n' 'fish_add_path --path --move $HOME/.local/bin' '' '# safe-chain' 'source ~/.safe-chain/scripts/init-fish.fish # Safe-chain Fish initialization script' >"$castle/home/.config/fish/config.fish"
    ln -s "$castle/home/.bashrc" "$HOME/.bashrc"; or exit 1
    ln -s "$zsh_profile" "$HOME/.zshrc"; or exit 1
    ln -s "$castle/home/.config/fish/config.fish" "$HOME/.config/fish/config.fish"; or exit 1
    git -C "$castle" init --quiet; or exit 1
    git -C "$castle" add .; or exit 1
    commit_profiles init
end

function commit_profiles --argument-names message
    git -C "$castle" -c user.name=test -c user.email=test@example.invalid commit --quiet -am "$message"
    or exit 1
end

function setup_rewrite
    printf '\n%s\n' 'source '"$HOME"'/.safe-chain/scripts/init-posix.sh # Safe-chain bash initialization script' >"$HOME/.bashrc"
    printf '\n%s\n' "$absolute_source" >"$HOME/.zshrc"
    printf '%s\n' 'fish_add_path --path --move $HOME/.local/bin' '' '# safe-chain' 'source '"$HOME"'/.safe-chain/scripts/init-fish.fish # Safe-chain Fish initialization script' >"$HOME/.config/fish/config.fish"
end

function sh
    $argv
end

function run_install --argument-names installer expected_exit
    set -g eupdate_exit_code 0
    begin
        eupdate_install_safe_chain "$castle" "$installer"
    end >"$fixture/output" 2>&1
    test "$eupdate_exit_code" -eq "$expected_exit"; or fail "step exit code was $eupdate_exit_code"
    set -g passed (math $passed + 1)
end

function git_state
    git -C "$castle" status --porcelain=v1
end

make_castle
run_install setup_rewrite 0
test -z "$(git_state)"; or fail 'rewrite was not restored'
test (count (string match '*restored setup rewrite in dotfiles:*' <"$fixture/output")) -eq 3
or fail 'expected all three profiles to be reported as restored'

make_castle
run_install true 0
test -z "$(git_state)"; or fail 'no-op installer changed a profile'

function rewrite_with_another_edit
    setup_rewrite
    printf '%s\n' 'alias ll="ls -l"' >>"$HOME/.zshrc"
end

make_castle
run_install rewrite_with_another_edit 0
test "$(git_state)" = ' M home/.zshrc'; or fail 'mixed change was not preserved independently'
string match --quiet '*leaving unexpected shell config changes*' <"$fixture/output"
or fail 'missing unexpected change report'

function rewrite_with_changed_mode
    setup_rewrite
    chmod +x "$zsh_profile"
end

make_castle
run_install rewrite_with_changed_mode 0
test -x "$zsh_profile"; or fail 'file mode change was discarded'
test "$(git_state)" = ' M home/.zshrc'; or fail 'file mode case affected other profiles'

# Changing line order or an unrelated blank line is not the installer rewrite.
function rewrite_with_moved_blank
    setup_rewrite
    printf '%s\n' 'fish_add_path --path --move $HOME/.local/bin' '# safe-chain' '' 'source '"$HOME"'/.safe-chain/scripts/init-fish.fish # Safe-chain Fish initialization script' >"$HOME/.config/fish/config.fish"
end

make_castle
run_install rewrite_with_moved_blank 0
test "$(git_state)" = ' M home/.config/fish/config.fish'; or fail 'unrelated blank line moved'

# Setup moves the managed initialization line to the end, keeping other lines in order.
function rewrite_from_middle
    setup_rewrite
    printf '%s\n' '# before' '# after' "$absolute_source" >"$HOME/.zshrc"
end

make_castle
printf '%s\n' '# before' "$relative_source" '# after' >"$zsh_profile"
commit_profiles 'source in the middle'
run_install rewrite_from_middle 0
test -z "$(git_state)"; or fail 'known move to the end was not restored'

# Preserve a staged edit even when the installer result hides it from git diff HEAD.
make_castle
printf '%s\n' 'alias test_marker=true' >>"$zsh_profile"
git -C "$castle" add home/.zshrc; or exit 1
set -l staged_before (git -C "$castle" rev-parse :home/.zshrc)
run_install setup_rewrite 0
test (git -C "$castle" rev-parse :home/.zshrc) = "$staged_before"; or fail 'staged edit was discarded'
test "$(git_state)" = 'MM home/.zshrc'; or fail 'staged profile was restored'
string match --quiet '*skipping restore for pre-existing changes*' <"$fixture/output"
or fail 'missing pre-existing change report'

make_castle
setup_rewrite
run_install true 0
test (count (git_state)) -eq 3; or fail 'pre-existing absolute paths were restored'

function rewrite_after_new_stage
    printf '%s\n' '# staged during install' >>"$zsh_profile"
    git -C "$castle" add home/.zshrc; or exit 1
    setup_rewrite
end

make_castle
run_install rewrite_after_new_stage 0
test "$(git_state)" = 'MM home/.zshrc'; or fail 'stage during install was overwritten'
git -C "$castle" show :home/.zshrc | string match --quiet '# staged during install'
or fail 'stage during install was lost'

function rewrite_before_failure
    setup_rewrite
    return 7
end

make_castle
run_install rewrite_before_failure 1
test -z "$(git_state)"; or fail 'partial installer failure left known rewrites'
string match --quiet '*command failed (exit=7): sh rewrite_before_failure*' <"$fixture/output"
or fail 'installer failure was not reported'

make_castle
command rm -- "$HOME/.zshrc"
cp "$zsh_profile" "$HOME/.zshrc"; or exit 1
run_install setup_rewrite 0
test -z "$(git_state)"; or fail 'unlinked profile changed the castle'
string match --quiet "$absolute_source" <"$HOME/.zshrc"; or fail 'unmanaged home profile was restored'

command rm -rf -- "$castle"
run_install true 0

echo "safe-chain rewrite tests: $passed passed"

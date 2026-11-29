#!/usr/bin/env fish

source (path resolve $argv[1]); or exit
set -g fixture (mktemp -d); or exit
set -g passed 0
function cleanup --on-event fish_exit
    command rm -rf -- "$fixture"
end

set -gx HOME "$fixture/home"
set -gx GIT_CONFIG_GLOBAL /dev/null
set -gx GIT_CONFIG_NOSYSTEM 1
set -g castle "$HOME/.homesick/repos/dotfiles"

function fail
    echo "FAIL: $argv" >&2
    cat "$fixture/output" >&2
    exit 1
end

function make_castle
    command rm -rf -- "$castle"
    mkdir -p "$castle/home/.config/fish"
    printf '%s\n' 'source ~/.safe-chain/scripts/init-posix.sh # Safe-chain bash initialization script' >"$castle/home/.bashrc"
    printf '%s\n' 'source ~/.safe-chain/scripts/init-posix.sh # Safe-chain Zsh initialization script' >"$castle/home/.zshrc"
    printf '%s\n' 'fish_add_path --path --move $HOME/.local/bin' '' '# safe-chain' 'source ~/.safe-chain/scripts/init-fish.fish # Safe-chain Fish initialization script' >"$castle/home/.config/fish/config.fish"
    git -C "$castle" init --quiet
    git -C "$castle" add .
    git -C "$castle" -c user.name=test -c user.email=test@example.invalid commit --quiet -m init
end

function setup_rewrite
    for file in home/.bashrc home/.zshrc
        set -l body (string replace -- 'source ~/' "source $HOME/" <"$castle/$file")
        printf '%s\n' '' $body >"$castle/$file"
    end
    set -l fish_config "$castle/home/.config/fish/config.fish"
    set -l body (string replace -- 'source ~/' "source $HOME/" <$fish_config)
    printf '%s\n' $body >$fish_config
end

function run_restore
    eupdate_restore_safe_chain_rewrites "$castle" >"$fixture/output" 2>&1
    or fail "restore returned $status"
end

function dirty_files
    git -C "$castle" status --porcelain | string sub --start 4
end

# The known setup rewrite is reverted in every file.
make_castle
setup_rewrite
run_restore
test -z "$(dirty_files)"; or fail 'rewrite was not restored'
string match --quiet '*restored setup rewrite in dotfiles: home/.bashrc home/.config/fish/config.fish home/.zshrc*' <"$fixture/output"
or fail 'missing restore report'
set passed (math $passed + 1)

# A clean castle reports that nothing changed.
run_restore
string match --quiet '*shell config in dotfiles unchanged*' <"$fixture/output"; or fail 'missing unchanged report'
set passed (math $passed + 1)

# Any other edit keeps that file as is, while pure rewrites elsewhere are still reverted.
make_castle
setup_rewrite
echo 'alias ll="ls -l"' >>"$castle/home/.zshrc"
run_restore
test "$(dirty_files)" = home/.zshrc; or fail "unexpected dirty files: $(dirty_files)"
string match --quiet '*left dotfiles changes other than the setup rewrite: home/.zshrc*' <"$fixture/output"
or fail 'missing warning'
set passed (math $passed + 1)

# An edit of the safe-chain line itself is not the known rewrite.
make_castle
string replace -- 'source ~/' 'source /opt/' <"$castle/home/.bashrc" >"$castle/home/.bashrc.new"
command mv -- "$castle/home/.bashrc.new" "$castle/home/.bashrc"
run_restore
test "$(dirty_files)" = home/.bashrc; or fail 'foreign absolute path was restored'
set passed (math $passed + 1)

# Removing a blank line is a user edit, not part of the rewrite.
make_castle
setup_rewrite
set -l fish_config "$castle/home/.config/fish/config.fish"
string match --invert --regex '^$' <$fish_config >"$fish_config.new"
command mv -- "$fish_config.new" $fish_config
run_restore
test "$(dirty_files)" = home/.config/fish/config.fish; or fail 'blank line removal was restored'
set passed (math $passed + 1)

# A rewrite that drops the final newline is still the known rewrite.
make_castle
printf '%s' "source $HOME/.safe-chain/scripts/init-posix.sh # Safe-chain bash initialization script" >"$castle/home/.bashrc"
run_restore
test -z "$(dirty_files)"; or fail 'rewrite without final newline was not restored'
set passed (math $passed + 1)

# A staged rewrite is also reverted in the index.
make_castle
setup_rewrite
git -C "$castle" add home/.bashrc
run_restore
test -z "$(dirty_files)"; or fail 'staged rewrite was not restored'
set passed (math $passed + 1)

# Machines without the castle are skipped.
command rm -rf -- "$castle"
run_restore
string match --quiet '*skip shell config check*' <"$fixture/output"; or fail 'missing skip report'
set passed (math $passed + 1)

echo "safe-chain rewrite tests: $passed passed"

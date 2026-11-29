#!/usr/bin/env fish

source (dirname (status filename))/../functions.fish; or exit
source (path dirname (path resolve (status filename)))/safe-chain-rewrites.fish; or exit

if type --query gh
    eupdate_run gh extension upgrade --all
else
    echo 'Skip gh'
end

if type --query cargo-install-update
    eupdate_run cargo install-update --all
else
    echo 'Skip cargo-install-update'
end

if type --query ghcup
    set -l ghcup_failed 0
    for tool in ghc cabal hls stack
        eupdate_run ghcup install $tool --set
        or set ghcup_failed 1
    end
    if test $ghcup_failed -eq 0
        eupdate_run ghcup gc --unset --tmpdirs
    else
        echo 'Skip ghcup gc: an installation failed'
    end
else
    echo 'Skip ghcup'
end

# Download must succeed before executing the installer.
set -g installer (mktemp)
or begin
    echo 'eupdate: could not create safe-chain installer file' >&2
    exit 1
end
function cleanup_installer --on-event fish_exit
    command rm -f -- "$installer"
    exit $argv[1]
end
eupdate_run curl -fsSL -o "$installer" https://github.com/AikidoSec/safe-chain/releases/latest/download/install-safe-chain.sh
and eupdate_run sh "$installer"
eupdate_run eupdate_restore_safe_chain_rewrites "$HOME/.homesick/repos/dotfiles"
eupdate_run command rm -f -- "$installer"
if type --query --no-function npm
    eupdate_run npm safe-chain-verify
end
if type --query --no-function uv
    eupdate_run uv safe-chain-verify
end

exit $eupdate_exit_code

# fish greeting
function fish_greeting
    fish --version
end

# homebrew
_evalcache /opt/homebrew/bin/brew shellenv fish

# color theme
fish_config theme choose 'Tomorrow Night Bright'

# vivid : set ls colors
set --global --export LS_COLORS (vivid generate one-dark)

# ls : use lsd command
abbr --add ls lsd

# cp : show files
alias cp 'cp -v'

# mv : show files
alias mv 'mv -v'

# rm : prompt once before removing, show files
alias rm 'rm -Iv'

# diff : unified format, colorize
alias diff 'diff --color -u'

# less : quit if one screen, colorize, chop long lines, no clearing screen
set --global --export LESS FRSX

# fzf : exact match, custom layout
set --global --export FZF_DEFAULT_OPTS '--exact --reverse --height=10'

# EDITOR : CotEditor
set --global --export EDITOR 'cot --wait'

# ghcup (haskell)
fish_add_path --path --move $HOME/.ghcup/bin

# cargo (rust)
fish_add_path --path --move $HOME/.cargo/bin

# java
set --local android_studio_jdk "/Applications/Android Studio.app/Contents/jbr/Contents/Home"
if test -d $android_studio_jdk
    set --global --export JAVA_HOME $android_studio_jdk
    fish_add_path --path --move "$JAVA_HOME/bin"
end

# android
set --global --export ANDROID_HOME $HOME/Library/Android/sdk
fish_add_path --path --move $ANDROID_HOME/platform-tools

# swiftly (swift)
source $HOME/.swiftly/env.fish
fish_add_path --path --move $SWIFTLY_BIN_DIR

# local
fish_add_path --path --move $HOME/.local/bin

# starship
starship init fish | source

# safe-chain
source ~/.safe-chain/scripts/init-fish.fish # Safe-chain Fish initialization script

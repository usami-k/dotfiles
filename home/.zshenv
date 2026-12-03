export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export ANDROID_HOME=$HOME/Library/Android/sdk
export PATH=$JAVA_HOME/bin:$HOME/.local/bin:$HOME/.cargo/bin:/opt/homebrew/bin:$ANDROID_HOME/platform-tools:$PATH
typeset -gU path

# .zshenv so mise [env] (e.g. per-dir GH_TOKEN) applies to non-interactive zsh -c too
eval "$(mise activate zsh)"

# Shared fish setup. ./install links this file into ~/.config/fish/conf.d/,
# which fish loads by itself. ~/.config/fish/config.fish is left as a plain
# per-machine file, so installers that append lines to it (gcloud, rustup and
# the like) change that file and not this repo.

# Remove fish help message on every new session
set fish_greeting

# Load aliases
source ~/.config/fish/aliases.fish

# Load environment variables for tools
source ~/.config/fish/env.fish

# ASDF configuration code
if test -z $ASDF_DATA_DIR
    set _asdf_shims "$HOME/.asdf/shims"
else
    set _asdf_shims "$ASDF_DATA_DIR/shims"
end

# Always move the shims to the front. A nested shell (every tmux pane) inherits
# a PATH that already has them, and conf.d/00-homebrew.fish has just moved
# Homebrew ahead of them again.
set -gx PATH $_asdf_shims (string match -v -- $_asdf_shims $PATH)
set --erase _asdf_shims

# PATH. Homebrew's own paths are not listed here: ./install generates
# conf.d/00-homebrew.fish from `brew shellenv`, which knows where Homebrew
# lives on each machine and loads before this file.
fish_add_path $HOME/.cargo/bin
fish_add_path $HOME/.local/bin
# Homebrew's rustup is keg-only: cargo, rustc and rustup live here
set -q HOMEBREW_PREFIX; and fish_add_path $HOMEBREW_PREFIX/opt/rustup/bin

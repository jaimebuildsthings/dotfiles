# Environment variables for tools. Loaded by dotfiles.fish.

# Ollama. Read by `ollama serve`, which is started by hand. Models are stored in
# ~/.ollama, outside this repo.
# Listen on this machine only
set -gx OLLAMA_HOST 127.0.0.1:11434
# No cloud models or web search
set -gx OLLAMA_NO_CLOUD 1
# Default context window, in tokens (64K)
set -gx OLLAMA_CONTEXT_LENGTH 64000

# Ask command-line tools not to send usage data (not every tool respects it)
set -gx DO_NOT_TRACK 1

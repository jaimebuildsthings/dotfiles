# Environment variables for tools. Loaded by dotfiles.fish.

# Ollama. Read by `ollama serve`, which is started by hand.
# Where models are stored
set -gx OLLAMA_MODELS $HOME/Models/ollama
# Listen on this machine only
set -gx OLLAMA_HOST 127.0.0.1:11434
# No cloud models or web search
set -gx OLLAMA_NO_CLOUD 1
# Default context window, in tokens (64K)
set -gx OLLAMA_CONTEXT_LENGTH 64000
# Store the context at 8 bits instead of 16: about half the memory, with a very
# small quality loss
set -gx OLLAMA_KV_CACHE_TYPE q8_0

# llama.cpp. Where `-hf` downloads are stored
set -gx LLAMA_CACHE $HOME/Models/llama.cpp
# Same folder for other Hugging Face tools (`hf download`), so files are shared
set -gx HF_HUB_CACHE $HOME/Models/llama.cpp

# Ask command-line tools not to send usage data (not every tool respects it)
set -gx DO_NOT_TRACK 1


# XDG Variables
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

# Paths
export CARGO_HOME="${HOME}/.local/share/cargo"
export DOOMDIR="${HOME}/.config/doom"
export DOTNET_CLI_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/dotnet"
export GTK2_RC_FILES="${XDG_CONFIG_HOME}/gtk-2.0/gtkrc"
export GUILE_HISTORY="${XDG_DATA_HOME}/guile/history"
export NPM_CONFIG_CACHE="${XDG_CACHE_HOME}/npm"
export NPM_CONFIG_INIT_MODULE="${XDG_CONFIG_HOME}/npm/config/npm-init.js"
export NPM_CONFIG_TMP="${XDG_RUNTIME_DIR}/npm"
export PARALLEL_HOME="${XDG_CONFIG_HOME/}parallel"
export PLAN9="${HOME}/.local/src/plan9"
export WINEPREFIX="${XDG_DATA_HOME}/wine"

export EDITOR="nvim"

## Guix
export GUIX_LOCPATH="${HOME}/.guix-profile/lib/locale"
export SSL_CERT_DIR="${HOME/.guix-profile/etc/ssl/certs:-$SSL_CERT_DIR}"
export SSL_CERT_FILE="${HOME}/.guix-profile/etc/ssl/certs/ca-certificates.crt"
export GIT_SSL_CAINFO="${SSL_CERT_FILE}"


fpath=(~/.local/share/zsh/completions $fpath)

# Created by Zap installer
[ -f "${XDG_DATA_HOME:-$HOME/.local/share}/zap/zap.zsh" ] && source "${XDG_DATA_HOME:-$HOME/.local/share}/zap/zap.zsh"
plug "zsh-users/zsh-autosuggestions"
plug "zap-zsh/supercharge"
plug "zap-zsh/zap-prompt"
plug "hlissner/zsh-autopair"
plug "MAHcodes/distro-prompt"
plug "sdiebolt/zsh-ssh-agent"
plug "wintermi/zsh-rust"
plug "wintermi/zsh-lsd"
plug "MichaelAquilina/zsh-you-should-use"
#plug "zsh-users/zsh-syntax-highlighting"
plug "zdharma-continuum/fast-syntax-highlighting"
plug "zsh-users/zsh-history-substring-search"
plug "zsh-users/zsh-completions"
plug "atoftegaard-git/zsh-omz-autocomplete"
plug "3v1n0/zsh-bash-completions-fallback"
plug "chivalryq/git-alias"
plug "embeddedpenguin/sanekeybinds"
plug "wintermi/zsh-oh-my-posh"
#plug "romkatv/zsh-prompt-benchmark"
plug "Aloxaf/fzf-tab"
#plug "xPMo/zsh-ls-colors"


# PATH Fuckery

typeset -U path PATH

export PYPY_PATH="$HOME/.local/share/pypy3.12/bin"
export PATH="$PATH:$PYPY_PATH"

export PATH="$HOME/.doom-emacs/bin:$PATH"

export PATH="$HOME/.local/share/dart-sass:$PATH"

export PATH="$PATH:$CARGO_HOME/bin"

export PATH="$PATH:$PLAN9/bin"

export PATH="$PATH:/usr/sbin:/sbin"

export PATH="${XDG_CONFIG_HOME}/guix/current/bin:${PATH}"

bindkey '^[[A' history-substring-search-up
bindkey '^[OA' history-substring-search-up
bindkey '^[[B' history-substring-search-down
bindkey '^[OB' history-substring-search-down

# Smarter completion initialisation:
# Once a day instead of every time zsh loads
autoload -Uz compinit
#if [ "$(date +'%j')" != "$(stat -f '%Sm' -t '%j' ~/.zcompdump 2>/dev/null)" ]; then
#    compinit
#else
#    compinit -C
#fi

local dump="${ZDOTDIR:-$HOME}/.zcompdump"
if [[ -f "$dump" && "$(date +'%j')" == "$(date -r "$dump" +'%j')" ]]; then
  compinit -C -d "$dump"
else
  compinit -d "$dump"
fi


ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE="20"
ZSH_AUTOSUGGEST_USE_ASYNC=1

# fzf-tab config
# disable sort when completing `git checkout`
zstyle ':completion:*:git-checkout:*' sort false
# set descriptions format to enable group support
# NOTE: don't use escape sequences (like '%F{red}%d%f') here, fzf-tab will ignore them
zstyle ':completion:*:descriptions' format '[%d]'
# set list-colors to enable filename colorizing
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
# force zsh not to show completion menu, which allows fzf-tab to capture the unambiguous prefix
zstyle ':completion:*' menu no
# preview directory's content with eza when completing cd
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -1 --color=always $realpath'
# custom fzf flags
# NOTE: fzf-tab does not follow FZF_DEFAULT_OPTS by default
zstyle ':fzf-tab:*' fzf-flags --color=fg:1,fg+:2 --bind=tab:accept
# To make fzf-tab follow FZF_DEFAULT_OPTS.
# NOTE: This may lead to unexpected behavior since some flags break this plugin. See Aloxaf/fzf-tab#455.
zstyle ':fzf-tab:*' use-fzf-default-opts yes
# switch group using `<` and `>`
zstyle ':fzf-tab:*' switch-group '<' '>'

# Aliases
alias wget="wget --hsts-file=$XDG_DATA_HOME/wget-hsts"

# Keep 100000 commands in memory
HISTSIZE=100000

# Save 100000 commands to disk
SAVEHIST=100000

# History file
HISTFILE=~/.zsh_history

# Append history instead of overwriting
setopt APPEND_HISTORY

# Share history between sessions
setopt SHARE_HISTORY


history() {
    if (( $# == 0 )); then
        builtin history 1
    else
        builtin history "$@"
    fi
}

export SSH_AUTH_SOCK="$HOME/.var/app/com.bitwarden.desktop/data/.bitwarden-ssh-agent.sock"


# Guix
#GUIX_PROFILE="/home/antoine/.config/guix/current"
#. "$GUIX_PROFILE/etc/profile"
#export GUIX_LOCPATH="$HOME/.guix-profile/lib/locale"



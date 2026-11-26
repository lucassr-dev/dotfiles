# ═══════════════════════════════════════════════════════════
# PATH (antes do prompt e dos tools: starship, mise e fzf podem morar aqui)
# ═══════════════════════════════════════════════════════════
export PATH="$HOME/.fzf/bin:$HOME/.local/share/mise/shims:$HOME/.local/bin:$HOME/bin:$PATH"

# ═══════════════════════════════════════════════════════════
# Plugins (antidote) e completions
# A lista fica em ~/.zsh_plugins.txt (o instalador gera a partir do menu).
# O antidote transforma a lista num .zsh estático, refeito só quando o .txt
# muda; os plugins pesados vêm com kind:defer e carregam depois do prompt.
# ═══════════════════════════════════════════════════════════
_zsh_plugins="$HOME/.zsh_plugins"
if [[ -f "${_zsh_plugins}.txt" ]]; then
  if [[ ! "${_zsh_plugins}.zsh" -nt "${_zsh_plugins}.txt" && -f "$HOME/.antidote/antidote.zsh" ]]; then
    (source "$HOME/.antidote/antidote.zsh" && antidote bundle <"${_zsh_plugins}.txt" >|"${_zsh_plugins}.zsh")
  fi
  [[ -f "${_zsh_plugins}.zsh" ]] && source "${_zsh_plugins}.zsh"
fi
unset _zsh_plugins

# Depois dos plugins (zsh-completions entra no fpath) e antes do fzf-tab, que
# vem adiado. O dump fica no cache para não sujar o $HOME.
mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
autoload -Uz compinit && compinit -d "${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompdump"

# evalcache guarda a saída dos `x init zsh` em disco. Depois de atualizar uma
# dessas ferramentas, rode _evalcache_clear. Sem o plugin, vira eval comum.
(( $+functions[_evalcache] )) || _evalcache() { eval "$("$@")"; }

# ═══════════════════════════════════════════════════════════
# Prompt: DEV_PROMPT_ZSH=starship (padrão) | p10k
# ═══════════════════════════════════════════════════════════
_p10k_dir="${XDG_DATA_HOME:-$HOME/.local/share}/powerlevel10k"
_dev_prompt_target="${DEV_PROMPT_ZSH:-${DEV_PROMPT_PROVIDER:-starship}}"
case "${_dev_prompt_target:l}" in
  p10k|powerlevel10k|oh-my-zsh) _dev_prompt_target=p10k ;;
  starship) ;;
  *)
    [[ -o interactive ]] && echo "⚠️  DEV_PROMPT_ZSH='$_dev_prompt_target' desconhecido. Usando Starship."
    _dev_prompt_target=starship
    ;;
esac
if [[ "$_dev_prompt_target" == starship ]] && ! command -v starship >/dev/null 2>&1; then
  [[ -o interactive ]] && echo "⚠️  Starship não encontrado; tentando Powerlevel10k."
  _dev_prompt_target=p10k
fi
if [[ "$_dev_prompt_target" == p10k && -f "$_p10k_dir/powerlevel10k.zsh-theme" ]]; then
  source "$_p10k_dir/powerlevel10k.zsh-theme"
  [[ -f "$HOME/.p10k.zsh" ]] && source "$HOME/.p10k.zsh"
elif command -v starship >/dev/null 2>&1; then
  _evalcache starship init zsh
fi
unset _p10k_dir _dev_prompt_target

# ═══════════════════════════════════════════════════════════
# Aliases
# ═══════════════════════════════════════════════════════════
alias ll='eza -la --icons --git'
alias ls='eza --icons'
if command -v bat >/dev/null 2>&1; then
  alias cat='bat'
elif command -v batcat >/dev/null 2>&1; then
  alias cat='batcat'
fi
alias vim='nvim'
alias g='git'
alias gs='git status'
alias ga='git add'
alias gc='git commit'
alias gp='git push'
alias gl='git log --oneline --graph --all'

# ═══════════════════════════════════════════════════════════
# Environment Variables
# ═══════════════════════════════════════════════════════════
export EDITOR=nvim
export VISUAL=nvim
[[ -f "$HOME/.ripgreprc" ]] && export RIPGREP_CONFIG_PATH="$HOME/.ripgreprc"

# ═══════════════════════════════════════════════════════════
# Tools
# ═══════════════════════════════════════════════════════════

# Zoxide (smart cd)
if command -v zoxide >/dev/null 2>&1; then
  _evalcache zoxide init zsh
  alias cd='z'
fi

# FZF
if command -v fzf >/dev/null 2>&1; then
  # fzf 0.48+ usa --zsh, versões antigas usam scripts separados.
  # Uma chamada só: testar e depois gerar rodava o fzf duas vezes por shell.
  _fzf_init="$(fzf --zsh 2>/dev/null)"
  if [[ -n "$_fzf_init" ]]; then
    eval "$_fzf_init"
  else
    # Fallback para versões antigas do fzf
    [[ -f /usr/share/doc/fzf/examples/key-bindings.zsh ]] && source /usr/share/doc/fzf/examples/key-bindings.zsh
    [[ -f /usr/share/doc/fzf/examples/completion.zsh ]] && source /usr/share/doc/fzf/examples/completion.zsh
    [[ -f /usr/share/fzf/key-bindings.zsh ]] && source /usr/share/fzf/key-bindings.zsh
    [[ -f /usr/share/fzf/completion.zsh ]] && source /usr/share/fzf/completion.zsh
    [[ -f ~/.fzf.zsh ]] && source ~/.fzf.zsh
  fi

  if command -v fd >/dev/null 2>&1; then
    export FZF_DEFAULT_COMMAND="fd --hidden --strip-cwd-prefix --exclude .git"
    export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
    export FZF_ALT_C_COMMAND="fd --type=d --hidden --strip-cwd-prefix --exclude .git"
  elif command -v fdfind >/dev/null 2>&1; then
    export FZF_DEFAULT_COMMAND="fdfind --hidden --strip-cwd-prefix --exclude .git"
    export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
    export FZF_ALT_C_COMMAND="fdfind --type=d --hidden --strip-cwd-prefix --exclude .git"
  fi
  unset _fzf_init
fi

# Mise (runtime manager) - gerencia Node.js, Python, Rust, etc
if command -v mise >/dev/null 2>&1; then
  _evalcache mise activate zsh
fi

# direnv (env por diretório)
if command -v direnv >/dev/null 2>&1; then
  _evalcache direnv hook zsh
fi

# Completion do uv (o instalador gravava no diretório do Oh My Zsh)
if command -v uv >/dev/null 2>&1; then
  _evalcache uv generate-shell-completion zsh
fi

# ═══════════════════════════════════════════════════════════
# Functions
# ═══════════════════════════════════════════════════════════

# Criar diretório e entrar nele
mkcd() {
  mkdir -p "$1" && cd "$1"
}

# Extrair qualquer arquivo compactado
extract() {
  if [ -f "$1" ]; then
    case "$1" in
      *.tar.bz2)   tar xjf "$1"   ;;
      *.tar.gz)    tar xzf "$1"   ;;
      *.bz2)       bunzip2 "$1"   ;;
      *.rar)       unrar x "$1"   ;;
      *.gz)        gunzip "$1"    ;;
      *.tar)       tar xf "$1"    ;;
      *.tbz2)      tar xjf "$1"   ;;
      *.tgz)       tar xzf "$1"   ;;
      *.zip)       unzip "$1"     ;;
      *.Z)         uncompress "$1";;
      *.7z)        7z x "$1"      ;;
      *)           echo "Formato desconhecido: '$1'" ;;
    esac
  else
    echo "'$1' não é um arquivo válido"
  fi
}

# Git commit com mensagem rápida
gcom() {
  git add .
  git commit -m "$*"
}

# ═══════════════════════════════════════════════════════════
# History
# ═══════════════════════════════════════════════════════════
HISTSIZE=10000
SAVEHIST=10000
HISTFILE=~/.zsh_history
setopt SHARE_HISTORY
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_SPACE

# ═══════════════════════════════════════════════════════════
# Completion (o compinit roda lá em cima, logo depois dos plugins)
# ═══════════════════════════════════════════════════════════
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'

[[ -f "$HOME/.atuin/bin/env" ]] && . "$HOME/.atuin/bin/env"

# Configuração local/de trabalho, fora do repositório público
[[ -f "$HOME/.config/zsh/work.zsh" ]] && source "$HOME/.config/zsh/work.zsh"
[[ -f "$HOME/.zshrc.local" ]] && source "$HOME/.zshrc.local"

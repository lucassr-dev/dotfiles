#!/usr/bin/env bash
# shellcheck disable=SC2034

CHECKPOINT_FILE="$HOME/.dotfiles-checkpoint"
CHECKPOINT_STAGE=""
RESUME_MODE=0

# SHA do commit do repo no momento do save/load -- mais confiavel que
# SCRIPT_VERSION (que fica travado em "1.0.0", nunca foi bumpado). Usado pra
# avisar quando um checkpoint antigo pode nao conhecer perguntas/COPY_* novos
# que um `git pull` trouxe entre uma tentativa de instalacao e outra.
_current_repo_sha() {
  local dir="${SCRIPT_DIR:-.}"
  if command -v git >/dev/null 2>&1 && git -C "$dir" rev-parse HEAD >/dev/null 2>&1; then
    git -C "$dir" rev-parse HEAD
  else
    echo "no-git:${SCRIPT_VERSION:-unknown}"
  fi
}

# Alias de compatibilidade — a implementacao real e _state_file_is_secure
# em lib/state.sh (sourced antes deste arquivo no install.sh). Mantido
# para quem ainda chamar pelo nome antigo.
_checkpoint_file_is_secure() {
  _state_file_is_secure "$@"
}

checkpoint_save() {
  local stage="$1"
  CHECKPOINT_STAGE="$stage"

  # Simulacao nao grava checkpoint: o arquivo mora em $HOME e sobrevive a
  # execucao, entao um DRY_RUN deixaria o instalador convencido de que ha uma
  # instalacao pela metade para retomar.
  if is_truthy "${DRY_RUN:-0}"; then
    return 0
  fi

  # Sincronizar globals atuais para state antes de salvar
  if declare -F _sync_globals_to_state >/dev/null 2>&1; then
    _sync_globals_to_state
  fi

  # umask no subshell: o arquivo já nasce 600, sem janela em que outro
  # usuário poderia lê-lo antes do chmod.
  (umask 077; : > "$CHECKPOINT_FILE")
  {
    echo "# Dotfiles Checkpoint - $(date)"
    echo "CHECKPOINT_STAGE=\"$stage\""
    printf 'CHECKPOINT_REPO_SHA=%q\n' "$(_current_repo_sha)"

    # Salvar state centralizado
    if declare -F _state_sorted_keys >/dev/null 2>&1; then
      local key
      for key in $(_state_sorted_keys); do
        printf 'state_set %q %q\n' "$key" "${DOTFILES_STATE[$key]}"
      done
    fi

    # Escolhas do usuário. declare -p serializa escalares e arrays com o
    # quoting exato: a versão anterior gravava "X=(${arr[*]})", que partia
    # caminhos com espaço em vários itens e, como o arquivo é carregado com
    # source, executaria um $(...) presente num caminho. -g porque o load
    # roda dentro de uma função e declare sem -g criaria variáveis locais.
    local var
    for var in $(_checkpoint_persisted_vars); do
      declare -p "$var" 2>/dev/null | sed -E 's/^declare -([a-zA-Z-]+) /declare -g\1 /; s/^declare -g- /declare -g /'
    done
  } > "$CHECKPOINT_FILE"

  chmod 600 "$CHECKPOINT_FILE" 2>/dev/null || true
}

# Lista fixa das escolhas que não seguem prefixo + toda COPY_* e SELECTED_*
# definida: a lista manual anterior esquecia flags novas (COPY_CLAUDE_CONFIG,
# SELECTED_OMZ_PLUGINS...) e o resume as perdia sem aviso.
_checkpoint_persisted_vars() {
  local fixas=(
    INSTALL_ZSH INSTALL_FISH INSTALL_NUSHELL INSTALL_ZSH_PLUGINS INSTALL_STARSHIP
    INSTALL_OH_MY_POSH INSTALL_POWERLEVEL10K INSTALL_BASE_DEPS GIT_CONFIGURE
    GIT_PERSONAL_NAME GIT_PERSONAL_EMAIL GIT_PERSONAL_USER GIT_PERSONAL_SSH_KEY
    GIT_WORK_NAME GIT_WORK_EMAIL GIT_WORK_USER GIT_WORK_SSH_KEY
    GIT_PERSONAL_DIRS GIT_WORK_DIRS DF_GIT_EDITOR DF_GIT_PAGER DF_GIT_SIGN
    ETAPAS_CONCLUIDAS
  )
  printf '%s\n' "${fixas[@]}"
  compgen -v COPY_ || true
  compgen -v SELECTED_ || true
}

checkpoint_load() {
  if [[ -f "$CHECKPOINT_FILE" ]]; then
    if ! _checkpoint_file_is_secure "$CHECKPOINT_FILE"; then
      echo "⚠️ Checkpoint inseguro detectado em $CHECKPOINT_FILE (owner/permissões inválidos)." >&2
      return 1
    fi

    # shellcheck source=/dev/null
    source "$CHECKPOINT_FILE"

    # Aviso de checkpoint potencialmente obsoleto -- nao bloqueia (pode ser so
    # um commit de doc/typo entre uma tentativa e outra), so avisa. Achado de
    # auditoria: resume pulava a ETAPA 1 (perguntas) incondicionalmente, entao
    # `git pull` trazendo `ask_*`/`COPY_*` novos era aplicado silenciosamente
    # com o estado antigo, sem o usuario nunca ver as opcoes novas.
    local _current_sha=""
    _current_sha="$(_current_repo_sha)"
    if [[ -n "${CHECKPOINT_REPO_SHA:-}" ]] && [[ -n "$_current_sha" ]] && [[ "$CHECKPOINT_REPO_SHA" != "$_current_sha" ]]; then
      echo "⚠️  Checkpoint foi salvo numa versão diferente do dotfiles (${CHECKPOINT_REPO_SHA:0:12} → ${_current_sha:0:12})." >&2
      echo "   Pode faltar perguntas/opções novas trazidas por 'git pull'. Se quiser recomeçar do zero:" >&2
      echo "   rm \"$CHECKPOINT_FILE\"" >&2
    fi

    # Sincronizar state carregado para globals
    if declare -F _sync_state_to_globals >/dev/null 2>&1; then
      _sync_state_to_globals
    fi
    return 0
  fi
  return 1
}

checkpoint_clear() {
  [[ -f "$CHECKPOINT_FILE" ]] && rm -f "$CHECKPOINT_FILE"
}

checkpoint_exists() {
  [[ -f "$CHECKPOINT_FILE" ]]
}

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
  CHECKPOINT_REPO_SHA=$(_current_repo_sha)
  CHECKPOINT_ONLY="${ETAPAS_ONLY:-}"
  CHECKPOINT_SKIP="${ETAPAS_SKIP:-}"
  SYNC_EXPORT_FINISHED="${SYNC_EXPORT_FINISHED:-0}"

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

  local temporary
  temporary=$(mktemp "${CHECKPOINT_FILE}.XXXXXX") || return 1
  {
    printf '%s\n' 'dotfiles-checkpoint|1'
    local var declaration key element
    for var in $(_checkpoint_persisted_vars); do
      declaration=$(declare -p "$var" 2>/dev/null) || continue
      if [[ "$declaration" == 'declare -a '* ]]; then
        printf 'array|%s|\n' "$var"
        local -n saved_values="$var"
        for element in "${saved_values[@]}"; do
          _checkpoint_record item "$var" "$element"
        done
      else
        _checkpoint_record scalar "$var" "${!var}"
      fi
    done
    if declare -F _state_sorted_keys >/dev/null 2>&1; then
      for key in $(_state_sorted_keys); do
        _checkpoint_record state "$key" "${DOTFILES_STATE[$key]}"
      done
    fi
    printf '%s\n' 'end||'
  } > "$temporary"
  if [[ $? -ne 0 ]] || ! mv -f "$temporary" "$CHECKPOINT_FILE"; then
    rm -f "$temporary"
    err "Não foi possível salvar o checkpoint."
    return 1
  fi
}

# Lista fixa das escolhas que não seguem prefixo + toda COPY_* e SELECTED_*
# definida: a lista manual anterior esquecia flags novas (COPY_CLAUDE_CONFIG,
# SELECTED_OMZ_PLUGINS...) e o resume as perdia sem aviso.
_checkpoint_fixed_vars() {
  printf '%s\n' \
    INSTALL_ZSH INSTALL_FISH INSTALL_NUSHELL INSTALL_ZSH_PLUGINS INSTALL_STARSHIP \
    INSTALL_OH_MY_POSH INSTALL_POWERLEVEL10K INSTALL_BASE_DEPS GIT_CONFIGURE \
    GIT_PERSONAL_NAME GIT_PERSONAL_EMAIL GIT_PERSONAL_USER GIT_PERSONAL_SSH_KEY \
    GIT_WORK_NAME GIT_WORK_EMAIL GIT_WORK_USER GIT_WORK_SSH_KEY \
    GIT_PERSONAL_DIRS GIT_WORK_DIRS DF_GIT_EDITOR DF_GIT_PAGER DF_GIT_SIGN \
    ETAPAS_CONCLUIDAS CHECKPOINT_STAGE CHECKPOINT_REPO_SHA CHECKPOINT_ONLY \
    CHECKPOINT_SKIP SYNC_EXPORT_FINISHED TARGET_OS LINUX_PKG_MANAGER MODE
}

_checkpoint_persisted_vars() {
  _checkpoint_fixed_vars
  compgen -v COPY_ || true
  compgen -v SELECTED_ || true
}

_checkpoint_record() {
  local value="$3"
  value=${value//%/%25}
  value=${value//|/%7C}
  value=${value//$'\n'/%0A}
  value=${value//$'\r'/%0D}
  printf '%s|%s|%s\n' "$1" "$2" "$value"
}

_checkpoint_read_data() {
  local header kind name value index complete=0 var
  local -a kinds=() names=() values=()
  local -A allowed=() types=()
  while IFS= read -r var; do allowed["$var"]=1; done < <(_checkpoint_fixed_vars)
  IFS= read -r header || return 1
  [[ "$header" == 'dotfiles-checkpoint|1' ]] || return 1
  while IFS='|' read -r kind name value; do
    [[ "$complete" -eq 0 ]] || return 1
    if [[ "$kind" == end && -z "$name$value" ]]; then
      complete=1
      continue
    fi
    if [[ "$kind" == state ]]; then
      [[ "$name" =~ ^[a-zA-Z0-9_.-]+$ ]] || return 1
    else
      [[ "$name" =~ ^[A-Z][A-Z0-9_]+$ ]] || return 1
      [[ "${allowed[$name]:-}" == 1 || "$name" == COPY_* || "$name" == SELECTED_* ]] || return 1
      case "$kind" in
        array|scalar)
          [[ -z "${types[$name]:-}" ]] || return 1
          types["$name"]="$kind"
          ;;
        item) [[ "${types[$name]:-}" == array ]] || return 1 ;;
        *) return 1 ;;
      esac
    fi
    value=${value//%0D/$'\r'}
    value=${value//%0A/$'\n'}
    value=${value//%7C/|}
    value=${value//%25/%}
    case "$name" in
      INSTALL_*|COPY_*|GIT_CONFIGURE|SYNC_EXPORT_FINISHED|DF_GIT_SIGN)
        [[ "$kind" == scalar && "$value" =~ ^[01]$ ]] || return 1
        ;;
      MODE)
        [[ "$kind" == scalar && "$value" =~ ^(install|sync)$ ]] || return 1
        ;;
    esac
    kinds+=("$kind")
    names+=("$name")
    values+=("$value")
  done
  [[ "$complete" -eq 1 ]] || return 1
  for (( index=0; index<${#kinds[@]}; index++ )); do
    name="${names[index]}"
    value="${values[index]}"
    case "${kinds[index]}" in
      state) state_set "$name" "$value" ;;
      scalar) printf -v "$name" '%s' "$value" ;;
      array) declare -ga "$name=()" ;;
      item)
        local -n restored_values="$name"
        restored_values+=("$value")
        ;;
    esac
  done
}

checkpoint_load() {
  if [[ -f "$CHECKPOINT_FILE" ]]; then
    if ! _checkpoint_file_is_secure "$CHECKPOINT_FILE"; then
      echo "⚠️ Checkpoint inseguro detectado em $CHECKPOINT_FILE (owner/permissões inválidos)." >&2
      return 1
    fi

    local header
    IFS= read -r header <"$CHECKPOINT_FILE" || return 1
    if [[ "$header" == dotfiles-checkpoint\|* ]]; then
      if ! _checkpoint_read_data <"$CHECKPOINT_FILE"; then
        warn "Checkpoint de dados inválido ou incompleto."
        return 1
      fi
    elif [[ "$header" == '# Dotfiles Checkpoint - '* ]]; then
      # Compatibilidade com checkpoints locais anteriores, validados acima.
      # shellcheck source=/dev/null
      source "$CHECKPOINT_FILE" || return 1
      if declare -F _sync_state_to_globals >/dev/null 2>&1; then
        _sync_state_to_globals
      fi
    else
      warn "Formato de checkpoint desconhecido."
      return 1
    fi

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

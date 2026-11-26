#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091
# ═══════════════════════════════════════════════════════════
# State Management — Gestão centralizada de estado
# ═══════════════════════════════════════════════════════════
#
# Substitui 50+ variáveis globais por um único associative array
# com API limpa para get/set/append/array operations.
#
# Uso:
#   state_set "system.os" "linux"
#   state_get "system.os"                    # → "linux"
#   state_append "selections.cli_tools" "fzf"
#   state_get_array "selections.cli_tools"   # → array
#   state_has "system.os"                    # → 0 (true)

declare -A DOTFILES_STATE=()

_state_ensure_map() {
  if ! declare -p DOTFILES_STATE 2>/dev/null | grep -q '^declare \-A'; then
    unset DOTFILES_STATE 2>/dev/null || true
    declare -g -A DOTFILES_STATE=()
  fi
}

state_set() {
  _state_ensure_map
  DOTFILES_STATE["$1"]="$2"
}

state_get() {
  _state_ensure_map
  local key="$1"
  local default="${2:-}"
  echo "${DOTFILES_STATE["$key"]:-$default}"
}

state_append() {
  _state_ensure_map
  local key="$1" value="$2"
  if [[ -n "${DOTFILES_STATE[$key]:-}" ]]; then
    DOTFILES_STATE["$key"]="${DOTFILES_STATE[$key]},$value"
  else
    DOTFILES_STATE["$key"]="$value"
  fi
}

state_get_array() {
  _state_ensure_map
  local key="$1"
  local csv="${DOTFILES_STATE[$key]:-}"
  [[ -z "$csv" ]] && return
  local IFS=','
  # shellcheck disable=SC2086
  echo $csv
}

state_get_array_into() {
  _state_ensure_map
  local key="$1"
  local -n _out_arr="$2"
  _out_arr=()
  local csv="${DOTFILES_STATE[$key]:-}"
  [[ -z "$csv" ]] && return
  IFS=',' read -ra _out_arr <<< "$csv"
}

state_has() {
  _state_ensure_map
  local key="$1"
  [[ -n "${DOTFILES_STATE["$key"]:-}" ]]
}

# Enumera as chaves de DOTFILES_STATE em ordem alfabetica estavel.
# Compartilhado por state_dump e checkpoint_save — os dois percorriam
# o array da mesma forma, cada um serializando o valor a sua maneira.
# (state_save tambem usava, mas foi removido em 2026-07-19 como codigo
# morto -- via auditoria direto no espelho publico -- junto com
# state_load e o teste de roundtrip.) So a travessia e comum; o formato
# de saida de cada um fica como esta (checkpoint_save nao pode mudar o
# que grava em disco).
_state_sorted_keys() {
  _state_ensure_map
  printf '%s\n' "${!DOTFILES_STATE[@]}" | sort
}

state_dump() {
  _state_ensure_map
  local key
  for key in $(_state_sorted_keys); do
    printf '%s=%s\n' "$key" "${DOTFILES_STATE[$key]}"
  done
}

state_clear() {
  _state_ensure_map
  DOTFILES_STATE=()
}

# Controle de seguranca compartilhado com lib/checkpoint.sh
# (_checkpoint_file_is_secure). Recusa arquivo que nao seja do usuario
# atual ou que tenha permissao de grupo/outro — barreira contra carregar
# um checkpoint plantado por terceiro (checkpoint_load faz source do
# arquivo). Mora aqui porque lib/state.sh e sourced antes de
# lib/checkpoint.sh no install.sh; o inverso quebraria em tempo de
# execucao.
_state_file_is_secure() {
  local file="$1"
  [[ -f "$file" ]] || return 1
  [[ -O "$file" ]] || return 1

  # NTFS nao tem bits de grupo/outro: no Git Bash/Cygwin o chmod 600 aparece
  # como 644 e a checagem abaixo recusaria todo checkpoint. O dono (-O) acima
  # continua valendo como barreira.
  case "${OSTYPE:-}" in msys*|cygwin*) return 0 ;; esac

  local perm=""
  if command -v stat >/dev/null 2>&1; then
    perm="$(stat -c '%a' "$file" 2>/dev/null || stat -f '%Lp' "$file" 2>/dev/null || true)"
  fi

  if [[ -n "$perm" ]] && [[ "$perm" =~ ^[0-7]{3,4}$ ]]; then
    local mode="$perm"
    [[ ${#mode} -eq 4 ]] && mode="${mode:1}"
    local group_digit="${mode:1:1}"
    local other_digit="${mode:2:1}"
    if (( 10#$group_digit != 0 || 10#$other_digit != 0 )); then
      return 1
    fi
  fi

  return 0
}

# ═══════════════════════════════════════════════════════════
# Compatibilidade — Ponte entre globals legadas e state
# ═══════════════════════════════════════════════════════════
#
# Durante a migração, estas funções sincronizam globals ↔ state.
# Serão removidas quando todas as funções usarem state diretamente.

_sync_globals_to_state() {
  # System
  state_set "system.os" "${TARGET_OS:-}"
  state_set "system.pkg_manager" "${LINUX_PKG_MANAGER:-}"
  state_set "system.mode" "${MODE:-install}"

  # Config flags
  state_set "config.install_zsh" "${INSTALL_ZSH:-1}"
  state_set "config.install_fish" "${INSTALL_FISH:-1}"
  state_set "config.install_nushell" "${INSTALL_NUSHELL:-0}"
  state_set "config.install_base_deps" "${INSTALL_BASE_DEPS:-1}"
  state_set "config.copy_terminal" "${COPY_TERMINAL_CONFIG:-0}"
  state_set "config.copy_vscode" "${COPY_VSCODE_SETTINGS:-0}"
  state_set "config.copy_ssh" "${COPY_SSH_KEYS:-0}"

  # Selections (arrays → csv)
  local arr
  if [[ ${#SELECTED_CLI_TOOLS[@]} -gt 0 ]]; then
    printf -v arr '%s,' "${SELECTED_CLI_TOOLS[@]}"
    state_set "selections.cli_tools" "${arr%,}"
  fi
  if [[ ${#SELECTED_IA_TOOLS[@]} -gt 0 ]]; then
    printf -v arr '%s,' "${SELECTED_IA_TOOLS[@]}"
    state_set "selections.ia_tools" "${arr%,}"
  fi
  if [[ ${#SELECTED_TERMINALS[@]} -gt 0 ]]; then
    printf -v arr '%s,' "${SELECTED_TERMINALS[@]}"
    state_set "selections.terminals" "${arr%,}"
  fi
  if [[ ${#SELECTED_RUNTIMES[@]} -gt 0 ]]; then
    printf -v arr '%s,' "${SELECTED_RUNTIMES[@]}"
    state_set "selections.runtimes" "${arr%,}"
  fi
  if [[ ${#SELECTED_NERD_FONTS[@]} -gt 0 ]]; then
    printf -v arr '%s,' "${SELECTED_NERD_FONTS[@]}"
    state_set "selections.fonts" "${arr%,}"
  fi
}

_sync_state_to_globals() {
  TARGET_OS="$(state_get 'system.os')"
  LINUX_PKG_MANAGER="$(state_get 'system.pkg_manager')"
  MODE="$(state_get 'system.mode' 'install')"

  INSTALL_ZSH="$(state_get 'config.install_zsh' '1')"
  INSTALL_FISH="$(state_get 'config.install_fish' '1')"
  INSTALL_NUSHELL="$(state_get 'config.install_nushell' '0')"
  INSTALL_BASE_DEPS="$(state_get 'config.install_base_deps' '1')"
  COPY_TERMINAL_CONFIG="$(state_get 'config.copy_terminal' '0')"
  COPY_VSCODE_SETTINGS="$(state_get 'config.copy_vscode' '0')"
  COPY_SSH_KEYS="$(state_get 'config.copy_ssh' '0')"

  state_get_array_into "selections.cli_tools" SELECTED_CLI_TOOLS
  state_get_array_into "selections.ia_tools" SELECTED_IA_TOOLS
  state_get_array_into "selections.terminals" SELECTED_TERMINALS
  state_get_array_into "selections.runtimes" SELECTED_RUNTIMES
  state_get_array_into "selections.fonts" SELECTED_NERD_FONTS
}

#!/usr/bin/env bash

backup_register() {
  local relative="$1" target="$2" manifest="$BACKUP_DIR/.dotfiles-manifest"
  [[ "$target" == "$HOME/"* ]] || return 0
  (
    umask 077
    if [[ ! -f "$manifest" ]]; then
      printf 'dotfiles-backup-1\0' >"$manifest" || exit 1
    fi
    printf '%s\0%s\0' "$relative" "$target" >>"$manifest"
  )
}

_rollback_relative() {
  [[ -n "$1" && "$1" != /* && "/$1/" != *'/../'* && "/$1/" != *'/./'* && "$1" != .dotfiles-manifest ]]
}

_rollback_path_is_local() {
  local root="$1" relative="$2" physical parent
  parent=$(dirname "$relative")
  physical=$(cd -P -- "$root/$parent" && pwd -P) || return 1
  if [[ "$parent" == . ]]; then
    [[ "$physical" == "$root" ]]
  else
    [[ "$physical" == "$root/$parent" ]]
  fi
}

_rollback_apply_entry() {
  local source="$1" target="$2" temporary
  local MODE=install
  backup_if_exists "$target" || return 1
  temporary=$(mktemp -d "$(dirname "$target")/.dotfiles-restore.XXXXXX") || return 1
  if ! cp -a "$source" "$temporary/restored"; then
    rm -rf -- "$temporary"
    return 1
  fi
  if [[ -e "$target" || -L "$target" ]]; then
    if ! mv -- "$target" "$temporary/before"; then
      rm -rf -- "$temporary"
      return 1
    fi
  fi
  if ! mv -- "$temporary/restored" "$target"; then
    if [[ -e "$temporary/before" || -L "$temporary/before" ]]; then
      mv -- "$temporary/before" "$target" || {
        err "A cópia anterior continua em $temporary/before."
        return 1
      }
    fi
    rm -rf -- "$temporary"
    return 1
  fi
  rm -rf -- "$temporary"
}

run_rollback() {
  local backup home_root manifest format relative target target_rel index
  local -a sources=() targets=()
  local -A unique_targets=()
  if [[ -z "$ROLLBACK_SOURCE" ]]; then
    err "Informe o diretório de backup com --from=CAMINHO."
    return 1
  fi
  backup=$(cd -P -- "$ROLLBACK_SOURCE" && pwd -P) || return 1
  home_root=$(cd -P -- "$HOME" && pwd -P) || return 1
  manifest="$backup/.dotfiles-manifest"
  if [[ -L "$manifest" ]] || ! _state_file_is_secure "$manifest"; then
    err "O backup precisa de um manifesto válido criado pelo instalador."
    return 1
  fi
  {
    IFS= read -r -d '' format || return 1
    if [[ "$format" != dotfiles-backup-1 ]]; then
      err "Versão de manifesto de backup desconhecida."
      return 1
    fi
    while IFS= read -r -d '' relative; do
      IFS= read -r -d '' target || return 1
      if [[ "$target" != "$HOME/"* ]]; then
        err "O manifesto aponta para fora do HOME."
        return 1
      fi
      target_rel=${target#"$HOME/"}
      if ! _rollback_relative "$target_rel" || [[ "$target_rel" == .bkp-* ]] ||
          [[ "$relative" != "$target_rel" ]] || ! _rollback_relative "$relative" ||
          ! _rollback_path_is_local "$home_root" "$target_rel" ||
          ! _rollback_path_is_local "$backup" "$relative" ||
          [[ ! -e "$backup/$relative" || -L "$backup/$relative" || -L "$target" ]]; then
        err "Caminho do manifesto indisponível ou inválido: $target."
        return 1
      fi
      if [[ "${unique_targets[$target]:-0}" == 1 ]]; then
        err "Destino repetido no manifesto: $target."
        return 1
      fi
      unique_targets["$target"]=1
      sources+=("$backup/$relative")
      targets+=("$target")
    done
  } <"$manifest"
  (( ${#targets[@]} )) || { err "O backup está vazio."; return 1; }

  show_section_header "Reverter configurações"
  for target in "${targets[@]}"; do
    printf '  %s\n' "$target"
  done
  if [[ "$ROLLBACK_APPLY" -ne 1 ]] || is_truthy "$DRY_RUN"; then
    msg "  Prévia. Use --apply para restaurar estes caminhos."
    return 0
  fi
  for (( index=0; index<${#targets[@]}; index++ )); do
    if ! _rollback_apply_entry "${sources[index]}" "${targets[index]}"; then
      err "Falha ao restaurar ${targets[index]}."
      return 1
    fi
    printf '  Restaurado %s\n' "${targets[index]}"
  done
  [[ -z "$BACKUP_DIR" ]] || printf '  Cópia de segurança da reversão em %s\n' "$BACKUP_DIR"
}

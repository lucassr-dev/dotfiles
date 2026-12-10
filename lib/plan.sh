#!/usr/bin/env bash

json_string() {
  local value="$1" marker replacement code
  value=${value//\\/\\\\}
  value=${value//\"/\\\"}
  if [[ "$value" == *[[:cntrl:]]* ]]; then
    for (( code=1; code<32; code++ )); do
      printf -v marker '%b' "\\x$(printf '%02x' "$code")"
      printf -v replacement '\\u%04x' "$code"
      value=${value//"$marker"/"$replacement"}
    done
  fi
  printf '"%s"' "$value"
}

json_list() {
  local separator="" value
  printf '['
  for value in "$@"; do
    printf '%s' "$separator"
    json_string "$value"
    separator=,
  done
  printf ']'
}

_manifest_source() {
  case "$TARGET_OS" in
    macos) printf '%s' macos/Brewfile ;;
    windows) printf '%s' windows/configuration.winget ;;
    *) printf '%s' "profiles/" ;;
  esac
}

_plan_checks() {
  local dependency separator=""
  local required=(git curl tar)
  printf '['
  for dependency in "${required[@]}"; do
    printf '%s{"id":' "$separator"
    json_string "$dependency"
    if has_cmd "$dependency"; then
      printf ',"available":true}'
    else
      printf ',"available":false}'
    fi
    separator=,
  done
  printf ']'
}

_plan_packages() {
  local entry key variable type package separator="" method availability stage priority version
  local -a sources=()
  local -A included=()
  _ensure_catalog_loaded
  [[ "$TARGET_OS" == linux || "$TARGET_OS" == wsl2 ]] && detect_linux_pkg_manager
  printf '['
  for entry in "${PERFIL_CHAVES[@]}"; do
    IFS='|' read -r key variable type <<<"$entry"
    case "$key" in
      cli_tools) stage=cli ;;
      ides|terminals|browsers|dev_tools|databases|communication|media|productivity|utilities) stage=gui ;;
      *) continue ;;
    esac
    if [[ "$MODE" == plan ]] && ! etapa_ativa "$stage"; then
      continue
    fi
    local -n values="$variable"
    for package in "${values[@]}"; do
      [[ "${included[$package]:-0}" == 0 ]] || continue
      included["$package"]=1
      method=$(_get_best_install_method "$package")
      if [[ -z "$method" && "$TARGET_OS" =~ ^(linux|wsl2)$ ]]; then
        case "$package" in
          tmux|jq|direnv)
            [[ -z "$LINUX_PKG_MANAGER" ]] || method="$LINUX_PKG_MANAGER:$package"
            ;;
        esac
      fi
      version=""
      availability=unresolved
      [[ -n "$method" ]] && availability=candidate
      if [[ "$stage" == cli ]] && cli_tool_installed "$package"; then
        availability=installed
        version=$(get_version "$package") || true
      fi
      IFS=',' read -r -a sources <<<"${APP_SOURCES[$package]:-}"
      printf '%s{"id":' "$separator"
      json_string "$package"
      printf ',"group":'; json_string "$key"
      printf ',"status":'; json_string "$availability"
      printf ',"version":'
      if [[ -n "$version" ]]; then json_string "$version"; else printf null; fi
      printf ',"preferred_source":'
      if [[ -n "$method" ]]; then json_string "$method"; else printf null; fi
      priority=$(get_install_priority "$package")
      local -a methods=()
      IFS=',' read -r -a methods <<<"$priority"
      printf ',"priority":'; json_list "${methods[@]}"
      printf ',"sources":'; json_list "${sources[@]}"
      printf '}'
      separator=,
    done
  done
  printf ']'
}

render_plan_json() {
  local slug separator="" entry key variable type
  printf '{"schema_version":1,"kind":'; json_string "$MODE"
  printf ',"platform":'; json_string "$TARGET_OS"
  printf ',"architecture":'; json_string "$ARCH"
  printf ',"profile":'; json_string "$PERFIL_NOME"
  printf ',"platform_manifest":'; json_string "$(_manifest_source)"
  printf ',"checks":'; _plan_checks
  printf ',"steps":['
  while IFS= read -r slug; do
    etapa_ativa "$slug" || continue
    printf '%s{"id":' "$separator"; json_string "$slug"
    printf ',"label":'; json_string "$(etapas_rotulo "$slug")"
    printf '}'
    separator=,
  done < <(etapas_slugs)
  printf '],"selections":{'
  separator=""
  for entry in "${PERFIL_CHAVES[@]}"; do
    IFS='|' read -r key variable type <<<"$entry"
    printf '%s' "$separator"; json_string "$key"; printf ':'
    case "$type" in
      lista)
        local -n selection="$variable"
        json_list "${selection[@]}"
        ;;
      flag)
        if is_truthy "${!variable:-0}"; then printf true; else printf false; fi
        ;;
      texto) json_string "${!variable:-}" ;;
    esac
    separator=,
  done
  printf '},"packages":'; _plan_packages
  printf '}\n'
}

show_station_plan() {
  local slug count=0 row label left width columns padding
  local -a steps=() rows=()
  while IFS= read -r slug; do
    etapa_ativa "$slug" && steps+=("$slug")
  done < <(etapas_slugs)

  width=$(ui_term_cols)
  columns=1
  (( width >= 72 )) && columns=2
  is_truthy "${DOTFILES_PLAIN:-0}" && columns=1
  local -i cell_width=$(( (width - 6) / columns ))
  (( cell_width > 43 )) && cell_width=43

  msg ""
  printf '  %b%s%b\n' "${UI_SKY}${UI_BOLD}" 'Dotfiles' "$UI_RESET"
  printf '  %b%s%b\n' "${UI_TEXT}${UI_BOLD}" 'Plano da estação' "$UI_RESET"
  msg_wrap "${PERFIL_NOME} · ${TARGET_OS} / ${ARCH}" 2
  msg ""
  msg_wrap "${#steps[@]} etapas · $(_count_total_packages) pacotes selecionados" 2
  msg ""
  for slug in "${steps[@]}"; do
    (( count += 1 ))
    label=$(etapas_rotulo "$slug")
    printf -v row '%2d  %s' "$count" "$label"
    rows+=("$row")
  done
  local index
  for (( index=0; index<${#rows[@]}; index+=columns )); do
    left="${rows[index]}"
    if (( columns == 2 && index+1 < ${#rows[@]} )); then
      padding=$((cell_width - $(_visible_len "$left")))
      (( padding < 0 )) && padding=0
      printf '  %s%*s  %s\n' "$left" "$padding" '' "${rows[index+1]}"
    else
      msg_wrap "$left" 2
    fi
  done
  msg ""
  msg_wrap "Use --dry-run para simular as ações antes de aplicar." 2
}

write_native_inventory() {
  local target="$1" temporary
  if [[ -d "$target" ]] || ! temporary=$(mktemp "${target}.XXXXXX"); then
    err "Não foi possível abrir o inventário em $target."
    return 1
  fi
  case "$TARGET_OS" in
    macos) brew bundle dump --describe --force --file="$temporary" >&2 ;;
    windows) winget export --output "$temporary" --include-versions --accept-source-agreements >&2 ;;
    *) render_plan_json >"$temporary" ;;
  esac
  if [[ $? -ne 0 || ! -s "$temporary" ]] || ! mv -f "$temporary" "$target"; then
    rm -f "$temporary"
    err "Não foi possível gravar o inventário nativo."
    return 1
  fi
}

run_plan_command() {
  if [[ -z "$PERFIL_PEDIDO" ]]; then
    err "Use --profile=NOME. Veja --list-profiles."
    return 1
  fi
  perfil_aplicar "$PERFIL_PEDIDO" || return 1
  if [[ "$MODE" == inventory && -n "$NATIVE_INVENTORY_PATH" ]]; then
    write_native_inventory "$NATIVE_INVENTORY_PATH" || return 1
  fi
  if [[ "$MODE" == inventory || "$JSON_OUTPUT" -eq 1 ]]; then
    render_plan_json
  else
    show_station_plan
  fi
}

declare -a REPORT_STEP_IDS=()
declare -a REPORT_STEP_STATES=()
declare -a REPORT_EXPECTED_STEPS=()
REPORT_JSON_TEMP=""

report_init() {
  local slug
  [[ -n "${REPORT_JSON_PATH:-}" ]] || return 0
  if [[ -d "$REPORT_JSON_PATH" ]] || ! REPORT_JSON_TEMP=$(mktemp "${REPORT_JSON_PATH}.XXXXXX"); then
    err "Não foi possível abrir o relatório JSON em $REPORT_JSON_PATH."
    return 1
  fi
  while IFS= read -r slug; do
    etapa_ativa "$slug" && REPORT_EXPECTED_STEPS+=("$slug")
  done < <(etapas_slugs)
  return 0
}

report_mark_step() {
  [[ -n "$REPORT_JSON_TEMP" ]] || return 0
  local status="${STEP_RESULT:-error}"
  if [[ "$status" == success ]] && is_truthy "$DRY_RUN"; then
    status=simulated
  fi
  REPORT_STEP_IDS+=("$1")
  REPORT_STEP_STATES+=("$status")
}

report_finish() {
  [[ -n "$REPORT_JSON_TEMP" ]] || return 0
  local result="$1" slug index state separator=""
  {
    printf '{"schema_version":1,"kind":"report","platform":'; json_string "$TARGET_OS"
    printf ',"architecture":'; json_string "$ARCH"
    printf ',"profile":'; json_string "$PERFIL_NOME"
    printf ',"exit_code":%d,"steps":[' "$result"
    for slug in "${REPORT_EXPECTED_STEPS[@]}"; do
      state=pending
      for (( index=0; index<${#REPORT_STEP_IDS[@]}; index++ )); do
        if [[ "${REPORT_STEP_IDS[index]}" == "$slug" ]]; then
          state="${REPORT_STEP_STATES[index]}"
          break
        fi
      done
      printf '%s{"id":' "$separator"; json_string "$slug"
      printf ',"status":'; json_string "$state"
      printf '}'
      separator=,
    done
    printf '],"critical_errors":%d,"warnings":%d}\n' "${#CRITICAL_ERRORS[@]}" "${#OPTIONAL_ERRORS[@]}"
  } >"$REPORT_JSON_TEMP" && mv -f "$REPORT_JSON_TEMP" "$REPORT_JSON_PATH" && return 0
  rm -f "$REPORT_JSON_TEMP"
  err "Não foi possível gravar o relatório JSON."
  return 1
}

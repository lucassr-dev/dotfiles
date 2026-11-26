#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091
#
# Resumo das selecoes, contagens, confirmacao, auto-enable de configs e resumo final.
# Extraido do install.sh sem mudar nenhum corpo de funcao.

print_selection_summary() {
  local label="$1"
  shift
  local items=("$@")
  local list="${UI_DIM}(nenhum)${UI_RESET}"
  if [[ ${#items[@]} -gt 0 ]]; then
    list="$(printf "%s, " "${items[@]}")"
    list="${list%, }"
  fi
  msg "  ${UI_CYAN}${UI_BOLD}$label${UI_RESET}: $list"
}

# ══════════════════════════════════════════════════════════════════════════════
# FUNÇÕES AUXILIARES PARA RESUMO RESPONSIVO
# ══════════════════════════════════════════════════════════════════════════════

_join_items() {
  local items=("$@")
  if [[ ${#items[@]} -eq 0 ]]; then
    echo "(nenhum)"
  else
    local result
    result=$(printf "%s, " "${items[@]}")
    echo "${result%, }"
  fi
}


# ══════════════════════════════════════════════════════════════════════════════
# RESUMO DE SELEÇÕES INTERATIVAS
# ══════════════════════════════════════════════════════════════════════════════

_rv_div() {
  local w="$1" title="$2" count="${3:-}"
  local pad_left="${left_pad:-0}"
  local divider_color="${rv_divider_color:-$UI_BORDER}"
  local section_color="${rv_section_color:-${UI_LAVENDER:-$UI_ACCENT}}"
  local count_suffix=""
  [[ -n "$count" ]] && count_suffix=" ($count)"
  local title_vis fill fill_str
  title_vis=$(_visible_len "${title}${count_suffix}")
  fill=$(( w - title_vis - 4 ))
  [[ $fill -lt 0 ]] && fill=0
  printf -v fill_str '%*s' "$fill" ''
  if [[ -n "$count" ]]; then
    printf "%*s%b\n" "$pad_left" "" "${divider_color}── ${section_color}${UI_BOLD}${title}${UI_RESET} ${UI_PEACH}${UI_BOLD}(${count})${UI_RESET}${divider_color} ${fill_str// /─}${UI_RESET}"
  else
    printf "%*s%b\n" "$pad_left" "" "${divider_color}── ${section_color}${UI_BOLD}${title}${UI_RESET}${divider_color} ${fill_str// /─}${UI_RESET}"
  fi
}

_rv_hbar() {
  local w="$1" bar
  local pad_left="${left_pad:-0}"
  local divider_color="${rv_divider_color:-$UI_BORDER}"
  printf -v bar '%*s' "$w" ''
  printf "%*s%b\n" "$pad_left" "" "${divider_color}${bar// /─}${UI_RESET}"
}

_rv_measure_label_width() {
  local min_width="$1"
  shift
  local max_width="$min_width"
  local label label_vis
  for label in "$@"; do
    label_vis=$(_visible_len "${label}:")
    [[ $label_vis -gt $max_width ]] && max_width="$label_vis"
  done
  echo $((max_width + 1))
}

_count_total_packages() {
  local total=0
  total=$((total + ${#SELECTED_CLI_TOOLS[@]}))
  total=$((total + ${#SELECTED_IA_TOOLS[@]}))
  total=$((total + ${#SELECTED_TERMINALS[@]}))
  total=$((total + ${#SELECTED_RUNTIMES[@]}))
  total=$((total + ${#SELECTED_NERD_FONTS[@]}))
  total=$((total + ${#SELECTED_IDES[@]}))
  total=$((total + ${#SELECTED_BROWSERS[@]}))
  total=$((total + ${#SELECTED_DEV_TOOLS[@]}))
  total=$((total + ${#SELECTED_DATABASES[@]}))
  total=$((total + ${#SELECTED_PRODUCTIVITY[@]}))
  total=$((total + ${#SELECTED_COMMUNICATION[@]}))
  total=$((total + ${#SELECTED_MEDIA[@]}))
  total=$((total + ${#SELECTED_UTILITIES[@]}))
  [[ ${INSTALL_ZSH:-0} -eq 1 ]] && ((total++))
  [[ ${INSTALL_FISH:-0} -eq 1 ]] && ((total++))
  [[ ${INSTALL_NUSHELL:-0} -eq 1 ]] && ((total++))
  [[ ${INSTALL_ZSH:-0} -eq 1 && ${INSTALL_ZSH_PLUGINS:-1} -eq 1 ]] && ((total++))
  [[ ${INSTALL_STARSHIP:-0} -eq 1 ]] && ((total++))
  [[ ${INSTALL_OH_MY_POSH:-0} -eq 1 ]] && ((total++))
  echo "$total"
}

_count_configs_to_copy() {
  local total=0

  [[ ${COPY_ZSH_CONFIG:-0} -eq 1 ]] && [[ ${INSTALL_ZSH:-0} -eq 1 ]] && ((total++))
  [[ ${COPY_FISH_CONFIG:-0} -eq 1 ]] && [[ ${INSTALL_FISH:-0} -eq 1 ]] && ((total++))
  [[ ${COPY_NUSHELL_CONFIG:-0} -eq 1 ]] && [[ ${INSTALL_NUSHELL:-0} -eq 1 ]] && ((total++))

  [[ ${COPY_GIT_CONFIG:-0} -eq 1 ]] && [[ ${GIT_CONFIGURE:-0} -eq 1 ]] && ((total++))
  [[ ${COPY_SSH_KEYS:-0} -eq 1 ]] && ((total++))

  local has_neovim=0 has_vscode=0 has_zed=0 has_helix=0
  for ide in "${SELECTED_IDES[@]}"; do
    case "$ide" in
      neovim) has_neovim=1 ;;
      vscode) has_vscode=1 ;;
      zed) has_zed=1 ;;
      helix) has_helix=1 ;;
    esac
  done
  [[ ${COPY_NVIM_CONFIG:-0} -eq 1 ]] && [[ $has_neovim -eq 1 ]] && ((total++))
  [[ ${COPY_VSCODE_SETTINGS:-0} -eq 1 ]] && [[ $has_vscode -eq 1 ]] && ((total++))
  [[ ${COPY_ZED_CONFIG:-0} -eq 1 ]] && [[ $has_zed -eq 1 ]] && ((total++))
  [[ ${COPY_HELIX_CONFIG:-0} -eq 1 ]] && [[ $has_helix -eq 1 ]] && ((total++))

  local has_tmux=0 has_lazygit=0 has_yazi=0 has_btop=0 has_direnv=0
  for tool in "${SELECTED_CLI_TOOLS[@]}"; do
    case "$tool" in
      tmux) has_tmux=1 ;;
      lazygit) has_lazygit=1 ;;
      yazi) has_yazi=1 ;;
      btop) has_btop=1 ;;
      direnv) has_direnv=1 ;;
    esac
  done
  [[ ${COPY_TMUX_CONFIG:-0} -eq 1 ]] && [[ $has_tmux -eq 1 ]] && ((total++))
  [[ ${COPY_LAZYGIT_CONFIG:-0} -eq 1 ]] && [[ $has_lazygit -eq 1 ]] && ((total++))
  [[ ${COPY_YAZI_CONFIG:-0} -eq 1 ]] && [[ $has_yazi -eq 1 ]] && ((total++))
  [[ ${COPY_BTOP_CONFIG:-0} -eq 1 ]] && [[ $has_btop -eq 1 ]] && ((total++))
  [[ ${COPY_DIRENV_CONFIG:-0} -eq 1 ]] && [[ $has_direnv -eq 1 ]] && ((total++))

  [[ ${COPY_STARSHIP_CONFIG:-0} -eq 1 ]] && [[ ${INSTALL_STARSHIP:-0} -eq 1 ]] && ((total++))
  [[ ${COPY_MISE_CONFIG:-0} -eq 1 ]] && [[ ${#SELECTED_RUNTIMES[@]} -gt 0 ]] && ((total++))

  local has_ghostty=0 has_kitty=0 has_alacritty=0 has_wezterm=0
  for term in "${SELECTED_TERMINALS[@]}"; do
    case "$term" in
      ghostty) has_ghostty=1 ;;
      kitty) has_kitty=1 ;;
      alacritty) has_alacritty=1 ;;
      wezterm) has_wezterm=1 ;;
    esac
  done
  [[ ${COPY_TERMINAL_CONFIG:-0} -eq 1 ]] && [[ $has_ghostty -eq 1 ]] && ((total++))
  [[ ${COPY_KITTY_CONFIG:-0} -eq 1 ]] && [[ $has_kitty -eq 1 ]] && ((total++))
  [[ ${COPY_ALACRITTY_CONFIG:-0} -eq 1 ]] && [[ $has_alacritty -eq 1 ]] && ((total++))
  [[ ${COPY_WEZTERM_CONFIG:-0} -eq 1 ]] && [[ $has_wezterm -eq 1 ]] && ((total++))

  echo "$total"
}

confirm_action() {
  local prompt="$1"
  echo ""
  echo -e "  ${UI_BOLD}${UI_BLUE}Enter${UI_RESET} para $prompt  │  ${UI_BOLD}${UI_YELLOW}P${UI_RESET} para pular"
  echo ""
  is_noninteractive && return 1
  local choice
  read -r -p "  → " choice || return 1
  case "${choice,,}" in
    p|pular|skip) return 1 ;;
    *) return 0 ;;
  esac
}

# ══════════════════════════════════════════════════════════════════════════════
# AUTO-ENABLE CONFIGS — habilita COPY_* para apps selecionados com config no repo
# ══════════════════════════════════════════════════════════════════════════════
_auto_enable_configs() {
  [[ ${INSTALL_ZSH:-0} -eq 1 ]]     && COPY_ZSH_CONFIG=1
  [[ ${INSTALL_FISH:-0} -eq 1 ]]    && COPY_FISH_CONFIG=1
  [[ ${INSTALL_NUSHELL:-0} -eq 1 ]] && COPY_NUSHELL_CONFIG=1
  [[ ${GIT_CONFIGURE:-0} -eq 1 ]]   && COPY_GIT_CONFIG=1
  [[ ${INSTALL_STARSHIP:-0} -eq 1 ]] && [[ -f "$CONFIG_SHARED/starship.toml" ]] && COPY_STARSHIP_CONFIG=1
  [[ ${#SELECTED_RUNTIMES[@]} -gt 0 ]] && COPY_MISE_CONFIG=1
  [[ ${#SELECTED_TERMINALS[@]} -gt 0 ]] && COPY_TERMINAL_CONFIG=1

  local _ide _tool _ia _term _rt _dt
  for _ide in "${SELECTED_IDES[@]}"; do
    case "$_ide" in
      neovim)  [[ -d "$CONFIG_SHARED/nvim" ]]                 && COPY_NVIM_CONFIG=1 ;;
      vscode|cursor)  [[ -f "$CONFIG_SHARED/vscode/settings.json" ]] && COPY_VSCODE_SETTINGS=1 ;;
      zed)     [[ -f "$CONFIG_SHARED/zed/settings.json" ]]    && COPY_ZED_CONFIG=1 ;;
      helix)   [[ -f "$CONFIG_SHARED/helix/config.toml" ]]    && COPY_HELIX_CONFIG=1 ;;
    esac
  done

  for _tool in "${SELECTED_CLI_TOOLS[@]}"; do
    case "$_tool" in
      tmux)    [[ -d "$CONFIG_SHARED/tmux" ]]                  && COPY_TMUX_CONFIG=1 ;;
      lazygit) [[ -f "$CONFIG_SHARED/lazygit/config.yml" ]]    && COPY_LAZYGIT_CONFIG=1 ;;
      yazi)    [[ -d "$CONFIG_SHARED/yazi" ]]                   && COPY_YAZI_CONFIG=1 ;;
      btop)    [[ -f "$CONFIG_SHARED/btop/btop.conf" ]]         && COPY_BTOP_CONFIG=1 ;;
      bat)     [[ -f "$CONFIG_SHARED/bat/config" ]]             && COPY_BAT_CONFIG=1 ;;
      ripgrep) [[ -f "$CONFIG_SHARED/.ripgreprc" ]]             && COPY_RIPGREP_CONFIG=1 ;;
      direnv)  [[ -f "$CONFIG_SHARED/direnv/.direnvrc" ]]       && COPY_DIRENV_CONFIG=1 ;;
    esac
  done

  for _ia in "${SELECTED_IA_TOOLS[@]}"; do
    [[ "$_ia" == "aider" ]] && [[ -f "$CONFIG_SHARED/aider/.aider.conf.yml" ]] && COPY_AIDER_CONFIG=1
    [[ "$_ia" == "claude-code" ]] && [[ -f "$CONFIG_SHARED/claude/CLAUDE.md" ]] && COPY_CLAUDE_CONFIG=1
  done

  for _term in "${SELECTED_TERMINALS[@]}"; do
    case "$_term" in
      kitty)     [[ -f "$CONFIG_SHARED/kitty/kitty.conf" ]]       && COPY_KITTY_CONFIG=1 ;;
      alacritty) [[ -f "$CONFIG_SHARED/alacritty/alacritty.toml" ]] && COPY_ALACRITTY_CONFIG=1 ;;
      wezterm)   [[ -f "$CONFIG_SHARED/wezterm/wezterm.lua" ]]     && COPY_WEZTERM_CONFIG=1 ;;
    esac
  done

  for _rt in "${SELECTED_RUNTIMES[@]}"; do
    case "$_rt" in
      node)   [[ -f "$CONFIG_SHARED/npm/.npmrc" ]]        && COPY_NPM_CONFIG=1
              [[ -f "$CONFIG_SHARED/pnpm/.pnpmrc" ]]      && COPY_PNPM_CONFIG=1
              [[ -f "$CONFIG_SHARED/yarn/.yarnrc" ]]       && COPY_YARN_CONFIG=1 ;;
      python) [[ -f "$CONFIG_SHARED/pip/pip.conf" ]]       && COPY_PIP_CONFIG=1 ;;
      rust)   [[ -f "$CONFIG_SHARED/cargo/config.toml" ]]  && COPY_CARGO_CONFIG=1 ;;
    esac
  done

  for _dt in "${SELECTED_DEV_TOOLS[@]}"; do
    [[ "$_dt" == "docker" ]] && [[ -f "$CONFIG_SHARED/docker/config.json" ]] && COPY_DOCKER_CONFIG=1
  done
}

print_error_block() {
  local pad="$1" title="$2" symbol="$3" color="$4"
  shift 4
  local items=("$@")
  if [[ ${#items[@]} -eq 0 ]]; then
    return
  fi
  printf "%*s  %b\n" "$pad" "" "$title"
  local item
  for item in "${items[@]}"; do
    printf "%*s  ${color}%s${UI_RESET} %s\n" "$pad" "" "$symbol" "$item"
  done
  echo ""
}

print_final_summary() {
  local force_exit="${1:-}"
  local exit_code=0
  if [[ ${#CRITICAL_ERRORS[@]} -gt 0 ]]; then
    exit_code=1
  fi
  if [[ -n "$force_exit" ]]; then
    exit_code="$force_exit"
  fi

  # O detalhe de falhas ja aparece dentro de print_post_install_report
  # (secoes "O QUE FALHOU"/"O QUE FOI PULADO") quando ela roda antes desta
  # funcao -- repetir aqui so duplicaria a tela sem necessidade de rolar.
  # Mas se print_final_summary for chamada sozinha (abort por FAIL_FAST
  # antes do relatorio existir), o detalhe completo tem que aparecer aqui,
  # que e a unica tela que o usuario vai ver.
  if [[ "${POST_INSTALL_REPORT_SHOWN:-0}" -ne 1 ]] && [[ ${#CRITICAL_ERRORS[@]} -gt 0 || ${#OPTIONAL_ERRORS[@]} -gt 0 ]]; then
    local width
    width=$(ui_width "$UI_WIDTH_MAX_FULL")
    local lp=2
    local fs_divider="${UI_OVERLAY1:-$UI_BORDER}"
    local fs_section="${UI_MAUVE:-$UI_ACCENT}"
    local bar
    printf -v bar '%*s' "$width" ''

    echo ""
    printf "%*s%b\n" "$lp" "" "${fs_divider}── ${fs_section}${UI_BOLD}⚠ FALHAS (${MODE})${UI_RESET}${fs_divider} ${bar:0:$((width - 22))}${UI_RESET}"
    print_error_block "$lp" "${UI_RED}${UI_BOLD}❌ Falhas críticas:${UI_RESET}" "✗" "$UI_RED" "${CRITICAL_ERRORS[@]}"
    print_error_block "$lp" "${UI_WARNING}⚠️  Falhas opcionais:${UI_RESET}" "·" "$UI_OVERLAY0" "${OPTIONAL_ERRORS[@]}"

    if [[ ${#CRITICAL_ERRORS[@]} -eq 0 ]]; then
      printf "%*s  %b\n" "$lp" "" "${UI_GREEN}✅ Execução concluída sem falhas críticas.${UI_RESET}"
    else
      printf "%*s  %b\n" "$lp" "" "${UI_RED}❌ Execução finalizada com falhas críticas.${UI_RESET}"
    fi

    echo ""
  fi

  if [[ "${POST_INSTALL_REPORT_SHOWN:-0}" -ne 1 ]] && [[ -n "${INSTALL_LOG:-}" ]] && [[ -f "${INSTALL_LOG:-}" ]]; then
    msg "  📄 Log completo: ${INSTALL_LOG}"
  fi

  exit "$exit_code"
}

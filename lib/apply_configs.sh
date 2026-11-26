#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091
#
# Aplicacao das configs no sistema: mapa de copia (_build_shared_copy_ops) e casos especiais.
# Extraido do install.sh sem mudar nenhum corpo de funcao.

# ════════════════════════════════════════════════════════════════
# Tabela declarativa de operações de cópia de config
# ════════════════════════════════════════════════════════════════
# Formato por linha: "FLAG|type|src_rel|dest_abs|src_exists_check"
#
# - FLAG: nome da variável COPY_X_CONFIG (verificada contra 1)
# - type: "file" (copy_file) ou "dir" (copy_dir)
# - src_rel: caminho relativo a $CONFIG_SHARED
# - dest_abs: caminho absoluto de destino (pode usar $HOME)
# - src_exists_check: arquivo/dir que deve existir no source (guard);
#                     vazio = apenas confere se COPY flag está ativa
#
# Casos especiais (fish, zsh, nushell, git, ssh, claude) ficam em funções
# dedicadas no apply_shared_configs() porque têm pré/pós-processamento.
# Claude Code especificamente: settings.json não pode ser copiado por cima
# (perderia secrets/hooks/permissions específicos da máquina) — precisa de
# merge via lib/../claude/merge-settings.mjs em vez de copy_file/copy_dir.
_build_shared_copy_ops() {
  SHARED_COPY_OPS=(
    # Tool configs (herdadas de copy_tool_configs)
    "COPY_LAZYGIT_CONFIG|dir|lazygit|$HOME/.config/lazygit|lazygit/config.yml"
    "COPY_YAZI_CONFIG|dir|yazi|$HOME/.config/yazi|yazi"
    "COPY_BTOP_CONFIG|dir|btop|$HOME/.config/btop|btop/btop.conf"
    "COPY_BAT_CONFIG|dir|bat|$HOME/.config/bat|bat/config"
    "COPY_KITTY_CONFIG|dir|kitty|$HOME/.config/kitty|kitty/kitty.conf"
    "COPY_ALACRITTY_CONFIG|dir|alacritty|$HOME/.config/alacritty|alacritty/alacritty.toml"
    "COPY_WEZTERM_CONFIG|dir|wezterm|$HOME/.config/wezterm|wezterm/wezterm.lua"
    "COPY_RIPGREP_CONFIG|file|.ripgreprc|$HOME/.ripgreprc|.ripgreprc"
    "COPY_NPM_CONFIG|file|npm/.npmrc|$HOME/.npmrc|npm/.npmrc"
    "COPY_PNPM_CONFIG|file|pnpm/.pnpmrc|$HOME/.config/pnpm/rc|pnpm/.pnpmrc"
    "COPY_YARN_CONFIG|file|yarn/.yarnrc|$HOME/.yarnrc|yarn/.yarnrc"
    "COPY_PIP_CONFIG|file|pip/pip.conf|$HOME/.config/pip/pip.conf|pip/pip.conf"
    "COPY_CARGO_CONFIG|file|cargo/config.toml|$HOME/.cargo/config.toml|cargo/config.toml"
    "COPY_ZED_CONFIG|file|zed/settings.json|$HOME/.config/zed/settings.json|zed/settings.json"
    "COPY_HELIX_CONFIG|dir|helix|$HOME/.config/helix|helix/config.toml"
    "COPY_AIDER_CONFIG|file|aider/.aider.conf.yml|$HOME/.aider.conf.yml|aider/.aider.conf.yml"
    "COPY_DOCKER_CONFIG|file|docker/config.json|$HOME/.docker/config.json|docker/config.json"
    "COPY_DIRENV_CONFIG|file|direnv/.direnvrc|$HOME/.config/direnv/direnvrc|direnv/.direnvrc"
    # Configs simples de topo (gated por cmd e não por fish/zsh/git/ssh que são especiais)
    "COPY_MISE_CONFIG|dir|mise|$HOME/.config/mise|mise"
    "COPY_STARSHIP_CONFIG|file|starship.toml|$HOME/.config/starship.toml|starship.toml"
    "COPY_NVIM_CONFIG|dir|nvim|$HOME/.config/nvim|nvim"
    "COPY_TMUX_CONFIG|file|tmux/.tmux.conf|$HOME/.tmux.conf|tmux/.tmux.conf"
  )

  # Destino de cada ferramenta no SO alvo (AppData no Windows, Library no
  # macOS): a tabela é config_path_os, a mesma que export, doctor e diff usam.
  local i flag type src dest chk
  for i in "${!SHARED_COPY_OPS[@]}"; do
    IFS='|' read -r flag type src dest chk <<< "${SHARED_COPY_OPS[$i]}"
    SHARED_COPY_OPS[i]="$flag|$type|$src|$(config_path_os "$dest")|$chk"
  done
}

# Executa uma entrada da tabela SHARED_COPY_OPS.
# Retorna cedo se a flag não está ativa ou o source não existe.
_run_copy_op() {
  local flag="$1" type="$2" src_rel="$3" dest="$4" src_check="$5"
  local flag_value="${!flag:-0}"

  if [[ "$flag_value" -ne 1 ]]; then
    return 0
  fi

  local src_full="$CONFIG_SHARED/$src_rel"
  if [[ -n "$src_check" ]]; then
    local check_path="$CONFIG_SHARED/$src_check"
    if [[ ! -e "$check_path" ]]; then
      return 0
    fi
  fi

  case "$type" in
    file) copy_file "$src_full" "$dest" ;;
    dir)  copy_dir "$src_full" "$dest" ;;
  esac
}

install_bat_catppuccin_theme() {
  [[ ${COPY_BAT_CONFIG:-0} -eq 0 ]] && return 0

  local bat_cmd=""
  if has_cmd bat; then
    bat_cmd="bat"
  elif has_cmd batcat; then
    bat_cmd="batcat"
  else
    return 0
  fi

  # O bat passou a empacotar Catppuccin na v0.26.0 (out/2025). Clonar o
  # repositorio nesse caso e trabalho morto: baixa, grava em ~/.config/bat/themes
  # e reconstroi o cache para um tema que ja estava ali. A checagem e pelo tema
  # disponivel, nao pela versao — assim continua funcionando em bat antigo, que
  # e justamente quem ainda precisa do clone.
  if "$bat_cmd" --list-themes 2>/dev/null | grep -qx "Catppuccin Mocha"; then
    msg "  ✅ Tema Catppuccin do bat ja vem no proprio bat ($("$bat_cmd" --version 2>/dev/null | head -1))"
    return 0
  fi

  local themes_dir="$HOME/.config/bat/themes"
  local catppuccin_dir="$themes_dir/catppuccin"

  if is_truthy "$DRY_RUN"; then
    msg "  🔎 (dry-run) instalaria tema Catppuccin do bat em $catppuccin_dir"
    return 0
  fi

  if ! has_cmd git; then
    record_failure "optional" "git não encontrado - necessário para instalar tema Catppuccin do bat"
    return 1
  fi

  mkdir -p "$themes_dir"

  if [[ -d "$catppuccin_dir/.git" ]]; then
    msg "  🔄 Atualizando tema Catppuccin do bat..."
    if ! git -C "$catppuccin_dir" pull --ff-only >/dev/null 2>&1; then
      warn "Falha ao atualizar tema Catppuccin do bat; mantendo versão atual."
    fi
  elif [[ -d "$catppuccin_dir" ]]; then
    msg "  ℹ️  Tema Catppuccin do bat já existe em $catppuccin_dir"
  else
    msg "  🎨 Instalando tema Catppuccin do bat..."
    if ! git clone --depth=1 https://github.com/catppuccin/bat.git "$catppuccin_dir" >/dev/null 2>&1; then
      record_failure "optional" "Falha ao clonar tema Catppuccin para bat"
      return 1
    fi
  fi

  msg "  🔧 Rebuild do cache de temas do bat..."
  if ! "$bat_cmd" cache --build >/dev/null 2>&1; then
    record_failure "optional" "Falha ao rebuild do cache de temas do bat"
    return 1
  fi

  if "$bat_cmd" --list-themes 2>/dev/null | grep -qi "Catppuccin Mocha"; then
    msg "  ✅ Tema Catppuccin Mocha disponível no bat"
  else
    warn "Tema Catppuccin não encontrado em '$bat_cmd --list-themes'"
  fi
}

# ──────────────────────────────────────────────────────────────
# Casos especiais: tratam preserve-PATH, P10k, Nushell scripts/,
# Git multi-conta + PRIVATE_SHARED override, SSH keys
# ──────────────────────────────────────────────────────────────

_apply_fish_config() {
  if ! is_truthy "$INSTALL_FISH"; then
    return 0
  fi
  if [[ ${COPY_FISH_CONFIG:-0} -ne 1 ]]; then
    msg "  ⏭️  Fish config: usuário optou por não copiar"
    return 0
  fi
  if ! has_cmd fish; then
    msg "  ⚠️ Fish não encontrado, pulando config."
    return 0
  fi

  local preserved=""
  preserved="$(extract_user_path_config_fish)"

  copy_dir "$CONFIG_SHARED/fish" "$HOME/.config/fish"
  normalize_crlf_to_lf "$HOME/.config/fish/config.fish"

  if [[ -n "$preserved" ]]; then
    msg "  🔄 Verificando configurações de PATH para preservar..."
    append_preserved_config "$HOME/.config/fish/config.fish" "$preserved"
  fi
}

_apply_zsh_config() {
  if ! is_truthy "$INSTALL_ZSH"; then
    return 0
  fi
  if [[ ${COPY_ZSH_CONFIG:-0} -ne 1 ]]; then
    msg "  ⏭️  Zsh config: usuário optou por não copiar"
    return 0
  fi
  if ! has_cmd zsh; then
    msg "  ⚠️ Zsh não encontrado, pulando .zshrc."
    return 0
  fi

  local preserved=""
  preserved="$(extract_user_path_config_zsh)"

  copy_file "$CONFIG_SHARED/zsh/.zshrc" "$HOME/.zshrc"
  normalize_crlf_to_lf "$HOME/.zshrc"
  if [[ -f "$CONFIG_SHARED/zsh/work.zsh" ]]; then
    copy_file "$CONFIG_SHARED/zsh/work.zsh" "$HOME/.config/zsh/work.zsh"
  fi

  if [[ -n "$preserved" ]]; then
    msg "  🔄 Verificando configurações de PATH para preservar..."
    append_preserved_config "$HOME/.zshrc" "$preserved"
  fi

  # Esta etapa roda antes da de temas, que instala o P10k: olhar só se a pasta
  # existe deixaria a máquina nova sem o .p10k.zsh.
  if [[ ${INSTALL_POWERLEVEL10K:-0} -eq 1 || -d "${XDG_DATA_HOME:-$HOME/.local/share}/powerlevel10k" ]]; then
    copy_file "$CONFIG_SHARED/zsh/.p10k.zsh" "$HOME/.p10k.zsh"
  fi
}

_apply_nushell_config() {
  if ! is_truthy "$INSTALL_NUSHELL"; then
    return 0
  fi
  if [[ ${COPY_NUSHELL_CONFIG:-0} -ne 1 ]]; then
    msg "  ⏭️  Nushell config: usuário optou por não copiar"
    return 0
  fi
  if ! has_cmd nu; then
    msg "  ⚠️ Nushell não encontrado após instalação, pulando config."
    return 0
  fi

  mkdir -p "$HOME/.config/nushell"
  copy_file "$CONFIG_SHARED/nushell/config.nu" "$HOME/.config/nushell/config.nu"
  copy_file "$CONFIG_SHARED/nushell/env.nu" "$HOME/.config/nushell/env.nu"
  mkdir -p "$HOME/.config/nushell/scripts"
}

_apply_git_config() {
  if [[ ${COPY_GIT_CONFIG:-0} -ne 1 ]]; then
    msg "  ⏭️  Git config: usuário optou por não copiar"
    return 0
  fi
  if ! has_cmd git; then
    msg "  ⚠️ Git não encontrado, pulando .gitconfig."
    return 0
  fi

  # Se GIT_CONFIGURE=1, a geração dinâmica (install_git_configuration) vai
  # sobrescrever esses arquivos. Pula cópia estática para preservar o
  # backup correto do original do usuário.
  if [[ ${GIT_CONFIGURE:-0} -eq 1 ]]; then
    msg "  ℹ️  Git config: será gerado interativamente (pulando cópia estática)"
    return 0
  fi

  local git_base="$CONFIG_SHARED/git/.gitconfig"
  local git_personal="$CONFIG_SHARED/git/.gitconfig-personal"
  local git_work="$CONFIG_SHARED/git/.gitconfig-work"

  if [[ -n "$PRIVATE_SHARED" ]]; then
    [[ -f "$PRIVATE_SHARED/git/.gitconfig" ]] && git_base="$PRIVATE_SHARED/git/.gitconfig"
    [[ -f "$PRIVATE_SHARED/git/.gitconfig-personal" ]] && git_personal="$PRIVATE_SHARED/git/.gitconfig-personal"
    [[ -f "$PRIVATE_SHARED/git/.gitconfig-work" ]] && git_work="$PRIVATE_SHARED/git/.gitconfig-work"
  fi

  copy_file "$git_base" "$HOME/.gitconfig"
  [[ -f "$git_personal" ]] && copy_file "$git_personal" "$HOME/.gitconfig-personal"
  [[ -f "$git_work" ]] && copy_file "$git_work" "$HOME/.gitconfig-work"
}

# Pós-processamento: o hint de links do repo chama xdg-open, que só existe no
# Linux. macOS abre com `open`; Windows com `cmd /c start ""`.
_postprocess_alacritty_opener() {
  [[ ${COPY_ALACRITTY_CONFIG:-0} -ne 1 ]] && return 0
  local abrir
  case "${TARGET_OS:-linux}" in
    macos)   abrir='command = "open"' ;;
    windows) abrir='command = { program = "cmd", args = ["/c", "start", ""] }' ;;
    *)       return 0 ;;
  esac
  local conf
  conf="$(config_path_os "$HOME/.config/alacritty/alacritty.toml")"
  [[ -f "$conf" ]] || return 0
  if is_truthy "${DRY_RUN:-0}"; then
    msg "  🔎 (dry-run) ajustaria o comando de links do Alacritty em $conf"
    return 0
  fi
  # -i.bak funciona no sed BSD e no GNU; -i'' no BSD tomaria o script como sufixo.
  if sed -i.bak "s|^command = \"xdg-open\"|$abrir|" "$conf"; then
    rm -f "$conf.bak"
  else
    warn "Não ajustou o comando de links do Alacritty em $conf"
  fi
}

# Claude Code: CLAUDE.md/RTK.md/skills copiam direto (cp -R aditivo, nao mexe
# em ~/.claude/projects|sessions|credentials.json|plugins que ja existirem).
# settings.json NAO e copiado por cima (perderia secrets/estado por-maquina) --
# um merge script Node funde so enabledPlugins/extraKnownMarketplaces/hooks/
# preferencias, preservando o resto.
_apply_claude_config() {
  [[ ${COPY_CLAUDE_CONFIG:-0} -eq 1 ]] || return 0
  [[ -d "$CONFIG_SHARED/claude" ]] || return 0

  msg "▶ Claude Code (CLAUDE.md, RTK.md, skills, settings.json)"

  copy_file "$CONFIG_SHARED/claude/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
  copy_file "$CONFIG_SHARED/claude/RTK.md" "$HOME/.claude/RTK.md"
  if [[ -d "$CONFIG_SHARED/claude/skills" ]]; then
    local skill_dir
    for skill_dir in "$CONFIG_SHARED/claude/skills"/*/; do
      [[ -d "$skill_dir" ]] || continue
      [[ -f "${skill_dir}SKILL.md" ]] || continue
      copy_dir "$skill_dir" "$HOME/.claude/skills/$(basename "$skill_dir")"
    done
  fi

  if ! has_cmd node; then
    warn "node não encontrado — pulando merge de settings.json do Claude Code (rode depois: node \"$CONFIG_SHARED/claude/merge-settings.mjs\")"
    return 0
  fi
  if is_truthy "$DRY_RUN"; then
    msg "  🔎 (dry-run) node merge-settings.mjs (funde plugins/hooks/preferencias em ~/.claude/settings.json, sem tocar em env/permissions.allow)"
    return 0
  fi
  if node "$CONFIG_SHARED/claude/merge-settings.mjs"; then
    INSTALLED_MISC+=("claude-code: settings.json mesclado")
  else
    record_failure "optional" "Falha ao mesclar settings.json do Claude Code"
  fi
}

# Instala os arquivos de tema que as configs copiadas pedem pelo nome.
#
# O caso concreto: shared/btop/btop.conf pede color_theme = "catppuccin_mocha",
# que NAO vem no pacote do btop. Sem este passo, uma maquina nova recebia a
# config e o btop caia no tema padrao sem dizer nada — o mesmo sintoma que levou
# tempo para ser diagnosticado nesta maquina em Set/2026.
#
# Reusa lib/theme_assets.sh, que ja trata DRY_RUN, ja recusa instalar quando o
# btop vem de snap com confinamento estrito (onde criar o diretorio de temas o
# faz abortar), e ja avisa em vez de falhar quando nao consegue baixar.
_apply_theme_assets() {
  declare -F install_theme_assets_for >/dev/null 2>&1 || return 0
  [[ ${COPY_BTOP_CONFIG:-0} -eq 1 || ${COPY_BAT_CONFIG:-0} -eq 1 ]] || return 0

  local tema="${TEMA_ATIVO:-catppuccin-mocha}"
  msg "▶ Assets de tema (${tema})"
  install_theme_assets_for "$tema"
}

apply_shared_configs() {
  msg "▶ Copiando configs compartilhadas"

  # Casos especiais (preserve-PATH, P10k, multi-conta, SSH prompts)
  _apply_fish_config
  _apply_zsh_config
  _apply_nushell_config
  _apply_git_config
  _apply_claude_config

  # Configs simples via tabela declarativa
  declare -a SHARED_COPY_OPS=()
  _build_shared_copy_ops
  local op
  for op in "${SHARED_COPY_OPS[@]}"; do
    IFS='|' read -r flag type src_rel dest src_check <<< "$op"
    _run_copy_op "$flag" "$type" "$src_rel" "$dest" "$src_check"
  done
  _postprocess_alacritty_opener

  # VS Code: função dedicada (resolve path por OS)
  if [[ ${COPY_VSCODE_SETTINGS:-0} -eq 1 ]]; then
    copy_vscode_settings
  else
    msg "  ⏭️  VS Code settings: usuário optou por não copiar"
  fi

  install_bat_catppuccin_theme
  _apply_theme_assets

  _apply_ssh_keys
}

#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091
#
# Etapas de instalacao: Ghostty, padroes pos-instalacao, uv/mise/spec-kit, pre-requisitos, shells e apps GUI.
# Extraido do install.sh sem mudar nenhum corpo de funcao.

# ensure_rust_cargo() → Movido para lib/tools.sh

ensure_ghostty_linux() {
  if has_cmd ghostty; then
    return 0
  fi

  msg "▶ Ghostty não encontrado. Tentando instalar..."

  detect_linux_pkg_manager
  case "${LINUX_PKG_MANAGER:-}" in
    apt-get)
      msg "  📦 Tentando instalar Ghostty via apt..."
      install_linux_packages optional ghostty || true
      ;;
    dnf)
      msg "  📦 Tentando instalar Ghostty via dnf..."
      install_linux_packages optional ghostty || true
      ;;
    pacman)
      msg "  📦 Tentando instalar Ghostty via pacman..."
      install_linux_packages optional ghostty || true
      ;;
    zypper)
      msg "  📦 Tentando instalar Ghostty via zypper..."
      install_linux_packages optional ghostty || true
      ;;
  esac

  if has_cmd ghostty; then
    msg "  ✅ Ghostty instalado via gerenciador da distro"
    INSTALLED_MISC+=("ghostty: distro package")
    return 0
  fi

  if has_cmd snap; then
    snap_install_or_refresh ghostty "Ghostty" optional --classic
    if has_cmd ghostty; then
      msg "  ✅ Ghostty instalado via snap"
      INSTALLED_MISC+=("ghostty: snap")
      return 0
    fi
  fi

  if has_cmd flatpak; then
    msg "  📦 Tentando instalar Ghostty via Flatpak..."
    flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1 || true
    if flatpak info com.mitchellh.ghostty >/dev/null 2>&1 || flatpak install -y flathub com.mitchellh.ghostty >/dev/null 2>&1; then
      msg "  ✅ Ghostty instalado via Flatpak"
      INSTALLED_MISC+=("ghostty: flatpak")
      return 0
    fi
  fi

  record_failure "optional" "Não foi possível instalar Ghostty automaticamente."
  msg "  ℹ️  Visite https://ghostty.org para instruções oficiais de instalação."
  return 1
}

# ═══════════════════════════════════════════════════════════
# Pós-configuração: shell e terminal padrão
# ═══════════════════════════════════════════════════════════

apply_post_install_defaults() {
  local changed=0

  # ── Fish como shell padrão ──
  if is_truthy "${INSTALL_FISH:-0}" && has_cmd fish; then
    local current_shell
    current_shell="$(basename "${SHELL:-}")"
    if [[ "$current_shell" != "fish" ]]; then
      local fish_path
      fish_path="$(command -v fish)"
      msg ""
      msg "  🐟 Fish está instalado mas não é o shell padrão (atual: $current_shell)"
      if ui_confirm "Definir Fish como shell padrão?"; then
        if is_truthy "${DRY_RUN:-0}"; then
          msg "  🔎 (dry-run) executaria: chsh -s $fish_path"
        else
          # Garantir que fish está em /etc/shells
          if ! grep -qx "$fish_path" /etc/shells 2>/dev/null; then
            msg "  📝 Adicionando $fish_path a /etc/shells..."
            echo "$fish_path" | sudo tee -a /etc/shells >/dev/null 2>&1 || true
          fi
          if chsh -s "$fish_path" 2>/dev/null; then
            msg "  ✅ Fish definido como shell padrão"
            msg "  💡 Abra um novo terminal para usar o Fish"
            changed=1
          else
            msg "  ⚠️  chsh falhou — defina manualmente com: chsh -s $fish_path"
          fi
        fi
      else
        msg "  ⏭️  Mantendo shell padrão: $current_shell"
      fi
    else
      msg "  ✅ Fish já é o shell padrão"
    fi
  fi

  # ── Terminal padrão (Linux/WSL2) ──
  if [[ "$TARGET_OS" == "linux" || "$TARGET_OS" == "wsl2" ]]; then
    local has_ghostty=0
    for term in "${SELECTED_TERMINALS[@]}"; do
      [[ "$term" == "ghostty" ]] && has_ghostty=1
    done

    if [[ $has_ghostty -eq 1 ]] && has_cmd ghostty; then
      local ghostty_path
      ghostty_path="$(command -v ghostty)"

      msg ""
      msg "  👻 Ghostty está instalado"
      if ui_confirm "Definir Ghostty como terminal padrão?"; then
        if is_truthy "${DRY_RUN:-0}"; then
          msg "  🔎 (dry-run) definiria Ghostty como terminal padrão"
        else
          local set_ok=0

          # Método 1: update-alternatives (Debian/Ubuntu)
          if has_cmd update-alternatives; then
            if sudo update-alternatives --install /usr/bin/x-terminal-emulator x-terminal-emulator "$ghostty_path" 50 2>/dev/null; then
              sudo update-alternatives --set x-terminal-emulator "$ghostty_path" 2>/dev/null && set_ok=1
            fi
          fi

          # Método 2: GNOME/gsettings (complementar)
          if has_cmd gsettings; then
            # Criar .desktop se não existe (necessário para snap)
            local desktop_file="$HOME/.local/share/applications/ghostty.desktop"
            if [[ ! -f "$desktop_file" ]]; then
              mkdir -p "$HOME/.local/share/applications"
              cat > "$desktop_file" << DESKTOP
[Desktop Entry]
Name=Ghostty
Comment=Terminal rápido e moderno
Exec=$ghostty_path
Icon=com.mitchellh.ghostty
Type=Application
Categories=System;TerminalEmulator;
Keywords=terminal;shell;prompt;command;
StartupNotify=true
DESKTOP
            fi
            gsettings set org.gnome.desktop.default-applications.terminal exec "$ghostty_path" 2>/dev/null && set_ok=1
            gsettings set org.gnome.desktop.default-applications.terminal exec-arg '' 2>/dev/null || true
          fi

          if [[ $set_ok -eq 1 ]]; then
            msg "  ✅ Ghostty definido como terminal padrão"
            changed=1
          else
            msg "  ⚠️  Não foi possível definir automaticamente"
            msg "  💡 Defina manualmente nas configurações do sistema"
          fi
        fi
      else
        msg "  ⏭️  Terminal padrão não alterado"
      fi
    fi
  fi

  [[ $changed -eq 0 ]] && msg "  ℹ️  Nenhuma alteração de padrão aplicada"
}

ensure_uv() {
  if has_cmd uv; then
    return 0
  fi

  msg "▶ uv (Python Package Manager) não encontrado. Instalando..."

  if download_and_run_script "https://astral.sh/uv/install.sh" "uv"; then
    export PATH="$HOME/.local/bin:$PATH"
    INSTALLED_MISC+=("uv: installer script")
    msg "  ✅ uv instalado com sucesso"

    if has_cmd fish && [[ -d "$HOME/.config/fish/completions" ]]; then
      uv generate-shell-completion fish > "$HOME/.config/fish/completions/uv.fish" 2>/dev/null
    fi
    if has_cmd zsh && [[ -d "$HOME/.oh-my-zsh/completions" ]]; then
      uv generate-shell-completion zsh > "$HOME/.oh-my-zsh/completions/_uv" 2>/dev/null
    fi

    return 0
  else
    record_failure "critical" "Falha ao instalar uv. Python packages precisarão ser instalados manualmente."
    return 1
  fi
}

ensure_mise() {
  if has_cmd mise; then
    return 0
  fi

  msg "▶ mise (runtime manager) não encontrado. Instalando..."

  if [[ "${TARGET_OS:-}" == "macos" ]] && has_cmd brew; then
    if brew install mise >/dev/null 2>&1; then
      INSTALLED_PACKAGES+=("brew: mise (install)")
      msg "  ✅ mise instalado via Homebrew"
      return 0
    fi
  fi

  if download_and_run_script "https://mise.run" "mise"; then
    export PATH="$HOME/.local/bin:$PATH"
    INSTALLED_MISC+=("mise: installer script")
    msg "  ✅ mise instalado com sucesso"
    return 0
  fi

  record_failure "critical" "Falha ao instalar mise. Instale manualmente (https://mise.jdx.dev/installing-mise.html)."
  return 1
}

ensure_spec_kit() {
  if ! has_cmd uv; then
    record_failure "optional" "uv não encontrado. spec-kit precisa de uv instalado."
    msg "  💡 Execute: ./install.sh --dry-run e selecione a instalação de runtimes."
    return 1
  fi

  if has_cmd specify; then
    local spec_version
    spec_version="$(specify --version 2>/dev/null | head -n1 || echo 'unknown')"
    msg "  ℹ️  spec-kit já instalado: $spec_version"
    if uv tool list 2>/dev/null | grep -q "specify-cli"; then
      msg "  💡 Para atualizar: uv tool upgrade specify-cli"
    fi
    return 0
  fi

  msg "▶ spec-kit (Spec-Driven Development) não encontrado. Instalando..."
  msg "  📚 Spec-Kit: Toolkit do GitHub para desenvolvimento guiado por especificações"
  msg "  🤖 Integra com Claude para gerar especificações e implementações"

  local install_output
  install_output="$(uv tool install specify-cli --from git+https://github.com/github/spec-kit.git 2>&1)"
  local install_status=$?

  if [[ $install_status -eq 0 ]]; then
    export PATH="$HOME/.local/bin:$PATH"
    if has_cmd specify; then
      local installed_version
      installed_version="$(specify --version 2>/dev/null | head -n1 || echo 'instalado')"
      msg "  ✅ spec-kit instalado com sucesso: $installed_version"
      INSTALLED_MISC+=("spec-kit: uv tool install")
      msg ""
      msg "  📖 Como usar o spec-kit:"
      msg "     • specify init <projeto> --ai claude  # Inicializar com Claude"
      msg "     • specify generate                     # Gerar implementação"
      msg "     • specify validate                     # Validar especificação"
      msg "     • specify --help                       # Ver todos os comandos"
      msg ""
      return 0
    else
      record_failure "optional" "spec-kit instalado mas comando 'specify' não encontrado no PATH"
      msg "  💡 Reinicie o shell ou adicione ~/.local/bin ao PATH"
      return 1
    fi
  else
    record_failure "optional" "Falha ao instalar spec-kit"
    msg "  📋 Saída do erro:"
    echo "$install_output" | head -n5 | sed 's/^/     /'
    msg ""
    msg "  🔧 Tente instalar manualmente:"
    msg "     uv tool install specify-cli --from git+https://github.com/github/spec-kit.git"
    msg ""
    msg "  📚 Mais informações: https://github.com/github/spec-kit"
    return 1
  fi
}

install_prerequisites() {
  if [[ "${INSTALL_BASE_DEPS:-1}" -ne 1 ]]; then
    msg "  ⏭️  Dependências base desativadas (INSTALL_BASE_DEPS=0)"
    BASE_DEPS_INSTALLED=1
    return 0
  fi
  if [[ "${BASE_DEPS_INSTALLED:-0}" -eq 1 ]]; then
    if has_cmd curl && has_cmd git; then
      return 0
    fi
    msg "  🔄 Dependências base não encontradas, reinstalando..."
  fi

  # macOS/Windows chamam brew/winget direto (sem passar por run_with_sudo), então
  # DRY_RUN precisa ser checado aqui -- senão "dry run" roda brew update/winget
  # install de verdade (achado real: era a causa mais provável do Dry Run macOS
  # do CI travar 30min+/6h+, não um loop de menu).
  if is_truthy "$DRY_RUN"; then
    msg "  🔎 (dry-run) instalaria dependências base via $TARGET_OS (brew/winget/apt/dnf/pacman/zypper)"
    BASE_DEPS_INSTALLED=1
    return 0
  fi

  local install_success=0
  case "$TARGET_OS" in
    linux|wsl2)
      install_linux_base_dependencies && install_success=1
      if is_wsl2; then
        msg "  ℹ️  WSL2 detectado - usando configurações Linux com ajustes para Windows"
      fi
      ;;
    macos)
      install_macos_base_dependencies && install_success=1
      ;;
    windows)
      install_windows_base_dependencies && install_success=1
      ;;
  esac

  [[ $install_success -eq 1 ]] && BASE_DEPS_INSTALLED=1
}

install_selected_shells() {
  case "$TARGET_OS" in
    linux|wsl2)
      install_linux_shells
      ;;
    macos)
      install_macos_shells
      ;;
  esac
}

install_selected_gui_apps() {
  case "$TARGET_OS" in
    linux|wsl2)
      install_linux_selected_apps
      ;;
    macos)
      install_macos_selected_apps
      ;;
    windows)
      install_windows_selected_apps
      ;;
  esac
}

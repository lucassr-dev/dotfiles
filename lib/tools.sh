#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091

cargo_smart_install() {
  local crate="$1"
  local display_name="${2:-$crate}"

  if has_cmd cargo-binstall; then
    msg "  📦 Instalando $display_name via binstall (binário)..."
    if run_mutating "cargo binstall $crate" cargo binstall -y "$crate"; then
      INSTALLED_MISC+=("binstall: $crate")
      return 0
    fi
  fi

  msg "  🦀 Instalando $display_name via cargo (compilando, pode demorar)..."
  if run_mutating "cargo install $crate" cargo install "$crate"; then
    INSTALLED_MISC+=("cargo: $crate")
    return 0
  fi

  record_failure "optional" "Falha ao instalar $display_name via cargo"
  return 1
}

ensure_cargo_binstall() {
  has_cmd cargo-binstall && return 0
  has_cmd cargo || return 1

  msg "  📦 Instalando cargo-binstall (acelera instalações futuras)..."
  if download_and_run_script "https://raw.githubusercontent.com/cargo-bins/cargo-binstall/main/install-from-binstall-release.sh" "cargo-binstall" "bash"; then
    export PATH="$HOME/.cargo/bin:$PATH"
    INSTALLED_MISC+=("cargo-binstall: script")
    return 0
  fi
  record_failure "optional" "Falha ao instalar cargo-binstall"
  return 1
}

cli_tool_installed() {
  local tool="$1"
  case "$tool" in
    bat) has_cmd bat || has_cmd batcat ;;
    fd) has_cmd fd || has_cmd fdfind ;;
    eza) has_cmd eza || has_cmd exa ;;
    ripgrep) has_cmd rg ;;
    delta) has_cmd delta ;;
    tealdeer) has_cmd tldr ;;
    yazi) has_cmd yazi ;;
    dust) has_cmd dust ;;
    # No Windows "wt" é o Windows Terminal; lá o worktrunk se instala como git-wt.
    worktrunk) if [[ "${TARGET_OS:-}" == "windows" ]]; then has_cmd git-wt; else has_cmd wt; fi ;;
    *) has_cmd "$tool" ;;
  esac
}

install_selected_cli_tools() {
  [[ ${#SELECTED_CLI_TOOLS[@]} -eq 0 ]] && return 0
  msg "▶ Instalando Ferramentas CLI selecionadas"

  case "$TARGET_OS" in
    linux|wsl2) install_cli_tools_linux ;;
    macos) install_cli_tools_macos ;;
    windows) install_cli_tools_windows ;;
  esac
}

ensure_rust_cargo() {
  if has_cmd cargo; then
    return 0
  fi

  msg "▶ Rust/Cargo não encontrado. Instalando..."

  if download_and_run_script "https://sh.rustup.rs" "Rust" "bash" "" "-y --no-modify-path"; then
    export PATH="$HOME/.cargo/bin:$PATH"
    INSTALLED_MISC+=("rustup: installer script")
    msg "  ✅ Rust/Cargo instalado com sucesso"
    return 0
  else
    record_failure "optional" "Falha ao instalar Rust/Cargo para as ferramentas que precisam dele."
    return 1
  fi
}

install_cli_tools_linux() {
  detect_linux_pkg_manager
  _ensure_catalog_loaded

  local native_batch=()
  local individual_tools=()
  local tool cmd_check best
  local rust_attempted=0 binstall_attempted=0

  for tool in "${SELECTED_CLI_TOOLS[@]}"; do
    if cli_tool_installed "$tool"; then
      msg "  ✅ $tool já instalado"
      continue
    fi

    if [[ -n "${APP_SOURCES[$tool]:-}" ]]; then
      best="$(_get_best_install_method "$tool")"
      if [[ -z "$best" && ",${APP_SOURCES[$tool]}," == *,cargo:* ]] &&
          [[ "$rust_attempted" -eq 0 ]] && ! has_cmd cargo; then
        rust_attempted=1
        ensure_rust_cargo
        best="$(_get_best_install_method "$tool")"
      fi
      if [[ "$best" == cargo:* && "$binstall_attempted" -eq 0 ]]; then
        binstall_attempted=1
        ensure_cargo_binstall
      fi
      case "$best" in
        apt:*|dnf:*|pacman:*|zypper:*) native_batch+=("${best#*:}") ;;
        *) individual_tools+=("$tool") ;;
      esac
    else
      case "$tool" in
        tmux|jq|direnv) native_batch+=("$tool") ;;
        *) warn "Ferramenta CLI '$tool' não encontrada no catálogo" ;;
      esac
    fi
  done

  if [[ ${#native_batch[@]} -gt 0 ]]; then
    msg "  📦 Pacotes do sistema: ${#native_batch[@]} pacotes (${native_batch[*]})"
    install_linux_packages optional "${native_batch[@]}"
  fi

  for tool in "${individual_tools[@]}"; do
    case "$tool" in
      ripgrep) cmd_check="rg" ;;
      tealdeer) cmd_check="tldr" ;;
      worktrunk) cmd_check="wt" ;;
      *) cmd_check="$tool" ;;
    esac
    install_with_priority "$tool" "$cmd_check" optional
  done
}

install_cli_tools_macos() {
  _ensure_catalog_loaded
  local tool cmd_check
  for tool in "${SELECTED_CLI_TOOLS[@]}"; do
    case "$tool" in
      ripgrep) cmd_check="rg" ;;
      tealdeer) cmd_check="tldr" ;;
      worktrunk) cmd_check="wt" ;;
      *) cmd_check="$tool" ;;
    esac

    if cli_tool_installed "$tool"; then
      msg "  ✅ $tool já instalado"
      continue
    fi

    if [[ -n "${APP_SOURCES[$tool]:-}" ]]; then
      install_with_priority "$tool" "$cmd_check" optional
    else
      warn "Ferramenta CLI '$tool' não encontrada no catálogo"
    fi
  done
}

install_cli_tools_windows() {
  _ensure_catalog_loaded
  local tool cmd_check
  for tool in "${SELECTED_CLI_TOOLS[@]}"; do
    case "$tool" in
      ripgrep) cmd_check="rg" ;;
      tealdeer) cmd_check="tldr" ;;
      worktrunk) cmd_check="git-wt" ;;
      tmux)
        warn "tmux não é suportado nativamente no Windows; use WSL."
        continue
        ;;
      *) cmd_check="$tool" ;;
    esac

    if cli_tool_installed "$tool"; then
      msg "  ✅ $tool já instalado"
      continue
    fi

    if [[ -n "${APP_SOURCES[$tool]:-}" ]]; then
      install_with_priority "$tool" "$cmd_check" optional
    else
      warn "Ferramenta CLI '$tool' não encontrada no catálogo"
    fi
  done
}

# Ferramenta que só existe no npm: mesma sequência de dry-run, npm ausente e
# falha registrada que os casos acima fazem um a um.
_npm_global_install() {
  local rotulo="$1" pacote="$2"
  msg "▶ $rotulo"
  if is_truthy "${DRY_RUN:-0}"; then
    msg "  🔎 (dry-run) npm i -g $pacote"
  elif ! has_cmd npm; then
    record_failure "optional" "$pacote requer npm (Node.js): selecione node em Runtimes"
  elif npm i -g "$pacote"; then
    INSTALLED_MISC+=("$pacote: npm")
  else
    record_failure "optional" "Falha ao instalar $pacote via npm"
  fi
}

install_selected_ia_tools() {
  [[ ${#SELECTED_IA_TOOLS[@]} -eq 0 ]] && return 0
  msg "▶ Instalando Ferramentas IA selecionadas"
  print_selection_summary "🤖 Ferramentas IA" "${SELECTED_IA_TOOLS[@]}"

  local tool
  for tool in "${SELECTED_IA_TOOLS[@]}"; do
    case "$tool" in
      spec-kit)
        ensure_uv
        ensure_spec_kit
        ;;
      copilot)
        msg "▶ GitHub Copilot CLI"
        if is_truthy "${DRY_RUN:-0}"; then
          msg "  🔎 (dry-run) instalaria o Copilot CLI (winget no Windows, npm nos demais)"
        elif [[ "$TARGET_OS" == "windows" ]]; then
          winget_install "GitHub.Copilot" "GitHub Copilot CLI" optional
        elif has_cmd npm; then
          msg "  📦 Instalando Copilot CLI via npm..."
          if npm i -g @github/copilot; then
            INSTALLED_MISC+=("copilot: npm")
          else
            record_failure "optional" "Falha ao instalar Copilot CLI via npm"
          fi
        else
          record_failure "optional" "Copilot CLI requer npm (Node.js): selecione node em Runtimes"
        fi
        ;;
      codex)
        msg "▶ Codex CLI"
        if is_truthy "${DRY_RUN:-0}"; then
          msg "  🔎 (dry-run) instalaria Codex CLI via Homebrew/npm"
          continue
        fi
        case "$TARGET_OS" in
          macos)
            if has_cmd brew; then
              brew_install_formula codex optional
            elif has_cmd npm; then
              msg "  📦 Instalando Codex via npm..."
              if npm i -g @openai/codex; then
                INSTALLED_MISC+=("codex: npm")
              else
                record_failure "optional" "Falha ao instalar Codex via npm"
              fi
            else
              warn "Codex requer Homebrew ou npm. Instale Node.js 18+ para usar npm."
            fi
            ;;
          linux|wsl2|windows)
            if has_cmd npm; then
              msg "  📦 Instalando Codex via npm..."
              if npm i -g @openai/codex; then
                INSTALLED_MISC+=("codex: npm")
              else
                record_failure "optional" "Falha ao instalar Codex via npm"
              fi
            else
              warn "Codex requer npm (Node.js 18+). Instale Node.js para usar npm."
            fi
            ;;
        esac
        ;;
      gemini-cli)
        msg "▶ Gemini CLI (Google)"
        if is_truthy "$DRY_RUN"; then
          msg "  🔎 (dry-run) instalaria Gemini CLI via Homebrew/npm"
        else
          case "$TARGET_OS" in
            macos)
              if has_cmd brew; then
                brew_install_formula gemini-cli optional
              elif has_cmd npm; then
                msg "  📦 Instalando Gemini CLI via npm..."
                if npm i -g @google/gemini-cli; then
                  INSTALLED_MISC+=("gemini-cli: npm")
                else
                  record_failure "optional" "Falha ao instalar Gemini CLI via npm"
                fi
              else
                warn "Gemini CLI requer Homebrew ou npm. Instale Node.js 18+ para usar npm."
              fi
              ;;
            linux|wsl2|windows)
              if has_cmd npm; then
                msg "  📦 Instalando Gemini CLI via npm..."
                if npm i -g @google/gemini-cli; then
                  INSTALLED_MISC+=("gemini-cli: npm")
                else
                  record_failure "optional" "Falha ao instalar Gemini CLI via npm"
                fi
              else
                warn "Gemini CLI requer npm (Node.js 18+). Instale Node.js para usar npm."
              fi
              ;;
          esac
        fi
        ;;
      opencode)
        msg "▶ OpenCode"
        if is_truthy "$DRY_RUN"; then
          msg "  🔎 (dry-run) instalaria OpenCode via Homebrew/npm"
        else
          case "$TARGET_OS" in
            macos)
              if has_cmd brew; then
                brew_install_formula opencode optional
              elif has_cmd npm; then
                msg "  📦 Instalando OpenCode via npm..."
                if npm i -g opencode-ai; then
                  INSTALLED_MISC+=("opencode: npm")
                else
                  record_failure "optional" "Falha ao instalar OpenCode via npm"
                fi
              else
                warn "OpenCode requer Homebrew ou npm. Instale Node.js 18+ para usar npm."
              fi
              ;;
            linux|wsl2|windows)
              if has_cmd npm; then
                msg "  📦 Instalando OpenCode via npm..."
                if npm i -g opencode-ai; then
                  INSTALLED_MISC+=("opencode: npm")
                else
                  record_failure "optional" "Falha ao instalar OpenCode via npm"
                fi
              else
                warn "OpenCode requer npm (Node.js 18+). Instale Node.js para usar npm."
              fi
              ;;
          esac
        fi
        ;;
      crush)
        msg "▶ Crush (Charm)"
        if is_truthy "$DRY_RUN"; then
          msg "  🔎 (dry-run) instalaria Crush via npm/winget"
        else
          case "$TARGET_OS" in
            macos|linux|wsl2)
              if has_cmd npm; then
                msg "  📦 Instalando Crush via npm..."
                if npm i -g @charmland/crush; then
                  INSTALLED_MISC+=("crush: npm")
                else
                  record_failure "optional" "Falha ao instalar Crush via npm"
                fi
              else
                warn "Crush requer npm (Node.js 18+). Instale Node.js para usar npm (não há fórmula Homebrew para o Crush)."
              fi
              ;;
            windows)
              if has_cmd winget; then
                msg "  📦 Instalando Crush via winget..."
                if winget install -e --id charmbracelet.crush --accept-package-agreements --accept-source-agreements; then
                  INSTALLED_MISC+=("crush: winget")
                else
                  record_failure "optional" "Falha ao instalar Crush via winget"
                fi
              elif has_cmd npm; then
                msg "  📦 Instalando Crush via npm..."
                if npm i -g @charmland/crush; then
                  INSTALLED_MISC+=("crush: npm")
                else
                  record_failure "optional" "Falha ao instalar Crush via npm"
                fi
              else
                warn "Crush requer winget ou npm. Instale Node.js 18+ para usar npm."
              fi
              ;;
          esac
        fi
        ;;
      claude-code)
        msg "▶ Claude Code"
        case "$TARGET_OS" in
          macos|linux|wsl2)
            msg "  📦 Instalando Claude Code via script oficial..."
            if download_and_run_script "https://claude.ai/install.sh" "Claude Code" "bash"; then
              INSTALLED_MISC+=("claude-code: install.sh")
            else
              record_failure "optional" "Falha ao instalar Claude Code via script"
            fi
            ;;
          windows)
            # NAO usar "irm ... | iex" direto -- isso bypassa REMOTE_SCRIPT_ALLOWLIST/
            # REMOTE_SCRIPT_STRICT/checksum e ignora DRY_RUN (achado de auditoria de
            # segurança: único de 14 install remotos do repo que fazia isso).
            if ! has_cmd powershell; then
              warn "PowerShell não encontrado. Instale Claude Code manualmente."
            elif ! has_cmd curl; then
              record_failure "optional" "curl não encontrado para baixar instalador do Claude Code"
            else
              local _url="https://claude.ai/install.ps1"
              local _host=""
              _host="$(_extract_url_host "$_url")"
              if [[ -z "$_host" ]] || ! _is_trusted_remote_host "$_host"; then
                local _trust_msg="Host remoto não permitido para Claude Code: ${_host:-$_url} (ajuste REMOTE_SCRIPT_ALLOWLIST)"
                if is_truthy "$REMOTE_SCRIPT_STRICT"; then
                  record_failure "critical" "$_trust_msg"
                else
                  warn "$_trust_msg"
                fi
              fi
              if is_truthy "$DRY_RUN"; then
                msg "  🔎 (dry-run) script remoto: Claude Code ($_url)"
              else
                msg "  📦 Instalando Claude Code via PowerShell..."
                local _ps1_script=""
                _ps1_script="$(mktemp --suffix=.ps1 2>/dev/null || mktemp).ps1"
                if curl -fsSL --proto '=https' --tlsv1.2 --retry 3 --retry-delay 1 "$_url" -o "$_ps1_script" \
                   && _verify_remote_script_checksum "$_ps1_script" "Claude Code" "" \
                   && powershell -NoProfile -ExecutionPolicy Bypass -File "$_ps1_script"; then
                  INSTALLED_MISC+=("claude-code: install.ps1")
                else
                  record_failure "optional" "Falha ao instalar Claude Code via PowerShell"
                fi
                rm -f "$_ps1_script"
              fi
            fi
            ;;
        esac

        # Ferramentas complementares do ecossistema Claude Code (nao vem do
        # instalador oficial acima): graphify (knowledge graph), notebooklm-py
        # (video/fontes), obsidian-skills (skills globais via npx). Mesmo
        # esquema multi-OS que uv/npx ja usam no resto do repo -- ver
        # shared/claude/README.md e o repo irmao claude-code-template pro
        # historico completo dessa integracao.
        if is_truthy "$DRY_RUN"; then
          msg "  🔎 (dry-run) instalaria graphify + notebooklm-py (via uv) e obsidian-skills (via npx)"
        else
          ensure_uv
          if has_cmd uv; then
            msg "  📦 Instalando graphify..."
            if uv tool install graphifyy >/dev/null 2>&1; then
              INSTALLED_MISC+=("graphify: uv tool")
              ("$HOME/.local/bin/graphify" install >/dev/null 2>&1 || graphify install >/dev/null 2>&1) || warn "graphify instalado, mas 'graphify install' falhou -- rode manualmente (pode precisar reabrir o terminal pro PATH atualizar)"
            else
              record_failure "optional" "Falha ao instalar graphify via uv"
            fi

            msg "  📦 Instalando notebooklm-py..."
            if uv tool install "notebooklm-py[browser]" >/dev/null 2>&1; then
              INSTALLED_MISC+=("notebooklm-py: uv tool")
              msg "  ℹ️  Rode 'notebooklm login' depois -- OAuth Google é manual por máquina"
            else
              record_failure "optional" "Falha ao instalar notebooklm-py via uv"
            fi
          else
            warn "uv não disponível -- pulando graphify/notebooklm-py"
          fi

          if has_cmd npx; then
            msg "  📦 Instalando obsidian-skills (global)..."
            if npx skills add kepano/obsidian-skills -g -y >/dev/null 2>&1; then
              INSTALLED_MISC+=("obsidian-skills: npx skills add")
            else
              record_failure "optional" "Falha ao instalar obsidian-skills via npx"
            fi
          else
            warn "npx não encontrado -- pulando obsidian-skills (precisa de Node.js)"
          fi
        fi
        ;;
      aider)
        msg "▶ Aider (AI Pair Programming)"
        ensure_uv
        if has_cmd uv; then
          msg "  📦 Instalando Aider via uv..."
          if uv tool install aider-chat; then
            INSTALLED_MISC+=("aider: uv tool")
          else
            record_failure "optional" "Falha ao instalar Aider via uv"
          fi
        elif has_cmd pipx; then
          msg "  📦 Instalando Aider via pipx..."
          if pipx install aider-chat; then
            INSTALLED_MISC+=("aider: pipx")
          else
            record_failure "optional" "Falha ao instalar Aider via pipx"
          fi
        else
          warn "Aider requer uv ou pipx. Instale Python e uv primeiro."
        fi
        ;;
      # goose virou binário Rust da Agentic AI Foundation (aaif-goose/goose).
      # O pacote Python goose-ai (uv/pipx) era o legado e saiu.
      # Doc: https://goose-docs.ai/docs/getting-started/installation
      goose)
        msg "▶ goose CLI (Agentic AI Foundation)"
        if is_truthy "${DRY_RUN:-0}"; then
          msg "  🔎 (dry-run) instalaria o goose CLI (winget, brew ou script oficial)"
        elif [[ "$TARGET_OS" == "windows" ]]; then
          winget_install "AgenticAIFoundation.gooseCLI" "goose CLI" optional
        elif has_cmd brew; then
          brew_install_formula block-goose-cli optional
        elif CONFIGURE=false download_and_run_script "https://github.com/aaif-goose/goose/releases/download/stable/download_cli.sh" "goose CLI" "bash"; then
          INSTALLED_MISC+=("goose: script oficial")
        fi
        ;;
      # Sucessor do Gemini CLI para uso individual (o gemini-cli segue para o
      # Gemini Code Assist corporativo). Doc: https://antigravity.google/docs/getting-started
      antigravity-cli)
        msg "▶ Antigravity CLI (agy)"
        if is_truthy "${DRY_RUN:-0}"; then
          msg "  🔎 (dry-run) instalaria o Antigravity CLI (winget, brew cask ou script oficial)"
        elif [[ "$TARGET_OS" == "windows" ]]; then
          winget_install "Google.AntigravityCLI" "Antigravity CLI" optional
        elif [[ "$TARGET_OS" == "macos" ]] && has_cmd brew; then
          brew_install_cask antigravity-cli optional
        elif download_and_run_script "https://antigravity.google/cli/install.sh" "Antigravity CLI" "bash"; then
          INSTALLED_MISC+=("antigravity-cli: script oficial")
        fi
        ;;
      promptfoo)
        msg "▶ Promptfoo (LLM eval framework)"
        if is_truthy "${DRY_RUN:-0}"; then
          msg "  🔎 (dry-run) instalaria promptfoo via npm"
        elif has_cmd npm; then
          msg "  📦 Instalando promptfoo via npm..."
          if npm i -g promptfoo; then
            INSTALLED_MISC+=("promptfoo: npm")
          else
            record_failure "optional" "Falha ao instalar promptfoo via npm"
          fi
        elif has_cmd brew; then
          brew_install_formula promptfoo optional
        else
          warn "promptfoo requer npm (Node.js) ou Homebrew. Instale Node primeiro."
        fi
        ;;
      repomix)         _npm_global_install "Repomix (repo como contexto para LLM)" repomix ;;
      ccusage)         _npm_global_install "ccusage (tokens e custo de Claude Code/Codex)" ccusage ;;
      rulesync)        _npm_global_install "rulesync (regras e MCP para todos os agentes)" rulesync ;;
      sandbox-runtime) _npm_global_install "sandbox-runtime (srt, sandbox para agentes)" @anthropic-ai/sandbox-runtime ;;
      llm)
        msg "▶ llm (chamada de modelo via pipe/script)"
        if is_truthy "$DRY_RUN"; then
          msg "  🔎 (dry-run) instalaria llm via Homebrew/uv/pipx"
        elif [[ "$TARGET_OS" == "macos" ]] && has_cmd brew; then
          brew_install_formula llm optional
        else
          ensure_uv
          if has_cmd uv; then
            msg "  📦 Instalando llm via uv..."
            if uv tool install llm; then
              INSTALLED_MISC+=("llm: uv tool")
            else
              record_failure "optional" "Falha ao instalar llm via uv"
            fi
          elif has_cmd pipx; then
            msg "  📦 Instalando llm via pipx..."
            if pipx install llm; then
              INSTALLED_MISC+=("llm: pipx")
            else
              record_failure "optional" "Falha ao instalar llm via pipx"
            fi
          else
            warn "llm requer Homebrew (macOS), uv ou pipx. Instale Python e uv primeiro."
          fi
        fi
        ;;
      ollama)
        msg "▶ Ollama (Runtime LLM Local)"
        case "$TARGET_OS" in
          linux|macos|wsl2)
            msg "  📦 Instalando Ollama via script oficial..."
            if download_and_run_script "https://ollama.com/install.sh" "Ollama" "sh"; then
              INSTALLED_MISC+=("ollama: install.sh")
            else
              record_failure "optional" "Falha ao instalar Ollama via script"
            fi
            ;;
          windows)
            winget_install "Ollama.Ollama" "Ollama" optional
            ;;
        esac
        ;;
    esac
  done
}

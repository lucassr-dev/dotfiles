#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091

# ═══════════════════════════════════════════════════════════
# Timeout portável
# ═══════════════════════════════════════════════════════════
run_with_timeout() {
  local seconds="$1"
  shift
  if has_cmd timeout; then
    timeout "$seconds" "$@"
  elif has_cmd gtimeout; then
    gtimeout "$seconds" "$@"
  else
    "$@"
  fi
}

# ═══════════════════════════════════════════════════════════
# Variáveis globais para Nerd Fonts
# ═══════════════════════════════════════════════════════════

NERD_FONTS_VERSION="${NERD_FONTS_VERSION:-latest}"
NERD_FONTS_BASE_URL="https://github.com/ryanoasis/nerd-fonts/releases/download"

NERD_FONTS_POPULAR=(
  "FiraCode"
  "JetBrainsMono"
  "Hack"
  "Meslo"
  "RobotoMono"
  "SourceCodePro"
  "UbuntuMono"
  "CascadiaCode"
  "Inconsolata"
  "Noto"
)

NERD_FONTS_ALL=(
  "0xProto"
  "3270"
  "Agave"
  "AnonymousPro"
  "Arimo"
  "AurulentSansMono"
  "BitstreamVeraSansMono"
  "CascadiaCode"
  "CodeNewRoman"
  "ComicShannsMono"
  "Cousine"
  "DaddyTimeMono"
  "DejaVuSansMono"
  "DroidSansMono"
  "EnvyCodeR"
  "FantasqueSansMono"
  "FiraCode"
  "FiraMono"
  "GeistMono"
  "Go-Mono"
  "Gohu"
  "Hack"
  "Hasklig"
  "HeavyData"
  "Hermit"
  "iA-Writer"
  "IBMPlexMono"
  "Inconsolata"
  "InconsolataGo"
  "InconsolataLGC"
  "IntelOneMono"
  "Iosevka"
  "IosevkaTerm"
  "JetBrainsMono"
  "Lekton"
  "LiberationMono"
  "Lilex"
  "MapleMono-NF"
  "Meslo"
  "Monaspace"
  "Monofur"
  "Monoid"
  "Mononoki"
  "MPlus"
  "NerdFontsSymbolsOnly"
  "Noto"
  "OpenDyslexic"
  "Overpass"
  "ProFont"
  "ProggyClean"
  "Recursive"
  "RobotoMono"
  "ShareTechMono"
  "SourceCodePro"
  "SpaceMono"
  "Terminus"
  "Tinos"
  "Ubuntu"
  "UbuntuMono"
  "UbuntuSans"
  "VictorMono"
)

declare -a SELECTED_NERD_FONTS=()

# ═══════════════════════════════════════════════════════════
# Funções auxiliares para instalação de fontes
# ═══════════════════════════════════════════════════════════

get_fonts_dir() {
  case "$TARGET_OS" in
    linux|wsl2)
      echo "${XDG_DATA_HOME:-$HOME/.local/share}/fonts"
      ;;
    macos)
      echo "$HOME/Library/Fonts"
      ;;
    windows)
      echo "$(win_env_path LOCALAPPDATA "$HOME/AppData/Local")/Microsoft/Windows/Fonts"
      ;;
    *)
      echo "$HOME/.fonts"
      ;;
  esac
}

ensure_fonts_dir() {
  local fonts_dir
  fonts_dir="$(get_fonts_dir)"

  if [[ ! -d "$fonts_dir" ]]; then
    if is_truthy "$DRY_RUN"; then
      msg "  🔎 (dry-run) criaria o diretorio de fontes: $fonts_dir"
      return 0
    fi
    msg "  📁 Criando diretório de fontes: $fonts_dir"
    mkdir -p "$fonts_dir" || {
      record_failure "optional" "Falha ao criar diretório de fontes: $fonts_dir"
      return 1
    }
  fi

  return 0
}

_windows_font_extractor_available() {
  [[ "${TARGET_OS:-}" == windows ]] && has_cmd powershell.exe && has_cmd cygpath
}

_extract_font_archive() {
  local archive="$1" destination="$2"
  if has_cmd unzip; then
    run_with_timeout 60 unzip -qo "$archive" -d "$destination"
  elif _windows_font_extractor_available; then
    local archive_windows destination_windows
    archive_windows=$(cygpath -aw "$archive") || return 1
    destination_windows=$(cygpath -aw "$destination") || return 1
    DOTFILES_ZIP_ARCHIVE="$archive_windows" DOTFILES_ZIP_DESTINATION="$destination_windows" \
      run_with_timeout 60 powershell.exe -NoProfile -NonInteractive -Command '
        $ErrorActionPreference = "Stop"
        Expand-Archive -LiteralPath $env:DOTFILES_ZIP_ARCHIVE -DestinationPath $env:DOTFILES_ZIP_DESTINATION -Force
      ' </dev/null
  else
    return 1
  fi
}

download_and_install_font() {
  # Gate unico de DRY_RUN para toda a fonte: o download, o unzip e a copia para
  # o diretorio de fontes acontecem dentro desta funcao. Gatear aqui evita
  # espalhar a checagem por cada um dos tres, e mantem o formato de mensagem
  # que o resto do instalador usa.
  if is_truthy "$DRY_RUN"; then
    msg "  🔎 (dry-run) baixaria e instalaria a fonte: ${1:-?}"
    return 0
  fi

  local font_name="$1"
  local fonts_dir
  fonts_dir="$(get_fonts_dir)"

  local latest_url="https://github.com/ryanoasis/nerd-fonts/releases/latest/download/${font_name}.zip"
  local version_url="$NERD_FONTS_BASE_URL/$NERD_FONTS_VERSION/${font_name}.zip"
  local primary_url="$latest_url"
  local fallback_url="$version_url"
  if [[ "$NERD_FONTS_VERSION" != "latest" ]]; then
    primary_url="$version_url"
    fallback_url="$latest_url"
  fi
  # Maple Mono não está no pacote do Nerd Fonts: a variante NF vem pronta do
  # próprio projeto (releases/latest é sempre o último release estável).
  if [[ "$font_name" == "MapleMono-NF" ]]; then
    primary_url="https://github.com/subframe7536/maple-font/releases/latest/download/MapleMono-NF.zip"
    fallback_url="$primary_url"
  fi
  local temp_zip="/tmp/${font_name}.zip"
  local temp_dir="/tmp/nerd-fonts-${font_name}"

  rm -rf "$temp_zip" "$temp_dir" 2>/dev/null

  if ! run_with_timeout "$CURL_TIMEOUT_NORMAL" curl -fsSL --max-time "$CURL_TIMEOUT_NORMAL" "$primary_url" -o "$temp_zip"; then
    if [[ "$fallback_url" != "$primary_url" ]]; then
      msg "  ⚠️  URL de versão falhou, tentando latest..."
    fi
    if ! run_with_timeout "$CURL_TIMEOUT_NORMAL" curl -fsSL --max-time "$CURL_TIMEOUT_NORMAL" "$fallback_url" -o "$temp_zip"; then
      warn "Falha ao baixar $font_name"
      rm -f "$temp_zip" 2>/dev/null
      return 1
    fi
  fi

  if [[ ! -f "$temp_zip" ]] || [[ ! -s "$temp_zip" ]]; then
    warn "Arquivo de $font_name vazio ou não encontrado"
    rm -f "$temp_zip" 2>/dev/null
    return 1
  fi

  mkdir -p "$temp_dir"

  # -q obrigatorio: sem ele o unzip imprime uma linha "inflating:" por arquivo,
  # e um pacote de Nerd Font tem mais de cem. Como os downloads rodam em ate 8
  # jobs paralelos (MAX_PARALLEL_DOWNLOADS), a saida de varios unzip chega
  # intercalada ao mesmo tee e ao mesmo terminal.
  #
  # Em Set/2026 isso derrubou o terminal do dono no meio de uma instalacao real:
  # o log parou de crescer no meio do unzip do Meslo, sem erro e sem conclusao,
  # e a janela inteira fechou. A saida nao tinha valor nenhum — o script ja
  # reporta o resultado por fonte.
  if _extract_font_archive "$temp_zip" "$temp_dir"; then
    local font_count=0
    while IFS= read -r -d '' font_file; do
      cp -f "$font_file" "$fonts_dir/" 2>/dev/null && ((font_count++))
    done < <(find "$temp_dir" -type f \( -iname '*.ttf' -o -iname '*.otf' \) -print0 2>/dev/null)

    if [[ $font_count -gt 0 ]]; then
      INSTALLED_MISC+=("nerd-font: $font_name")
    else
      warn "Nenhum arquivo de fonte encontrado em $font_name"
      rm -rf "$temp_zip" "$temp_dir" 2>/dev/null
      return 1
    fi
  else
    warn "Falha ao extrair $font_name"
    rm -rf "$temp_zip" "$temp_dir" 2>/dev/null
    return 1
  fi

  rm -rf "$temp_zip" "$temp_dir" 2>/dev/null
  return 0
}

# Fonte copiada para %LOCALAPPDATA%\Microsoft\Windows\Fonts só carrega se tiver
# um valor em HKCU\...\Fonts apontando para o arquivo. Sem isso o Windows
# Terminal cai na fonte padrão e os ícones do Starship/eza saem quebrados.
# Pula arquivos que já têm entrada (fontes instaladas pelo próprio Windows).
# DOTFILES_FONT_REG_KEY existe para o teste não tocar no registro real.
register_windows_fonts() {
  if is_truthy "${DRY_RUN:-0}"; then
    msg "  🔎 (dry-run) registraria as fontes de $(get_fonts_dir) no HKCU"
    return 0
  fi
  if ! has_cmd powershell.exe || ! has_cmd cygpath; then
    msg "  ℹ️  Reinicie a sessão do Windows para ver as novas fontes"
    return 0
  fi
  local fonts_win key out
  fonts_win="$(cygpath -w "$(get_fonts_dir)")"
  key="${DOTFILES_FONT_REG_KEY:-HKCU:\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Fonts}"
  msg "  🔄 Registrando fontes no Windows (HKCU)..."
  if ! out="$(FONTS_DIR="$fonts_win" FONTS_KEY="$key" powershell.exe -NoProfile -ExecutionPolicy Bypass -Command '
      $ErrorActionPreference = "Stop"
      $key = $env:FONTS_KEY
      if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
      $props = Get-ItemProperty -Path $key
      $jaRegistrados = @{}
      foreach ($p in $props.PSObject.Properties) {
        if ($p.Name -notlike "PS*" -and $p.Value -is [string]) { $jaRegistrados[[IO.Path]::GetFileName($p.Value).ToLower()] = $true }
      }
      $novos = 0
      Get-ChildItem -LiteralPath $env:FONTS_DIR -File | Where-Object { $_.Extension -in ".ttf", ".otf" } | ForEach-Object {
        if (-not $jaRegistrados.ContainsKey($_.Name.ToLower())) {
          $tipo = if ($_.Extension -eq ".otf") { "OpenType" } else { "TrueType" }
          New-ItemProperty -Path $key -Name ($_.BaseName + " (" + $tipo + ")") -Value $_.FullName -PropertyType String -Force | Out-Null
          $novos++
        }
      }
      Write-Output $novos' 2>&1 | tr -d '\r')"; then
    warn "Falha ao registrar fontes no HKCU: ${out}"
    return 1
  fi
  msg "  ✅ Fontes registradas: ${out##*$'\n'} nova(s)"
}

refresh_font_cache() {
  case "$TARGET_OS" in
    linux|wsl2)
      if has_cmd fc-cache; then
        run_mutating "fc-cache -f $(get_fonts_dir)" fc-cache -f "$(get_fonts_dir)" >/dev/null 2>&1 || true
      fi
      ;;
    macos)
      # atsutil (Apple Type Services) regenera o banco de fontes do user
      if has_cmd atsutil; then
        msg "  🔄 Atualizando cache de fontes (atsutil)..."
        atsutil databases -removeUser >/dev/null 2>&1 || true
      else
        msg "  ℹ️  atsutil indisponível; reinicie aplicativos para ver as novas fontes"
      fi
      ;;
    windows)
      register_windows_fonts
      ;;
  esac
}

# ═══════════════════════════════════════════════════════════
# Tela de informação sobre Nerd Fonts
# ═══════════════════════════════════════════════════════════

show_nerd_fonts_info() {
  show_section_header "🔤 NERD FONTS - Fontes com Ícones e Símbolos"

  msg "Nerd Fonts são fontes patcheadas com milhares de ícones e símbolos."
  msg ""
  msg "⚠️  Por que são essenciais:"
  msg ""
  msg "  • Temas de shell (Starship, Oh My Zsh, Oh My Posh) usam ícones"
  msg "  • Terminais modernos (Ghostty, Kitty, Alacritty) exibem símbolos"
  msg "  • IDEs e editores (VS Code, Neovim) mostram file icons"
  msg "  • Ferramentas CLI (eza, lsd, bat) usam ícones coloridos"
  msg "  • Sem elas, você verá '�' ou '?' no lugar de ícones, temas podem quebrar"
  msg ""
  msg "📦 Onde serão instaladas:"
  msg ""

  case "$TARGET_OS" in
    linux|wsl2)
      msg "  • Linux/WSL2: ~/.local/share/fonts (user fonts directory)"
      ;;
    macos)
      msg "  • macOS: ~/Library/Fonts (user Library folder)"
      ;;
    windows)
      msg "  • Windows: %LOCALAPPDATA%\\Microsoft\\Windows\\Fonts (AppData\\Local)"
      ;;
  esac

  msg ""
  msg "🎨 Fontes recomendadas:"
  msg ""
  msg "  • FiraCode       - Ligaduras elegantes, muito popular"
  msg "  • JetBrainsMono  - Ótima legibilidade, feita para código"
  msg "  • Hack           - Limpa e clara, boa para terminais"
  msg "  • Meslo          - Derivada da Menlo, excelente no macOS"
  msg "  • CascadiaCode   - Moderna, feita pela Microsoft"
  msg ""
}

# ═══════════════════════════════════════════════════════════
# Seleção de Nerd Fonts
# ═══════════════════════════════════════════════════════════

ask_nerd_fonts() {
  while true; do
    SELECTED_NERD_FONTS=()
    clear_screen
    show_nerd_fonts_info

    msg ""
    msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    msg "  🎯 ESCOLHA SUAS FONTES"
    msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    msg ""
    msg "Escolha uma das opções:"
    msg ""
    msg "  1) Instalar apenas fontes recomendadas (5 fontes mais populares)"
    msg "  2) Escolher fontes manualmente (lista completa)"
    msg "  3) Instalar todas as fontes disponíveis (~2GB)"
    msg "  4) Pular instalação de fontes"
    msg ""

    local choice=""
    local selection_done=0
    while [[ $selection_done -eq 0 ]]; do
      if ! read -r -p "  Digite 1, 2, 3 ou 4: " choice; then
        if [[ ! -t 0 ]]; then
          msg "  ℹ️  Entrada não interativa detectada. Pulando instalação de Nerd Fonts."
          choice="4"
        else
          choice=""
        fi
      fi
      case "$choice" in
        1)
          SELECTED_NERD_FONTS=("FiraCode" "JetBrainsMono" "Hack" "Meslo" "CascadiaCode")
          selection_done=1
          ;;
        2)
          msg ""
          select_multiple_items "🔤 Selecione as Nerd Fonts que deseja instalar" SELECTED_NERD_FONTS "${NERD_FONTS_ALL[@]}"
          selection_done=1
          ;;
        3)
          msg ""
          msg "  ⚠️  AVISO: Instalar todas as fontes baixará ~2GB de dados!"
          msg ""
          echo -e "  ${UI_CYAN}Enter${UI_RESET} para confirmar  │  ${UI_YELLOW}P${UI_RESET} para voltar"
          local confirm_all
          read -r -p "  → " confirm_all
          if [[ "${confirm_all,,}" != "p" ]]; then
            SELECTED_NERD_FONTS=("${NERD_FONTS_ALL[@]}")
            selection_done=1
          fi
          ;;
        4)
          SELECTED_NERD_FONTS=()
          selection_done=1
          ;;
        *)
          msg "  ⚠️  Opção inválida. Digite 1, 2, 3 ou 4."
          ;;
      esac
    done

    local fonts_summary=()
    if [[ ${#SELECTED_NERD_FONTS[@]} -gt 0 ]]; then
      fonts_summary=("${SELECTED_NERD_FONTS[@]}")
    else
      fonts_summary=("(nenhuma)")
    fi

    if confirm_selection "🔤 Nerd Fonts" "${fonts_summary[@]}"; then
      break
    fi
  done
}

# ═══════════════════════════════════════════════════════════
# Instalação das Nerd Fonts selecionadas
# ═══════════════════════════════════════════════════════════

install_nerd_fonts() {
  [[ ${#SELECTED_NERD_FONTS[@]} -eq 0 ]] && return 0

  local total_fonts=${#SELECTED_NERD_FONTS[@]}

  msg "▶ Instalando Nerd Fonts"
  msg "  📍 Versão: $NERD_FONTS_VERSION"
  msg "  📂 Destino: $(get_fonts_dir)"
  msg "  📊 Total: $total_fonts fonte(s)"
  msg ""

  if is_truthy "$DRY_RUN"; then
    local preview_font
    for preview_font in "${SELECTED_NERD_FONTS[@]}"; do
      download_and_install_font "$preview_font"
    done
    return 0
  fi

  if [[ $total_fonts -gt 10 && -t 0 ]] && ! is_noninteractive; then
    warn "⚠️  Você selecionou $total_fonts fontes. Isso pode demorar alguns minutos."
    warn "    Cada fonte tem ~20-50MB e precisa ser baixada e extraída."
    msg ""
    echo -e "  ${UI_CYAN}Enter${UI_RESET} para continuar  │  ${UI_YELLOW}P${UI_RESET} para pular"
    local continue_choice
    read -r -p "  → " continue_choice || return 0
    if [[ "${continue_choice,,}" == "p" ]]; then
      msg "  ⏭️  Instalação de fontes cancelada pelo usuário"
      return 0
    fi
    msg ""
  fi

  if ! has_cmd curl; then
    record_failure "critical" "curl não encontrado - necessário para download de fontes" "Instale: sudo apt-get install -y curl"
    return 1
  fi

  if ! has_cmd unzip && ! _windows_font_extractor_available; then
    if [[ "${TARGET_OS:-}" == "macos" ]] && has_cmd brew; then
      brew_install_formula unzip optional
    fi
    if ! has_cmd unzip; then
      record_failure "critical" "Nenhum extrator ZIP disponível para as fontes." "Instale unzip ou use Git Bash com Windows PowerShell."
      return 1
    fi
  fi

  ensure_fonts_dir || return 1

  local MAX_PARALLEL=${MAX_PARALLEL_DOWNLOADS:-8}
  local results_file="/tmp/dotfiles-fonts-results-$$"
  : > "$results_file"

  _download_font_job() {
    local font="$1"
    local rfile="$2"
    if download_and_install_font "$font"; then
      echo "OK:$font" >> "$rfile"
    else
      # Retry único para falhas transitórias de rede/CDN.
      sleep 1
      if download_and_install_font "$font"; then
        echo "OK:$font" >> "$rfile"
      else
        echo "FAIL:$font" >> "$rfile"
      fi
    fi
  }

  msg "  ⚡ Baixando $total_fonts fontes ($MAX_PARALLEL simultâneas)..."
  msg ""

  local -a pids=()
  for font in "${SELECTED_NERD_FONTS[@]}"; do
    _download_font_job "$font" "$results_file" &
    pids+=($!)

    if [[ ${#pids[@]} -ge $MAX_PARALLEL ]]; then
      wait "${pids[0]}" 2>/dev/null || true
      pids=("${pids[@]:1}")
    fi
  done

  for pid in "${pids[@]}"; do
    wait "$pid" 2>/dev/null || true
  done

  local installed_count=0
  local failed_count=0
  while IFS= read -r line; do
    case "$line" in
      OK:*)
        ((installed_count++))
        local fname="${line#OK:}"
        INSTALLED_MISC+=("nerd-font: $fname")
        ;;
      FAIL:*)
        ((failed_count++))
        local fname="${line#FAIL:}"
        record_failure "optional" "Falha ao instalar fonte: $fname"
        ;;
    esac
  done < "$results_file"

  rm -f "$results_file" 2>/dev/null

  msg ""
  msg "  📊 Resumo da instalação:"
  msg "    ✅ Instaladas: $installed_count"
  [[ $failed_count -gt 0 ]] && msg "    ❌ Falharam: $failed_count"
  msg ""

  refresh_font_cache

  msg "  ✅ Instalação de Nerd Fonts concluída!"
  msg ""
}

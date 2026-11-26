#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091

# ═══════════════════════════════════════════════════════════
# Funções de suporte para winget
# ═══════════════════════════════════════════════════════════

# O winget grava o PATH novo no registro, mas o Git Bash em execução continua
# com o PATH antigo: sem isto, code, mise e os CLIs portáteis instalados nesta
# sessão ficam invisíveis e as etapas seguintes (extensões do VS Code,
# runtimes) são puladas com um aviso. Relê Máquina + Usuário e expande %VAR%.
refresh_windows_path() {
  has_cmd powershell.exe || return 0
  has_cmd cygpath || return 0
  local win_path unix_path
  win_path="$(powershell.exe -NoProfile -Command '[Environment]::ExpandEnvironmentVariables([Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [Environment]::GetEnvironmentVariable("Path","User"))' 2>/dev/null | tr -d '\r')"
  [[ -n "$win_path" ]] || return 0
  unix_path="$(cygpath -u -p "$win_path" 2>/dev/null)" || return 0
  PATH="$(printf '%s' "$PATH:$unix_path" | awk -v RS=: -v ORS=: 'length && !seen[$0]++' | sed 's/:$//')"
  export PATH
  hash -r
}

winget_install() {
  # Gate de DRY_RUN. Ate Set/2026 nenhuma das funcoes de instalacao de app GUI em Windows/macOS tinha um: o gate so existia uma camada acima, em install_prerequisites, que cobre so as dependencias base. Um DRY_RUN=1 interativo com apps selecionados instalava de verdade. No Linux isso nao acontecia porque tudo passa por run_with_sudo, que ja checa.
  if is_truthy "${DRY_RUN:-0}"; then
    msg "  🔎 (dry-run) winget_install $*"
    return 0
  fi

  local package_id="$1"
  local friendly_name="$2"
  local level="${3:-optional}"

  if ! has_cmd winget; then
    record_failure "$level" "winget não disponível; não foi possível instalar $friendly_name"
    return
  fi

  if winget list --id "$package_id" -e --source winget 2>/dev/null | tr -d '\r' | grep -Fq "$package_id"; then
    msg "  🔄 Atualizando $friendly_name via winget..."
    if winget upgrade --id "$package_id" -e --source winget --accept-source-agreements --accept-package-agreements --disable-interactivity; then
      INSTALLED_MISC+=("winget: $friendly_name (upgrade)")
    fi
    return 0
  fi

  msg "  📦 Instalando $friendly_name via winget..."
  if winget install --id "$package_id" -e --source winget --accept-source-agreements --accept-package-agreements --disable-interactivity; then
    INSTALLED_MISC+=("winget: $friendly_name")
    refresh_windows_path
  else
    record_failure "$level" "Falha ao instalar via winget: $friendly_name ($package_id)"
  fi
}

_choco_pkg_installed() {
  local pkg="$1"
  has_cmd choco || return 1
  choco list --local-only --exact "$pkg" --limit-output 2>/dev/null | grep -Fq "${pkg}|"
}

_choco_install_or_upgrade() {
  # Gate de DRY_RUN — ver nota em winget_install.
  if is_truthy "${DRY_RUN:-0}"; then
    msg "  🔎 (dry-run) _choco_install_or_upgrade $*"
    return 0
  fi

  local pkg="$1"
  if _choco_pkg_installed "$pkg"; then
    choco upgrade "$pkg" -y >/dev/null 2>&1 || true
  else
    choco install "$pkg" -y >/dev/null 2>&1 || true
  fi
}

_scoop_pkg_installed() {
  local pkg="$1"
  has_cmd scoop || return 1
  scoop list "$pkg" 2>/dev/null | awk 'NR>1 {print $1}' | grep -Fxq "$pkg"
}

_scoop_install_or_update() {
  # Gate de DRY_RUN — ver nota em winget_install.
  if is_truthy "${DRY_RUN:-0}"; then
    msg "  🔎 (dry-run) _scoop_install_or_update $*"
    return 0
  fi

  local pkg="$1"
  if _scoop_pkg_installed "$pkg"; then
    scoop update "$pkg" >/dev/null 2>&1 || true
  else
    scoop install "$pkg" >/dev/null 2>&1 || true
  fi
}

_windows_install_fallback_pkg() {
  local friendly="$1"
  local cmd_check="$2"
  local choco_pkg="$3"
  local scoop_pkg="$4"
  local level="${5:-optional}"
  local attempted=0

  if has_cmd "$cmd_check"; then
    msg "  ✅ $friendly já instalado"
    return 0
  fi

  if has_cmd choco && [[ -n "$choco_pkg" ]]; then
    attempted=1
    msg "  📦 Tentando $friendly via chocolatey..."
    _choco_install_or_upgrade "$choco_pkg"
    if has_cmd "$cmd_check"; then
      INSTALLED_MISC+=("choco: $friendly")
      return 0
    fi
  fi

  if has_cmd scoop && [[ -n "$scoop_pkg" ]]; then
    attempted=1
    msg "  📦 Tentando $friendly via scoop..."
    _scoop_install_or_update "$scoop_pkg"
    if has_cmd "$cmd_check"; then
      INSTALLED_MISC+=("scoop: $friendly")
      return 0
    fi
  fi

  if [[ $attempted -eq 0 ]]; then
    record_failure "$level" "$friendly não instalado: winget/choco/scoop indisponíveis"
  else
    record_failure "$level" "Falha ao instalar $friendly via choco/scoop"
  fi
  return 1
}

# ═══════════════════════════════════════════════════════════
# Instalação de dependências base no Windows
# ═══════════════════════════════════════════════════════════

install_windows_base_dependencies() {
  msg "▶ Verificando dependências Windows"

  if has_cmd winget; then
    msg "  🔄 Atualizando fontes do winget..."
    if winget source update --accept-source-agreements; then
      INSTALLED_MISC+=("winget: source update")
    fi

    winget_install "Git.Git" "Git" "critical"
    winget_install "Microsoft.PowerShell" "PowerShell 7" "critical"
    winget_install "Microsoft.WindowsTerminal" "Windows Terminal" "critical"
    winget_install "ImageMagick.ImageMagick" "ImageMagick" "optional"
    winget_install "junegunn.fzf" "fzf" "critical"
    winget_install "charmbracelet.gum" "gum" "optional"

    if ! has_cmd curl; then
      msg "  📦 curl não encontrado, instalando..."
      winget_install "cURL.cURL" "curl" "critical"
    fi
    return 0
  fi

  warn "winget não encontrado. Usando fallback via chocolatey/scoop para dependências base."
  if ! has_cmd choco && ! has_cmd scoop; then
    record_failure "critical" "winget/choco/scoop indisponíveis. Não foi possível instalar dependências base no Windows."
    return 1
  fi

  _windows_install_fallback_pkg "Git" git git git critical
  _windows_install_fallback_pkg "Windows Terminal" wt microsoft-windows-terminal windows-terminal optional || true
  _windows_install_fallback_pkg "ImageMagick" magick imagemagick imagemagick optional
  _windows_install_fallback_pkg "fzf" fzf fzf fzf critical
  _windows_install_fallback_pkg "gum" gum gum gum optional
  if ! has_cmd curl; then
    _windows_install_fallback_pkg "curl" curl curl curl critical
  fi

  return 0
}

install_ruby_windows() {
  if has_cmd ruby; then
    msg "  ✅ Ruby já disponível no sistema"
    return 0
  fi

  local installed=0
  # RubyInstaller já inclui DevKit com MSYS2 (libffi, openssl, etc)
  if has_cmd winget; then
    winget_install RubyInstallerTeam.RubyWithDevKit.3.4 "Ruby+DevKit" optional
    has_cmd ruby && installed=1
  fi

  if [[ $installed -eq 0 ]] && has_cmd choco; then
    _choco_install_or_upgrade ruby
    has_cmd ruby && installed=1
  fi

  if [[ $installed -eq 0 ]] && has_cmd scoop; then
    scoop install ruby 2>/dev/null && has_cmd ruby && installed=1
  fi

  if [[ $installed -eq 1 ]]; then
    msg "  ✅ Ruby (latest) instalado no Windows (winget/choco/scoop)"
    return 0
  fi

  record_failure "optional" "Ruby não instalado no Windows: winget/choco/scoop indisponíveis ou falharam"
  return 1
}

install_php_windows() {
  if has_cmd php; then
    msg "  ✅ PHP já disponível no sistema"
    return 0
  fi

  local installed=0
  if has_cmd winget; then
    winget_install PHP.PHP.8.4 "PHP" optional
    has_cmd php && installed=1
  fi

  if [[ $installed -eq 0 ]] && has_cmd choco; then
    _choco_install_or_upgrade php
    has_cmd php && installed=1
  fi

  if [[ $installed -eq 1 ]]; then
    msg "  ✅ PHP (latest) instalado/atualizado no Windows (winget/choco)"
    return 0
  fi

  record_failure "optional" "PHP não instalado no Windows: winget/choco indisponíveis ou falharam"
  return 1
}

# ═══════════════════════════════════════════════════════════
# Aplicação de configurações específicas do Windows
# ═══════════════════════════════════════════════════════════

# Pasta Documentos real. Com o OneDrive (Known Folder Move) ela vira
# OneDrive\Documentos, e o perfil do PowerShell mora la, nao em ~/Documents.
win_documents_dir() {
  local docs_win=""
  if has_cmd powershell.exe; then
    docs_win="$(powershell.exe -NoProfile -Command '[Console]::OutputEncoding=[Text.UTF8Encoding]::new(); [Environment]::GetFolderPath("MyDocuments")' 2>/dev/null | tr -d '\r' || true)"
  fi
  if [[ -n "$docs_win" ]] && has_cmd cygpath; then
    cygpath -u "$docs_win"
  else
    printf '%s\n' "$(win_env_path USERPROFILE "$HOME")/Documents"
  fi
}

apply_windows_configs() {
  [[ -d "$CONFIG_WINDOWS" ]] || return
  msg "▶ Copiando configs Windows"
  copy_file "$CONFIG_WINDOWS/.wslconfig" "$(win_env_path USERPROFILE "$HOME")/.wslconfig"
  if [[ ${COPY_TERMINAL_CONFIG:-0} -eq 1 ]]; then
    copy_windows_terminal_settings
    copy_windows_powershell_profiles
  else
    msg "  ⏭️  Terminal config: usuário optou por não copiar"
  fi
}

copy_windows_terminal_settings() {
  local wt_settings="$CONFIG_WINDOWS/windows-terminal-settings.json"
  [[ -f "$wt_settings" ]] || return 0

  local base
  base="$(win_env_path LOCALAPPDATA "$HOME/AppData/Local")"

  local wt_stable="$base/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json"
  if [[ -d "$(dirname "$wt_stable")" ]]; then
    copy_file "$wt_settings" "$wt_stable"
  fi

  local wt_preview="$base/Packages/Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe/LocalState/settings.json"
  if [[ -d "$(dirname "$wt_preview")" ]]; then
    copy_file "$wt_settings" "$wt_preview"
  fi

  local wt_unpackaged="$base/Microsoft/Windows Terminal/settings.json"
  if [[ -d "$(dirname "$wt_unpackaged")" ]]; then
    copy_file "$wt_settings" "$wt_unpackaged"
  fi
}

copy_windows_powershell_profiles() {
  local profile_src="$CONFIG_WINDOWS/powershell/profile.ps1"
  [[ -f "$profile_src" ]] || return

  # Só o PowerShell 7. O Windows PowerShell 5.1 traz o PSReadLine 2.0, que não
  # tem -PredictionSource: o mesmo perfil quebra na inicialização dele.
  copy_file "$profile_src" "$(win_documents_dir)/PowerShell/Microsoft.PowerShell_profile.ps1"
}

export_windows_configs_back() {
  local base
  base="$(win_env_path LOCALAPPDATA "$HOME/AppData/Local")"

  local wt_stable="$base/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json"
  if [[ -f "$wt_stable" ]]; then
    export_file "$wt_stable" "$CONFIG_WINDOWS/windows-terminal-settings.json"
  fi

  local ps_profile
  ps_profile="$(win_documents_dir)/PowerShell/Microsoft.PowerShell_profile.ps1"
  if [[ -f "$ps_profile" ]]; then
    export_file "$ps_profile" "$CONFIG_WINDOWS/powershell/profile.ps1"
  fi

  local wslconfig
  wslconfig="$(win_env_path USERPROFILE "$HOME")/.wslconfig"
  if [[ -f "$wslconfig" ]]; then
    export_file "$wslconfig" "$CONFIG_WINDOWS/.wslconfig"
  fi
}

# ═══════════════════════════════════════════════════════════
# Helper: instalar app usando o catálogo ou fallback para winget
# ═══════════════════════════════════════════════════════════

_install_windows_app() {
  local app="$1"
  local cmd_check="${2:-$app}"
  local winget_id="${3:-}"
  local winget_name="${4:-$app}"

  if is_app_processed "$app"; then
    return 0
  fi
  mark_app_processed "$app"

  if [[ -n "${APP_SOURCES[$app]:-}" ]]; then
    install_with_priority "$app" "$cmd_check" optional
  elif [[ -n "$winget_id" ]]; then
    winget_install "$winget_id" "$winget_name" optional
  fi
}

# ═══════════════════════════════════════════════════════════
# Instalação de apps selecionados no Windows
# ═══════════════════════════════════════════════════════════

# windows/configuration.winget: pacotes de dev, Modo de Desenvolvedor, ssh-agent,
# Terminal-Icons e workloads do VS, de forma declarativa e idempotente.
# Ligado por padrão; DOTFILES_WINGET_CONFIG=0 (ou --skip=gui) pula.
apply_winget_configuration() {
  local cfg="$CONFIG_WINDOWS/configuration.winget"
  [[ -f "$cfg" ]] || return 0
  if [[ "${DOTFILES_WINGET_CONFIG:-1}" == "0" ]]; then
    msg "  ⏭️  configuration.winget pulado (DOTFILES_WINGET_CONFIG=0)"
    return 0
  fi
  if is_truthy "${DRY_RUN:-0}"; then
    msg "  🔎 (dry-run) winget configure -f windows/configuration.winget"
    return 0
  fi
  if ! has_cmd winget; then
    record_failure "optional" "winget indisponível: configuration.winget não aplicado"
    return 1
  fi

  msg "▶ Aplicando windows/configuration.winget"
  # Aplicar/validar configuração exige os recursos estendidos do winget.
  local out
  if ! out="$(winget configure --enable --disable-interactivity 2>&1)"; then
    warn "winget configure --enable falhou: ${out##*$'\n'}"
  fi
  if winget configure -f "$(cygpath -w "$cfg")" --accept-configuration-agreements --disable-interactivity; then
    INSTALLED_MISC+=("winget configure: configuration.winget")
  else
    record_failure "optional" "winget configure falhou (veja: winget configure list)" "Rode de novo: winget configure -f windows/configuration.winget"
  fi
  refresh_windows_path
}

install_windows_selected_apps() {
  apply_winget_configuration

  if ! has_cmd winget; then
    warn "winget não disponível, tentando fontes alternativas (scoop/choco) quando disponíveis"
  fi

  msg "▶ Instalando apps selecionados (Windows)"

  for ide in "${SELECTED_IDES[@]}"; do
    case "$ide" in
      vscode) _install_windows_app vscode code "Microsoft.VisualStudioCode" "VS Code" ;;
      zed) _install_windows_app zed zed "ZedIndustries.Zed" "Zed" ;;
      cursor) msg "  ℹ️  Cursor deve ser instalado manualmente: https://cursor.com" ;;
      devin-desktop) install_devin_desktop ;;
      neovim) _install_windows_app neovim nvim "Neovim.Neovim" "Neovim" ;;
      sublime-text) _install_windows_app sublime-text subl "SublimeHQ.SublimeText.4" "Sublime Text" ;;
      android-studio) _install_windows_app android-studio studio "Google.AndroidStudio" "Android Studio" ;;
      intellij-idea) msg "  ℹ️  IntelliJ IDEA: use JetBrains Toolbox para instalar." ;;
      pycharm) msg "  ℹ️  PyCharm: use JetBrains Toolbox para instalar." ;;
      webstorm) msg "  ℹ️  WebStorm: use JetBrains Toolbox para instalar." ;;
      phpstorm) msg "  ℹ️  PhpStorm: use JetBrains Toolbox para instalar." ;;
      goland) msg "  ℹ️  GoLand: use JetBrains Toolbox para instalar." ;;
      rubymine) msg "  ℹ️  RubyMine: use JetBrains Toolbox para instalar." ;;
      clion) msg "  ℹ️  CLion: use JetBrains Toolbox para instalar." ;;
      rider) msg "  ℹ️  Rider: use JetBrains Toolbox para instalar." ;;
      datagrip) msg "  ℹ️  DataGrip: use JetBrains Toolbox para instalar." ;;
      *)
        if [[ -n "${APP_SOURCES[$ide]:-}" ]]; then
          _install_windows_app "$ide" "$ide"
        else
          record_failure "optional" "IDE sem instalador automático no Windows: $ide"
        fi
        ;;
    esac
  done

  for terminal in "${SELECTED_TERMINALS[@]}"; do
    case "$terminal" in
      windows-terminal) ;;
      wezterm) _install_windows_app wezterm wezterm "wez.wezterm" "WezTerm" ;;
      alacritty) _install_windows_app alacritty alacritty "Alacritty.Alacritty" "Alacritty" ;;
      *)
        if [[ -n "${APP_SOURCES[$terminal]:-}" ]]; then
          _install_windows_app "$terminal" "$terminal"
        else
          record_failure "optional" "Terminal sem instalador automático no Windows: $terminal"
        fi
        ;;
    esac
  done

  for browser in "${SELECTED_BROWSERS[@]}"; do
    case "$browser" in
      firefox) _install_windows_app firefox firefox "Mozilla.Firefox" "Firefox" ;;
      chrome) _install_windows_app chrome chrome "Google.Chrome" "Chrome" ;;
      brave) _install_windows_app brave brave "Brave.Brave" "Brave" ;;
      arc) _install_windows_app arc arc "TheBrowserCompany.Arc" "Arc" ;;
      vivaldi) _install_windows_app vivaldi vivaldi "Vivaldi.Vivaldi" "Vivaldi" ;;
      edge) _install_windows_app edge edge "Microsoft.Edge" "Edge" ;;
      opera) _install_windows_app opera opera "Opera.Opera" "Opera" ;;
      librewolf) _install_windows_app librewolf librewolf "LibreWolf.LibreWolf" "LibreWolf" ;;
      *)
        if [[ -n "${APP_SOURCES[$browser]:-}" ]]; then
          _install_windows_app "$browser" "$browser"
        else
          record_failure "optional" "Navegador sem instalador automático no Windows: $browser"
        fi
        ;;
    esac
  done

  for tool in "${SELECTED_DEV_TOOLS[@]}"; do
    case "$tool" in
      docker) _install_windows_app docker docker "Docker.DockerDesktop" "Docker Desktop" ;;
      postman) _install_windows_app postman postman "Postman.Postman" "Postman" ;;
      dbeaver) _install_windows_app dbeaver dbeaver "DBeaver.DBeaver.Community" "DBeaver" ;;
      bruno) _install_windows_app bruno bruno "Bruno.Bruno" "Bruno" ;;
      insomnia) _install_windows_app insomnia insomnia "Insomnia.Insomnia" "Insomnia" ;;
      gitkraken) _install_windows_app gitkraken gitkraken "Axosoft.GitKraken" "GitKraken" ;;
      mongodb-compass) _install_windows_app mongodb-compass "MongoDB Compass" "MongoDB.Compass.Full" "MongoDB Compass" ;;
      redis-insight) install_redis_insight ;;
      *)
        if [[ -n "${APP_SOURCES[$tool]:-}" ]]; then
          _install_windows_app "$tool" "$tool"
        else
          record_failure "optional" "Dev tool sem instalador automático no Windows: $tool"
        fi
        ;;
    esac
  done

  for db in "${SELECTED_DATABASES[@]}"; do
    case "$db" in
      postgresql) _install_windows_app postgresql psql "PostgreSQL.PostgreSQL.17" "PostgreSQL" ;;
      redis) _install_windows_app redis redis-cli "Redis.Redis" "Redis" ;;
      mysql) _install_windows_app mysql mysql "Oracle.MySQL" "MySQL" ;;
      mariadb) _install_windows_app mariadb mariadb "MariaDB.Server" "MariaDB" ;;
      mongodb) msg "  ℹ️  MongoDB Server no Windows: instale manualmente o Community Server (Compass é apenas GUI)." ;;
      *)
        if [[ -n "${APP_SOURCES[$db]:-}" ]]; then
          _install_windows_app "$db" "$db"
        else
          record_failure "optional" "Banco sem instalador automático no Windows: $db"
        fi
        ;;
    esac
  done

  for app in "${SELECTED_PRODUCTIVITY[@]}"; do
    case "$app" in
      slack) _install_windows_app slack slack "SlackTechnologies.Slack" "Slack" ;;
      notion) _install_windows_app notion notion "Notion.Notion" "Notion" ;;
      obsidian) _install_windows_app obsidian obsidian "Obsidian.Obsidian" "Obsidian" ;;
      logseq) _install_windows_app logseq logseq "Logseq.Logseq" "Logseq" ;;
      anki) _install_windows_app anki anki "Anki.Anki" "Anki" ;;
      joplin) _install_windows_app joplin joplin "Joplin.Joplin" "Joplin" ;;
      appflowy) _install_windows_app appflowy appflowy "AppFlowy.AppFlowy" "AppFlowy" ;;
      *)
        if [[ -n "${APP_SOURCES[$app]:-}" ]]; then
          _install_windows_app "$app" "$app"
        else
          record_failure "optional" "App de produtividade sem instalador automático no Windows: $app"
        fi
        ;;
    esac
  done

  for app in "${SELECTED_COMMUNICATION[@]}"; do
    case "$app" in
      discord) _install_windows_app discord discord "Discord.Discord" "Discord" ;;
      telegram) _install_windows_app telegram telegram "Telegram.TelegramDesktop" "Telegram" ;;
      whatsapp)
        # Só existe na Microsoft Store (o ID WhatsApp.WhatsApp saiu do repo winget).
        if has_cmd winget && winget install --id 9NKSQGP7F2NH -e --source msstore --accept-source-agreements --accept-package-agreements --disable-interactivity; then
          INSTALLED_MISC+=("msstore: WhatsApp")
        else
          record_failure "optional" "Falha ao instalar WhatsApp pela Microsoft Store (9NKSQGP7F2NH)"
        fi
        ;;
      signal) _install_windows_app signal signal "OpenWhisperSystems.Signal" "Signal" ;;
      teams) _install_windows_app teams teams "Microsoft.Teams" "Teams" ;;
      zoom) _install_windows_app zoom zoom "Zoom.Zoom" "Zoom" ;;
      thunderbird) _install_windows_app thunderbird thunderbird "Mozilla.Thunderbird" "Thunderbird" ;;
      *)
        if [[ -n "${APP_SOURCES[$app]:-}" ]]; then
          _install_windows_app "$app" "$app"
        else
          record_failure "optional" "App de comunicação sem instalador automático no Windows: $app"
        fi
        ;;
    esac
  done

  for app in "${SELECTED_MEDIA[@]}"; do
    case "$app" in
      vlc) _install_windows_app vlc vlc "VideoLAN.VLC" "VLC" ;;
      spotify) _install_windows_app spotify spotify "Spotify.Spotify" "Spotify" ;;
      obs-studio) _install_windows_app obs-studio obs "OBSProject.OBSStudio" "OBS Studio" ;;
      gimp) _install_windows_app gimp gimp "GIMP.GIMP" "GIMP" ;;
      inkscape) _install_windows_app inkscape inkscape "Inkscape.Inkscape" "Inkscape" ;;
      blender) _install_windows_app blender blender "BlenderFoundation.Blender" "Blender" ;;
      audacity) _install_windows_app audacity audacity "Audacity.Audacity" "Audacity" ;;
      kdenlive) _install_windows_app kdenlive kdenlive "KDE.Kdenlive" "Kdenlive" ;;
      *)
        if [[ -n "${APP_SOURCES[$app]:-}" ]]; then
          _install_windows_app "$app" "$app"
        else
          record_failure "optional" "App de mídia sem instalador automático no Windows: $app"
        fi
        ;;
    esac
  done

  for app in "${SELECTED_UTILITIES[@]}"; do
    case "$app" in
      powertoys) _install_windows_app powertoys powertoys "Microsoft.PowerToys" "PowerToys" ;;
      sharex) _install_windows_app sharex sharex "ShareX.ShareX" "ShareX" ;;
      bitwarden) _install_windows_app bitwarden bitwarden "Bitwarden.Bitwarden" "Bitwarden" ;;
      1password) _install_windows_app 1password 1password "AgileBits.1Password" "1Password" ;;
      keepassxc) _install_windows_app keepassxc keepassxc "KeePassXCTeam.KeePassXC" "KeePassXC" ;;
      syncthing) _install_windows_app syncthing syncthing "Syncthing.Syncthing" "Syncthing" ;;
      *)
        if [[ -n "${APP_SOURCES[$app]:-}" ]]; then
          _install_windows_app "$app" "$app"
        else
          record_failure "optional" "Utilitário sem instalador automático no Windows: $app"
        fi
        ;;
    esac
  done
}

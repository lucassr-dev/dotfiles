#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091
# ═══════════════════════════════════════════════════════════════════════════════
# Sistema de Prioridade de Instalação
# ═══════════════════════════════════════════════════════════════════════════════
#
# Ordem de prioridade configurável por OS via variáveis de ambiente:
#   INSTALL_PRIORITY_LINUX="official,cargo,flatpak,snap,apt"
#   INSTALL_PRIORITY_MACOS="official,brew,cargo"
#   INSTALL_PRIORITY_WINDOWS="official,winget,cargo,scoop,choco"
#
# Critério de ordenação: binário pré-compilado mais recente primeiro, compilação
# do código-fonte (cargo) como fallback quando não há binário disponível.
# ═══════════════════════════════════════════════════════════════════════════════

# Prioridades padrão por OS
PRIORITY_LINUX_DEFAULT="official,cargo,flatpak,snap,apt"
PRIORITY_MACOS_DEFAULT="official,brew,cargo"
PRIORITY_WINDOWS_DEFAULT="official,winget,cargo,scoop,choco"

# ═══════════════════════════════════════════════════════════════════════════════
# Catálogo de Apps - define quais fontes estão disponíveis para cada app
# ═══════════════════════════════════════════════════════════════════════════════
# Formato: APP_SOURCES[app]="fonte1:pkg1,fonte2:pkg2,..."
# Fontes: official, cargo, snap, flatpak, apt, brew, winget, scoop, choco

declare -A APP_SOURCES

init_app_catalog() {
  # ─────────────────────────────────────────────────────────────────────────────
  # CLI Tools
  # ─────────────────────────────────────────────────────────────────────────────
  APP_SOURCES[lazygit]="official:github/jesseduffield/lazygit,brew:lazygit,winget:JesseDuffield.lazygit,scoop:lazygit"
  APP_SOURCES[lazydocker]="official:github/jesseduffield/lazydocker,brew:lazydocker,winget:JesseDuffield.Lazydocker"
  # yq do mikefarah. O pacote apt "yq" e outra ferramenta (wrapper Python, outra sintaxe).
  APP_SOURCES[yq]="brew:yq,snap:yq,winget:MikeFarah.yq"
  APP_SOURCES[carapace]="brew:carapace,winget:rsteube.Carapace"
  APP_SOURCES[btop]="snap:btop,apt:btop,brew:btop,flatpak:io.github.AstroTechPy.Btop"
  APP_SOURCES[gh]="official:github-cli,apt:gh,brew:gh,winget:GitHub.cli"
  APP_SOURCES[fzf]="official:github/junegunn/fzf,apt:fzf,brew:fzf,winget:junegunn.fzf"
  APP_SOURCES[eza]="cargo:eza,apt:eza,brew:eza,winget:eza-community.eza"
  APP_SOURCES[zoxide]="cargo:zoxide,apt:zoxide,brew:zoxide,winget:ajeetdsouza.zoxide"
  APP_SOURCES[bat]="cargo:bat,apt:bat,brew:bat,winget:sharkdp.bat"
  APP_SOURCES[ripgrep]="cargo:ripgrep,apt:ripgrep,brew:ripgrep,winget:BurntSushi.ripgrep.MSVC"
  APP_SOURCES[fd]="cargo:fd-find,apt:fd-find,brew:fd,winget:sharkdp.fd"
  APP_SOURCES[delta]="cargo:git-delta,apt:git-delta,brew:git-delta,winget:dandavison.delta"
  APP_SOURCES[starship]="official:starship.rs,cargo:starship,brew:starship,winget:Starship.Starship"
  APP_SOURCES[atuin]="official:atuin.sh,cargo:atuin,brew:atuin"
  APP_SOURCES[tealdeer]="cargo:tealdeer,brew:tealdeer,winget:dbrgn.tealdeer"
  APP_SOURCES[yazi]="cargo:yazi-fm,brew:yazi,winget:sxyazi.yazi"
  APP_SOURCES[procs]="cargo:procs,brew:procs,winget:dalance.procs"
  APP_SOURCES[dust]="cargo:du-dust,brew:dust,winget:bootandy.dust"
  APP_SOURCES[sd]="cargo:sd,brew:sd,winget:chmln.sd"
  APP_SOURCES[tokei]="cargo:tokei,brew:tokei,winget:XAMPPRocky.Tokei"
  APP_SOURCES[hyperfine]="cargo:hyperfine,brew:hyperfine,winget:sharkdp.hyperfine"
  APP_SOURCES[mise]="official:mise.run,brew:mise,winget:jdx.mise,cargo:mise"
  APP_SOURCES[tmux]="apt:tmux,brew:tmux,dnf:tmux,pacman:tmux,zypper:tmux"
  # neovim NAO entra no catalogo generico: exige 0.12+ para a config LazyVim
  # entregue neste repositorio, e apt/brew/winget entregam versoes mais antigas.
  # A instalacao passa sempre por install_neovim() (lib/editors.sh), pinada via
  # mise, chamada como instalador especial nos case de os_linux.sh e os_macos.sh.
  APP_SOURCES[helix]="apt:helix,brew:helix,winget:Helix.Helix"
  APP_SOURCES[jq]="apt:jq,brew:jq,winget:jqlang.jq"
  APP_SOURCES[age]="apt:age,brew:age,winget:FiloSottile.age"
  APP_SOURCES[direnv]="apt:direnv,brew:direnv,winget:direnv.direnv"
  APP_SOURCES[duf]="apt:duf,brew:duf,winget:muesli.duf,cargo:duf"
  APP_SOURCES[gping]="cargo:gping,brew:gping,winget:orf.gping"
  APP_SOURCES[difftastic]="cargo:difftastic,brew:difftastic"
  APP_SOURCES[zellij]="cargo:zellij,brew:zellij"
  APP_SOURCES[xh]="cargo:xh,brew:xh,winget:ducaale.xh"
  APP_SOURCES[rclone]="apt:rclone,brew:rclone,winget:Rclone.Rclone"
  APP_SOURCES[broot]="cargo:broot,apt:broot,brew:broot"
  APP_SOURCES[glow]="brew:glow,apt:glow,winget:charmbracelet.glow,pacman:glow"
  APP_SOURCES[navi]="cargo:navi,brew:navi,pacman:navi"
  APP_SOURCES[topgrade]="cargo:topgrade,brew:topgrade,winget:topgrade-rs.topgrade"
  APP_SOURCES[just]="cargo:just,brew:just,winget:Casey.Just,apt:just"
  APP_SOURCES[jj]="cargo:jj-cli,brew:jj,winget:jj-vcs.jj"
  APP_SOURCES[ast-grep]="cargo:ast-grep,brew:ast-grep,winget:ast-grep.ast-grep"
  # Sem crate (é Go); o apt tem versão velha, mas é o que existe no Linux sem brew.
  APP_SOURCES[gitleaks]="brew:gitleaks,winget:Gitleaks.Gitleaks,apt:gitleaks"
  APP_SOURCES[worktrunk]="cargo:worktrunk,brew:worktrunk,winget:max-sixty.worktrunk"
  APP_SOURCES[fish]="apt:fish,brew:fish,dnf:fish,pacman:fish,zypper:fish"
  APP_SOURCES[zsh]="apt:zsh,brew:zsh,dnf:zsh,pacman:zsh,zypper:zsh"
  APP_SOURCES[nushell]="apt:nushell,brew:nushell,winget:Nushell.Nushell"

  # ─────────────────────────────────────────────────────────────────────────────
  # Apps GUI - Produtividade
  # ─────────────────────────────────────────────────────────────────────────────
  APP_SOURCES[slack]="snap:slack --classic,flatpak:com.slack.Slack,brew:slack,winget:SlackTechnologies.Slack"
  APP_SOURCES[obsidian]="snap:obsidian --classic,flatpak:md.obsidian.Obsidian,brew:obsidian,winget:Obsidian.Obsidian"
  APP_SOURCES[notion]="snap:notion-snap-reborn,brew:notion,winget:Notion.Notion"
  APP_SOURCES[logseq]="flatpak:com.logseq.Logseq,brew:logseq,winget:Logseq.Logseq"
  APP_SOURCES[anki]="flatpak:net.ankiweb.Anki,brew:anki,winget:Anki.Anki"
  APP_SOURCES[joplin]="flatpak:net.cozic.joplin_desktop,brew:joplin,winget:Joplin.Joplin"
  APP_SOURCES[appflowy]="flatpak:io.appflowy.AppFlowy,brew:appflowy,winget:AppFlowy.AppFlowy"

  # ─────────────────────────────────────────────────────────────────────────────
  # Apps GUI - Comunicação
  # ─────────────────────────────────────────────────────────────────────────────
  APP_SOURCES[discord]="snap:discord,flatpak:com.discordapp.Discord,brew:discord,winget:Discord.Discord"
  APP_SOURCES[telegram]="flatpak:org.telegram.desktop,brew:telegram,winget:Telegram.TelegramDesktop"
  APP_SOURCES[whatsapp]="flatpak:io.github.mimbrero.WhatsAppDesktop,brew:whatsapp"
  APP_SOURCES[signal]="flatpak:org.signal.Signal,brew:signal,winget:OpenWhisperSystems.Signal"
  APP_SOURCES[teams]="flatpak:com.github.IsmaelMartinez.teams_for_linux,brew:microsoft-teams,winget:Microsoft.Teams"
  APP_SOURCES[zoom]="flatpak:us.zoom.Zoom,brew:zoom,winget:Zoom.Zoom"
  APP_SOURCES[thunderbird]="flatpak:org.mozilla.Thunderbird,brew:thunderbird,winget:Mozilla.Thunderbird"
  APP_SOURCES[element]="flatpak:im.riot.Riot,brew:element,winget:Element.Element"

  # ─────────────────────────────────────────────────────────────────────────────
  # Apps GUI - Mídia
  # ─────────────────────────────────────────────────────────────────────────────
  APP_SOURCES[spotify]="snap:spotify,flatpak:com.spotify.Client,brew:spotify,winget:Spotify.Spotify"
  APP_SOURCES[vlc]="apt:vlc,flatpak:org.videolan.VLC,brew:vlc,winget:VideoLAN.VLC"
  APP_SOURCES[obs-studio]="flatpak:com.obsproject.Studio,brew:obs,winget:OBSProject.OBSStudio"
  APP_SOURCES[gimp]="flatpak:org.gimp.GIMP,brew:gimp,winget:GIMP.GIMP"
  APP_SOURCES[inkscape]="flatpak:org.inkscape.Inkscape,brew:inkscape,winget:Inkscape.Inkscape"
  APP_SOURCES[blender]="flatpak:org.blender.Blender,brew:blender,winget:BlenderFoundation.Blender"
  APP_SOURCES[audacity]="flatpak:org.audacityteam.Audacity,brew:audacity,winget:Audacity.Audacity"
  APP_SOURCES[kdenlive]="flatpak:org.kde.kdenlive,brew:kdenlive,winget:KDE.Kdenlive"
  APP_SOURCES[mpv]="apt:mpv,flatpak:io.mpv.Mpv,brew:mpv"
  APP_SOURCES[krita]="flatpak:org.kde.krita,brew:krita,winget:KDE.Krita"
  APP_SOURCES[handbrake]="flatpak:fr.handbrake.ghb,brew:handbrake,winget:HandBrake.HandBrake"
  APP_SOURCES[qbittorrent]="apt:qbittorrent,flatpak:org.qbittorrent.qBittorrent,brew:qbittorrent,winget:qBittorrent.qBittorrent"

  # ─────────────────────────────────────────────────────────────────────────────
  # Apps GUI - Desenvolvimento
  # ─────────────────────────────────────────────────────────────────────────────
  APP_SOURCES[vscode]="official:code.visualstudio.com,apt:code,snap:code --classic,brew:visual-studio-code,winget:Microsoft.VisualStudioCode"
  APP_SOURCES[docker]="official:docker.com,apt:docker-ce,brew:docker,winget:Docker.DockerDesktop"
  APP_SOURCES[postman]="snap:postman,flatpak:com.getpostman.Postman,brew:postman,winget:Postman.Postman"
  APP_SOURCES[dbeaver]="snap:dbeaver-ce --classic,flatpak:io.dbeaver.DBeaverCommunity,brew:dbeaver-community,winget:DBeaver.DBeaver.Community"
  APP_SOURCES[bruno]="flatpak:com.usebruno.Bruno,brew:bruno,winget:Bruno.Bruno"
  APP_SOURCES[insomnia]="flatpak:rest.insomnia.Insomnia,brew:insomnia,winget:Insomnia.Insomnia"
  APP_SOURCES[gitkraken]="flatpak:com.axosoft.GitKraken,brew:gitkraken,winget:Axosoft.GitKraken"
  APP_SOURCES[mongodb-compass]="flatpak:com.mongodb.Compass,brew:mongodb-compass,winget:MongoDB.Compass.Full"
  APP_SOURCES[redis-insight]="brew:redis-insight,winget:RedisInsight.RedisInsight"
  APP_SOURCES[httpie]="apt:httpie,brew:httpie,winget:HTTPie.HTTPie"
  APP_SOURCES[mkcert]="apt:mkcert,brew:mkcert,winget:FiloSottile.mkcert"
  APP_SOURCES[sourcetree]="brew:sourcetree,winget:Atlassian.Sourcetree"
  APP_SOURCES[sublime-merge]="brew:sublime-merge,winget:SublimeHQ.SublimeMerge"
  APP_SOURCES[k9s]="brew:k9s,winget:Derailed.k9s"
  APP_SOURCES[lens]="brew:lens,winget:Mirantis.Lens"
  APP_SOURCES[zed]="flatpak:dev.zed.Zed,brew:zed,winget:ZedIndustries.Zed"
  APP_SOURCES[sublime-text]="flatpak:com.sublimetext.three,brew:sublime-text,winget:SublimeHQ.SublimeText.4"
  APP_SOURCES[wezterm]="official:wezfurlong.org,flatpak:org.wezfurlong.wezterm,brew:wezterm,winget:wez.wezterm"

  # ─────────────────────────────────────────────────────────────────────────────
  # Apps GUI - Navegadores
  # ─────────────────────────────────────────────────────────────────────────────
  APP_SOURCES[firefox]="apt:firefox,flatpak:org.mozilla.firefox,brew:firefox,winget:Mozilla.Firefox"
  APP_SOURCES[chrome]="official:google.com/chrome,flatpak:com.google.Chrome,brew:google-chrome,winget:Google.Chrome"
  APP_SOURCES[brave]="official:brave.com,flatpak:com.brave.Browser,brew:brave-browser,winget:Brave.Brave"
  APP_SOURCES[zen]="flatpak:io.github.AstroTechPy.Zen,brew:zen"
  APP_SOURCES[arc]="brew:arc,winget:TheBrowserCompany.Arc"
  APP_SOURCES[vivaldi]="apt:vivaldi-stable,brew:vivaldi,winget:Vivaldi.Vivaldi"
  APP_SOURCES[edge]="flatpak:com.microsoft.Edge,brew:microsoft-edge,winget:Microsoft.Edge"
  APP_SOURCES[opera]="flatpak:com.opera.Opera,brew:opera,winget:Opera.Opera"
  APP_SOURCES[opera-gx]="winget:Opera.OperaGX"  # Opera GX: somente Windows via winget; Linux/macOS requer instalação manual
  APP_SOURCES[librewolf]="flatpak:io.gitlab.librewolf-community,brew:librewolf,winget:LibreWolf.LibreWolf"

  # ─────────────────────────────────────────────────────────────────────────────
  # Apps GUI - Utilitários
  # ─────────────────────────────────────────────────────────────────────────────
  APP_SOURCES[flameshot]="flatpak:org.flameshot.Flameshot,apt:flameshot,brew:flameshot"
  APP_SOURCES[powertoys]="winget:Microsoft.PowerToys,choco:powertoys"
  APP_SOURCES[sharex]="winget:ShareX.ShareX,choco:sharex"
  APP_SOURCES[balenaetcher]="flatpak:io.balena.etcher,brew:balenaetcher,winget:Balena.Etcher"
  APP_SOURCES[veracrypt]="flatpak:org.veracrypt.VeraCrypt,brew:veracrypt,winget:IDRIX.VeraCrypt"
  APP_SOURCES[spectacle]="apt:spectacle,flatpak:org.kde.spectacle"
  APP_SOURCES[wsl]="winget:Microsoft.WSL"
  APP_SOURCES[flatpak]="apt:flatpak"
  APP_SOURCES[timeshift]="apt:timeshift"
  APP_SOURCES[bitwarden]="flatpak:com.bitwarden.desktop,brew:bitwarden,winget:Bitwarden.Bitwarden"
  APP_SOURCES[1password]="flatpak:com.1password.1Password,brew:1password,winget:AgileBits.1Password"
  APP_SOURCES[keepassxc]="flatpak:org.keepassxc.KeePassXC,brew:keepassxc,winget:KeePassXCTeam.KeePassXC"
  APP_SOURCES[syncthing]="apt:syncthing,brew:syncthing,winget:Syncthing.Syncthing"

  # ─────────────────────────────────────────────────────────────────────────────
  # Bancos de Dados
  # ─────────────────────────────────────────────────────────────────────────────
  APP_SOURCES[postgresql]="apt:postgresql,brew:postgresql@17,winget:PostgreSQL.PostgreSQL.17"
  APP_SOURCES[redis]="apt:redis,brew:redis,winget:Redis.Redis"
  APP_SOURCES[mysql]="apt:mysql-server,brew:mysql,winget:Oracle.MySQL"
  APP_SOURCES[mariadb]="apt:mariadb-server,brew:mariadb,winget:MariaDB.Server"
  APP_SOURCES[sqlite]="apt:sqlite3,brew:sqlite,winget:SQLite.SQLite"
  # SEM entrada de catalogo de proposito: "mongosh" e so o shell/client, nao o
  # servidor. Com APP_SOURCES[mongodb] apontando pra mongosh, o app-id
  # "mongodb" (usado por SELECTED_DATABASES, DATABASE_APPS em data/apps.sh)
  # instalava silenciosamente so o client e nunca chegava a chamar
  # install_mongodb_linux()/o brew formula mongodb-community reais (achado de
  # auditoria: sombreamento). Se quiser so o mongosh, adicione um app-id
  # separado no catalogo (ex: "mongosh") em vez de reusar "mongodb".
  APP_SOURCES[elasticsearch]="apt:elasticsearch,brew:elastic/tap/elasticsearch-full,winget:Elastic.Elasticsearch"
  APP_SOURCES[podman]="apt:podman,brew:podman,winget:RedHat.Podman"

  # ─────────────────────────────────────────────────────────────────────────────
  # AI Tools
  # ─────────────────────────────────────────────────────────────────────────────
  APP_SOURCES[ollama]="official:ollama.com,brew:ollama,winget:Ollama.Ollama"
}

# ═══════════════════════════════════════════════════════════════════════════════
# Obter prioridade de instalação para o OS atual
# ═══════════════════════════════════════════════════════════════════════════════

# ═══════════════════════════════════════════════════════════════════════════════
# Excecoes de prioridade por app
# ═══════════════════════════════════════════════════════════════════════════════
#
# Ferramenta de terminal que le configuracao de ~/.config NAO pode vir de pacote
# em sandbox. Snap com confinamento estrito e flatpak isolam o $HOME:
#
#   - o perfil AppArmor do snapd exclui todo dot-dir do topo de $HOME
#     (regra "owner @{HOME}/[^s.]** rwklix," em
#     /var/lib/snapd/apparmor/profiles/snap.<app>.<app>)
#   - o flatpak redireciona a configuracao para ~/.var/app/<id>/config
#
# Nos dois casos o dotfile e escrito normalmente, a ferramenta nunca o le, e a
# falha e SILENCIOSA. Foi exatamente o que aconteceu com o btop desta maquina:
# o btop.conf e de marco, e o snap nunca conseguiu abri-lo (apparmor="DENIED"
# no log do kernel, verificado em Set/2026). Pior: criar ~/.config/btop/themes/
# faz o btop abortar com SIGABRT, porque ele tolera nao conseguir CRIAR o
# diretorio mas nao tolera encontra-lo sem poder ler.
#
# Para essas ferramentas, pacote nativo primeiro; sandbox so como ultimo
# recurso, que ainda e melhor do que nao ter a ferramenta.
declare -A APP_PRIORITY_OVERRIDE=(
  [btop]="official,apt,brew,cargo,snap,flatpak"
)

get_install_priority() {
  local app="${1:-}"
  if [[ -n "$app" && -n "${APP_PRIORITY_OVERRIDE[$app]:-}" ]]; then
    echo "${APP_PRIORITY_OVERRIDE[$app]}"
    return
  fi
  case "$TARGET_OS" in
    linux|wsl2)
      echo "${INSTALL_PRIORITY_LINUX:-$PRIORITY_LINUX_DEFAULT}"
      ;;
    macos)
      echo "${INSTALL_PRIORITY_MACOS:-$PRIORITY_MACOS_DEFAULT}"
      ;;
    windows)
      echo "${INSTALL_PRIORITY_WINDOWS:-$PRIORITY_WINDOWS_DEFAULT}"
      ;;
    *)
      echo "$PRIORITY_LINUX_DEFAULT"
      ;;
  esac
}

# ═══════════════════════════════════════════════════════════════════════════════
# Funções de instalação por fonte
# ═══════════════════════════════════════════════════════════════════════════════

_install_via_official() {
  local app="$1"
  local source_info="$2"
  local level="${3:-optional}"

  case "$source_info" in
    github/jesseduffield/lazygit)
      _install_jesseduffield_release lazygit "$level"
      ;;
    github/jesseduffield/lazydocker)
      _install_jesseduffield_release lazydocker "$level"
      ;;
    github/junegunn/fzf)
      install_fzf_latest
      ;;
    github-cli)
      _install_gh_official "$level"
      ;;
    starship.rs)
      _install_starship_official "$level"
      ;;
    atuin.sh)
      _install_atuin_official "$level"
      ;;
    mise.run)
      _install_mise_official "$level"
      ;;
    code.visualstudio.com)
      _install_vscode_official "$level"
      ;;
    docker.com)
      _install_docker_official "$level"
      ;;
    google.com/chrome)
      _install_chrome_official "$level"
      ;;
    brave.com)
      _install_brave_official "$level"
      ;;
    wezfurlong.org)
      # install_wezterm_linux so serve pra Linux -- sem esse guard, "official"
      # "sucede" silenciosamente em macOS/Windows (a funcao nao tem `return 1`
      # final) e nunca cai pro brew/winget reais (achado de auditoria).
      case "$TARGET_OS" in
        linux|wsl2) install_wezterm_linux ;;
        *) return 1 ;;
      esac
      ;;
    *)
      return 1
      ;;
  esac
}

# lazygit e lazydocker (mesmo autor, mesmo padrão de release do goreleaser).
# Só Linux: o binário baixado é o de Linux; macOS e Windows usam brew/winget.
_install_jesseduffield_release() {
  local name="$1"
  local level="${2:-optional}"
  [[ "$TARGET_OS" == "macos" || "$TARGET_OS" == "windows" ]] && return 1
  msg "  📦 Instalando $name via GitHub Releases..."

  local version=""
  version="$(curl -fsSL "https://api.github.com/repos/jesseduffield/${name}/releases/latest" 2>/dev/null | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p' || echo "")"

  if [[ -z "$version" ]]; then
    record_failure "$level" "Falha ao obter versão do $name do GitHub"
    return 1
  fi

  local arch
  case "$(uname -m)" in
    x86_64|amd64) arch="x86_64" ;;
    aarch64|arm64) arch="arm64" ;;
    *) arch="$(uname -m)" ;;
  esac

  local url="https://github.com/jesseduffield/${name}/releases/download/v${version}/${name}_${version}_Linux_${arch}.tar.gz"
  local tmp_dir=""
  tmp_dir="$(mktemp -d)"

  if ! has_cmd tar; then
    record_failure "optional" "tar nao encontrado - necessario para extrair o $name"
    return 1
  fi
  if curl -fsSL "$url" -o "$tmp_dir/$name.tar.gz" && \
     tar xf "$tmp_dir/$name.tar.gz" -C "$tmp_dir" "$name"; then
    run_with_sudo mkdir -p /usr/local/bin
    if run_with_sudo cp "$tmp_dir/$name" "/usr/local/bin/$name" && \
       run_with_sudo chmod 755 "/usr/local/bin/$name"; then
      INSTALLED_MISC+=("$name: v${version} (official)")
      rm -rf "$tmp_dir" 2>/dev/null || true
      return 0
    fi
  fi

  rm -rf "$tmp_dir" 2>/dev/null || true
  record_failure "$level" "Falha ao instalar $name via GitHub"
  return 1
}

_install_gh_official() {
  local level="${1:-optional}"
  [[ "$TARGET_OS" == "macos" || "$TARGET_OS" == "windows" ]] && return 1
  msg "  📦 Instalando GitHub CLI via repositório oficial..."

  case "$LINUX_PKG_MANAGER" in
    apt-get)
      if curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | run_with_sudo tee /usr/share/keyrings/githubcli-archive-keyring.gpg > /dev/null; then
        run_with_sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg
        echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | run_with_sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
        LINUX_PKG_UPDATED=0
        if install_linux_packages "$level" gh; then
          INSTALLED_MISC+=("gh: official repo")
          return 0
        fi
      fi
      ;;
    dnf)
      if run_with_sudo dnf install -y 'dnf-command(config-manager)' && \
         run_with_sudo dnf config-manager --add-repo https://cli.github.com/packages/rpm/gh-cli.repo && \
         run_with_sudo dnf install -y gh; then
        INSTALLED_MISC+=("gh: official repo")
        return 0
      fi
      ;;
  esac

  record_failure "$level" "Falha ao instalar gh via repositório oficial"
  return 1
}

# No Windows os scripts oficiais (sh) instalam no /usr/local/bin do Git Bash ou
# em ~/.local/bin, fora do PATH do PowerShell: o winget assume nesses casos.
_install_starship_official() {
  local level="${1:-optional}"
  [[ "$TARGET_OS" == "windows" ]] && return 1
  msg "  📦 Instalando Starship via script oficial..."

  if download_and_run_script "https://starship.rs/install.sh" "Starship" "sh" "" "-y"; then
    INSTALLED_MISC+=("starship: official")
    return 0
  fi

  record_failure "$level" "Falha ao instalar Starship via script oficial"
  return 1
}

_install_atuin_official() {
  local level="${1:-optional}"
  [[ "$TARGET_OS" == "windows" ]] && return 1
  msg "  📦 Instalando Atuin via script oficial..."

  if download_and_run_script "https://setup.atuin.sh" "Atuin" "bash" "" "--non-interactive"; then
    INSTALLED_MISC+=("atuin: official")
    return 0
  fi

  record_failure "$level" "Falha ao instalar Atuin via script oficial"
  return 1
}

_install_mise_official() {
  local level="${1:-optional}"
  [[ "$TARGET_OS" == "windows" ]] && return 1
  msg "  📦 Instalando mise via script oficial..."

  if download_and_run_script "https://mise.run" "mise"; then
    export PATH="$HOME/.local/bin:$PATH"
    INSTALLED_MISC+=("mise: official")
    return 0
  fi

  record_failure "$level" "Falha ao instalar mise via script oficial"
  return 1
}

_install_vscode_official() {
  local level="${1:-optional}"
  msg "  📦 Instalando VS Code via canal oficial..."

  case "${TARGET_OS:-}" in
    macos)
      local tmp_dir=""
      local zip_file=""
      tmp_dir="$(mktemp -d)"
      zip_file="$tmp_dir/vscode-macos.zip"

      if curl -fsSL "https://update.code.visualstudio.com/latest/darwin-universal/stable" -o "$zip_file" && \
         unzip -q "$zip_file" -d "$tmp_dir" && \
         [[ -d "$tmp_dir/Visual Studio Code.app" ]] && \
         run_with_sudo ditto "$tmp_dir/Visual Studio Code.app" "/Applications/Visual Studio Code.app"; then
        INSTALLED_MISC+=("vscode: official macOS package")
        rm -rf "$tmp_dir" 2>/dev/null || true
        return 0
      fi

      rm -rf "$tmp_dir" 2>/dev/null || true
      record_failure "$level" "Falha ao instalar VS Code via pacote oficial (macOS)"
      return 1
      ;;

    windows)
      local arch_slug="win32-x64-user"
      local proc_arch="${PROCESSOR_ARCHITECTURE:-}"
      local proc_arch_w6432="${PROCESSOR_ARCHITEW6432:-}"
      local tmp_exe=""
      local installer_path_win=""

      if [[ "$proc_arch" == "ARM64" || "$proc_arch_w6432" == "ARM64" ]]; then
        arch_slug="win32-arm64-user"
      fi

      tmp_exe="$(mktemp "${TMPDIR:-/tmp}/vscode-installer-XXXXXX.exe")"
      installer_path_win="$tmp_exe"
      if has_cmd cygpath; then
        installer_path_win="$(cygpath -w "$tmp_exe" 2>/dev/null || echo "$tmp_exe")"
      elif has_cmd wslpath; then
        installer_path_win="$(wslpath -w "$tmp_exe" 2>/dev/null || echo "$tmp_exe")"
      fi

      if curl -fsSL "https://update.code.visualstudio.com/latest/${arch_slug}/stable" -o "$tmp_exe" && \
         has_cmd powershell.exe && \
         powershell.exe -NoProfile -ExecutionPolicy Bypass -Command \
           "Start-Process -FilePath '$installer_path_win' -ArgumentList '/VERYSILENT','/NORESTART','/MERGETASKS=!runcode' -Wait -PassThru | Out-Null"; then
        INSTALLED_MISC+=("vscode: official windows installer")
        rm -f "$tmp_exe" 2>/dev/null || true
        return 0
      fi

      rm -f "$tmp_exe" 2>/dev/null || true
      record_failure "$level" "Falha ao instalar VS Code via instalador oficial (Windows)"
      return 1
      ;;

    linux|wsl2)
      case "$LINUX_PKG_MANAGER" in
        apt-get)
          if has_cmd gpg && \
             run_with_sudo mkdir -p /etc/apt/keyrings && \
             curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | run_with_sudo gpg --dearmor --yes -o /etc/apt/keyrings/packages.microsoft.gpg && \
             run_with_sudo chmod 644 /etc/apt/keyrings/packages.microsoft.gpg && \
             printf '%s\n' \
               "Types: deb" \
               "URIs: https://packages.microsoft.com/repos/code" \
               "Suites: stable" \
               "Components: main" \
               "Architectures: amd64 arm64 armhf" \
               "Signed-By: /etc/apt/keyrings/packages.microsoft.gpg" | \
               run_with_sudo tee /etc/apt/sources.list.d/vscode.sources >/dev/null; then
            LINUX_PKG_UPDATED=0
            install_linux_packages "$level" apt-transport-https code
            if has_cmd code || is_app_installed "vscode" "code"; then
              INSTALLED_MISC+=("vscode: official repo (apt)")
              return 0
            fi
          fi
          ;;

        dnf)
          if run_with_sudo rpm --import https://packages.microsoft.com/keys/microsoft.asc && \
             printf '%s\n' \
               "[code]" \
               "name=Visual Studio Code" \
               "baseurl=https://packages.microsoft.com/yumrepos/vscode" \
               "enabled=1" \
               "autorefresh=1" \
               "type=rpm-md" \
               "gpgcheck=1" \
               "gpgkey=https://packages.microsoft.com/keys/microsoft.asc" | \
               run_with_sudo tee /etc/yum.repos.d/vscode.repo >/dev/null; then
            LINUX_PKG_UPDATED=0
            install_linux_packages "$level" code
            if has_cmd code || is_app_installed "vscode" "code"; then
              INSTALLED_MISC+=("vscode: official repo (dnf)")
              return 0
            fi
          fi
          ;;

        zypper)
          if run_with_sudo rpm --import https://packages.microsoft.com/keys/microsoft.asc && \
             printf '%s\n' \
               "[code]" \
               "name=Visual Studio Code" \
               "baseurl=https://packages.microsoft.com/yumrepos/vscode" \
               "enabled=1" \
               "type=rpm-md" \
               "gpgcheck=1" \
               "gpgkey=https://packages.microsoft.com/keys/microsoft.asc" | \
               run_with_sudo tee /etc/zypp/repos.d/vscode.repo >/dev/null; then
            LINUX_PKG_UPDATED=0
            install_linux_packages "$level" code
            if has_cmd code || is_app_installed "vscode" "code"; then
              INSTALLED_MISC+=("vscode: official repo (zypper)")
              return 0
            fi
          fi
          ;;
      esac
      ;;
  esac

  record_failure "$level" "Falha ao instalar VS Code via canal oficial"
  return 1
}

_install_docker_official() {
  local level="${1:-optional}"
  msg "  📦 Instalando Docker via script oficial..."

  if download_and_run_script "https://get.docker.com" "Docker"; then
    run_with_sudo usermod -aG docker "$USER" 2>/dev/null || true
    INSTALLED_MISC+=("docker: official")
    return 0
  fi

  record_failure "$level" "Falha ao instalar Docker via script oficial"
  return 1
}

_install_chrome_official() {
  local level="${1:-optional}"
  msg "  📦 Instalando Google Chrome via .deb oficial..."

  local tmp_deb=""
  tmp_deb="$(mktemp)"

  if curl -fsSL "https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb" -o "$tmp_deb" && \
     run_with_sudo dpkg -i "$tmp_deb"; then
    rm -f "$tmp_deb"
    INSTALLED_MISC+=("chrome: official")
    return 0
  fi

  run_with_sudo apt-get install -f -y 2>/dev/null || true
  rm -f "$tmp_deb"
  record_failure "$level" "Falha ao instalar Chrome via .deb oficial"
  return 1
}

_install_brave_official() {
  local level="${1:-optional}"
  msg "  📦 Instalando Brave via repositório oficial..."

  case "$LINUX_PKG_MANAGER" in
    apt-get)
      if run_with_sudo mkdir -p /usr/share/keyrings && \
         curl -fsSL https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg | run_with_sudo tee /usr/share/keyrings/brave-browser-archive-keyring.gpg > /dev/null && \
         run_with_sudo chmod 644 /usr/share/keyrings/brave-browser-archive-keyring.gpg && \
         printf '%s\n' \
           "Types: deb" \
           "URIs: https://brave-browser-apt-release.s3.brave.com/" \
           "Suites: stable" \
           "Components: main" \
           "Architectures: amd64" \
           "Signed-By: /usr/share/keyrings/brave-browser-archive-keyring.gpg" | \
           run_with_sudo tee /etc/apt/sources.list.d/brave-browser-release.sources >/dev/null; then
        LINUX_PKG_UPDATED=0
        if install_linux_packages "$level" brave-browser; then
          INSTALLED_MISC+=("brave: official repo")
          return 0
        fi
      fi
      ;;
  esac

  record_failure "$level" "Falha ao instalar Brave via repositório oficial"
  return 1
}

_install_via_cargo() {
  local app="$1"
  local crate="$2"
  local level="${3:-optional}"

  has_cmd cargo || return 1

  msg "  📦 Instalando $app via cargo ($crate)..."
  if cargo_smart_install "$crate" "$app"; then
    return 0
  fi

  return 1
}

_install_via_snap() {
  local app="$1"
  local pkg_with_args="$2"
  local level="${3:-optional}"

  has_cmd snap || return 1

  local pkg="${pkg_with_args%% *}"
  local args=""
  [[ "$pkg_with_args" == *" "* ]] && args="${pkg_with_args#* }"

  msg "  📦 Instalando $app via snap ($pkg)..."

  if has_snap_pkg "$pkg"; then
    if run_with_sudo snap refresh "$pkg"; then
      INSTALLED_MISC+=("$app: snap refresh")
      return 0
    fi
  else
    # shellcheck disable=SC2086
    if run_with_sudo snap install $args "$pkg"; then
      INSTALLED_MISC+=("$app: snap install")
      return 0
    fi
  fi

  return 1
}

_install_via_flatpak() {
  local app="$1"
  local ref="$2"
  local level="${3:-optional}"

  has_cmd flatpak || return 1

  flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true

  msg "  📦 Instalando $app via flatpak ($ref)..."

  if flatpak info "$ref" >/dev/null 2>&1; then
    if flatpak update -y "$ref"; then
      INSTALLED_MISC+=("$app: flatpak update")
      return 0
    fi
  else
    if flatpak install -y flathub "$ref"; then
      INSTALLED_MISC+=("$app: flatpak install")
      return 0
    fi
  fi

  return 1
}

_install_via_apt() {
  local app="$1"
  local pkg="$2"
  local level="${3:-optional}"

  [[ "$LINUX_PKG_MANAGER" == "apt-get" ]] || return 1

  msg "  📦 Instalando $app via apt ($pkg)..."
  install_linux_packages "$level" "$pkg"

  if has_cmd dpkg && dpkg -l "$pkg" 2>/dev/null | grep -q '^ii'; then
    INSTALLED_MISC+=("$app: apt install")
    return 0
  fi
  if has_cmd rpm && rpm -q "$pkg" >/dev/null 2>&1; then
    INSTALLED_MISC+=("$app: rpm install")
    return 0
  fi

  return 1
}

_install_via_brew() {
  local app="$1"
  local formula="$2"
  local level="${3:-optional}"

  has_cmd brew || return 1

  msg "  📦 Instalando $app via brew ($formula)..."

  if brew list --cask "$formula" &>/dev/null || brew list "$formula" &>/dev/null; then
    if brew upgrade "$formula" &>/dev/null || brew upgrade --cask "$formula" &>/dev/null; then
      INSTALLED_MISC+=("$app: brew upgrade")
      return 0
    fi
    return 0
  fi

  if brew install "$formula" &>/dev/null || brew install --cask "$formula" &>/dev/null; then
    INSTALLED_MISC+=("$app: brew install")
    return 0
  fi

  return 1
}

_install_via_winget() {
  local app="$1"
  local pkg="$2"
  local level="${3:-optional}"

  has_cmd winget || return 1

  if winget list --id "$pkg" -e --source winget 2>/dev/null | tr -d '\r' | grep -Fq "$pkg"; then
    msg "  🔄 Atualizando $app via winget ($pkg)..."
    if winget upgrade --id "$pkg" -e --source winget --accept-source-agreements --accept-package-agreements --disable-interactivity; then
      INSTALLED_MISC+=("$app: winget upgrade")
      return 0
    fi
    # Se já estava instalado, não deve cair para outra fonte por erro de upgrade.
    return 0
  fi

  msg "  📦 Instalando $app via winget ($pkg)..."

  if winget install --id "$pkg" -e --source winget --accept-source-agreements --accept-package-agreements --disable-interactivity; then
    INSTALLED_MISC+=("$app: winget install")
    declare -F refresh_windows_path >/dev/null && refresh_windows_path
    return 0
  fi

  return 1
}

_install_via_scoop() {
  local app="$1"
  local pkg="$2"
  local level="${3:-optional}"

  has_cmd scoop || return 1

  if scoop list "$pkg" 2>/dev/null | awk 'NR>1 {print $1}' | grep -Fxq "$pkg"; then
    msg "  🔄 Atualizando $app via scoop ($pkg)..."
    scoop update "$pkg" >/dev/null 2>&1 || true
    INSTALLED_MISC+=("$app: scoop update")
    return 0
  fi

  msg "  📦 Instalando $app via scoop ($pkg)..."

  if scoop install "$pkg"; then
    INSTALLED_MISC+=("$app: scoop install")
    return 0
  fi

  return 1
}

_install_via_choco() {
  local app="$1"
  local pkg="$2"
  local level="${3:-optional}"

  has_cmd choco || return 1

  if choco list --local-only --exact "$pkg" --limit-output 2>/dev/null | grep -Fq "${pkg}|"; then
    msg "  🔄 Atualizando $app via choco ($pkg)..."
    if choco upgrade "$pkg" -y; then
      INSTALLED_MISC+=("$app: choco upgrade")
      return 0
    fi
    return 0
  fi

  msg "  📦 Instalando $app via choco ($pkg)..."

  if choco install "$pkg" -y; then
    INSTALLED_MISC+=("$app: choco install")
    return 0
  fi

  return 1
}

# ═══════════════════════════════════════════════════════════════════════════════
# Função principal: instalar app usando prioridade configurada
# ═══════════════════════════════════════════════════════════════════════════════

_get_best_install_method() {
  local app="$1"
  local sources="${APP_SOURCES[$app]:-}"
  [[ -z "$sources" ]] && return

  local priority
  priority="$(get_install_priority "$app")"
  IFS=',' read -ra priority_list <<< "$priority"

  for method in "${priority_list[@]}"; do
    IFS=',' read -ra source_list <<< "$sources"
    for source_entry in "${source_list[@]}"; do
      local source_method="${source_entry%%:*}"
      local source_pkg="${source_entry#*:}"
      if [[ "$source_method" == "$method" ]]; then
        case "$method" in
          apt)     [[ "${LINUX_PKG_MANAGER:-}" == "apt-get" ]] && echo "apt:$source_pkg" && return ;;
          cargo)   has_cmd cargo && echo "cargo:$source_pkg" && return ;;
          snap)    has_cmd snap && echo "snap:$source_pkg" && return ;;
          flatpak) has_cmd flatpak && echo "flatpak:$source_pkg" && return ;;
          brew)    has_cmd brew && echo "brew:$source_pkg" && return ;;
          winget)  has_cmd winget && echo "winget:$source_pkg" && return ;;
          scoop)   has_cmd scoop && echo "scoop:$source_pkg" && return ;;
          choco)   has_cmd choco && echo "choco:$source_pkg" && return ;;
          official) echo "official:$source_pkg" && return ;;
        esac
      fi
    done
  done
}

install_with_priority() {
  local app="$1"
  local cmd_check="${2:-$app}"
  local level="${3:-optional}"

  _ensure_catalog_loaded

  if is_app_installed "$app" "$cmd_check"; then
    msg "  ✅ $app já instalado"
    return 0
  fi

  local sources="${APP_SOURCES[$app]:-}"
  if [[ -z "$sources" ]]; then
    warn "App '$app' não encontrado no catálogo"
    return 1
  fi

  local priority
  priority="$(get_install_priority "$app")"

  # Gate único para todos os _install_via_*: no Linux o run_with_sudo já
  # barrava, mas winget/scoop/choco/brew/cargo instalavam de verdade em DRY_RUN.
  if is_truthy "${DRY_RUN:-0}"; then
    msg "  🔎 (dry-run) instalaria $app (ordem: $priority)"
    return 0
  fi

  IFS=',' read -ra priority_list <<< "$priority"

  for method in "${priority_list[@]}"; do
    local pkg=""
    local installed_after_attempt=0
    IFS=',' read -ra source_list <<< "$sources"
    for source_entry in "${source_list[@]}"; do
      local source_method="${source_entry%%:*}"
      local source_pkg="${source_entry#*:}"
      if [[ "$source_method" == "$method" ]]; then
        pkg="$source_pkg"
        break
      fi
    done

    [[ -z "$pkg" ]] && continue

    case "$method" in
      official)
        if _install_via_official "$app" "$pkg" "$level"; then
          return 0
        fi
        ;;
      cargo)
        if _install_via_cargo "$app" "$pkg" "$level"; then
          return 0
        fi
        ;;
      snap)
        if _install_via_snap "$app" "$pkg" "$level"; then
          return 0
        fi
        ;;
      flatpak)
        if _install_via_flatpak "$app" "$pkg" "$level"; then
          return 0
        fi
        ;;
      apt)
        if _install_via_apt "$app" "$pkg" "$level"; then
          return 0
        fi
        ;;
      brew)
        if _install_via_brew "$app" "$pkg" "$level"; then
          return 0
        fi
        ;;
      winget)
        if _install_via_winget "$app" "$pkg" "$level"; then
          return 0
        fi
        ;;
      scoop)
        if _install_via_scoop "$app" "$pkg" "$level"; then
          return 0
        fi
        ;;
      choco)
        if _install_via_choco "$app" "$pkg" "$level"; then
          return 0
        fi
        ;;
    esac

    if is_app_installed "$app" "$cmd_check"; then
      installed_after_attempt=1
    fi
    [[ $installed_after_attempt -eq 1 ]] && return 0
  done

  record_failure "$level" "Nenhum método de instalação funcionou para $app" "Verifique se apt/snap/cargo estão disponíveis, ou instale manualmente"
  return 1
}

# Lazy-load: catálogo inicializado na primeira chamada
_CATALOG_LOADED=0
_ensure_catalog_loaded() {
  [[ $_CATALOG_LOADED -eq 1 ]] && return
  init_app_catalog
  _CATALOG_LOADED=1
}

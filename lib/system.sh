#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091
#
# Deteccao de SO/arquitetura e instaladores Linux avulsos (flatpak/snap, Zen, pgAdmin, MongoDB, Composer).
# Extraido do install.sh sem mudar nenhum corpo de funcao.

# Define TARGET_OS e ARCH direto nas globais: chamado em $(...) o ARCH
# calculado aqui se perdia no subshell.
detect_os() {
  case "${OSTYPE:-}" in
    linux*)
      if grep -qiE '(microsoft|wsl)' /proc/version 2>/dev/null; then
        TARGET_OS="wsl2"
      else
        TARGET_OS="linux"
      fi
      ;;
    darwin*) TARGET_OS="macos" ;;
    msys*|cygwin*|win32*) TARGET_OS="windows" ;;
    *) err "Sistema sem suporte: ${OSTYPE:-desconhecido}."; return 1 ;;
  esac

  # Detectar arquitetura
  ARCH="$(uname -m)"
  case "$ARCH" in
    x86_64|amd64) ARCH="x86_64" ;;
    aarch64|arm64) ARCH="aarch64" ;;
    armv7l) ARCH="armv7" ;;
    *) ARCH="$ARCH" ;;
  esac
  state_set "system.arch" "$ARCH"
}

is_wsl2() {
  [[ "$TARGET_OS" == "wsl2" ]]
}

install_via_flatpak_or_snap() {
  local cmd="$1"
  local friendly="$2"
  local flatpak_ref="$3"
  local snap_pkg="${4:-}"

  if has_cmd "$cmd"; then
    local version=""
    version="$($cmd --version 2>/dev/null | head -n 1 || echo '')"
    if [[ -n "$version" ]]; then
      msg "  ✅ $friendly já instalado ($version)"
    else
      msg "  ✅ $friendly já instalado"
    fi
    return 0
  fi

  if has_cmd flatpak; then
    flatpak_install_or_update "$flatpak_ref" "$friendly" optional
    return 0
  fi

  if [[ -n "$snap_pkg" ]] && has_cmd snap; then
    snap_install_or_refresh "$snap_pkg" "$friendly" optional
    return 0
  fi

  if [[ -n "$snap_pkg" ]]; then
    record_failure "optional" "$friendly não instalado: Flatpak/Snap indisponíveis nesta distro."
  else
    record_failure "optional" "$friendly não instalado: Flatpak indisponível nesta distro."
  fi
  return 1
}

install_zen_linux() {
  install_via_flatpak_or_snap "zen-browser" "Zen Browser" "io.github.ranfdev.Zen"
}

install_pgadmin_linux() {
  install_via_flatpak_or_snap "pgadmin4" "pgAdmin" "org.pgadmin.pgadmin4"
}

install_mongodb_linux() {
  if has_cmd mongod; then
    local mongo_version
    mongo_version="$(mongod --version 2>/dev/null | head -n 1 || echo '')"
    if [[ -n "$mongo_version" ]]; then
      msg "  ✅ MongoDB já instalado ($mongo_version)"
    fi
    return 0
  fi

  detect_linux_pkg_manager
  case "${LINUX_PKG_MANAGER:-}" in
    apt-get)
      # Desde a licença SSPL (2018), Debian/Ubuntu removeram mongodb-org dos
      # repos padrão -- "apt-get install mongodb" falha com "pacote não
      # encontrado" em distros atuais (achado de auditoria). Tenta adicionar
      # o repo oficial primeiro; best-effort (codename pode nao ser suportado
      # ainda pelo MongoDB) -- se falhar, cai no aviso final com link da doc.
      _add_mongodb_apt_repo_linux
      install_linux_packages optional mongodb-org || \
      install_linux_packages optional mongodb || true
      ;;
    dnf)
      install_linux_packages optional mongodb-org-server || \
      install_linux_packages optional mongodb-server || true
      ;;
    pacman)
      install_linux_packages optional mongodb || true
      ;;
    zypper)
      install_linux_packages optional mongodb || true
      ;;
  esac

  if has_cmd mongod; then
    msg "  ✅ MongoDB Server instalado"
    return 0
  fi

  record_failure "optional" "MongoDB Server não instalado automaticamente no Linux" "Repo oficial pode não suportar sua distro/versão ainda -- veja https://www.mongodb.com/docs/manual/administration/install-on-linux/"
  return 1
}

# Adiciona o repo apt oficial do MongoDB (best-effort). So roda se
# mongodb-org ainda não estiver disponível via repo já configurado.
_add_mongodb_apt_repo_linux() {
  is_truthy "$DRY_RUN" && { msg "  🔎 (dry-run) adicionaria repo apt oficial do MongoDB"; return 0; }
  [[ -f /etc/apt/sources.list.d/mongodb-org.list ]] && return 0
  ! has_cmd curl && return 1

  local distro_id="" codename=""
  if [[ -f /etc/os-release ]]; then
    distro_id="$(. /etc/os-release && echo "$ID")"
    codename="$(. /etc/os-release && echo "${VERSION_CODENAME:-}")"
  fi
  [[ -z "$distro_id" || -z "$codename" ]] && return 1

  local repo_os=""
  case "$distro_id" in
    ubuntu) repo_os="ubuntu" ;;
    debian) repo_os="debian" ;;
    *) return 1 ;; # derivadas (Mint, Pop!_OS, etc.) tem codename proprio que nao bate com o repo do Mongo
  esac

  local keyring="/usr/share/keyrings/mongodb-server-7.0.gpg"
  if curl -fsSL "https://pgp.mongodb.com/server-7.0.asc" | run_with_sudo gpg -o "$keyring" --dearmor 2>/dev/null; then
    echo "deb [ arch=amd64,arm64 signed-by=$keyring ] https://repo.mongodb.org/apt/$repo_os $codename/mongodb-org/7.0 multiverse" \
      | run_with_sudo tee /etc/apt/sources.list.d/mongodb-org.list > /dev/null
    LINUX_PKG_UPDATED=0
    return 0
  fi
  return 1
}

# install_php_build_deps_linux() → Movido para lib/os_linux.sh
# install_php_build_deps_macos() → Movido para lib/os_macos.sh
# install_php_windows() → Movido para lib/os_windows.sh

install_composer_and_laravel() {
  if ! has_cmd composer; then
    if has_cmd mise; then
      msg "  📦 Composer (latest) via mise..."
      if ! mise use -g -y composer@latest >/dev/null 2>&1; then
        record_failure "optional" "Falha ao instalar Composer via mise"
        return
      fi
    else
      record_failure "optional" "Composer não instalado: mise ausente"
      return
    fi
  fi

  if ! has_cmd laravel; then
    msg "  📦 Laravel installer via Composer..."
    if composer global require laravel/installer >/dev/null 2>&1; then
      local bin_dir
      bin_dir="$(composer global config bin-dir --absolute 2>/dev/null || true)"
      if [[ -n "$bin_dir" && -x "$bin_dir/laravel" ]]; then
        mkdir -p "$HOME/.local/bin"
        if [[ ! -e "$HOME/.local/bin/laravel" ]]; then
          ln -s "$bin_dir/laravel" "$HOME/.local/bin/laravel" 2>/dev/null || true
        fi
      fi
    else
      record_failure "optional" "Falha ao instalar Laravel installer via Composer"
    fi
  fi
}

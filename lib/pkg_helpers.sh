#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091
#
# snap/flatpak e deteccao de app ja instalado.
# Extraido do install.sh sem mudar nenhum corpo de funcao.

snap_install_or_refresh() {
  local pkg="$1"
  local friendly="$2"
  local level="${3:-optional}"
  shift 3 || true
  local install_args=("$@")

  has_cmd snap || return 0

  if has_snap_pkg "$pkg"; then
    msg "  🔄 Atualizando $friendly via snap..."
    if run_with_sudo snap refresh "$pkg"; then
      INSTALLED_MISC+=("$friendly: snap refresh")
    else
      record_failure "$level" "Falha ao atualizar via snap: $friendly ($pkg)"
    fi
    return 0
  fi

  msg "  📦 Instalando $friendly via snap..."
  if run_with_sudo snap install "${install_args[@]}" "$pkg"; then
    INSTALLED_MISC+=("$friendly: snap install")
  else
    record_failure "$level" "Falha ao instalar via snap: $friendly ($pkg)"
  fi
}

flatpak_install_or_update() {
  local ref="$1"
  local friendly="$2"
  local level="${3:-optional}"

  has_cmd flatpak || return 0
  flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true

  if flatpak info "$ref" >/dev/null 2>&1; then
    msg "  🔄 Atualizando $friendly via flatpak..."
    if flatpak update -y "$ref"; then
      INSTALLED_MISC+=("$friendly: flatpak update")
    else
      record_failure "$level" "Falha ao atualizar via flatpak: $friendly ($ref)"
    fi
    return 0
  fi

  msg "  📦 Instalando $friendly via flatpak..."
  if flatpak install -y flathub "$ref"; then
    INSTALLED_MISC+=("$friendly: flatpak install")
  else
    record_failure "$level" "Falha ao instalar via flatpak: $friendly ($ref)"
  fi
}

has_snap_pkg() {
  has_cmd snap || return 1
  snap list "$1" >/dev/null 2>&1
}

has_flatpak_ref() {
  has_cmd flatpak || return 1
  flatpak info "$1" >/dev/null 2>&1
}

_source_field_value() {
  local sources="$1"
  local field="$2"
  local token
  local -a _src_tokens=()
  IFS=',' read -ra _src_tokens <<< "$sources"
  for token in "${_src_tokens[@]}"; do
    if [[ "$token" == "$field:"* ]]; then
      printf '%s\n' "${token#"$field:"}"
      return 0
    fi
  done
  return 1
}

# Verifica se app está instalado em QUALQUER fonte (cmd, dpkg/rpm, snap, flatpak, brew, winget, choco, scoop)
is_app_installed() {
  local app="$1"
  local cmd_check="${2:-$app}"

  has_cmd "$cmd_check" && return 0

  # Lazy-load catálogo se necessário
  declare -F _ensure_catalog_loaded >/dev/null 2>&1 && _ensure_catalog_loaded

  local sources="${APP_SOURCES[$app]:-}"
  [[ -z "$sources" ]] && return 1

  local apt_pkg snap_pkg flatpak_ref brew_pkg winget_pkg choco_pkg scoop_pkg
  apt_pkg=$(_source_field_value "$sources" "apt" || true)
  snap_pkg=$(_source_field_value "$sources" "snap" || true)
  flatpak_ref=$(_source_field_value "$sources" "flatpak" || true)
  brew_pkg=$(_source_field_value "$sources" "brew" || true)
  winget_pkg=$(_source_field_value "$sources" "winget" || true)
  choco_pkg=$(_source_field_value "$sources" "choco" || true)
  scoop_pkg=$(_source_field_value "$sources" "scoop" || true)

  # Snap entries podem conter argumentos (ex.: "code --classic")
  [[ -n "$snap_pkg" ]] && snap_pkg="${snap_pkg%% *}"

  # Linux: dpkg, rpm, snap, flatpak
  if [[ "${TARGET_OS:-}" == "linux" ]] || [[ "${TARGET_OS:-}" == "wsl2" ]]; then
    [[ -n "$apt_pkg" ]] && has_cmd dpkg && dpkg -l "$apt_pkg" 2>/dev/null | grep -q '^ii' && return 0
    [[ -n "$apt_pkg" ]] && has_cmd rpm && rpm -q "$apt_pkg" >/dev/null 2>&1 && return 0
  fi
  [[ -n "$snap_pkg" ]] && has_snap_pkg "$snap_pkg" && return 0
  [[ -n "$flatpak_ref" ]] && has_flatpak_ref "$flatpak_ref" && return 0

  # macOS: brew (cask + formula)
  if [[ -n "$brew_pkg" ]] && has_cmd brew; then
    brew list --cask "$brew_pkg" &>/dev/null && return 0
    brew list "$brew_pkg" &>/dev/null && return 0
  fi

  # Windows: winget, choco, scoop
  if [[ -n "$winget_pkg" ]] && has_cmd winget; then
    winget list --id "$winget_pkg" -e --source winget 2>/dev/null | tr -d '\r' | grep -Fq "$winget_pkg" && return 0
  fi
  if [[ -n "$choco_pkg" ]] && has_cmd choco; then
    choco list --local-only --exact "$choco_pkg" --limit-output 2>/dev/null | grep -Fq "${choco_pkg}|" && return 0
  fi
  if [[ -n "$scoop_pkg" ]] && has_cmd scoop; then
    scoop list "$scoop_pkg" 2>/dev/null | awk 'NR>1 {print $1}' | grep -Fxq "$scoop_pkg" && return 0
  fi

  return 1
}

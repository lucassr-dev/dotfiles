#!/usr/bin/env bats
#
# Destinos de config por OS em _build_shared_copy_ops (lib/apply_configs.sh,
# que so define funcoes e pode ser carregado direto).

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  source "$REPO_ROOT/lib/core.sh"
  source "$REPO_ROOT/lib/apply_configs.sh"
  win_env_path() { printf '%s\n' "${2:-}"; }
  HOME="/home/teste"
}

dest_of() {
  local e
  for e in "${SHARED_COPY_OPS[@]}"; do
    [[ "$e" == "$1|"* ]] && { IFS='|' read -r _ _ _ d _ <<< "$e"; echo "$d"; return; }
  done
}

@test "Linux e macOS continuam em ~/.config" {
  TARGET_OS=linux _build_shared_copy_ops
  [ "$(dest_of COPY_LAZYGIT_CONFIG)" = "/home/teste/.config/lazygit" ]
  [ "$(dest_of COPY_PIP_CONFIG)" = "/home/teste/.config/pip/pip.conf" ]
}

@test "Windows usa AppData de cada ferramenta" {
  TARGET_OS=windows _build_shared_copy_ops
  [ "$(dest_of COPY_LAZYGIT_CONFIG)" = "/home/teste/AppData/Local/lazygit" ]
  [ "$(dest_of COPY_NVIM_CONFIG)" = "/home/teste/AppData/Local/nvim" ]
  [ "$(dest_of COPY_YAZI_CONFIG)" = "/home/teste/AppData/Roaming/yazi/config" ]
  [ "$(dest_of COPY_HELIX_CONFIG)" = "/home/teste/AppData/Roaming/helix" ]
  [ "$(dest_of COPY_ZED_CONFIG)" = "/home/teste/AppData/Roaming/Zed/settings.json" ]
  [ "$(dest_of COPY_PIP_CONFIG)" = "/home/teste/AppData/Roaming/pip/pip.ini" ]
}

@test "Windows mantem em ~/.config o que le de la" {
  TARGET_OS=windows _build_shared_copy_ops
  [ "$(dest_of COPY_STARSHIP_CONFIG)" = "/home/teste/.config/starship.toml" ]
  [ "$(dest_of COPY_MISE_CONFIG)" = "/home/teste/.config/mise" ]
  [ "$(dest_of COPY_WEZTERM_CONFIG)" = "/home/teste/.config/wezterm" ]
}

@test "pnpm vai para onde cada SO lê a config global" {
  TARGET_OS=linux _build_shared_copy_ops
  [ "$(dest_of COPY_PNPM_CONFIG)" = "/home/teste/.config/pnpm/rc" ]
  TARGET_OS=macos _build_shared_copy_ops
  [ "$(dest_of COPY_PNPM_CONFIG)" = "/home/teste/Library/Preferences/pnpm/rc" ]
  TARGET_OS=windows _build_shared_copy_ops
  [ "$(dest_of COPY_PNPM_CONFIG)" = "/home/teste/AppData/Local/pnpm/config/rc" ]
}

@test "doctor e diff comparam o caminho do Windows, não o ~/.config" {
  CONFIG_SHARED=/repo/shared CONFIG_LINUX=/repo/linux CONFIG_MACOS=/repo/macos CONFIG_WINDOWS=/repo/windows
  win_documents_dir() { echo "/home/teste/OneDrive/Documentos"; }
  source "$REPO_ROOT/data/config_map.sh"
  run config_map_do_os windows
  [[ "$output" == *"dir|/home/teste/AppData/Local/lazygit|/repo/shared/lazygit|"* ]]
  [[ "$output" == *"file|/home/teste/AppData/Roaming/pip/pip.ini|"* ]]
  [[ "$output" == *"file|/home/teste/AppData/Roaming/helix/languages.toml|"* ]]
  [[ "$output" != *"/home/teste/.config/lazygit"* ]]
  [[ "$output" == *"LocalState/settings.json|/repo/windows/windows-terminal-settings.json|Windows Terminal|windows"* ]]
  [[ "$output" == *"file|/home/teste/OneDrive/Documentos/PowerShell/Microsoft.PowerShell_profile.ps1|/repo/windows/powershell/profile.ps1|"* ]]
  [[ "$output" == *"file|/home/teste/.wslconfig|/repo/windows/.wslconfig|"* ]]
}

@test "entradas só do Windows não aparecem no Linux" {
  CONFIG_SHARED=/repo/shared CONFIG_LINUX=/repo/linux CONFIG_MACOS=/repo/macos CONFIG_WINDOWS=/repo/windows
  source "$REPO_ROOT/data/config_map.sh"
  run config_map_do_os linux
  [[ "$output" != *"Windows Terminal"* ]]
  [[ "$output" != *"wslconfig"* ]]
}

@test "Alacritty: hint de links usa o abridor de cada SO e continua TOML válido" {
  local os conf
  for os in macos windows; do
    rm -rf "$BATS_TEST_TMPDIR/h"; mkdir -p "$BATS_TEST_TMPDIR/h"
    HOME="$BATS_TEST_TMPDIR/h"
    conf="$(TARGET_OS=$os config_path_os "$HOME/.config/alacritty/alacritty.toml")"
    mkdir -p "$(dirname "$conf")"
    cp "$REPO_ROOT/shared/alacritty/alacritty.toml" "$conf"
    COPY_ALACRITTY_CONFIG=1 TARGET_OS=$os DRY_RUN=0 _postprocess_alacritty_opener
    if grep -q 'xdg-open' "$conf"; then return 1; fi
    case "$os" in
      macos)   grep -qx 'command = "open"' "$conf" ;;
      windows) grep -qx 'command = { program = "cmd", args = \["/c", "start", ""\] }' "$conf" ;;
    esac
    if command -v python3 >/dev/null 2>&1; then
      python3 -c 'import sys,tomllib; tomllib.load(open(sys.argv[1],"rb"))' "$conf"
    fi
  done
}

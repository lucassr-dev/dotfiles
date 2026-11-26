#!/usr/bin/env bats
#
# Destinos de config por OS em _build_shared_copy_ops (install.sh). O install.sh
# chama main incondicionalmente, entao a funcao e extraida com awk.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  source "$REPO_ROOT/lib/core.sh"
  eval "$(awk '/^_build_shared_copy_ops\(\) \{/{d=1} d{print} d && /^\}/{exit}' "$REPO_ROOT/install.sh")"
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
  CONFIG_SHARED=/repo/shared CONFIG_LINUX=/repo/linux CONFIG_MACOS=/repo/macos
  source "$REPO_ROOT/data/config_map.sh"
  run config_map_do_os windows
  [[ "$output" == *"dir|/home/teste/AppData/Local/lazygit|/repo/shared/lazygit|"* ]]
  [[ "$output" == *"file|/home/teste/AppData/Roaming/pip/pip.ini|"* ]]
  [[ "$output" == *"file|/home/teste/AppData/Roaming/helix/languages.toml|"* ]]
  [[ "$output" != *"/home/teste/.config/lazygit"* ]]
}

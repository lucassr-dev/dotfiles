#!/usr/bin/env bats
#
# Destinos de config por OS em _build_shared_copy_ops (install.sh). O install.sh
# chama main incondicionalmente, entao a funcao e extraida com awk.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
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
  [ "$(dest_of COPY_HELIX_CONFIG)" = "/home/teste/AppData/Roaming/helix/config.toml" ]
  [ "$(dest_of COPY_ZED_CONFIG)" = "/home/teste/AppData/Roaming/Zed/settings.json" ]
  [ "$(dest_of COPY_PIP_CONFIG)" = "/home/teste/AppData/Roaming/pip/pip.ini" ]
}

@test "Windows mantem em ~/.config o que le de la" {
  TARGET_OS=windows _build_shared_copy_ops
  [ "$(dest_of COPY_STARSHIP_CONFIG)" = "/home/teste/.config/starship.toml" ]
  [ "$(dest_of COPY_MISE_CONFIG)" = "/home/teste/.config/mise" ]
  [ "$(dest_of COPY_WEZTERM_CONFIG)" = "/home/teste/.config/wezterm" ]
}

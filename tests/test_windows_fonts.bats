#!/usr/bin/env bats
#
# register_windows_fonts (lib/nerd_fonts.sh). Usa uma chave de registro
# temporaria (DOTFILES_FONT_REG_KEY) para nao tocar no HKCU\...\Fonts real.

setup() {
  case "${OSTYPE:-}" in msys*|cygwin*) ;; *) skip "so roda no Git Bash/Windows" ;; esac
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  msg() { :; }; warn() { echo "WARN: $*"; }; record_failure() { :; }
  has_cmd() { command -v "$1" >/dev/null 2>&1; }
  is_truthy() { [[ "${1:-}" == 1 ]]; }
  win_env_path() { printf '%s\n' "${2:-}"; }
  TARGET_OS=windows DRY_RUN=0
  # shellcheck disable=SC1091
  source "$REPO_ROOT/lib/nerd_fonts.sh"
  FAKE="$(mktemp -d)"
  get_fonts_dir() { echo "$FAKE"; }
  export DOTFILES_FONT_REG_KEY="HKCU:\\Software\\dotfiles-test-fonts-$$"
  printf 'x' > "$FAKE/JetBrainsMonoNerdFont-Regular.ttf"
  printf 'x' > "$FAKE/MapleMono-NF-Bold.otf"
  printf 'x' > "$FAKE/leia-me.txt"
}

teardown() {
  powershell.exe -NoProfile -Command "Remove-Item -Path '$DOTFILES_FONT_REG_KEY' -Recurse -Force -ErrorAction SilentlyContinue" >/dev/null 2>&1
  rm -rf "$FAKE"
}

valores() {
  powershell.exe -NoProfile -Command "(Get-ItemProperty -Path '$DOTFILES_FONT_REG_KEY').PSObject.Properties | Where-Object Name -notlike 'PS*' | ForEach-Object { \$_.Name + '=' + \$_.Value }" | tr -d '\r'
}

@test "registra .ttf e .otf e ignora outros arquivos" {
  register_windows_fonts
  run valores
  [[ "$output" == *"JetBrainsMonoNerdFont-Regular (TrueType)="* ]]
  [[ "$output" == *"MapleMono-NF-Bold (OpenType)="* ]]
  [[ "$output" != *"leia-me"* ]]
}

@test "rodar duas vezes nao duplica entradas" {
  register_windows_fonts
  register_windows_fonts
  run valores
  [ "$(printf '%s\n' "$output" | grep -c 'JetBrainsMono')" -eq 1 ]
}

@test "arquivo ja registrado com outro nome nao ganha segunda entrada" {
  local winfile
  winfile="$(cygpath -w "$FAKE/JetBrainsMonoNerdFont-Regular.ttf")"
  powershell.exe -NoProfile -Command "New-Item -Path '$DOTFILES_FONT_REG_KEY' -Force | Out-Null; New-ItemProperty -Path '$DOTFILES_FONT_REG_KEY' -Name 'JetBrainsMono NF Regular (TrueType)' -Value '$winfile' -PropertyType String -Force | Out-Null" >/dev/null
  register_windows_fonts
  run valores
  [ "$(printf '%s\n' "$output" | grep -c 'JetBrainsMono')" -eq 1 ]
}

@test "DRY_RUN nao grava nada" {
  DRY_RUN=1 register_windows_fonts
  run powershell.exe -NoProfile -Command "Test-Path '$DOTFILES_FONT_REG_KEY'"
  [[ "$output" == False* ]]
}

#!/usr/bin/env bats
#
# refresh_windows_path (lib/os_windows.sh): depois de um winget install o PATH
# novo fica so no registro. Estes testes so fazem sentido no Git Bash.

setup() {
  case "${OSTYPE:-}" in msys*|cygwin*) ;; *) skip "so roda no Git Bash/Windows" ;; esac
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  msg() { :; }; warn() { :; }; record_failure() { :; }
  has_cmd() { command -v "$1" >/dev/null 2>&1; }
  is_truthy() { [[ "${1:-}" == 1 ]]; }
  # shellcheck disable=SC1091
  source "$REPO_ROOT/lib/os_windows.sh"
  SYS32="$(cygpath -u "${SYSTEMROOT:-C:\\Windows}")/System32"
  PS51="$SYS32/WindowsPowerShell/v1.0"
}

@test "recupera do registro o que nao estava no PATH da sessao" {
  local esperado
  esperado="$(cygpath -u "$(powershell.exe -NoProfile -Command '[Environment]::GetEnvironmentVariable("Path","Machine")' | tr -d '\r' | cut -d';' -f1)")"
  PATH="/usr/bin:$SYS32:$PS51"
  refresh_windows_path
  [[ ":$PATH:" == *":$esperado:"* ]]
}

@test "mantem o PATH da sessao na frente e sem duplicatas" {
  PATH="/usr/bin:$SYS32:$PS51"
  refresh_windows_path
  refresh_windows_path
  [[ "$PATH" == /usr/bin:* ]]
  local dups
  dups="$(printf '%s\n' "${PATH//:/$'\n'}" | sort | uniq -d | wc -l)"
  [ "$dups" -eq 0 ]
}

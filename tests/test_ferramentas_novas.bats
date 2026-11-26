#!/usr/bin/env bats
#
# worktrunk: no Windows "wt" é o Windows Terminal, então ter wt no PATH não
# pode contar como worktrunk instalado. _npm_global_install: dry-run não chama
# npm e npm ausente vira falha opcional, não erro de shell.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  source "$REPO_ROOT/lib/core.sh"
  source "$REPO_ROOT/lib/tools.sh"
  msg() { echo "$*"; }
  declare -ga OPTIONAL_ERRORS=() CRITICAL_ERRORS=() INSTALLED_MISC=()
  FAIL_FAST=0
}

@test "worktrunk no Windows não confunde com o wt do Windows Terminal" {
  has_cmd() { [[ "$1" == wt ]]; }
  TARGET_OS=windows
  run cli_tool_installed worktrunk
  [ "$status" -eq 1 ]
  TARGET_OS=linux
  cli_tool_installed worktrunk
}

@test "_npm_global_install em DRY_RUN não chama npm" {
  npm() { echo "NPM-CHAMADO"; }
  has_cmd() { return 0; }
  DRY_RUN=1 run _npm_global_install "Repomix" repomix
  [[ "$output" == *"(dry-run) npm i -g repomix"* ]]
  [[ "$output" != *"NPM-CHAMADO"* ]]
}

@test "_npm_global_install sem npm registra falha opcional" {
  has_cmd() { return 1; }
  DRY_RUN=0 _npm_global_install "ccusage" ccusage || true
  [ "${#OPTIONAL_ERRORS[@]}" -eq 1 ]
  [[ "${OPTIONAL_ERRORS[0]}" == *"ccusage requer npm"* ]]
}

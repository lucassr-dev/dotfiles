#!/usr/bin/env bats
#
# Sem ninguém para responder, ui_confirm diz "não" (antes o default "s" fazia
# chsh para o fish com stdin em EOF) e --yes sem perfil é recusado na entrada.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  source "$REPO_ROOT/lib/core.sh"
  source "$REPO_ROOT/lib/ui.sh"
  UI_MODE=bash
}

@test "ui_confirm com NONINTERACTIVE=1 responde não mesmo com default s" {
  NONINTERACTIVE=1 run ui_confirm "Definir Fish como shell padrão?" y
  [ "$status" -eq 1 ]
  [[ "$output" == *"não-interativo"* ]]
}

@test "ui_confirm com stdin em EOF responde não" {
  run ui_confirm "Definir Fish como shell padrão?" y < /dev/null
  [ "$status" -eq 1 ]
}

@test "--yes sem --profile é recusado" {
  run bash "$REPO_ROOT/install.sh" --yes < /dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"precisa de --profile"* ]]
}

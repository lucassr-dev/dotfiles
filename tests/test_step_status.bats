#!/usr/bin/env bats
#
# step_end sem status deriva o resultado do que a etapa registrou (antes toda
# etapa dizia "Concluido") e detect_os define TARGET_OS/ARCH no shell atual
# (chamado em $(...) o ARCH se perdia).

_etapa() {
  bash -c "
    cd '$BATS_TEST_DIRNAME/..'
    . lib/core.sh
    . lib/colors.sh 2>/dev/null
    . lib/utils.sh
    . lib/components.sh
    . lib/ui.sh
    FAIL_FAST=0
    declare -a CRITICAL_ERRORS=() OPTIONAL_ERRORS=()
    INSTALL_TOTAL_STEPS=3
    INSTALL_STEP=0
    step_begin 'Etapa'
    $1
    step_end
  " 2>&1
}

@test "step_end sem falhas diz Concluido" {
  run _etapa ':'
  [[ "$output" == *"Concluido"* ]]
}

@test "step_end com falha opcional diz Com avisos" {
  run _etapa 'record_failure optional "x falhou"'
  [[ "$output" == *"Com avisos"* ]]
  [[ "$output" != *"Concluido"* ]]
}

@test "step_end com falha crítica diz Com erros" {
  run _etapa 'record_failure critical "x falhou"'
  [[ "$output" == *"Com erros"* ]]
}

@test "detect_os define TARGET_OS e ARCH sem subshell" {
  eval "$(awk '/^detect_os\(\) \{/{d=1} d{print} d && /^\}/{exit}' "$BATS_TEST_DIRNAME/../install.sh")"
  state_set() { :; }
  TARGET_OS="" ARCH=""
  detect_os
  [ -n "$TARGET_OS" ]
  [ -n "$ARCH" ]
}

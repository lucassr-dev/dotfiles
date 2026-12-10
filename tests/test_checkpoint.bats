#!/usr/bin/env bats
# Cobre a lógica de versionamento adicionada em 2026-07-19 (auditoria item 2):
# checkpoint agora grava o SHA do commit do repo e avisa no load se divergir.
# checkpoint_save/load dependem de vários globals do install.sh (SELECTED_*,
# GIT_*, COPY_*) -- declarados vazios/default aqui, igual o script real faz
# antes de sourcing os libs.

setup() {
  export SCRIPT_DIR="$BATS_TEST_DIRNAME/.."
  export SCRIPT_VERSION="1.0.0"
  export TMP_HOME
  TMP_HOME="$(mktemp -d)"
  export HOME="$TMP_HOME"

  declare -gA DOTFILES_STATE=()
  declare -ga SELECTED_CLI_TOOLS=() SELECTED_IA_TOOLS=() SELECTED_TERMINALS=()
  declare -ga SELECTED_RUNTIMES=() SELECTED_NERD_FONTS=() SELECTED_IDES=()
  declare -ga SELECTED_BROWSERS=() SELECTED_DEV_TOOLS=() SELECTED_DATABASES=()
  declare -ga SELECTED_PRODUCTIVITY=() SELECTED_COMMUNICATION=() SELECTED_MEDIA=()
  declare -ga SELECTED_UTILITIES=() GIT_PERSONAL_DIRS=() GIT_WORK_DIRS=()

  source "$SCRIPT_DIR/lib/state.sh"
  source "$SCRIPT_DIR/lib/checkpoint.sh"
}

teardown() {
  rm -rf "$TMP_HOME"
}

@test "_current_repo_sha returns a non-empty value" {
  result="$(_current_repo_sha)"
  [ -n "$result" ]
}

@test "checkpoint_save writes CHECKPOINT_REPO_SHA to the file" {
  checkpoint_save "test-stage"
  grep -Fq "scalar|CHECKPOINT_REPO_SHA|" "$CHECKPOINT_FILE"
}

@test "checkpoint_save then checkpoint_load with matching SHA does not warn" {
  checkpoint_save "test-stage"
  run checkpoint_load
  [ "$status" -eq 0 ]
  [[ "$output" != *"versão diferente"* ]]
}

@test "checkpoint_load warns when CHECKPOINT_REPO_SHA does not match current" {
  checkpoint_save "test-stage"
  sed -i 's/^scalar|CHECKPOINT_REPO_SHA|.*/scalar|CHECKPOINT_REPO_SHA|deadbeefdeadbeefdeadbeefdeadbeefdeadbeef/' "$CHECKPOINT_FILE"
  run checkpoint_load
  [ "$status" -eq 0 ]
  [[ "$output" == *"versão diferente"* ]]
}

@test "checkpoint_save then checkpoint_load roundtrips a state value" {
  state_set "test.roundtrip" "hello"
  checkpoint_save "test-stage"
  state_clear
  checkpoint_load
  result="$(state_get "test.roundtrip")"
  [ "$result" = "hello" ]
}

@test "checkpoint_exists reflects file presence" {
  ! checkpoint_exists
  checkpoint_save "test-stage"
  checkpoint_exists
}

@test "checkpoint_clear removes the checkpoint file" {
  checkpoint_save "test-stage"
  checkpoint_exists
  checkpoint_clear
  ! checkpoint_exists
}

@test "checkpoint preserva item de array com espaço e não executa \$(...) no load" {
  local marker="$TMP_HOME/pwned"
  GIT_PERSONAL_DIRS=("$TMP_HOME/Área de Trabalho" "\$(touch $marker)")
  checkpoint_save "test-stage"
  GIT_PERSONAL_DIRS=()
  checkpoint_load
  [ "${#GIT_PERSONAL_DIRS[@]}" -eq 2 ]
  [ "${GIT_PERSONAL_DIRS[0]}" = "$TMP_HOME/Área de Trabalho" ]
  [ ! -e "$marker" ]
}

@test "checkpoint persiste COPY_* e SELECTED_* fora da lista antiga" {
  COPY_CLAUDE_CONFIG=1
  declare -ga SELECTED_OMZ_PLUGINS=(git fzf-tab)
  checkpoint_save "test-stage"
  unset COPY_CLAUDE_CONFIG SELECTED_OMZ_PLUGINS
  checkpoint_load
  [ "$COPY_CLAUDE_CONFIG" = "1" ]
  [ "${SELECTED_OMZ_PLUGINS[1]}" = "fzf-tab" ]
}

@test "checkpoint_load dentro de função cria variáveis globais" {
  INSTALL_ZSH=1
  checkpoint_save "test-stage"
  unset INSTALL_ZSH
  _carregar() { checkpoint_load; }
  _carregar
  [ "$INSTALL_ZSH" = "1" ]
}

@test "resume pula as etapas concluídas e roda as demais" {
  source "$SCRIPT_DIR/lib/etapas.sh"
  is_truthy() { [[ "${1:-}" == 1 ]]; }
  declare -ga CRITICAL_ERRORS=()
  STEP_CRITICAL_BASE=0
  etapa_concluida shells
  etapa_concluida cli
  ETAPAS_CONCLUIDAS=()
  checkpoint_load
  RESUME_MODE=1
  run etapa_ativa shells
  [ "$status" -eq 1 ]
  run etapa_ativa cli
  [ "$status" -eq 1 ]
  etapa_ativa gui
  [ "$(etapas_ativas_total)" -eq "$(( $(etapas_slugs | wc -l) - 2 ))" ]
}

@test "etapa com erro crítico novo não é marcada como concluída" {
  source "$SCRIPT_DIR/lib/etapas.sh"
  _step_count_array() { local -n _a="$1"; echo "${#_a[@]}"; }
  declare -ga CRITICAL_ERRORS=()
  STEP_CRITICAL_BASE=0
  CRITICAL_ERRORS+=("falhou")
  etapa_concluida cli
  [ "${#ETAPAS_CONCLUIDAS[@]}" -eq 0 ]
}

@test "sem resume, etapa concluída continua ativa" {
  source "$SCRIPT_DIR/lib/etapas.sh"
  ETAPAS_CONCLUIDAS=(shells)
  RESUME_MODE=0
  etapa_ativa shells
}

@test "checkpoint versionado trata conteúdo desconhecido como dado inválido" {
  checkpoint_save "test-stage"
  grep -Fxq 'dotfiles-checkpoint|1' "$CHECKPOINT_FILE"
  printf '\n%s\n' 'touch "$HOME/executado"' >>"$CHECKPOINT_FILE"
  run checkpoint_load
  [ "$status" -ne 0 ]
  [ ! -e "$HOME/executado" ]
}

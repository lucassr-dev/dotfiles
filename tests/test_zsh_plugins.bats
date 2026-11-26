#!/usr/bin/env bats
#
# ~/.zsh_plugins.txt gerado para o antidote. A ordem não é estética: o fzf-tab
# tem de vir depois do compinit (que o .zshrc roda logo após a lista) e antes de
# quem embrulha widgets, e o syntax highlighting tem de ser o último.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  source "$REPO_ROOT/lib/core.sh"
  source "$REPO_ROOT/lib/theme_preview.sh"
  source "$REPO_ROOT/lib/themes.sh"
}

_pos() { grep -n "$1" <<< "$output" | head -1 | cut -d: -f1; }

@test "sem escolha usa o conjunto padrão do repo" {
  SELECTED_OMZ_PLUGINS=() SELECTED_OMZ_EXTERNAL_PLUGINS=()
  run _zsh_plugins_lista
  [[ "$output" == *"ohmyzsh/ohmyzsh path:plugins/git"* ]]
  [[ "$output" == *"ohmyzsh/ohmyzsh path:lib/git.zsh"* ]]
  [[ "$output" == *"Aloxaf/fzf-tab kind:defer"* ]]
  [[ "$output" == *"mroth/evalcache"* ]]
}

@test "ordem: fpath antes do fzf-tab, fzf-tab antes do autosuggest, highlight por último" {
  SELECTED_OMZ_PLUGINS=() SELECTED_OMZ_EXTERNAL_PLUGINS=()
  run _zsh_plugins_lista
  [ "$(_pos zsh-completions)" -lt "$(_pos fzf-tab)" ]
  [ "$(_pos fzf-tab)" -lt "$(_pos zsh-autosuggestions)" ]
  [ "$(_pos zsh-autosuggestions)" -lt "$(_pos fast-syntax-highlighting)" ]
  [ "$(_pos fast-syntax-highlighting)" -eq "$(grep -c . <<< "$output")" ]
}

@test "sem plugin do OMZ não carrega use-omz nem lib/git.zsh" {
  SELECTED_OMZ_PLUGINS=() SELECTED_OMZ_EXTERNAL_PLUGINS=(fzf-tab)
  run _zsh_plugins_lista
  [[ "$output" != *"use-omz"* ]]
  [[ "$output" != *"lib/git.zsh"* ]]
}

@test "só um syntax highlighting, o fast tem prioridade" {
  SELECTED_OMZ_PLUGINS=() SELECTED_OMZ_EXTERNAL_PLUGINS=(zsh-syntax-highlighting fast-syntax-highlighting)
  run _zsh_plugins_lista
  [[ "$output" == *"fast-syntax-highlighting"* ]]
  [[ "$output" != *"zsh-users/zsh-syntax-highlighting"* ]]
}

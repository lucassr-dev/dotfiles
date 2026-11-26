#!/usr/bin/env bats
#
# Gerador do ~/.gitconfig (lib/git_config.sh). Cada teste gera a config num
# HOME temporário e consulta o git de verdade dentro de repositórios reais,
# porque o que importa é o que o git resolve, não o texto gravado.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  ORIG_HOME="$HOME"
  export HOME
  HOME="$(mktemp -d "$ORIG_HOME/.df-bats-git-XXXX")"
  MODE=install DRY_RUN=0 BACKUP_DIR="$HOME/bkp"
  TARGET_OS="linux"
  case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) TARGET_OS="windows" ;; esac
  msg() { :; }; warn() { :; }; record_failure() { :; }
  is_truthy() { [[ "${1:-}" == 1 ]]; }
  DELTA_DISPONIVEL=1
  has_cmd() { [[ "$1" == delta ]] && return $((1 - DELTA_DISPONIVEL)); command -v "$1" >/dev/null 2>&1; }
  # shellcheck disable=SC1091
  source "$REPO_ROOT/lib/fileops.sh"
  # shellcheck disable=SC1091
  source "$REPO_ROOT/lib/git_config.sh"
  GIT_CONFIGURE=1
  GIT_PERSONAL_NAME="Pessoal"; GIT_PERSONAL_EMAIL="pessoal@example.com"
  GIT_PERSONAL_SSH_KEY="$HOME/.ssh/pessoal"
  GIT_WORK_NAME="Work"; GIT_WORK_EMAIL="work@example.com"
  # git_config.sh usa `declare -a`; sourced dentro de setup() isso cria
  # variaveis locais a funcao. -g torna as listas visiveis no corpo do teste.
  declare -ga GIT_PERSONAL_DIRS=("~/projects")
  declare -ga GIT_WORK_DIRS=("$HOME/work")
  GIT_EDITOR=code GIT_PAGER=delta
  for r in qualquer work projects; do
    mkdir -p "$HOME/$r/r"; git -C "$HOME/$r/r" init -q
  done
}

teardown() {
  rm -rf "$HOME"
  HOME="$ORIG_HOME"
}

cfg() { git -C "$HOME/$1/r" config "$2" 2>/dev/null || true; }

@test "identidade pessoal vale fora das pastas mapeadas" {
  install_git_configuration >/dev/null
  [ "$(cfg qualquer user.email)" = "pessoal@example.com" ]
}

@test "sshCommand pessoal nao vaza para fora das pastas mapeadas" {
  install_git_configuration >/dev/null
  [ -z "$(cfg qualquer core.sshCommand)" ]
  [ -n "$(cfg projects core.sshCommand)" ]
}

@test "pasta de trabalho dada como caminho absoluto aplica a conta de trabalho" {
  install_git_configuration >/dev/null
  [ "$(cfg work user.email)" = "work@example.com" ]
}

@test "includeIf grava ~ sem expandir (casa no git.exe do Windows)" {
  install_git_configuration >/dev/null
  run grep -c 'gitdir/i:~/' "$HOME/.gitconfig"
  [ "$output" -eq 2 ]
}

@test "editor grafico recebe --wait" {
  install_git_configuration >/dev/null
  [ "$(cfg qualquer core.editor)" = "code --wait" ]
}

@test "delta disponivel vira pager e diffFilter" {
  install_git_configuration >/dev/null
  [ "$(cfg qualquer core.pager)" = "delta" ]
  [ "$(cfg qualquer interactive.diffFilter)" = "delta --color-only" ]
}

@test "sem delta o pager cai para less e nao grava diffFilter" {
  DELTA_DISPONIVEL=0
  install_git_configuration >/dev/null
  [ "$(cfg qualquer core.pager)" = "less" ]
  [ -z "$(cfg qualquer interactive.diffFilter)" ]
}

@test "credential helper por plataforma" {
  install_git_configuration >/dev/null
  if [[ "$TARGET_OS" == windows ]]; then
    [ "$(cfg qualquer credential.helper)" = "manager" ]
  else
    [ "$(cfg qualquer credential.helper)" = "cache --timeout=3600" ]
  fi
}

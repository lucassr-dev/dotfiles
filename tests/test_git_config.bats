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
  _ensure_backup_dir() { mkdir -p "$BACKUP_DIR"; }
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
  DF_GIT_EDITOR=code DF_GIT_PAGER=delta DF_GIT_SIGN=0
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
  run grep -c 'gitdir/i:~/' "$HOME/.config/git/dotfiles.inc"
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
  if [[ "$TARGET_OS" == windows ]] || command -v git-credential-manager >/dev/null 2>&1; then
    [ "$(cfg qualquer credential.helper)" = "manager" ]
  else
    [ "$(cfg qualquer credential.helper)" = "cache --timeout=3600" ]
  fi
}

@test "~/.gitconfig ganha o include no topo e preserva o que ja tinha" {
  printf '[safe]\n    directory = /srv/repo\n' > "$HOME/.gitconfig"
  install_git_configuration >/dev/null
  [ "$(head -1 "$HOME/.gitconfig")" = "[include]" ]
  [ "$(cfg qualquer safe.directory)" = "/srv/repo" ]
  [ "$(cfg qualquer user.email)" = "pessoal@example.com" ]
}

@test "rodar duas vezes nao duplica o include" {
  install_git_configuration >/dev/null
  install_git_configuration >/dev/null
  [ "$(git config -f "$HOME/.gitconfig" --get-all include.path | grep -c dotfiles.inc)" -eq 1 ]
}

@test "~/.gitconfig gerado pela versao antiga e substituido sem helper duplicado" {
  printf '# Alternar automaticamente entre contas pessoal e trabalho\n[credential]\n    helper = cache --timeout=3600\n    helper = manager-core\n' > "$HOME/.gitconfig"
  install_git_configuration >/dev/null
  # --global: no Windows o Git for Windows tambem grava um helper no nivel de sistema.
  local helpers
  helpers="$(git -C "$HOME/qualquer/r" config --global --includes --get-all credential.helper)"
  [ "$(printf '%s\n' "$helpers" | wc -l)" -eq 1 ]
  [[ "$helpers" != *manager-core* ]]
}

@test "chaves modernas do git" {
  install_git_configuration >/dev/null
  [ "$(cfg qualquer merge.conflictstyle)" = "zdiff3" ]
  [ "$(cfg qualquer diff.algorithm)" = "histogram" ]
  [ "$(cfg qualquer rerere.enabled)" = "true" ]
  [ "$(cfg qualquer rebase.updateRefs)" = "true" ]
  [ "$(cfg qualquer help.autocorrect)" = "prompt" ]
}

@test "assinatura com SSH so quando pedida" {
  install_git_configuration >/dev/null
  [ -z "$(cfg qualquer gpg.format)" ]

  mkdir -p "$HOME/.ssh"
  printf 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITeste pessoal@host\n' > "$HOME/.ssh/pessoal.pub"
  DF_GIT_SIGN=1
  install_git_configuration >/dev/null
  [ "$(cfg qualquer gpg.format)" = "ssh" ]
  [ "$(cfg qualquer commit.gpgSign)" = "true" ]
  [[ "$(cfg qualquer user.signingkey)" == *pessoal.pub ]]
  grep -q '^pessoal@example.com namespaces="git" ssh-ed25519 ' "$HOME/.config/git/allowed_signers"
}

@test "assinatura pedida sem chave .pub nao liga gpgSign" {
  DF_GIT_SIGN=1
  install_git_configuration >/dev/null
  [ -z "$(cfg qualquer commit.gpgSign)" ]
}

@test "sshCommand mantem as aspas do caminho da chave (caminho com espaco)" {
  GIT_PERSONAL_SSH_KEY="$HOME/Minhas Chaves/pessoal"
  install_git_configuration >/dev/null
  [[ "$(cfg projects core.sshCommand)" == *"-i \""*"Minhas Chaves/pessoal\" -o IdentitiesOnly=yes" ]]
}

@test "Windows: sshCommand usa o OpenSSH do sistema e caminho C:/" {
  [[ "$TARGET_OS" == windows ]] || skip "so no Git Bash/Windows"
  install_git_configuration >/dev/null
  local cmd
  cmd="$(cfg projects core.sshCommand)"
  [[ "$cmd" == "C:/Windows/System32/OpenSSH/ssh.exe -i \"C:/"* ]]
}
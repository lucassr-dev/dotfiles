#!/usr/bin/env bats

load helpers/ambiente

setup() {
  ambiente_isolado
  FIXTURE="$TEST_HOME/repo"
  mkdir -p "$FIXTURE/shared/fish"
  cp "$REPO_ROOT/install.sh" "$FIXTURE/"
  cp -R "$REPO_ROOT/lib" "$REPO_ROOT/data" "$FIXTURE/"
}

teardown() { ambiente_limpar; }

_installer() {
  env HOME="$TEST_HOME" XDG_CONFIG_HOME="$TEST_XDG_CONFIG" \
    XDG_DATA_HOME="$TEST_XDG_DATA" XDG_CACHE_HOME="$TEST_XDG_CACHE" \
    XDG_STATE_HOME="$TEST_XDG_STATE" TMPDIR="$TEST_HOME" \
    NO_COLOR=1 FORCE_UI_MODE=bash bash "$FIXTURE/install.sh" "$@" </dev/null
}

@test "perfil parcial funciona e o recorte exclui dependencias base" {
  printf '%s\n' 'install_zsh = 0' 'cli_tools = tmux' > "$TEST_HOME/profile.conf"
  chmod 600 "$TEST_HOME/profile.conf"
  run _installer --profile="$TEST_HOME/profile.conf" --only=configs --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"[1/1]"* ]]
  [[ "$output" != *"instalaria dependências base"* ]]
  [[ "$output" != *$'\033['* ]]
}

@test "export dry-run preserva o conteudo e nao cria destinos" {
  mkdir -p "$TEST_XDG_CONFIG/fish"
  printf 'repo\r\n' > "$FIXTURE/shared/fish/config.fish"
  printf 'local\n' > "$TEST_XDG_CONFIG/fish/config.fish"
  printf 'strict-ssl=true\n' > "$TEST_HOME/.npmrc"
  run _installer export --dry-run
  [ "$status" -eq 0 ]
  cmp "$FIXTURE/shared/fish/config.fish" <(printf 'repo\r\n')
  [ ! -e "$FIXTURE/shared/npm" ]
}

@test "dry-run com perfil preserva checkpoint existente" {
  printf 'CHECKPOINT_STAGE="install"\n' > "$TEST_HOME/.dotfiles-checkpoint"
  chmod 600 "$TEST_HOME/.dotfiles-checkpoint"
  printf '%s\n' 'install_base_deps = 0' 'cli_tools =' 'ia_tools =' 'terminals =' > "$TEST_HOME/profile.conf"
  chmod 600 "$TEST_HOME/profile.conf"
  run _installer --profile="$TEST_HOME/profile.conf" --only=configs --dry-run
  [ "$status" -eq 0 ]
  cmp "$TEST_HOME/.dotfiles-checkpoint" <(printf 'CHECKPOINT_STAGE="install"\n')
  [[ "$output" != *"Deseja retomar"* ]]
}

@test "instalacao real sem terminal exige perfil antes de tocar no sistema" {
  run _installer --only=temas
  [ "$status" -ne 0 ]
  [[ "$output" == *"--profile"* ]]
  [ ! -e "$TEST_HOME/.dotfiles-checkpoint" ]
}

@test "simulacao de SSH nunca cria ~/.ssh" {
  mkdir -p "$FIXTURE/shared/.ssh"
  printf 'Host exemplo\n' > "$FIXTURE/shared/.ssh/config"
  printf 'copy_ssh = 1\n' > "$TEST_HOME/profile.conf"
  chmod 600 "$TEST_HOME/profile.conf"
  run _installer --profile="$TEST_HOME/profile.conf" --only=ssh --dry-run
  [ "$status" -eq 0 ]
  [ ! -e "$TEST_HOME/.ssh" ]
}

@test "perfil de SSH aplica config nova e preserva config existente sem pergunta" {
  mkdir -p "$FIXTURE/shared/.ssh"
  printf 'Host exemplo\n' > "$FIXTURE/shared/.ssh/config"
  printf 'copy_ssh = 1\n' > "$TEST_HOME/profile.conf"
  chmod 600 "$TEST_HOME/profile.conf"
  run _installer --profile="$TEST_HOME/profile.conf" --only=ssh
  [ "$status" -eq 0 ]
  cmp "$FIXTURE/shared/.ssh/config" "$TEST_HOME/.ssh/config"
  printf 'Host existente\n' > "$TEST_HOME/.ssh/config"
  run _installer --profile="$TEST_HOME/profile.conf" --only=ssh
  [ "$status" -eq 0 ]
  cmp "$TEST_HOME/.ssh/config" <(printf 'Host existente\n')
}

@test "recorte vazio explicito falha sem instalar" {
  run _installer --only= --dry-run
  [ "$status" -ne 0 ]
  [[ "$output" == *"--only"* ]]
}

@test "CLI nativa no Linux nao instala Rust quando a selecao nao usa cargo" {
  run no_ambiente '
    . lib/tools.sh
    declare -A APP_SOURCES=()
    SELECTED_CLI_TOOLS=(tmux)
    detect_linux_pkg_manager() { :; }
    _ensure_catalog_loaded() { :; }
    cli_tool_installed() { return 1; }
    ensure_rust_cargo() { echo RUST_INESPERADO; }
    install_linux_packages() { echo "PACOTES=$*"; }
    install_cli_tools_linux
  '
  [[ "$output" == *"PACOTES=optional tmux"* ]]
  [[ "$output" != *"RUST_INESPERADO"* ]]
}

@test "plano JSON lista etapas do perfil sem escrever no home" {
  printf 'cli_tools = tmux\n' > "$TEST_HOME/profile.conf"
  chmod 600 "$TEST_HOME/profile.conf"
  run _installer plan --json --profile="$TEST_HOME/profile.conf" --only=cli,configs
  [ "$status" -eq 0 ]
  printf '%s' "$output" | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["schema_version"] == 1
assert p["kind"] == "plan"
assert [step["id"] for step in p["steps"]] == ["cli", "configs"]
assert p["selections"]["cli_tools"] == ["tmux"]
'
  [ ! -e "$TEST_HOME/.dotfiles-checkpoint" ]
}

@test "inventario anuncia a plataforma e registra a origem do perfil" {
  printf 'cli_tools = ripgrep\n' > "$TEST_HOME/profile.conf"
  chmod 600 "$TEST_HOME/profile.conf"
  run _installer inventory --json --profile="$TEST_HOME/profile.conf"
  [ "$status" -eq 0 ]
  printf '%s' "$output" | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["kind"] == "inventory"
assert p["platform"] in ("linux", "wsl2", "macos", "windows")
assert p["profile"] == "profile"
assert any(entry["id"] == "ripgrep" for entry in p["packages"])
'
}

@test "relatorio JSON registra simulacao por etapa" {
  printf 'cli_tools = tmux\n' > "$TEST_HOME/profile.conf"
  chmod 600 "$TEST_HOME/profile.conf"
  run _installer --profile="$TEST_HOME/profile.conf" --only=configs --dry-run --report-json="$TEST_HOME/report.json"
  [ "$status" -eq 0 ]
  python3 - "$TEST_HOME/report.json" <<'PY'
import json, sys
with open(sys.argv[1]) as handle:
    report = json.load(handle)
assert report["schema_version"] == 1
assert report["steps"] == [{"id": "configs", "status": "simulated"}]
assert report["exit_code"] == 0
PY
}

@test "rollback exibe o plano e recupera o arquivo anterior com --apply" {
  mkdir -p "$FIXTURE/shared/tmux"
  printf 'versao do repo\n' > "$FIXTURE/shared/tmux/.tmux.conf"
  printf 'versao anterior\n' > "$TEST_HOME/.tmux.conf"
  printf 'cli_tools = tmux\n' > "$TEST_HOME/profile.conf"
  chmod 600 "$TEST_HOME/profile.conf"
  run _installer --profile="$TEST_HOME/profile.conf" --only=configs
  [ "$status" -eq 0 ]
  local backups=("$TEST_HOME"/.bkp-*)
  run _installer rollback --from="${backups[0]}"
  [ "$status" -eq 0 ]
  cmp "$TEST_HOME/.tmux.conf" "$FIXTURE/shared/tmux/.tmux.conf"
  run _installer rollback --from="${backups[0]}" --apply
  [ "$status" -eq 0 ]
  cmp "$TEST_HOME/.tmux.conf" <(printf 'versao anterior\n')
}

@test "rollback rejeita manifesto que aponta para fora do HOME" {
  mkdir "$TEST_HOME/.bkp-fixture"
  printf 'dotfiles-backup-1\0file\0/tmp/dotfiles-unapproved\0' > "$TEST_HOME/.bkp-fixture/.dotfiles-manifest"
  chmod 600 "$TEST_HOME/.bkp-fixture/.dotfiles-manifest"
  printf 'backup\n' > "$TEST_HOME/.bkp-fixture/file"
  run _installer rollback --from="$TEST_HOME/.bkp-fixture"
  [ "$status" -ne 0 ]
  [[ "$output" == *"fora do HOME"* ]]
}

@test "catalogo resolve gerenciadores nativos do Linux pelo id cadastrado" {
  run no_ambiente '
    . lib/install_priority.sh
    TARGET_OS=linux
    _ensure_catalog_loaded
    for LINUX_PKG_MANAGER in apt-get dnf pacman zypper; do
      _get_best_install_method tmux
    done
  '
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' apt:tmux dnf:tmux pacman:tmux zypper:tmux)" ]
}

@test "falha de rede retorna erro sem tentar executar o download" {
  bin_falso curl
  bin_falso executador
  run no_ambiente '
    . lib/remote.sh
    DRY_RUN=0
    REMOTE_SCRIPT_ALLOWLIST=example.invalid
    CURL_CONNECT_TIMEOUT=1
    CURL_TIMEOUT_LONG=1
    FAKE_EXIT=7
    export FAKE_EXIT
    record_failure() { echo "$2"; }
    download_and_run_script https://example.invalid/script.sh teste executador
  '
  [ "$status" -ne 0 ]
  [[ "$output" == *"Falha ao baixar"* ]]
  ! grep -q 'executador' "$MOCK_LOG"
  ! grep -q -- '--progress-bar' "$MOCK_LOG"
}

@test "cancelar na revisão do SSH preserva o home" {
  mkdir -p "$FIXTURE/shared/.ssh"
  printf 'Host exemplo\n' > "$FIXTURE/shared/.ssh/config"
  python3 - "$FIXTURE" "$TEST_HOME" <<'PY'
import os
import pathlib
import pty
import select
import signal
import sys
import time

fixture, home = sys.argv[1:]
pid, terminal = pty.fork()
if pid == 0:
    env = dict(os.environ, HOME=home, TERM="xterm", FORCE_UI_MODE="bash")
    os.execvpe("bash", ["bash", fixture + "/install.sh", "--only=ssh", "--plain"], env)

output = bytearray()
def expect(fragment):
    expected = fragment.encode()
    deadline = time.monotonic() + 10
    while expected not in output and time.monotonic() < deadline:
        if select.select([terminal], [], [], 0.2)[0]:
            output.extend(os.read(terminal, 4096))
    assert expected in output, output.decode(errors="replace")

try:
    expect("Enter para começar")
    os.write(terminal, b"\n")
    expect("P para pular.")
    os.write(terminal, b"\n")
    expect("[A] Aplicar")
    os.write(terminal, b"s\n")
    expect("Instalação cancelada.")
    assert os.waitpid(pid, 0)[1] == 0
except BaseException:
    try:
        os.kill(pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    raise
finally:
    os.close(terminal)
assert b"\x1b[" not in output
assert not (pathlib.Path(home) / ".ssh").exists()
assert not (pathlib.Path(home) / ".dotfiles-checkpoint").exists()
PY
}

@test "simulacao de runtimes nao chama mise nem cria configuracao" {
  bin_falso mise
  printf 'runtimes = php, node\n' > "$TEST_HOME/profile.conf"
  chmod 600 "$TEST_HOME/profile.conf"
  PATH="$FAKE_BIN:$PATH" run _installer --profile="$TEST_HOME/profile.conf" --only=runtimes --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"mise use -g php@latest"* ]]
  [[ "$output" == *"mise use -g node@lts"* ]]
  [ ! -e "$TEST_HOME/.config/mise" ]
  [ ! -s "$MOCK_LOG" ]
}

@test "FZF usa esquema monocromatico quando NO_COLOR esta definido" {
  bin_falso fzf
  run no_ambiente '
    ui_select_multi_fzf "Selecao multipla" result "foo" "bar"
    ui_select_single_fzf "Selecao simples" result "foo" "bar"
  '
  [ "$status" -eq 0 ]
  [ "$(grep -c -- "--color=bw" "$MOCK_LOG")" -eq 2 ]
  ! grep -q -- '--color=header' "$MOCK_LOG"
}

@test "texto simples escolhe Bash mesmo com FZF e Gum instalados" {
  python3 - "$REPO_ROOT" <<'PY'
import os
import pty
import sys

pid, terminal = pty.fork()
if pid == 0:
    os.chdir(sys.argv[1])
    os.execvp("bash", ["bash", "-c", """
        . lib/core.sh
        . lib/ui.sh
        has_cmd() { return 0; }
        DOTFILES_PLAIN=1 FORCE_UI_MODE=fzf
        detect_ui_mode
        [[ "$UI_MODE" == bash ]]
    """])
try:
    assert os.waitpid(pid, 0)[1] == 0
finally:
    os.close(terminal)
PY
}

@test "a simulação de fontes no Windows funciona sem extrator ZIP" {
  run no_ambiente '
    . lib/nerd_fonts.sh
    TARGET_OS=windows
    DRY_RUN=1
    SELECTED_NERD_FONTS=(JetBrainsMono)
    has_cmd() { return 1; }
    record_failure() { printf "%s\\n" "$2"; }
    install_nerd_fonts
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"baixaria e instalaria a fonte: JetBrainsMono"* ]]
  [ ! -d "$TEST_HOME/AppData" ]
}

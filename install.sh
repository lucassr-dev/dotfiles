#!/usr/bin/env bash
set -uo pipefail
# shellcheck disable=SC2034,SC2329,SC1091

if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
  if [[ "$OSTYPE" == darwin* ]]; then
    brew_bash=""
    if command -v brew >/dev/null 2>&1; then
      brew_prefix=$(brew --prefix bash 2>/dev/null) && brew_bash="$brew_prefix/bin/bash"
    fi
    for candidate in "$brew_bash" /opt/homebrew/bin/bash /usr/local/bin/bash; do
      [[ -x "$candidate" ]] || continue
      if "$candidate" -c '(( BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 4) ))'; then
        exec "$candidate" "${BASH_SOURCE[0]}" "$@"
      fi
    done
    printf '%s\n' "No macOS, instale o Homebrew em https://brew.sh e rode 'brew install bash'." >&2
  fi
  printf 'Use Bash 4.4 ou mais recente. Versão atual: %s\n' "$BASH_VERSION" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_SHARED="$SCRIPT_DIR/shared"
CONFIG_LINUX="$SCRIPT_DIR/linux"
CONFIG_MACOS="$SCRIPT_DIR/macos"
CONFIG_WINDOWS="$SCRIPT_DIR/windows"
DATA_APPS="$SCRIPT_DIR/data/apps.sh"
DATA_RUNTIMES="$SCRIPT_DIR/data/runtimes.sh"
# lib/core.sh define msg/warn/is_truthy/has_cmd/record_failure/run_with_sudo/
# run_mutating/_ensure_backup_dir (+ BACKUP_DIR). Precisa ser o primeiro
# source: o bloco de dados de apps/runtimes mais abaixo ja chama
# warn() no nivel superior do script, antes de qualquer outro source.
source "$SCRIPT_DIR/lib/core.sh" || exit 1
TARGET_OS=""
ARCH=""
LINUX_PKG_MANAGER=""
LINUX_PKG_UPDATED=0
MODE="install"
FAIL_FAST="${FAIL_FAST:-0}"
DRY_RUN="${DRY_RUN:-0}"
SCRIPT_VERSION="1.0.0"
VERBOSE="${VERBOSE:-0}"
CONFIRM_OVERWRITE="${CONFIRM_OVERWRITE:-0}"
REMOTE_SCRIPT_STRICT="${REMOTE_SCRIPT_STRICT:-1}"
REMOTE_SCRIPT_REQUIRE_CHECKSUM="${REMOTE_SCRIPT_REQUIRE_CHECKSUM:-0}"
REMOTE_SCRIPT_ALLOWLIST="${REMOTE_SCRIPT_ALLOWLIST:-astral.sh,mise.run,sh.rustup.rs,raw.githubusercontent.com,starship.rs,setup.atuin.sh,get.docker.com,ohmyposh.dev,claude.ai,antigravity.google,github.com}"
INSTALL_ZSH="${INSTALL_ZSH:-1}"
INSTALL_FISH="${INSTALL_FISH:-1}"
INSTALL_NUSHELL="${INSTALL_NUSHELL:-0}"
INSTALL_BASE_DEPS=1
BASE_DEPS_INSTALLED=0

COPY_ZSH_CONFIG=0
COPY_FISH_CONFIG=0
COPY_NUSHELL_CONFIG=0
COPY_GIT_CONFIG=0
COPY_NVIM_CONFIG=0
COPY_TMUX_CONFIG=0
COPY_TERMINAL_CONFIG=0
COPY_MISE_CONFIG=0
COPY_STARSHIP_CONFIG=0
COPY_SSH_KEYS=0
COPY_VSCODE_SETTINGS=0
COPY_LAZYGIT_CONFIG=0
COPY_YAZI_CONFIG=0
COPY_BTOP_CONFIG=0
COPY_BAT_CONFIG=0
COPY_KITTY_CONFIG=0
COPY_ALACRITTY_CONFIG=0
COPY_WEZTERM_CONFIG=0
COPY_RIPGREP_CONFIG=0
COPY_NPM_CONFIG=0
COPY_PNPM_CONFIG=0
COPY_YARN_CONFIG=0
COPY_PIP_CONFIG=0
COPY_CARGO_CONFIG=0
COPY_ZED_CONFIG=0
COPY_HELIX_CONFIG=0
COPY_AIDER_CONFIG=0
COPY_CLAUDE_CONFIG=0
COPY_DOCKER_CONFIG=0
COPY_DIRENV_CONFIG=0

PRIVATE_DIR="${DOTFILES_PRIVATE_DIR:-}"
PRIVATE_SHARED=""

if [[ -z "$PRIVATE_DIR" ]]; then
  if [[ -d "$SCRIPT_DIR/../config-private" ]]; then
    PRIVATE_DIR="$SCRIPT_DIR/../config-private"
  elif [[ -d "$HOME/.dotfiles-private" ]]; then
    PRIVATE_DIR="$HOME/.dotfiles-private"
  fi
fi

if [[ -n "$PRIVATE_DIR" ]] && [[ -d "$PRIVATE_DIR/shared" ]]; then
  PRIVATE_SHARED="$PRIVATE_DIR/shared"
fi

declare -a CRITICAL_ERRORS=()
declare -a OPTIONAL_ERRORS=()
declare -a COPIED_PATHS=()
declare -a INSTALLED_PACKAGES=()
declare -a INSTALLED_MISC=()
POST_INSTALL_REPORT_SHOWN=0

# ═══════════════════════════════════════════════════════════
# Trap para cleanup em caso de interrupção (Ctrl+C)
# ═══════════════════════════════════════════════════════════
cleanup_on_exit() {
  local exit_code=$?
  if [[ $exit_code -ne 0 ]] && [[ -f "$HOME/.dotfiles-checkpoint" ]]; then
    echo ""
    echo "⚠️  Instalação interrompida. Execute novamente para retomar."
  fi
  if declare -F report_finish >/dev/null && ! report_finish "$exit_code"; then
    exit_code=1
  fi
  exit "$exit_code"
}
trap cleanup_on_exit EXIT
trap 'echo ""; echo "⚠️  Interrupção detectada (Ctrl+C)"; exit 130' INT TERM

source "$SCRIPT_DIR/lib/state.sh" || exit 1
source "$SCRIPT_DIR/lib/checkpoint.sh" || exit 1

source "$SCRIPT_DIR/lib/cli.sh" || exit 1

# lib/etapas.sh antes do parsing: a validacao de --only/--skip consulta o
# catalogo, e recusar nome errado so vale se for na entrada.
source "$SCRIPT_DIR/lib/etapas.sh" || exit 1
source "$SCRIPT_DIR/lib/perfil.sh" || exit 1
source "$SCRIPT_DIR/lib/crypto.sh" || exit 1
PERFIL_PEDIDO=""
JSON_OUTPUT=0
REPORT_JSON_PATH=""
ROLLBACK_SOURCE=""
ROLLBACK_APPLY=0
NATIVE_INVENTORY_PATH=""

for arg in "$@"; do
  case "$arg" in
    install|export|sync|doctor|diff|plan|inventory|rollback) MODE="$arg" ;;
    -h|--help) show_usage; exit 0 ;;
    -v|--version) show_version; exit 0 ;;
    -n|--dry-run) DRY_RUN=1 ;;
    --confirm-overwrite) CONFIRM_OVERWRITE=1 ;;
    --native-output=*) NATIVE_INVENTORY_PATH="${arg#--native-output=}" ;;
    --from=*) ROLLBACK_SOURCE="${arg#--from=}" ;;
    --apply) ROLLBACK_APPLY=1 ;;
    --report-json=*) REPORT_JSON_PATH="${arg#--report-json=}" ;;
    --ui-theme=light|--ui-theme=dark) export DOTFILES_UI_THEME="${arg#--ui-theme=}" ;;
    --plain) export DOTFILES_PLAIN=1 DOTFILES_REDUCED_MOTION=1 NO_COLOR=1 ;;
    --json) JSON_OUTPUT=1 ;;
    --verbose) VERBOSE=1 ;;
    --no-color) export NO_COLOR=1 ;;
    --only=|--skip=|--profile=|--ssh-identity=)
      err "Informe um valor para ${arg%=}."
      exit 1
      ;;
    --list-stages) etapas_slugs; exit 0 ;;
    --only=*) ETAPAS_ONLY="${arg#--only=}" ;;
    --profile=*) PERFIL_PEDIDO="${arg#--profile=}"; export NONINTERACTIVE=1 ;;
    -y|--yes|--non-interactive) export NONINTERACTIVE=1 ;;
    --ssh-identity=*) CRYPTO_IDENTIDADE="${arg#--ssh-identity=}" ;;
    --list-profiles) perfil_listar; exit 0 ;;
    --skip=*) ETAPAS_SKIP="${arg#--skip=}" ;;
    *)
      echo "Argumento desconhecido: $arg" >&2
      echo "" >&2
      show_usage >&2
      exit 1
      ;;
  esac
done

if declare -F etapas_validar >/dev/null 2>&1; then
  etapas_validar "$ETAPAS_ONLY" "--only" || exit 1
  etapas_validar "$ETAPAS_SKIP" "--skip" || exit 1
fi

# --yes sem perfil cairia nos menus ask_* lendo EOF; recusar aqui e mais claro.
if is_truthy "${NONINTERACTIVE:-0}" && [[ -z "$PERFIL_PEDIDO" ]] && [[ "${MODE:-install}" == "install" || "${MODE:-install}" == "sync" ]]; then
  echo "  ❌ --yes/NONINTERACTIVE precisa de --profile=NOME para saber o que instalar (veja --list-profiles)" >&2
  exit 1
fi

# Identidade errada so apareceria na hora de decifrar, no meio da instalacao,
# depois de tudo o mais ja ter rodado. Melhor parar aqui.
if [[ -n "${CRYPTO_IDENTIDADE:-}" ]]; then
  if [[ ! -r "$CRYPTO_IDENTIDADE" ]]; then
    echo "  ❌ --ssh-identity: arquivo nao encontrado ou sem permissao de leitura: $CRYPTO_IDENTIDADE" >&2
    exit 1
  fi
  if declare -F crypto_identidade_valida >/dev/null 2>&1 && \
     ! crypto_identidade_valida "$CRYPTO_IDENTIDADE"; then
    echo "  ❌ --ssh-identity: $CRYPTO_IDENTIDADE nao contem uma chave AGE-SECRET-KEY" >&2
    echo "     Gere uma com: age-keygen -o CAMINHO" >&2
    exit 1
  fi
fi

source "$SCRIPT_DIR/lib/pkg_helpers.sh" || exit 1

source "$SCRIPT_DIR/lib/fileops.sh" || exit 1

source "$SCRIPT_DIR/lib/preserve_path.sh" || exit 1

# ═══════════════════════════════════════════════════════════
# Seleção Interativa de Apps GUI
# ═══════════════════════════════════════════════════════════

declare -a SELECTED_IDES=()
declare -a SELECTED_BROWSERS=()
declare -a SELECTED_DEV_TOOLS=()
declare -a SELECTED_DATABASES=()
declare -a SELECTED_PRODUCTIVITY=()
declare -a SELECTED_COMMUNICATION=()
declare -a SELECTED_MEDIA=()
declare -a SELECTED_UTILITIES=()
declare -a SELECTED_RUNTIMES=()
declare -a SELECTED_CLI_TOOLS=()
declare -a SELECTED_IA_TOOLS=()
declare -a SELECTED_TERMINALS=()
INTERACTIVE_GUI_APPS=true

# shellcheck disable=SC1090
if [[ -f "$DATA_APPS" ]]; then
  source "$DATA_APPS"
else
  warn "Arquivo de dados de apps não encontrado: $DATA_APPS"
fi
# shellcheck disable=SC1090
if [[ -f "$DATA_RUNTIMES" ]]; then
  source "$DATA_RUNTIMES"
else
  warn "Arquivo de dados de runtimes não encontrado: $DATA_RUNTIMES"
fi

source "$SCRIPT_DIR/lib/colors.sh" || exit 1
source "$SCRIPT_DIR/lib/utils.sh" || exit 1
source "$SCRIPT_DIR/lib/components.sh" || exit 1
source "$SCRIPT_DIR/lib/ui.sh" || exit 1
detect_terminal_capabilities
detect_ui_mode
source "$SCRIPT_DIR/lib/banner.sh" || exit 1
source "$SCRIPT_DIR/lib/selections.sh" || exit 1
source "$SCRIPT_DIR/lib/nerd_fonts.sh" || exit 1
source "$SCRIPT_DIR/lib/theme_preview.sh" || exit 1
source "$SCRIPT_DIR/lib/theme_select.sh" || exit 1
source "$SCRIPT_DIR/lib/themes.sh" || exit 1

declare -A APPS_PROCESSED

mark_app_processed() {
  local app="$1"
  APPS_PROCESSED["$app"]=1
}

is_app_processed() {
  local app="$1"
  [[ "${APPS_PROCESSED[$app]:-0}" == "1" ]]
}

source "$SCRIPT_DIR/lib/install_priority.sh" || exit 1
source "$SCRIPT_DIR/lib/os_linux.sh" || exit 1
source "$SCRIPT_DIR/lib/os_macos.sh" || exit 1
source "$SCRIPT_DIR/lib/os_windows.sh" || exit 1
source "$SCRIPT_DIR/lib/gui_apps.sh" || exit 1
source "$SCRIPT_DIR/lib/app_installers.sh" || exit 1
source "$SCRIPT_DIR/lib/tools.sh" || exit 1
source "$SCRIPT_DIR/lib/git_config.sh" || exit 1
source "$SCRIPT_DIR/lib/ssh.sh" || exit 1
source "$SCRIPT_DIR/lib/runtimes.sh" || exit 1
source "$SCRIPT_DIR/lib/editors.sh" || exit 1
source "$SCRIPT_DIR/lib/report.sh" || exit 1
source "$SCRIPT_DIR/lib/export.sh" || exit 1
# data/themes.sh e lib/theme_assets.sh: o instalador copia configs que pedem um
# tema por NOME (btop.conf pede "catppuccin_mocha"). Quando esse tema nao vem no
# pacote da ferramenta, o nome sozinho nao faz nada — ela cai no padrao, em
# silencio. theme_assets.sh sabe instalar o que falta e ja traz a guarda do btop
# em snap confinado.
source "$SCRIPT_DIR/data/themes.sh" || exit 1
source "$SCRIPT_DIR/lib/theme_assets.sh" || exit 1
# data/config_map.sh: a correspondencia sistema <-> repo como DADO, nao como
# chamada. E o que o doctor precisa para responder "o que aqui esta diferente
# do repo?" -- pergunta que exige iterar a lista, nao so percorre-la uma vez.
source "$SCRIPT_DIR/data/config_map.sh" || exit 1
source "$SCRIPT_DIR/lib/doctor.sh" || exit 1
# lib/diff.sh reaproveita doctor_comparar: e a mesma comparacao, mudando so o
# quanto se mostra dela. Por isso carrega depois.
source "$SCRIPT_DIR/lib/diff.sh" || exit 1

source "$SCRIPT_DIR/lib/review_helpers.sh" || exit 1
source "$SCRIPT_DIR/lib/system.sh" || exit 1
source "$SCRIPT_DIR/lib/remote.sh" || exit 1
source "$SCRIPT_DIR/lib/install_steps.sh" || exit 1
source "$SCRIPT_DIR/lib/apply_configs.sh" || exit 1
source "$SCRIPT_DIR/lib/plan.sh" || exit 1
source "$SCRIPT_DIR/lib/rollback.sh" || exit 1

main() {
  if [[ ! -d "$CONFIG_SHARED" ]]; then
    echo "❌ Pasta shared/ não encontrada em $CONFIG_SHARED" >&2
    exit 1
  fi

  detect_os || exit 1

  if [[ -n "$NATIVE_INVENTORY_PATH" ]] && is_truthy "$DRY_RUN"; then
    err "Use inventory sem --native-output para uma consulta somente leitura."
    exit 1
  fi
  if [[ -n "$REPORT_JSON_PATH" && "$MODE" != install && "$MODE" != sync ]]; then
    err "--report-json exige install ou sync."
    exit 1
  fi
  if [[ "$MODE" != rollback && ( -n "$ROLLBACK_SOURCE" || "$ROLLBACK_APPLY" -eq 1 ) ]]; then
    err "--from e --apply são opções de rollback."
    exit 1
  fi
  if [[ -n "$NATIVE_INVENTORY_PATH" && "$MODE" != inventory ]]; then
    err "--native-output é uma opção do comando inventory."
    exit 1
  fi
  if [[ "$MODE" == rollback ]]; then
    run_rollback
    exit $?
  fi
  if [[ "$MODE" == plan || "$MODE" == inventory ]]; then
    run_plan_command
    exit $?
  elif [[ "$JSON_OUTPUT" -eq 1 ]]; then
    err "--json está disponível para plan e inventory."
    exit 1
  fi

  INSTALL_LOG=""
  if ! is_truthy "$DRY_RUN"; then
    INSTALL_LOG="$HOME/.dotfiles-install-$(date +%Y%m%d-%H%M%S).log"
  fi

  # doctor sai aqui, antes do INSTALL_LOG: diagnostico e read-only e nao deve
  # deixar arquivo para tras so por ter sido consultado.
  if [[ "$MODE" == "doctor" ]]; then
    run_doctor
    exit $?
  fi

  if [[ "$MODE" == "diff" ]]; then
    run_diff
    exit $?
  fi

  if [[ "$MODE" == "export" ]]; then
    export_configs
    exit $?
  fi

  if [[ ! -t 0 ]] && ! is_truthy "$DRY_RUN"; then
    if [[ -z "$PERFIL_PEDIDO" ]]; then
      err "Sem terminal interativo. Use --profile=minimo ou informe um perfil próprio."
      exit 1
    fi
    if is_truthy "$CONFIRM_OVERWRITE"; then
      err "--confirm-overwrite requer um terminal."
      exit 1
    fi
  fi

  if ! is_noninteractive && [[ -t 0 ]]; then
    if ! is_truthy "$DRY_RUN" && checkpoint_exists; then
      show_section_header "Instalação anterior"
      msg_wrap "Enter retoma. N revisa outro plano. S sai."
      local resume_choice
      while true; do
        read -r -p "  → " resume_choice || exit 0
        case "${resume_choice,,}" in
          "")
            checkpoint_load || exit 1
            if [[ -z "$ETAPAS_ONLY" && -z "$ETAPAS_SKIP" ]]; then
              ETAPAS_ONLY="${CHECKPOINT_ONLY:-}"
              ETAPAS_SKIP="${CHECKPOINT_SKIP:-}"
            fi
            etapas_validar "$ETAPAS_ONLY" "--only" || exit 1
            etapas_validar "$ETAPAS_SKIP" "--skip" || exit 1
            RESUME_MODE=1
            break
            ;;
          n) break ;;
          s) exit 0 ;;
        esac
      done
    fi
    if [[ "$RESUME_MODE" -ne 1 ]]; then
      show_banner
      pause_before_next_section "Enter para começar" "true" || exit 0
    fi
  fi

  clear_screen

  # ══════════════════════════════════════════════════════════════
  # ETAPA 1: Seleções Essenciais (pular se resumindo)
  # ══════════════════════════════════════════════════════════════
  if [[ -n "$PERFIL_PEDIDO" ]]; then
    perfil_aplicar "$PERFIL_PEDIDO" || exit 1
    msg ""
    msg "  ${UI_SKY}${UI_BOLD}Perfil${UI_RESET}${UI_OVERLAY1} — ${PERFIL_NOME} (${PERFIL_ARQUIVO})${UI_RESET}"
    _auto_enable_configs
  elif [[ "$RESUME_MODE" -ne 1 && "$ETAPAS_ONLY" == ssh ]]; then
    ask_ssh_keys
    [[ "$COPY_SSH_KEYS" -eq 1 ]] || exit 0
    review_selections
  elif [[ "$RESUME_MODE" -ne 1 ]]; then
    etapa_ativa base && ask_base_dependencies
    ask_shells
    ask_nerd_fonts
    ask_themes
    [[ $INSTALL_ZSH -eq 1 ]] && ask_zsh_plugins
    [[ $INSTALL_STARSHIP -eq 1 ]] && ask_starship_preset
    [[ $INSTALL_OH_MY_POSH -eq 1 ]] && ask_oh_my_posh_theme
    [[ $INSTALL_FISH -eq 1 ]] && ask_fish_plugins

    # ══════════════════════════════════════════════════════════════
    # ETAPA 2: Apps e Ferramentas
    # ══════════════════════════════════════════════════════════════
    ask_terminals
    ask_cli_tools
    ask_ia_tools
    ask_gui_apps
    ask_runtimes
    ask_git_configuration
    etapa_ativa ssh && ask_ssh_keys

    _auto_enable_configs

    # ══════════════════════════════════════════════════════════════
    # Confirmação Final e Checkpoint
    # ══════════════════════════════════════════════════════════════
    review_selections

  else
    msg "  ⏩ Retomando instalação do checkpoint..."
  fi

  if etapa_ativa ssh && [[ "$COPY_SSH_KEYS" -eq 1 && -z "${CRYPTO_IDENTIDADE:-}" ]] &&
      ! is_truthy "$DRY_RUN" && is_noninteractive; then
    local origem arquivo
    origem="$(_resolve_ssh_source)"
    if [[ -n "$origem" ]]; then
      for arquivo in "$origem"/*.age; do
        [[ -f "$arquivo" ]] || continue
        err "Use a identidade age correspondente ou restaure as chaves em um terminal."
        exit 1
      done
    fi
  fi

  local total
  total=$(etapas_ativas_total)
  if [[ "$total" -eq 0 && "$RESUME_MODE" -ne 1 ]]; then
    err "O recorte não seleciona nenhuma etapa. Veja --list-stages."
    exit 1
  fi
  report_init || exit 1
  clear_screen
  if ! is_truthy "$DRY_RUN"; then
    checkpoint_save "install" || exit 1
    (umask 077; : >> "$INSTALL_LOG") || exit 1
    if [[ -t 2 && "${IS_CI:-0}" -eq 0 ]] && ! is_truthy "${DOTFILES_REDUCED_MOTION:-0}"; then
      exec {INSTALL_PROGRESS_FD}>&2
    fi
    local sem_cor=$'s/\033\\[[0-9;?]*[A-Za-z]//g'
    exec > >(tee >(sed -E "$sem_cor" >> "$INSTALL_LOG")) 2>&1
  fi
  if [[ "$MODE" == sync && "${SYNC_EXPORT_FINISHED:-0}" -ne 1 ]]; then
    export_configs || exit 1
    SYNC_EXPORT_FINISHED=1
    checkpoint_save "install" || exit 1
  fi
  step_init "$total"

  # Instalacao recortada tem que se anunciar como recortada. Sem esta linha a
  # tela final diria "concluida" depois de rodar 1 de 13 etapas, e o relatorio
  # pareceria o de uma instalacao inteira que nao instalou quase nada.
  local _recorte
  _recorte="$(etapas_resumo_do_recorte)"
  if [[ -n "$_recorte" ]]; then
    msg ""
    msg "  ${UI_YELLOW}${UI_BOLD}Instalação parcial${UI_RESET}${UI_OVERLAY1} — ${_recorte}${UI_RESET}"
  fi

  if etapa_ativa base; then
    step_begin "Dependências base"
    if install_prerequisites; then
      step_end
      etapa_concluida base
    else
      record_failure critical "Não foi possível preparar as dependências base." "Execute bash install.sh doctor e revise o gerenciador de pacotes."
      step_end error
      report_mark_step base
      print_final_summary
    fi
  fi

  if etapa_ativa shells; then
    local _shell_desc=""
    [[ ${INSTALL_ZSH:-0} -eq 1 ]] && _shell_desc+="Zsh "
    [[ ${INSTALL_FISH:-0} -eq 1 ]] && _shell_desc+="Fish "
    [[ ${INSTALL_NUSHELL:-0} -eq 1 ]] && _shell_desc+="Nushell "
    step_begin "Shells" "${_shell_desc:+${_shell_desc% }}"
    install_selected_shells
    step_end
    etapa_concluida shells
  fi

  if etapa_ativa cli; then
    step_begin "Ferramentas CLI" "${#SELECTED_CLI_TOOLS[@]} ferramentas selecionadas"
    install_selected_cli_tools
    step_end
    etapa_concluida cli
  fi

  if etapa_ativa gui; then
    step_begin "Apps GUI"
    install_selected_gui_apps
    step_end
    etapa_concluida gui
  fi

  # Antes de IA, VS Code e configs: Codex/npx e o merge do settings.json do
  # Claude precisam do node, que numa máquina limpa só existe depois daqui.
  if etapa_ativa runtimes; then
    step_begin "Runtimes" "${#SELECTED_RUNTIMES[@]} runtimes selecionados"
    install_selected_runtimes
    step_end
    etapa_concluida runtimes
  fi

  if etapa_ativa ia; then
    step_begin "Ferramentas IA" "${#SELECTED_IA_TOOLS[@]} ferramentas selecionadas"
    install_selected_ia_tools
    step_end
    etapa_concluida ia
  fi

  if etapa_ativa vscode; then
    step_begin "Extensões VS Code"
    install_vscode_extensions
    step_end
    etapa_concluida vscode
  fi

  if etapa_ativa configs; then
    step_begin "Configs Compartilhados"
    apply_shared_configs
    step_end
    etapa_concluida configs
  fi

  if etapa_ativa ssh; then
    step_begin "Chaves SSH"
    _apply_ssh_keys
    step_end
    etapa_concluida ssh
  fi

  if etapa_ativa git; then
    step_begin "Git" "${GIT_CONFIGURE:+configuracao interativa}"
    install_git_configuration
    step_end
    etapa_concluida git
  fi

  if etapa_ativa plataforma; then
    step_begin "Configs de Plataforma" "${TARGET_OS}"
    case "$TARGET_OS" in
      linux|wsl2) apply_linux_configs ;;
      macos) apply_macos_configs ;;
      windows) apply_windows_configs ;;
    esac
    step_end
    etapa_concluida plataforma
  fi

  if etapa_ativa editores; then
    step_begin "Editores"
    install_selected_editors
    step_end
    etapa_concluida editores
  fi

  if etapa_ativa fontes; then
    step_begin "Fontes Nerd" "${#SELECTED_NERD_FONTS[@]} fontes selecionadas"
    install_nerd_fonts
    step_end
    etapa_concluida fontes
  fi

  if etapa_ativa temas; then
    step_begin "Temas"
    install_selected_themes
    step_end
    etapa_concluida temas
  fi

  if etapa_ativa padroes; then
    step_begin "Padrões do Sistema" "shell e terminal"
    apply_post_install_defaults
    step_end
    etapa_concluida padroes
  fi

  clear_screen

  if ! is_truthy "$DRY_RUN" && [[ ${#CRITICAL_ERRORS[@]} -eq 0 ]]; then
    checkpoint_clear
  fi

  if is_truthy "$DRY_RUN"; then
    msg "  Simulação concluída. Revise as ações acima antes de aplicar o plano."
  else
    print_post_install_report
    POST_INSTALL_REPORT_SHOWN=1
  fi

  print_final_summary
}

main "$@"

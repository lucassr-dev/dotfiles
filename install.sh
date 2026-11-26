#!/usr/bin/env bash
set -uo pipefail
# shellcheck disable=SC2034,SC2329,SC1091

if [[ "${BASH_VERSINFO[0]}" -lt 4 ]] || { [[ "${BASH_VERSINFO[0]}" -eq 4 ]] && [[ "${BASH_VERSINFO[1]}" -lt 3 ]]; }; then
  echo "bash 4.3+ necessario. Versao atual: ${BASH_VERSION}" >&2
  if [[ "$OSTYPE" == darwin* ]]; then
    echo "macOS: instale via 'brew install bash' e use '/opt/homebrew/bin/bash install.sh'" >&2
  fi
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
  exit $exit_code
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

for arg in "$@"; do
  case "$arg" in
    install|export|sync|doctor|diff) MODE="$arg" ;;
    -h|--help) show_usage; exit 0 ;;
    -v|--version) show_version; exit 0 ;;
    -n|--dry-run) DRY_RUN=1 ;;
    --confirm-overwrite) CONFIRM_OVERWRITE=1 ;;
    --verbose) VERBOSE=1 ;;
    --no-color) export NO_COLOR=1 ;;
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

main() {
  if [[ ! -d "$CONFIG_SHARED" ]]; then
    echo "❌ Pasta shared/ não encontrada em $CONFIG_SHARED" >&2
    exit 1
  fi

  detect_os

  # Simulacao nao suja o $HOME: em DRY_RUN o log vai para o diretorio temporario
  # do sistema. Sem isso, cada `DRY_RUN=1 bash install.sh` deixava um
  # .dotfiles-install-*.log permanente no home de quem so queria simular.
  if is_truthy "$DRY_RUN"; then
    INSTALL_LOG="${TMPDIR:-/tmp}/dotfiles-install-dryrun-$(date +%Y%m%d-%H%M%S).log"
  else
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

  if [[ "$MODE" == "sync" ]]; then
    export_configs
    msg ""
    msg "╔══════════════════════════════════════╗"
    msg "║   Agora instalando configs...        ║"
    msg "╚══════════════════════════════════════╝"
    sleep 1
  fi

  if [[ "$MODE" == "install" || "$MODE" == "sync" ]]; then
    if checkpoint_exists && [[ "$RESUME_MODE" -ne 1 ]] && is_noninteractive; then
      msg "  ℹ️  Checkpoint de instalação anterior ignorado (modo não-interativo): $CHECKPOINT_FILE"
    elif checkpoint_exists && [[ "$RESUME_MODE" -ne 1 ]]; then
      echo ""
      echo "╭──────────────────────────────────────────────────────────╮"
      echo "│  🔄 Checkpoint encontrado de instalação anterior         │"
      echo "│     Deseja retomar de onde parou?                        │"
      echo "├──────────────────────────────────────────────────────────┤"
      echo "│  Enter = Retomar    N = Nova instalação                  │"
      echo "╰──────────────────────────────────────────────────────────╯"
      local resume_choice
      read -r -p "  → " resume_choice
      if [[ "${resume_choice,,}" != "n" ]]; then
        if checkpoint_load; then
          RESUME_MODE=1
          msg "  ✅ Checkpoint carregado. Retomando instalação..."
        else
          warn "Checkpoint não pôde ser carregado. Iniciando nova instalação..."
        fi
        sleep 1
      else
        checkpoint_clear
        msg "  🗑️  Checkpoint removido. Iniciando nova instalação..."
        sleep 1
      fi
    fi

    show_banner
    pause_before_next_section "Pressione Enter para começar a configuração..." "true"
  fi

  clear_screen

  # ══════════════════════════════════════════════════════════════
  # ETAPA 1: Seleções Essenciais (pular se resumindo)
  # ══════════════════════════════════════════════════════════════
  if [[ -n "$PERFIL_PEDIDO" ]]; then
    # Caminho do perfil: sem nenhum ask_*. As globais ja vieram do arquivo,
    # so os pre-requisitos e a derivacao de configs continuam necessarios --
    # o primeiro instala o que o resto pressupoe, o segundo liga os COPY_*
    # a partir do que foi escolhido.
    perfil_aplicar "$PERFIL_PEDIDO" || exit 1
    msg ""
    msg "  ${UI_SKY}${UI_BOLD}Perfil${UI_RESET}${UI_OVERLAY1} — ${PERFIL_NOME} (${PERFIL_ARQUIVO})${UI_RESET}"
    install_prerequisites
    UI_MODE=""
    detect_ui_mode
    _auto_enable_configs
    checkpoint_save "install"
  elif [[ "$RESUME_MODE" -ne 1 ]]; then
    ask_base_dependencies
    pause_before_next_section
    install_prerequisites
    UI_MODE=""
    detect_ui_mode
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
    ask_ssh_keys

    _auto_enable_configs

    # ══════════════════════════════════════════════════════════════
    # Confirmação Final e Checkpoint
    # ══════════════════════════════════════════════════════════════
    review_selections

    checkpoint_save "install"
  else
    msg "  ⏩ Retomando instalação do checkpoint..."
  fi

  clear_screen
  # 600 porque o log guarda caminhos e saída de instaladores desta conta; o
  # sed tira as cores, que no arquivo só atrapalham grep/less.
  (umask 077; : >> "$INSTALL_LOG")
  local _sem_cor=$'s/\033\\[[0-9;?]*[A-Za-z]//g'
  exec > >(tee >(sed -E "$_sem_cor" >> "$INSTALL_LOG")) 2>&1
  step_init "$(etapas_ativas_total)"

  # Instalacao recortada tem que se anunciar como recortada. Sem esta linha a
  # tela final diria "concluida" depois de rodar 1 de 13 etapas, e o relatorio
  # pareceria o de uma instalacao inteira que nao instalou quase nada.
  local _recorte
  _recorte="$(etapas_resumo_do_recorte)"
  if [[ -n "$_recorte" ]]; then
    msg ""
    msg "  ${UI_YELLOW}${UI_BOLD}Instalação parcial${UI_RESET}${UI_OVERLAY1} — ${_recorte}${UI_RESET}"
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

  if [[ ${#CRITICAL_ERRORS[@]} -eq 0 ]]; then
    checkpoint_clear
  fi

  print_post_install_report
  POST_INSTALL_REPORT_SHOWN=1

  print_final_summary
}

main "$@"

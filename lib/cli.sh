#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091
#
# Ajuda e versao (--help, --version).
# Extraido do install.sh sem mudar nenhum corpo de funcao.

show_version() {
  echo "dotfiles-installer v${SCRIPT_VERSION}"
}

show_usage() {
  local c="" b="" r=""
  if [[ -t 1 ]] && [[ -z "${NO_COLOR:-}" ]]; then
    c="${UI_SKY:-\033[0;36m}" b="${UI_BOLD:-\033[1m}" r="${UI_RESET:-\033[0m}"
  fi
  echo -e "${b}dotfiles-installer${r} v${SCRIPT_VERSION}"
  echo ""
  echo -e "${b}Uso:${r} bash install.sh [COMANDO] [OPCOES]"
  echo ""
  echo -e "${b}Comandos:${r}"
  echo -e "  ${c}install${r}     Instalar dotfiles no sistema (padrao)"
  echo -e "  ${c}export${r}      Exportar configs do sistema para o repo"
  echo -e "  ${c}sync${r}        Sincronizacao bidirecional"
  echo -e "  ${c}doctor${r}      Diagnosticar ambiente e divergencias (nao altera nada)"
  echo -e "  ${c}diff${r}        Mostrar o que difere entre repo e sistema"
  echo ""
  echo -e "${b}Opcoes:${r}"
  echo -e "  ${c}-h${r}, ${c}--help${r}          Mostrar esta ajuda"
  echo -e "  ${c}-v${r}, ${c}--version${r}       Mostrar versao"
  echo -e "  ${c}-n${r}, ${c}--dry-run${r}       Simular sem alterar o sistema"
  echo -e "  ${c}--verbose${r}           Saida detalhada"
  echo -e "  ${c}--confirm-overwrite${r} Perguntar antes de sobrescrever configs"
  echo -e "  ${c}--no-color${r}          Desativar cores (equivale a NO_COLOR=1)"
  echo -e "  ${c}--only=${r}A,B          Rodar somente estas etapas"
  echo -e "  ${c}--skip=${r}A,B          Rodar tudo menos estas etapas"
  echo -e "  ${c}--profile=${r}NOME      Instalar sem perguntar nada, usando um perfil"
  echo -e "  ${c}-y${r}, ${c}--yes${r}           Nao perguntar nada (exige --profile para instalar)"
  echo -e "  ${c}--list-profiles${r}     Listar os perfis disponiveis"
  echo -e "  ${c}--ssh-identity=${r}PATH  Decifrar chaves com identidade age, sem senha"
  echo ""
  echo -e "${b}Variaveis de ambiente:${r}"
  echo -e "  DRY_RUN=1                    Mesmo que --dry-run"
  echo -e "  CONFIRM_OVERWRITE=1          Mesmo que --confirm-overwrite"
  echo -e "  NO_COLOR=1                   Mesmo que --no-color"
  echo -e "  NONINTERACTIVE=1             Mesmo que --yes"
  echo -e "  FORCE_UI_MODE=bash           Forcar modo de UI (fzf/gum/bash)"
  echo -e "  REMOTE_SCRIPT_STRICT=0       Permitir hosts fora da allowlist"
  echo -e "  REMOTE_SCRIPT_REQUIRE_CHECKSUM=1  Exigir SHA256 para scripts remotos"
  echo -e "  REMOTE_SCRIPT_ALLOWLIST=...  Lista CSV de hosts confiaveis"
  echo ""
  echo -e "${b}Exemplos:${r}"
  echo -e "  bash install.sh                    Instalacao interativa"
  echo -e "  bash install.sh --dry-run          Simular instalacao"
  echo -e "  bash install.sh export             Exportar configs atuais"
  echo -e "  bash install.sh sync --verbose     Sync com saida detalhada"
  echo -e "  bash install.sh doctor             Diagnosticar sem alterar nada"
  echo -e "  bash install.sh diff --verbose     Ver o conteudo de cada diferenca"
  echo -e "  bash install.sh --only=temas       Reinstalar so os temas"
  echo -e "  bash install.sh --skip=fontes,gui  Instalar tudo menos fontes e apps GUI"
  echo -e "  bash install.sh --profile=minimo   Instalacao sem perguntas (maquina nova)"
}

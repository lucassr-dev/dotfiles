#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091

# ═══════════════════════════════════════════════════════════
# Variáveis globais
# ═══════════════════════════════════════════════════════════

declare -a GIT_PERSONAL_DIRS=()
declare -a GIT_WORK_DIRS=()
GIT_PERSONAL_NAME=""
GIT_PERSONAL_EMAIL=""
GIT_PERSONAL_USER=""
GIT_PERSONAL_SSH_KEY=""
GIT_WORK_NAME=""
GIT_WORK_EMAIL=""
GIT_WORK_USER=""
GIT_WORK_SSH_KEY=""
DF_GIT_EDITOR="code"
DF_GIT_PAGER="delta"
DF_GIT_SIGN=0
GIT_CONFIGURE=0

# Pré-carrega defaults a partir dos .gitconfig-personal/.gitconfig-work estáticos
# para que o fluxo interativo sugira valores existentes em vez de campos vazios.
_git_load_static_defaults() {
  local config_dir="${CONFIG_SHARED:-shared}/git"
  local private_dir="${PRIVATE_SHARED:-}"

  # Prioridade: private_shared > config_shared > sistema atual
  local personal_file="" work_file=""
  if [[ -n "$private_dir" ]] && [[ -f "$private_dir/git/.gitconfig-personal" ]]; then
    personal_file="$private_dir/git/.gitconfig-personal"
  elif [[ -f "$config_dir/.gitconfig-personal" ]]; then
    personal_file="$config_dir/.gitconfig-personal"
  elif [[ -f "$HOME/.gitconfig-personal" ]]; then
    personal_file="$HOME/.gitconfig-personal"
  fi

  if [[ -n "$private_dir" ]] && [[ -f "$private_dir/git/.gitconfig-work" ]]; then
    work_file="$private_dir/git/.gitconfig-work"
  elif [[ -f "$config_dir/.gitconfig-work" ]]; then
    work_file="$config_dir/.gitconfig-work"
  elif [[ -f "$HOME/.gitconfig-work" ]]; then
    work_file="$HOME/.gitconfig-work"
  fi

  if [[ -n "$personal_file" ]]; then
    GIT_PERSONAL_NAME="$(git config -f "$personal_file" user.name 2>/dev/null || true)"
    GIT_PERSONAL_EMAIL="$(git config -f "$personal_file" user.email 2>/dev/null || true)"
    GIT_PERSONAL_USER="$(git config -f "$personal_file" github.user 2>/dev/null || true)"
    local ssh_cmd=""
    ssh_cmd="$(git config -f "$personal_file" core.sshCommand 2>/dev/null || true)"
    if [[ "$ssh_cmd" =~ -i[[:space:]]+([^[:space:]]+) ]]; then
      GIT_PERSONAL_SSH_KEY="${BASH_REMATCH[1]}"
      GIT_PERSONAL_SSH_KEY="${GIT_PERSONAL_SSH_KEY/#\~/$HOME}"
      GIT_PERSONAL_SSH_KEY="${GIT_PERSONAL_SSH_KEY%\"}"
      GIT_PERSONAL_SSH_KEY="${GIT_PERSONAL_SSH_KEY#\"}"
    fi
  fi

  if [[ -n "$work_file" ]]; then
    GIT_WORK_NAME="$(git config -f "$work_file" user.name 2>/dev/null || true)"
    GIT_WORK_EMAIL="$(git config -f "$work_file" user.email 2>/dev/null || true)"
    GIT_WORK_USER="$(git config -f "$work_file" github.user 2>/dev/null || true)"
    local ssh_cmd=""
    ssh_cmd="$(git config -f "$work_file" core.sshCommand 2>/dev/null || true)"
    if [[ "$ssh_cmd" =~ -i[[:space:]]+([^[:space:]]+) ]]; then
      GIT_WORK_SSH_KEY="${BASH_REMATCH[1]}"
      GIT_WORK_SSH_KEY="${GIT_WORK_SSH_KEY/#\~/$HOME}"
      GIT_WORK_SSH_KEY="${GIT_WORK_SSH_KEY%\"}"
      GIT_WORK_SSH_KEY="${GIT_WORK_SSH_KEY#\"}"
    fi
  fi
}

# Sanitiza path de diretório para uso em gitdir includeIf
# Remove caracteres perigosos que poderiam injetar diretivas git config
# O ~ fica sem expandir: o git o expande sozinho nos 3 sistemas. Expandir no
# Git Bash gravava /c/Users/..., formato que o git.exe nativo nunca casa.
# SC2088 avisa justamente do ~ literal entre aspas, que aqui e o objetivo.
# shellcheck disable=SC2088
_sanitize_gitdir() {
  local dir="$1"
  [[ "$dir" == "$HOME" ]] && dir="~"
  [[ "$dir" == "$HOME"/* ]] && dir="~/${dir#"$HOME"/}"
  # Rejeitar paths com caracteres que quebram git config
  if [[ "$dir" =~ [\"\'\`\$\;\\] ]]; then
    warn "Diretório rejeitado (caracteres inválidos): $dir"
    return 1
  fi
  if [[ "$dir" == "~" || "$dir" == "~/"* ]]; then
    echo "$dir"
    return 0
  fi
  if [[ "$dir" != /* ]]; then
    warn "Diretório deve ser absoluto ou começar com ~: $dir"
    return 1
  fi
  if [[ "${TARGET_OS:-}" == "windows" ]] && command -v cygpath >/dev/null 2>&1; then
    dir="$(cygpath -m "$dir")"
  fi
  echo "$dir"
}

# Editores gráficos devolvem o controle na hora; sem a flag de espera o git
# recebe a mensagem vazia e aborta o commit.
_git_editor_command() {
  case "$1" in
    code|code-insiders|cursor|windsurf|codium|zed) echo "$1 --wait" ;;
    subl) echo "subl -w" ;;
    *) echo "$1" ;;
  esac
}

# Caminho que o git.exe e o ssh.exe nativos entendem. No Git Bash o $HOME vira
# /c/Users/..., que eles não resolvem em core.sshCommand nem em signingkey.
_git_native_path() {
  local p="$1"
  [[ -z "$p" ]] && return 0
  if [[ "${TARGET_OS:-}" == "windows" ]] && command -v cygpath >/dev/null 2>&1; then
    cygpath -m "$p"
  else
    printf '%s\n' "$p"
  fi
}

# No Windows, o OpenSSH do sistema: é ele que conversa com o ssh-agent do
# Windows. O ssh embutido no Git pediria a senha da chave a cada push.
_git_ssh_bin() {
  if [[ "${TARGET_OS:-}" == "windows" && -f /c/Windows/System32/OpenSSH/ssh.exe ]]; then
    echo "C:/Windows/System32/OpenSSH/ssh.exe"
  else
    echo "ssh"
  fi
}

_write_account_gitconfig() {
  local file="$1" name="$2" email="$3" user="$4" key="$5" sign="$6"
  {
    echo "[user]"
    echo "    name = $name"
    echo "    email = $email"
    echo "    useConfigOnly = true"
    if [[ "$sign" -eq 1 && -n "$key" ]]; then
      echo "    signingkey = ${key}.pub"
    fi
    if [[ -n "$user" ]]; then
      printf '\n[github]\n    user = %s\n' "$user"
    fi
    if [[ -n "$key" ]]; then
      # \" escapado: aspas soltas são sintaxe do formato do gitconfig e somem
      # na leitura, e uma chave num caminho com espaço quebraria o comando.
      printf '\n[core]\n    sshCommand = %s -i \\"%s\\" -o IdentitiesOnly=yes\n' "$(_git_ssh_bin)" "$key"
    fi
  } > "$file"
}

# Assinatura de commits e tags com a chave SSH de cada conta. A mesma chave
# precisa estar no GitHub também como "Signing Key" para o selo "Verified".
_write_ssh_signing() {
  local gitconfig="$1" signers="$HOME/.config/git/allowed_signers" pub
  : > "$signers"
  pub="${GIT_PERSONAL_SSH_KEY:+$GIT_PERSONAL_SSH_KEY.pub}"
  [[ -n "$pub" && -f "$pub" ]] && printf '%s namespaces="git" %s\n' "$GIT_PERSONAL_EMAIL" "$(cut -d' ' -f1,2 "$pub")" >> "$signers"
  pub="${GIT_WORK_SSH_KEY:+$GIT_WORK_SSH_KEY.pub}"
  [[ -n "$pub" && -f "$pub" ]] && printf '%s namespaces="git" %s\n' "$GIT_WORK_EMAIL" "$(cut -d' ' -f1,2 "$pub")" >> "$signers"

  if [[ ! -s "$signers" ]]; then
    warn "  ⚠️  Assinatura pedida, mas nenhuma chave .pub encontrada — commits sem assinatura"
    rm -f "$signers"
    return 0
  fi
  printf '\n[gpg]\n    format = ssh\n\n[gpg "ssh"]\n    allowedSignersFile = ~/.config/git/allowed_signers\n\n[commit]\n    gpgSign = true\n\n[tag]\n    gpgSign = true\n' >> "$gitconfig"
  msg "  🔏 Commits e tags assinados com a chave SSH (adicione a .pub no GitHub como Signing Key)"
}

# Garante o include do dotfiles.inc no TOPO do ~/.gitconfig, preservando o
# resto. Um ~/.gitconfig gerado pela versão antiga do instalador (que
# sobrescrevia o arquivo inteiro) vai para o backup e é trocado.
# SC2088: o ~ literal é intencional, o git expande sozinho.
# shellcheck disable=SC2088
_ensure_gitconfig_includes() {
  local main="$HOME/.gitconfig" ref='~/.config/git/dotfiles.inc'
  if [[ -f "$main" ]] && grep -qF 'Alternar automaticamente entre contas pessoal e trabalho' "$main"; then
    backup_if_exists "$main"
    rm -f "$main"
  fi
  if [[ -f "$main" ]] && git config -f "$main" --get-all include.path 2>/dev/null | grep -qxF "$ref"; then
    return 0
  fi
  [[ -f "$main" ]] && backup_if_exists "$main"
  local tmp
  tmp="$(mktemp)"
  {
    printf '[include]\n    path = %s\n' "$ref"
    if [[ -f "$main" ]]; then
      echo ""
      cat "$main"
    fi
  } > "$tmp"
  mv "$tmp" "$main"
}

_find_ssh_keys() {
  local -n _out_keys="$1"
  _out_keys=()

  if [[ -d "$HOME/.ssh" ]]; then
    while IFS= read -r key; do
      _out_keys+=("$key")
    done < <(find "$HOME/.ssh" -maxdepth 1 -type f ! -name "*.pub" ! -name "known_hosts*" ! -name "config" ! -name "authorized_keys*" 2>/dev/null)
  fi

  if [[ -n "${SCRIPT_DIR:-}" ]] && [[ -d "$SCRIPT_DIR/shared/.ssh" ]]; then
    while IFS= read -r key; do
      local key_basename
      key_basename="$(basename "$key")"
      local found=0
      for existing in "${_out_keys[@]}"; do
        if [[ "$(basename "$existing")" == "$key_basename" ]]; then
          found=1
          break
        fi
      done
      [[ $found -eq 0 ]] && _out_keys+=("$key")
    done < <(find "$SCRIPT_DIR/shared/.ssh" -maxdepth 1 -type f ! -name "*.pub" ! -name "known_hosts*" ! -name "config" ! -name "authorized_keys*" 2>/dev/null)
  fi
}

# ═══════════════════════════════════════════════════════════
# Tela de informação sobre Git multi-conta
# ═══════════════════════════════════════════════════════════

show_git_multi_account_info() {
  show_section_header "🔐 GIT MULTI-CONTA - Configuração Automatizada"

  msg "O Git pode alternar automaticamente entre contas pessoal e trabalho"
  msg "baseado no diretório do projeto."
  msg ""
  msg "📝 Como funciona:"
  msg ""
  msg "  • Você define pastas para projetos pessoais (ex: ~/personal/, ~/projects/)"
  msg "  • Você define pastas para projetos de trabalho (ex: ~/work/, ~/workspace/)"
  msg "  • O Git usa includeIf para aplicar name/email correto automaticamente"
  msg "  • Cada commit terá o autor correto baseado na pasta do repo"
  msg "  • Chaves SSH diferentes para cada conta (pessoal vs trabalho)"
  msg ""
  msg "🎯 Benefícios:"
  msg ""
  msg "  • Sem necessidade de configurar git manualmente em cada repo"
  msg "  • Evita commits com autor errado (ex: email pessoal em repo do trabalho)"
  msg "  • Funciona automaticamente ao clonar novos repos"
  msg "  • Suporte para múltiplos usuários GitHub/GitLab"
  msg "  • Usa a chave SSH correta automaticamente por diretório"
  msg ""
  msg "⚙️  Configurações adicionais:"
  msg ""
  msg "  • Editor padrão (nvim, vim, nano, code, etc)"
  msg "  • Pager para diffs (delta, less, cat)"
  msg "  • Aliases úteis (st, co, lg, etc)"
  msg "  • Configurações avançadas de diff/merge"
  msg ""
}

# ═══════════════════════════════════════════════════════════
# Seleção de configuração Git
# ═══════════════════════════════════════════════════════════

ask_git_configuration() {
  while true; do
    GIT_CONFIGURE=0

    clear_screen
    show_git_multi_account_info

    if ! confirm_action "configurar Git multi-conta"; then
      msg ""
      msg "  ⏭️  Pulando configuração Git"
      return 0
    fi

    GIT_CONFIGURE=1
    _git_load_static_defaults

  msg ""
  msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  msg "  👤 CONTA PESSOAL - Diretórios"
  msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  msg ""
  msg "Digite os diretórios onde você guarda projetos pessoais."
  msg "Separe múltiplos diretórios por espaço."
  msg ""
  msg "Exemplos:"
  msg "  • ~/personal"
  msg "  • ~/projects ~/personal ~/dev"
  msg "  • ~/code/personal ~/github"
  msg ""

  local personal_dirs_input=""
  read -r -p "  Diretórios pessoais (Enter para '~/personal ~/projects'): " personal_dirs_input

  if [[ -z "$personal_dirs_input" ]]; then
    GIT_PERSONAL_DIRS=("$HOME/personal" "$HOME/projects")
  else
    local -a _raw_dirs=()
    read -r -a _raw_dirs <<< "$personal_dirs_input"
    GIT_PERSONAL_DIRS=()
    for _d in "${_raw_dirs[@]}"; do
      _d="${_d/#\~/$HOME}"
      GIT_PERSONAL_DIRS+=("$_d")
    done
  fi

  msg ""
  msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  msg "  👤 CONTA PESSOAL - Dados"
  msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  msg ""

  local _input=""
  local _def_name="${GIT_PERSONAL_NAME:-}"
  local _def_email="${GIT_PERSONAL_EMAIL:-}"
  local _def_user="${GIT_PERSONAL_USER:-}"

  read -r -p "  Nome completo${_def_name:+ [$_def_name]}: " _input
  GIT_PERSONAL_NAME="${_input:-$_def_name}"

  read -r -p "  Email${_def_email:+ [$_def_email]}: " _input
  GIT_PERSONAL_EMAIL="${_input:-$_def_email}"

  read -r -p "  Usuário GitHub/GitLab${_def_user:+ [$_def_user]}: " _input
  GIT_PERSONAL_USER="${_input:-$_def_user}"

  msg ""
  msg "🔑 Chave SSH para conta pessoal:"
  msg ""

  local ssh_keys=()
  _find_ssh_keys ssh_keys

  # Determinar default da chave SSH pessoal
  local _default_key_idx=1
  if [[ -n "$GIT_PERSONAL_SSH_KEY" ]] && [[ ${#ssh_keys[@]} -gt 0 ]]; then
    local _ki=1
    for key in "${ssh_keys[@]}"; do
      if [[ "$key" == "$GIT_PERSONAL_SSH_KEY" ]]; then
        _default_key_idx=$_ki
        break
      fi
      _ki=$((_ki + 1))
    done
  fi

  if [[ ${#ssh_keys[@]} -gt 0 ]]; then
    msg "  Chaves SSH encontradas:"
    local idx=1
    for key in "${ssh_keys[@]}"; do
      local _marker=""
      [[ $idx -eq $_default_key_idx ]] && _marker=" ←"
      msg "    $idx) $(basename "$key")${_marker}"
      idx=$((idx + 1))
    done
    msg ""

    local key_choice=""
    read -r -p "  Selecione uma chave (número) ou digite o caminho [$_default_key_idx]: " key_choice
    key_choice="${key_choice:-$_default_key_idx}"

    if [[ "$key_choice" =~ ^[0-9]+$ ]] && (( key_choice >= 1 )) && (( key_choice <= ${#ssh_keys[@]} )); then
      GIT_PERSONAL_SSH_KEY="${ssh_keys[key_choice-1]}"
    else
      GIT_PERSONAL_SSH_KEY="$key_choice"
    fi
  else
    msg "  ⚠️  Nenhuma chave SSH encontrada em ~/.ssh ou shared/.ssh"
    local _def_ssh="${GIT_PERSONAL_SSH_KEY:-}"
    read -r -p "  Caminho da chave SSH${_def_ssh:+ [$_def_ssh]}: " _input
    GIT_PERSONAL_SSH_KEY="${_input:-$_def_ssh}"
  fi

  msg ""
  msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  msg "  💼 CONTA TRABALHO - Diretórios"
  msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  msg ""
  msg "Digite os diretórios onde você guarda projetos de trabalho."
  msg "Separe múltiplos diretórios por espaço."
  msg ""
  msg "Exemplos:"
  msg "  • ~/work"
  msg "  • ~/work ~/workspace ~/company"
  msg "  • ~/work ~/humu ~/office"
  msg ""

  local work_dirs_input=""
  read -r -p "  Diretórios de trabalho (Enter para '~/work ~/workspace'): " work_dirs_input

  if [[ -z "$work_dirs_input" ]]; then
    GIT_WORK_DIRS=("$HOME/work" "$HOME/workspace")
  else
    local -a _raw_dirs=()
    read -r -a _raw_dirs <<< "$work_dirs_input"
    GIT_WORK_DIRS=()
    for _d in "${_raw_dirs[@]}"; do
      _d="${_d/#\~/$HOME}"
      GIT_WORK_DIRS+=("$_d")
    done
  fi

  msg ""
  msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  msg "  💼 CONTA TRABALHO - Dados"
  msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  msg ""

  local _def_wname="${GIT_WORK_NAME:-}"
  local _def_wemail="${GIT_WORK_EMAIL:-}"
  local _def_wuser="${GIT_WORK_USER:-}"

  read -r -p "  Nome completo${_def_wname:+ [$_def_wname]}: " _input
  GIT_WORK_NAME="${_input:-$_def_wname}"

  read -r -p "  Email${_def_wemail:+ [$_def_wemail]}: " _input
  GIT_WORK_EMAIL="${_input:-$_def_wemail}"

  read -r -p "  Usuário GitHub/GitLab${_def_wuser:+ [$_def_wuser]}: " _input
  GIT_WORK_USER="${_input:-$_def_wuser}"

  msg ""
  msg "🔑 Chave SSH para conta de trabalho:"
  msg ""

  local ssh_keys=()
  _find_ssh_keys ssh_keys

  # Determinar default da chave SSH de trabalho
  local _default_wkey_idx=2
  if [[ -n "$GIT_WORK_SSH_KEY" ]] && [[ ${#ssh_keys[@]} -gt 0 ]]; then
    local _ki=1
    for key in "${ssh_keys[@]}"; do
      if [[ "$key" == "$GIT_WORK_SSH_KEY" ]]; then
        _default_wkey_idx=$_ki
        break
      fi
      _ki=$((_ki + 1))
    done
  fi

  if [[ ${#ssh_keys[@]} -gt 0 ]]; then
    msg "  Chaves SSH encontradas:"
    local idx=1
    for key in "${ssh_keys[@]}"; do
      local _marker=""
      [[ $idx -eq $_default_wkey_idx ]] && _marker=" ←"
      msg "    $idx) $(basename "$key")${_marker}"
      idx=$((idx + 1))
    done
    msg ""

    local key_choice=""
    read -r -p "  Selecione uma chave (número) ou digite o caminho [$_default_wkey_idx]: " key_choice
    key_choice="${key_choice:-$_default_wkey_idx}"

    if [[ "$key_choice" =~ ^[0-9]+$ ]] && (( key_choice >= 1 )) && (( key_choice <= ${#ssh_keys[@]} )); then
      GIT_WORK_SSH_KEY="${ssh_keys[key_choice-1]}"
    else
      GIT_WORK_SSH_KEY="$key_choice"
    fi
  else
    msg "  ⚠️  Nenhuma chave SSH encontrada em ~/.ssh ou shared/.ssh"
    local _def_wssh="${GIT_WORK_SSH_KEY:-}"
    read -r -p "  Caminho da chave SSH${_def_wssh:+ [$_def_wssh]}: " _input
    GIT_WORK_SSH_KEY="${_input:-$_def_wssh}"
  fi

  msg ""
  msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  msg "  ⚙️  PREFERÊNCIAS"
  msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  msg ""

  local editor_input=""
  read -r -p "  Editor padrão (nvim/vim/nano/code) [code]: " editor_input
  DF_GIT_EDITOR="${editor_input:-code}"

  local pager_input=""
  read -r -p "  Pager para diffs (delta/less/cat) [delta]: " pager_input
  DF_GIT_PAGER="${pager_input:-delta}"

  local sign_input=""
  read -r -p "  Assinar commits com a chave SSH? (requer a .pub no GitHub como Signing Key) [s/N]: " sign_input
  DF_GIT_SIGN=0
  [[ "${sign_input,,}" == s* ]] && DF_GIT_SIGN=1

    msg ""
    msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    msg "  ✅ RESUMO DA CONFIGURAÇÃO GIT"
    msg "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    msg ""
    msg "👤 CONTA PESSOAL:"
    msg "  • Nome: $GIT_PERSONAL_NAME"
    msg "  • Email: $GIT_PERSONAL_EMAIL"
    [[ -n "$GIT_PERSONAL_USER" ]] && msg "  • Usuário: $GIT_PERSONAL_USER"
    [[ -n "$GIT_PERSONAL_SSH_KEY" ]] && msg "  • Chave SSH: $GIT_PERSONAL_SSH_KEY"
    msg "  • Diretórios: ${GIT_PERSONAL_DIRS[*]}"
    msg ""
    msg "💼 CONTA TRABALHO:"
    msg "  • Nome: $GIT_WORK_NAME"
    msg "  • Email: $GIT_WORK_EMAIL"
    [[ -n "$GIT_WORK_USER" ]] && msg "  • Usuário: $GIT_WORK_USER"
    [[ -n "$GIT_WORK_SSH_KEY" ]] && msg "  • Chave SSH: $GIT_WORK_SSH_KEY"
    msg "  • Diretórios: ${GIT_WORK_DIRS[*]}"
    msg ""
    msg "⚙️  PREFERÊNCIAS:"
    msg "  • Editor: $DF_GIT_EDITOR"
    msg "  • Pager: $DF_GIT_PAGER"
    msg "  • Assinar commits: $([[ "$DF_GIT_SIGN" == 1 ]] && echo sim || echo não)"

    local git_summary="$GIT_PERSONAL_NAME <$GIT_PERSONAL_EMAIL>"
    if confirm_selection "🔧 Git Config" "$git_summary"; then
      break
    fi
  done
}

# ═══════════════════════════════════════════════════════════
# Instalação da configuração Git
# ═══════════════════════════════════════════════════════════

install_git_configuration() {
  [[ $GIT_CONFIGURE -eq 0 ]] && return 0

  msg "▶ Configurando Git multi-conta"
  msg ""

  if is_truthy "${DRY_RUN:-0}"; then
    msg "  🔎 (dry-run) criaria ~/.gitconfig-personal e ~/.gitconfig-work"
    msg "  🔎 (dry-run) geraria ~/.config/git/dotfiles.inc e o incluiria no topo do ~/.gitconfig"
    msg "  🔎 (dry-run) garantiria diretórios: ${GIT_PERSONAL_DIRS[*]} ${GIT_WORK_DIRS[*]}"
    return 0
  fi

  local personal_key work_key sign=0
  personal_key="$(_git_native_path "$GIT_PERSONAL_SSH_KEY")"
  work_key="$(_git_native_path "$GIT_WORK_SSH_KEY")"
  [[ "${DF_GIT_SIGN:-0}" == "1" ]] && sign=1

  if [[ -z "$GIT_PERSONAL_NAME" ]] || [[ -z "$GIT_PERSONAL_EMAIL" ]]; then
    warn "  ⚠️  Nome ou email pessoal vazio — preservando ~/.gitconfig-personal existente"
  else
    _write_account_gitconfig "$HOME/.gitconfig-personal" "$GIT_PERSONAL_NAME" "$GIT_PERSONAL_EMAIL" "$GIT_PERSONAL_USER" "$personal_key" "$sign"
    msg "  ✅ Criado: ~/.gitconfig-personal"

    # Só a identidade vale em qualquer pasta. O sshCommand da conta pessoal
    # fica restrito aos includeIf, senão força a chave pessoal em todo remoto.
    {
      echo "[user]"
      echo "    name = $GIT_PERSONAL_NAME"
      echo "    email = $GIT_PERSONAL_EMAIL"
      if [[ "$sign" -eq 1 && -n "$personal_key" ]]; then
        echo "    signingkey = ${personal_key}.pub"
      fi
    } > "$HOME/.gitconfig-identity"
  fi

  if [[ -z "$GIT_WORK_NAME" ]] || [[ -z "$GIT_WORK_EMAIL" ]]; then
    warn "  ⚠️  Nome ou email de trabalho vazio — preservando ~/.gitconfig-work existente"
  else
    _write_account_gitconfig "$HOME/.gitconfig-work" "$GIT_WORK_NAME" "$GIT_WORK_EMAIL" "$GIT_WORK_USER" "$work_key" "$sign"
    msg "  ✅ Criado: ~/.gitconfig-work"
  fi

  # Tudo o que o instalador gera mora em ~/.config/git/dotfiles.inc; o
  # ~/.gitconfig só o inclui no topo. Antes ele era sobrescrito inteiro e
  # perdia o que outras ferramentas gravam lá (git lfs, gh, safe.directory).
  local gitconfig="$HOME/.config/git/dotfiles.inc"
  mkdir -p "$(dirname "$gitconfig")"
  backup_if_exists "$gitconfig"
  cat > "$gitconfig" << 'EOF'
# Gerado pelo instalador do dotfiles. Para sobrescrever algo, edite o
# ~/.gitconfig: ele inclui este arquivo no topo, então o que vier depois vale.

# Identidade pessoal como padrão em qualquer pasta; os includeIf abaixo sobrescrevem
[include]
    path = ~/.gitconfig-identity

EOF

  for dir in "${GIT_PERSONAL_DIRS[@]}"; do
    local safe_dir
    safe_dir="$(_sanitize_gitdir "$dir")" || continue
    {
      echo "[includeIf \"gitdir/i:${safe_dir}/\"]"
      echo "    path = ~/.gitconfig-personal"
      echo ""
    } >> "$gitconfig"
  done

  for dir in "${GIT_WORK_DIRS[@]}"; do
    local safe_dir
    safe_dir="$(_sanitize_gitdir "$dir")" || continue
    {
      echo "[includeIf \"gitdir/i:${safe_dir}/\"]"
      echo "    path = ~/.gitconfig-work"
      echo ""
    } >> "$gitconfig"
  done

  local editor_cmd pager="$DF_GIT_PAGER"
  editor_cmd="$(_git_editor_command "$DF_GIT_EDITOR")"
  if [[ "$pager" == "delta" ]] && ! has_cmd delta; then
    warn "  ⚠️  delta não encontrado — usando less como pager do git"
    pager="less"
  fi

  cat >> "$gitconfig" << EOF
[alias]
    st = status
    co = checkout
    br = branch
    ci = commit
    lg = log --oneline --graph --all --decorate
    last = log -1 HEAD
    unstage = reset HEAD --
    undo = reset --soft HEAD~1

[core]
    editor = $editor_cmd
    pager = $pager

# zdiff3: mostra a base do conflito sem repetir as linhas iguais dos dois lados
[merge]
    conflictstyle = zdiff3

[diff]
    algorithm = histogram
    colorMoved = default
    colorMovedWS = allow-indentation-change

# Reaplica sozinho a resolução de um conflito que já foi resolvido antes
[rerere]
    enabled = true
    autoupdate = true

[rebase]
    autoSquash = true
    autoStash = true
    updateRefs = true

[push]
    default = current
    autoSetupRemote = true
    followTags = true

[pull]
    rebase = false

[fetch]
    prune = true

[branch]
    sort = -committerdate

[tag]
    sort = version:refname

[column]
    ui = auto

[help]
    autocorrect = prompt

[commit]
    verbose = true

[init]
    defaultBranch = main
EOF

  if [[ "$pager" == "delta" ]]; then
    cat >> "$gitconfig" << 'EOF_DELTA'

[interactive]
    diffFilter = delta --color-only

[delta]
    navigate = true
    light = false
    side-by-side = true
    line-numbers = true
EOF_DELTA
  fi

  # fsmonitor nativo só existe no Windows e no macOS. longpaths: node_modules
  # passa fácil do limite de 260 caracteres do Windows.
  local helper
  case "${TARGET_OS:-}" in
    windows)
      printf '\n[core]\n    longpaths = true\n    fsmonitor = true\n    untrackedCache = true\n\n[credential]\n    helper = manager\n' >> "$gitconfig"
      helper="manager"
      ;;
    macos)
      printf '\n[core]\n    fsmonitor = true\n    untrackedCache = true\n\n[credential]\n    helper = osxkeychain\n' >> "$gitconfig"
      helper="osxkeychain"
      ;;
    *)
      helper="cache --timeout=3600"
      has_cmd git-credential-manager && helper="manager"
      printf '\n[core]\n    untrackedCache = true\n\n[credential]\n    helper = %s\n' "$helper" >> "$gitconfig"
      ;;
  esac
  msg "  ℹ️  Credential helper: $helper"

  if [[ "$sign" -eq 1 ]]; then
    _write_ssh_signing "$gitconfig"
  fi

  _ensure_gitconfig_includes
  msg "  ✅ Criado: ~/.config/git/dotfiles.inc (incluído no topo do ~/.gitconfig)"
  msg ""

  msg "  📁 Criando diretórios configurados..."
  for dir in "${GIT_PERSONAL_DIRS[@]}" "${GIT_WORK_DIRS[@]}"; do
    local expanded_dir="${dir/#\~/$HOME}"
    if [[ ! -d "$expanded_dir" ]]; then
      if mkdir -p "$expanded_dir" 2>/dev/null; then
        msg "    ✅ $dir"
      else
        warn "    ⚠️  Falha ao criar $dir"
      fi
    else
      msg "    ✅ $dir (já existe)"
    fi
  done

  # ── Gerar ~/.ssh/config com Host aliases para GitHub ──
  generate_ssh_config

  msg ""
  msg "  ✅ Configuração Git multi-conta concluída!"
  msg ""

  INSTALLED_MISC+=("git: multi-conta configurada")
}

# ═══════════════════════════════════════════════════════════
# Geração de ~/.ssh/config com Host aliases
# ═══════════════════════════════════════════════════════════
#
# Complementa o sshCommand do gitconfig. O sshCommand seleciona
# a chave por diretório (pós-clone), enquanto o Host alias
# permite clones com git@github.com-<user>:... (pré-clone).

generate_ssh_config() {
  local ssh_config="$HOME/.ssh/config"

  # Se manage_ssh_keys já copiou o config estático do repo, não sobrescrever
  if [[ -f "$ssh_config" ]] && grep -q "github.com-" "$ssh_config" 2>/dev/null; then
    msg "  ℹ️  SSH config já contém Host aliases (copiado do repo)"
    return 0
  fi

  local needs_write=0
  local entries=()

  # Coletar entradas a gerar (pessoal + trabalho)
  if [[ -n "$GIT_PERSONAL_USER" ]] && [[ -n "$GIT_PERSONAL_SSH_KEY" ]]; then
    local host_alias="github.com-${GIT_PERSONAL_USER}"
    entries+=("$host_alias|$GIT_PERSONAL_SSH_KEY")
  fi

  if [[ -n "$GIT_WORK_USER" ]] && [[ -n "$GIT_WORK_SSH_KEY" ]]; then
    local host_alias="github.com-${GIT_WORK_USER}"
    entries+=("$host_alias|$GIT_WORK_SSH_KEY")
  fi

  [[ ${#entries[@]} -eq 0 ]] && return 0

  mkdir -p "$HOME/.ssh"

  # Verificar quais entradas já existem
  local new_entries=()
  for entry in "${entries[@]}"; do
    local alias="${entry%%|*}"
    if [[ -f "$ssh_config" ]] && grep -q "^Host ${alias}$" "$ssh_config" 2>/dev/null; then
      msg "  ℹ️  SSH Host '$alias' já configurado"
    else
      new_entries+=("$entry")
      needs_write=1
    fi
  done

  [[ $needs_write -eq 0 ]] && return 0

  # Adicionar novas entradas ao config (append, preserva existente)
  {
    # Separador se o arquivo já existe e tem conteúdo
    if [[ -f "$ssh_config" ]] && [[ -s "$ssh_config" ]]; then
      echo ""
      echo "# ── Gerado por dotfiles installer ──"
    else
      echo "# ════════════════════════════════════════════════════════════════"
      echo "# SSH Config - Gerado pelo dotfiles installer"
      echo "# ════════════════════════════════════════════════════════════════"
    fi

    for entry in "${new_entries[@]}"; do
      local alias="${entry%%|*}"
      local key="${entry##*|}"
      echo ""
      echo "Host ${alias}"
      echo "    HostName github.com"
      echo "    User git"
      echo "    IdentityFile ${key}"
      echo "    IdentitiesOnly yes"
    done

    # Adicionar bloco global se o arquivo é novo
    if [[ ! -f "$ssh_config" ]] || [[ ! -s "$ssh_config" ]]; then
      echo ""
      echo "# ════════════════════════════════════════════════════════════════"
      echo "# Configurações Globais"
      echo "# ════════════════════════════════════════════════════════════════"
      echo "Host *"
      echo "    AddKeysToAgent yes"
      echo "    ServerAliveInterval 60"
      echo "    ServerAliveCountMax 3"
    fi
  } >> "$ssh_config"

  chmod 600 "$ssh_config"

  for entry in "${new_entries[@]}"; do
    local alias="${entry%%|*}"
    msg "  ✅ SSH Host '${alias}' configurado"
  done
}

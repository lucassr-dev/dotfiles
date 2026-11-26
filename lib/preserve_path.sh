#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091
#
# Preservacao de PATH e configs que o usuario ja tinha no zsh/fish.
# Extraido do install.sh sem mudar nenhum corpo de funcao.

# ═══════════════════════════════════════════════════════════
# Preservação de PATH e configurações existentes
# ═══════════════════════════════════════════════════════════

tool_config_exists() {
  local file="$1"
  local line="$2"

  [[ ! -f "$file" ]] && return 1
  case "$line" in
    *"NVM_DIR"*|*"nvm.sh"*)
      grep -q "NVM_DIR\|nvm\.sh" "$file" 2>/dev/null && return 0
      ;;
    *"ANDROID_HOME"*|*"ANDROID_SDK_ROOT"*)
      grep -q "ANDROID_HOME\|ANDROID_SDK_ROOT" "$file" 2>/dev/null && return 0
      ;;
    *"/Android/Sdk"*|*"/platform-tools"*)
      grep -q "Android/Sdk\|platform-tools" "$file" 2>/dev/null && return 0
      ;;
    *"SDKMAN_DIR"*|*"sdkman-init"*)
      grep -q "SDKMAN_DIR\|sdkman-init" "$file" 2>/dev/null && return 0
      ;;
    *"PYENV_ROOT"*|*"pyenv init"*)
      grep -q "PYENV_ROOT\|pyenv init" "$file" 2>/dev/null && return 0
      ;;
    *"RBENV_ROOT"*|*"rbenv init"*)
      grep -q "RBENV_ROOT\|rbenv init" "$file" 2>/dev/null && return 0
      ;;
    *"JAVA_HOME"*)
      grep -q "JAVA_HOME" "$file" 2>/dev/null && return 0
      ;;
    *"GOPATH"*|*"GOROOT"*)
      grep -q "GOPATH\|GOROOT" "$file" 2>/dev/null && return 0
      ;;
    *"/go/bin"*)
      grep -q "/go/bin" "$file" 2>/dev/null && return 0
      ;;
    *".yarn/bin"*|*".config/yarn"*)
      grep -q "\.yarn/bin\|\.config/yarn" "$file" 2>/dev/null && return 0
      ;;
    *"PNPM_HOME"*|*".local/share/pnpm"*)
      grep -q "PNPM_HOME\|\.local/share/pnpm" "$file" 2>/dev/null && return 0
      ;;
    *"BUN_INSTALL"*|*".bun/bin"*)
      grep -q "BUN_INSTALL\|\.bun/bin" "$file" 2>/dev/null && return 0
      ;;
    *"DENO_INSTALL"*|*".deno/bin"*)
      grep -q "DENO_INSTALL\|\.deno/bin" "$file" 2>/dev/null && return 0
      ;;
    *"FLUTTER_HOME"*|*"flutter/bin"*)
      grep -q "FLUTTER_HOME\|flutter/bin" "$file" 2>/dev/null && return 0
      ;;
    *"DOTNET_ROOT"*|*".dotnet"*)
      grep -q "DOTNET_ROOT\|\.dotnet" "$file" 2>/dev/null && return 0
      ;;
    *"mise"*"activate"*|*"mise/shims"*)
      grep -q "mise.*activate\|mise/shims" "$file" 2>/dev/null && return 0
      ;;
    *"HOMEBREW_PREFIX"*|*"/home/linuxbrew"*)
      grep -q "HOMEBREW_PREFIX\|/home/linuxbrew" "$file" 2>/dev/null && return 0
      ;;
    *"/snap/bin"*)
      grep -q "/snap/bin" "$file" 2>/dev/null && return 0
      ;;
  esac

  return 1
}
append_preserved_config() {
  local file="$1"
  local preserved_config="$2"
  local added_count=0
  local skipped_count=0

  [[ -z "$preserved_config" ]] && return 0
  [[ ! -f "$file" ]] && return 1

  local lines_to_add=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" ]] && continue
    [[ "$line" =~ ^#.*═ ]] && continue
    [[ "$line" =~ ^#.*[Pp]reservad ]] && continue

    if tool_config_exists "$file" "$line"; then
      ((skipped_count++))
    else
      lines_to_add+=("$line")
      ((added_count++))
    fi
  done <<< "$preserved_config"

  if [[ ${#lines_to_add[@]} -gt 0 ]]; then
    append_block_to_file "$file" \
      "" \
      "# ═══════════════════════════════════════════════════════════" \
      "# Configurações preservadas do arquivo anterior" \
      "# (NVM, Android, SDKMAN, pyenv, Go, yarn, pnpm, etc.)" \
      "# ═══════════════════════════════════════════════════════════" \
      "${lines_to_add[@]}"
    msg "    ✅ $added_count configurações preservadas"
    [[ $skipped_count -gt 0 ]] && msg "    ℹ️  $skipped_count já existiam (ignoradas)"
  else
    msg "    ℹ️  Todas as configurações já existem no novo arquivo"
  fi
}

extract_user_path_config_zsh() {
  local zshrc="$HOME/.zshrc"
  [[ -f "$zshrc" ]] || return

  local preserved_lines=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" ]] && continue

    case "$line" in
      *"NVM_DIR"*|*"nvm.sh"*|*"nvm bash_completion"*)
        preserved_lines+=("$line")
        ;;
      *"ANDROID_HOME"*|*"ANDROID_SDK_ROOT"*|*"/Android/Sdk"*|*"/android"*"/tools"*|*"/platform-tools"*)
        preserved_lines+=("$line")
        ;;
      *"SDKMAN_DIR"*|*"sdkman-init.sh"*|*".sdkman"*)
        preserved_lines+=("$line")
        ;;
      *"PYENV_ROOT"*|*"pyenv init"*)
        preserved_lines+=("$line")
        ;;
      *"RBENV_ROOT"*|*"rbenv init"*)
        preserved_lines+=("$line")
        ;;
      *"JAVA_HOME"*|*"JDK_HOME"*)
        preserved_lines+=("$line")
        ;;
      *"GOPATH"*|*"GOROOT"*|*"/go/bin"*)
        preserved_lines+=("$line")
        ;;
      *".yarn/bin"*|*".config/yarn"*|*"yarn global"*)
        preserved_lines+=("$line")
        ;;
      *"PNPM_HOME"*|*".local/share/pnpm"*)
        preserved_lines+=("$line")
        ;;
      *"BUN_INSTALL"*|*".bun/bin"*)
        preserved_lines+=("$line")
        ;;
      *"DENO_INSTALL"*|*".deno/bin"*)
        preserved_lines+=("$line")
        ;;
      *"FLUTTER_HOME"*|*"flutter/bin"*)
        preserved_lines+=("$line")
        ;;
      *"DOTNET_ROOT"*|*".dotnet"*)
        preserved_lines+=("$line")
        ;;
      *".cargo/env"*|*"CARGO_HOME"*|*"RUSTUP_HOME"*)
        ;;
      *"/home/linuxbrew"*|*"HOMEBREW_PREFIX"*)
        preserved_lines+=("$line")
        ;;
      *"/snap/bin"*)
        preserved_lines+=("$line")
        ;;
    esac
  done < "$zshrc"

  if [[ ${#preserved_lines[@]} -gt 0 ]]; then
    printf '%s\n' ""
    printf '%s\n' "# ═══════════════════════════════════════════════════════════"
    printf '%s\n' "# Configurações preservadas do .zshrc anterior"
    printf '%s\n' "# (NVM, Android, SDKMAN, pyenv, Go, yarn, pnpm, etc.)"
    printf '%s\n' "# ═══════════════════════════════════════════════════════════"
    printf '%s\n' "${preserved_lines[@]}"
  fi
}

extract_user_path_config_fish() {
  local fishrc="$HOME/.config/fish/config.fish"
  [[ -f "$fishrc" ]] || return

  local preserved_lines=()

  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" ]] && continue

    case "$line" in
      *"NVM_DIR"*|*"nvm.fish"*|*"bass"*"nvm"*)
        preserved_lines+=("$line")
        ;;
      *"ANDROID_HOME"*|*"ANDROID_SDK_ROOT"*|*"/Android/Sdk"*|*"/android"*"/tools"*|*"/platform-tools"*)
        preserved_lines+=("$line")
        ;;
      *"SDKMAN_DIR"*|*".sdkman"*)
        preserved_lines+=("$line")
        ;;
      *"PYENV_ROOT"*|*"pyenv init"*)
        preserved_lines+=("$line")
        ;;
      *"RBENV_ROOT"*|*"rbenv init"*)
        preserved_lines+=("$line")
        ;;
      *"JAVA_HOME"*|*"JDK_HOME"*)
        preserved_lines+=("$line")
        ;;
      *"GOPATH"*|*"GOROOT"*|*"/go/bin"*)
        preserved_lines+=("$line")
        ;;
      *".yarn/bin"*|*".config/yarn"*|*"yarn global"*)
        preserved_lines+=("$line")
        ;;
      *"PNPM_HOME"*|*".local/share/pnpm"*)
        preserved_lines+=("$line")
        ;;
      *"BUN_INSTALL"*|*".bun/bin"*)
        preserved_lines+=("$line")
        ;;
      *"DENO_INSTALL"*|*".deno/bin"*)
        preserved_lines+=("$line")
        ;;
      *"FLUTTER_HOME"*|*"flutter/bin"*)
        preserved_lines+=("$line")
        ;;
      *"DOTNET_ROOT"*|*".dotnet"*)
        preserved_lines+=("$line")
        ;;
      *"/home/linuxbrew"*|*"HOMEBREW_PREFIX"*)
        preserved_lines+=("$line")
        ;;
      *"/snap/bin"*)
        preserved_lines+=("$line")
        ;;
    esac
  done < "$fishrc"

  if [[ ${#preserved_lines[@]} -gt 0 ]]; then
    printf '%s\n' ""
    printf '%s\n' "# ═══════════════════════════════════════════════════════════"
    printf '%s\n' "# Configurações preservadas do config.fish anterior"
    printf '%s\n' "# (NVM, Android, SDKMAN, pyenv, Go, yarn, pnpm, etc.)"
    printf '%s\n' "# ═══════════════════════════════════════════════════════════"
    printf '%s\n' "${preserved_lines[@]}"
  fi
}

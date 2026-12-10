#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2329,SC1091
#
# Scripts remotos: allowlist de hosts, checksum SHA256 e download_and_run_script.
# Extraido do install.sh sem mudar nenhum corpo de funcao.

_extract_url_host() {
  local url="$1"
  url="${url#*://}"
  url="${url%%/*}"
  url="${url%%\?*}"
  url="${url%%#*}"
  url="${url%%:*}"
  printf '%s\n' "$url"
}

_is_trusted_remote_host() {
  local host="$1"
  local allowed
  local -a allowlist=()
  IFS=',' read -r -a allowlist <<< "$REMOTE_SCRIPT_ALLOWLIST"

  for allowed in "${allowlist[@]}"; do
    allowed="${allowed// /}"
    [[ -z "$allowed" ]] && continue
    if [[ "$host" == "$allowed" || "$host" == *."$allowed" ]]; then
      return 0
    fi
  done
  return 1
}

_sha256_file() {
  local file="$1"
  if has_cmd sha256sum; then
    sha256sum "$file" | awk '{print $1}'
    return 0
  fi
  if has_cmd shasum; then
    shasum -a 256 "$file" | awk '{print $1}'
    return 0
  fi
  return 1
}

_verify_remote_script_checksum() {
  local file="$1"
  local friendly="$2"
  local expected="${3:-}"

  if [[ -z "$expected" ]]; then
    if is_truthy "$REMOTE_SCRIPT_REQUIRE_CHECKSUM"; then
      record_failure "critical" "Checksum SHA256 obrigatório e ausente para $friendly"
      return 1
    fi
    warn "Script remoto sem checksum SHA256: $friendly (use REMOTE_SCRIPT_REQUIRE_CHECKSUM=1 para bloquear)"
    return 0
  fi

  local current=""
  current="$(_sha256_file "$file" 2>/dev/null || true)"
  if [[ -z "$current" ]]; then
    record_failure "critical" "Ferramenta SHA256 indisponível para validar script de $friendly"
    return 1
  fi
  if [[ "$current" != "$expected" ]]; then
    record_failure "critical" "Checksum SHA256 inválido para $friendly (esperado $expected, obtido $current)"
    return 1
  fi

  return 0
}

download_and_run_script() {
  local url="$1"
  local friendly="$2"
  local shell_bin="${3:-sh}"
  local curl_extra="${4:-}"
  local script_args="${5:-}"
  local expected_sha256="${6:-}"
  local host=""

  host="$(_extract_url_host "$url")"
  if [[ -z "$host" ]]; then
    record_failure "critical" "URL inválida para instalador remoto ($friendly): $url"
    return 1
  fi

  if ! _is_trusted_remote_host "$host"; then
    local trust_msg="Host remoto não permitido para $friendly: $host (ajuste REMOTE_SCRIPT_ALLOWLIST)"
    if is_truthy "$REMOTE_SCRIPT_STRICT"; then
      record_failure "critical" "$trust_msg"
      return 1
    fi
    warn "$trust_msg"
  fi

  if is_truthy "$DRY_RUN"; then
    msg "  🔎 (dry-run) script remoto: $friendly ($url)"
    return 0
  fi

  if ! has_cmd curl; then
    record_failure "critical" "curl não encontrado. Instale curl primeiro para continuar."
    return 1
  fi
  if ! has_cmd "$shell_bin"; then
    record_failure "critical" "Shell '$shell_bin' não encontrada para executar script de $friendly"
    return 1
  fi

  local temp_script=""
  temp_script="$(mktemp)" || {
    record_failure "critical" "Falha ao criar arquivo temporário para instalador $friendly"
    return 1
  }

  local -a curl_args=(-fsSL --proto '=https' --tlsv1.2 --retry 3 --retry-delay 1 --connect-timeout "$CURL_CONNECT_TIMEOUT" --max-time "$CURL_TIMEOUT_LONG")
  if [[ -n "$curl_extra" ]]; then
    local -a extra_args=()
    read -r -a extra_args <<< "$curl_extra"
    curl_args+=("${extra_args[@]}")
  fi

  local download_rc=0
  if [[ -n "${INSTALL_PROGRESS_FD:-}" && -t "$INSTALL_PROGRESS_FD" ]]; then
    curl "${curl_args[@]}" --no-silent --progress-bar "$url" -o "$temp_script" 2>&"$INSTALL_PROGRESS_FD" || download_rc=$?
  else
    curl "${curl_args[@]}" "$url" -o "$temp_script" || download_rc=$?
  fi
  if [[ "$download_rc" -ne 0 ]]; then
    rm -f "$temp_script"
    record_failure "critical" "Falha ao baixar instalador $friendly"
    return 1
  fi

  chmod 700 "$temp_script" 2>/dev/null || true
  if ! _verify_remote_script_checksum "$temp_script" "$friendly" "$expected_sha256"; then
    rm -f "$temp_script"
    return 1
  fi

  local rc=0
  local -a exec_args=()
  if [[ -n "$script_args" ]]; then
    read -r -a exec_args <<< "$script_args"
  fi

  # < /dev/null evita que scripts interativos travem esperando input
  if is_truthy "$VERBOSE"; then
    "$shell_bin" "$temp_script" "${exec_args[@]}" < /dev/null || rc=$?
  else
    "$shell_bin" "$temp_script" "${exec_args[@]}" < /dev/null >/dev/null 2>&1 || rc=$?
  fi
  rm -f "$temp_script"

  [[ $rc -eq 0 ]]
}

#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-restore.XXXXXXXX")"
trap 'rm -rf -- "$fixture"' EXIT
workspace_home="$fixture/Usuário de teste"
mkdir -p "$workspace_home"
profile="$fixture/restore.conf"

cat > "$profile" <<'PROFILE'
install_base_deps = 0
install_zsh = 0
install_fish = 0
install_nushell = 0
cli_tools = tmux
PROFILE
chmod 600 "$profile"

restore() {
  env HOME="$workspace_home" XDG_CONFIG_HOME="$workspace_home/.config" \
    XDG_CACHE_HOME="$workspace_home/.cache" XDG_DATA_HOME="$workspace_home/.local/share" \
    XDG_STATE_HOME="$workspace_home/.local/state" NO_COLOR=1 FORCE_UI_MODE=bash \
    DOTFILES_REDUCED_MOTION=1 "$BASH" "$repo/install.sh" \
    --profile="$profile" --only=configs "$@" </dev/null
}

destination="$workspace_home/.tmux.conf"
source_config="$repo/shared/tmux/.tmux.conf"

restore --dry-run
[[ ! -e "$destination" && ! -e "$workspace_home/.dotfiles-checkpoint" ]]
restore
cmp "$source_config" "$destination"
restore
[[ -z "$(find "$workspace_home" -maxdepth 1 -name '.bkp-*' -print)" ]]

printf '%s\n' '# configuração anterior' > "$destination"
restore
cmp "$source_config" "$destination"
shopt -s nullglob
backups=("$workspace_home"/.bkp-*/.tmux.conf)
[[ "${#backups[@]}" -eq 1 ]]
cmp "${backups[0]}" <(printf '%s\n' '# configuração anterior')
[[ ! -e "$workspace_home/.dotfiles-checkpoint" ]]
printf 'Restauração, reexecução e backup verificados em %s (%s).\n' "$OSTYPE" "$(uname -m)"

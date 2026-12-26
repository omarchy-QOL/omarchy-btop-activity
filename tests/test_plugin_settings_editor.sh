#!/bin/bash
set -euo pipefail

PLUGIN_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
TEMP_ROOT=$(mktemp -d)
trap 'rm -rf -- "$TEMP_ROOT"' EXIT
mkdir -p "$TEMP_ROOT/bin"
export EDITOR_LOG="$TEMP_ROOT/editor.log"
cat >"$TEMP_ROOT/bin/omarchy-launch-editor" <<'MOCK'
#!/bin/bash
printf '%s\n' "$@" >"$EDITOR_LOG.part"
mv -- "$EDITOR_LOG.part" "$EDITOR_LOG"
exec sleep 3
MOCK
chmod 0755 "$TEMP_ROOT/bin/omarchy-launch-editor"
export PATH="$TEMP_ROOT/bin:$PATH"
settings="$TEMP_ROOT/user config/omarchy/ilyazar.btop/settings.toml"

# The settings row stays disabled as long as the helper runs.
edit() {
  rm -f -- "$EDITOR_LOG"
  timeout 1 bash "$PLUGIN_ROOT/helpers/plugin-settings.sh" "$settings" edit || {
    printf 'the helper waited for the editor\n' >&2
    return 1
  }
  for _ in {1..20}; do [[ -e $EDITOR_LOG ]] && return; sleep 0.05; done
  printf 'the editor did not start\n' >&2
  return 1
}

# Opening a missing file must not create it without consent.
if bash "$PLUGIN_ROOT/helpers/plugin-settings.sh" "$settings" edit 2>"$TEMP_ROOT/error"; then
  printf 'missing settings were opened without consent\n' >&2
  exit 1
fi
[[ ! -e $settings && ! -e $EDITOR_LOG ]]

bash "$PLUGIN_ROOT/helpers/plugin-settings.sh" "$settings" create
cmp "$PLUGIN_ROOT/settings.example.toml" "$settings"
[[ $(stat -c '%a' "$settings") == 600 && ! -e $EDITOR_LOG ]]
edit
printf '%s\n' "$settings" >"$TEMP_ROOT/expected"
cmp "$TEMP_ROOT/expected" "$EDITOR_LOG"

# Opening an existing file must preserve edits, even invalid ones.
printf 'left_click = "unfinished' >"$settings"
cp "$settings" "$TEMP_ROOT/saved"
bash "$PLUGIN_ROOT/helpers/plugin-settings.sh" "$settings" create
edit
cmp "$TEMP_ROOT/saved" "$settings"

# User-managed symlinks remain intact.
mv "$settings" "$TEMP_ROOT/linked"
ln -s "$TEMP_ROOT/linked" "$settings"
edit
[[ -L $settings ]]
cmp "$TEMP_ROOT/saved" "$TEMP_ROOT/linked"

# A missing launcher is reported in the settings.
mkdir "$TEMP_ROOT/bare"
for tool in bash dirname; do ln -s "$(command -v "$tool")" "$TEMP_ROOT/bare/"; done
if PATH="$TEMP_ROOT/bare" bash "$PLUGIN_ROOT/helpers/plugin-settings.sh" "$settings" edit 2>"$TEMP_ROOT/error"; then
  printf 'a missing launcher went unnoticed\n' >&2
  exit 1
fi
grep -q 'omarchy-launch-editor' "$TEMP_ROOT/error"

printf 'ok - plugin settings editor\n'

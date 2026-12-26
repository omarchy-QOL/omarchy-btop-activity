#!/bin/bash
set -euo pipefail

TEST_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
TEMP_ROOT=$(mktemp -d)
readonly TEST_DIR TEMP_ROOT
trap 'rm -rf -- "$TEMP_ROOT"' EXIT

mkdir -p "$TEMP_ROOT/bin"
printf '%s\n' '#!/bin/bash' "printf '%s\\n' \"\$@\" >\"\$EDITOR_LOG\"" \
  >"$TEMP_ROOT/bin/omarchy-launch-editor"
chmod 0755 "$TEMP_ROOT/bin/omarchy-launch-editor"
export EDITOR_LOG=$TEMP_ROOT/editor.log HOME=$TEMP_ROOT/home

PATH="$TEMP_ROOT/bin:$PATH" bash "$TEST_DIR/../helpers/open-keybindings.sh"

# Any extra argument breaks an editor: the launcher takes files only.
[[ $(<"$EDITOR_LOG") == "$HOME/.config/hypr/bindings.lua" ]]
printf 'ok - the default editor gets the keybindings file alone\n'

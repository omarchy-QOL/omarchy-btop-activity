#!/bin/bash
set -euo pipefail

[[ $# -eq 2 ]] || exit 2
mode=$1
config=$2
app_id=org.omarchy.btop-activity

case $mode in Floating | Tiled) ;; *) exit 2 ;; esac

address=$(hyprctl clients -j | jq -r --arg app_id "$app_id" \
  'first(.[] | select(.class == $app_id) | .address) // empty')
if [[ -n $address ]]; then
  exec hyprctl dispatch "hl.dsp.focus({ window = \"address:$address\" })"
fi

[[ -n $config && -f $config && -r $config ]] || {
  message='The btop plugin configuration is not ready. Open btop from the plugin first.'
  printf '%s\n' "$message" >&2
  omarchy-notification-send "btop Activity" "$message"
  exit 1
}

# The plugin's private identity is not covered by Omarchy's stock btop rule.
# Omarchy's floating-window tag carries float, center and size, so the user's
# own rules for that tag apply here too. A tiled window gets them as well and is
# tiled once it is open: it then has a size to return to when it floats later.
hyprctl eval "
  if ilyazar_btop_activity_rule then ilyazar_btop_activity_rule:set_enabled(false) end
  ilyazar_btop_activity_rule = hl.window_rule({
    match = { class = '^org[.]omarchy[.]btop-activity$' }, tag = '+floating-window'
  })
  if ilyazar_btop_activity_tile then ilyazar_btop_activity_tile:remove() end
  ilyazar_btop_activity_tile = '$mode' == 'Tiled' and hl.on('window.open', function(window)
    if window.class ~= '$app_id' then return end
    local address = 'address:' .. window.address
    hl.dispatch(hl.dsp.window.tag({ tag = '-floating-window', window = address }))
    hl.dispatch(hl.dsp.window.float({ action = 'tile', window = address }))
  end)"
# With --config, btop looks for user themes only in --themes-dir, so the
# private config would fall back to the builtin theme instead of Omarchy's
# "current" one from ~/.config/btop/themes.
themes_dir="${XDG_CONFIG_HOME:-$HOME/.config}/btop/themes"
args=(--config "$config")
[[ -d $themes_dir ]] && args+=(--themes-dir "$themes_dir")
exec omarchy-launch-tui --app-id="$app_id" btop "${args[@]}"

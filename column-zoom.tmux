#!/usr/bin/env bash
#
#   Part of https://github.com/spatino/tmux-column-zoom
#
#   Entry point: registers key bindings.
#
#   Bindings configured here:
#     z  -> column zoom (this plugin)
#     Z  -> native tmux full-window zoom (resize-pane -Z)
#
#   @column_zoom_trigger  key that toggles column zoom  (default: z)
#

# shellcheck disable=SC1007
D_PLUGIN=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
D_SCRIPTS="$D_PLUGIN/scripts"

# shellcheck source=scripts/utils.sh
. "$D_SCRIPTS/utils.sh"

trigger_key="$(get_tmux_option "@column_zoom_trigger" "z")"

# Pass #{pane_id} as argument so tmux expands it before run-shell executes —
# TMUX_PANE is not set inside run-shell environments.
$TMUX_BIN bind-key "$trigger_key" run-shell "$D_SCRIPTS/column_zoom.sh #{pane_id}" || {
    $TMUX_BIN display-message "$plugin_name: failed to bind trigger key '$trigger_key'"
}

# Remap Z to native tmux zoom (freeing Z from power-zoom default).
$TMUX_BIN bind-key Z resize-pane -Z

# Clear any stale column zoom state on config reload (session-scoped).
$TMUX_BIN set-option -su @column_zoom_state 2>/dev/null || true

log_it "column-zoom loaded, trigger: $trigger_key"

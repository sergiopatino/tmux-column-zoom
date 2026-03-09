#!/usr/bin/env bash
#
#   Part of https://github.com/spatino/tmux-column-zoom
#
#   Common utilities
#

plugin_name="tmux-column-zoom"

[[ -z "$TMUX_BIN" ]] && TMUX_BIN="tmux"

#
#  If log_file is empty or undefined, no logging will occur.
#  Uncomment to enable:
#
# log_file=~/tmp/"$plugin_name".log

log_it() {
    [[ -z "$log_file" ]] && return
    printf "[%s] %s\n" "$(date '+%H:%M:%S')" "$@" >>"$log_file"
}

error_msg() {
    local msg="ERROR: $1"
    log_it "$msg"
    $TMUX_BIN display-message "$plugin_name $msg"
    sleep 1
    exit 1
}

get_tmux_option() {
    local option="$1"
    local default_value="$2"
    local value
    value=$($TMUX_BIN show-option -gqv "$option")
    if [[ -z "$value" ]]; then
        echo "$default_value"
    else
        echo "$value"
    fi
}

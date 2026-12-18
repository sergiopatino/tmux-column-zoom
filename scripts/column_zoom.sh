#!/usr/bin/env bash
#
#   Part of https://github.com/spatino/tmux-column-zoom
#
#   Column zoom: zoom a pane to fill its vertical column, leaving all
#   other columns untouched. Press the same key again to restore.
#
#   Uses select-layout with a computed layout string to atomically resize
#   all panes in the column, avoiding tmux redistributing space between
#   sequential resize-pane calls.
#
#   State is stored in the tmux option @column_zoom_state as a
#   space-separated list of records:
#
#     <window_id>:<col_left>:<zoomed_pane_id>:<layout_body>
#
#   where layout_body is the full window layout (without checksum) before
#   zoom, used to restore the original layout exactly on unzoom.
#

# shellcheck disable=SC1007
D_SCRIPTS=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

# shellcheck source=utils.sh
. "$D_SCRIPTS/utils.sh"

# ---------------------------------------------------------------------------
# State helpers — session-scoped
# ---------------------------------------------------------------------------

read_state() {
    $TMUX_BIN show-option -sv @column_zoom_state 2>/dev/null
}

write_state() {
    if [[ -z "$1" ]]; then
        $TMUX_BIN set-option -su @column_zoom_state 2>/dev/null || true
    else
        $TMUX_BIN set-option -s @column_zoom_state "$1"
    fi
}

find_record() {
    local window_id="$1"
    local col_left="$2"
    local state
    state="$(read_state)"
    for record in $state; do
        local rec_win rec_col
        rec_win="$(echo "$record" | cut -d: -f1)"
        rec_col="$(echo "$record" | cut -d: -f2)"
        if [[ "$rec_win" == "$window_id" && "$rec_col" == "$col_left" ]]; then
            echo "$record"
            return
        fi
    done
}

remove_record() {
    local window_id="$1"
    local col_left="$2"
    local state new_state
    state="$(read_state)"
    new_state=""
    for record in $state; do
        local rec_win rec_col
        rec_win="$(echo "$record" | cut -d: -f1)"
        rec_col="$(echo "$record" | cut -d: -f2)"
        if [[ "$rec_win" == "$window_id" && "$rec_col" == "$col_left" ]]; then
            continue
        fi
        new_state="$new_state $record"
    done
    write_state "${new_state# }"
}

# Apply a layout body string to a window, prepending the correct checksum.
apply_layout() {
    local window_id="$1"
    local layout_body="$2"
    local checksum
    checksum="$(python3 "$D_SCRIPTS/layout_zoom.py" checksum "$layout_body")"
    if [[ "$layout_body" == \{* ]]; then
        $TMUX_BIN select-layout -t "$window_id" "$layout_body"
    else
        $TMUX_BIN select-layout -t "$window_id" "${checksum},${layout_body}"
    fi
}

# ---------------------------------------------------------------------------
# Main logic
# ---------------------------------------------------------------------------

column_zoom() {
    local this_pane="$1"
    if [[ -z "$this_pane" ]]; then
        error_msg "no pane ID supplied"
    fi

    local window_id col_left
    window_id="$($TMUX_BIN display-message -p -t "$this_pane" '#{window_id}')"
    col_left="$($TMUX_BIN display-message -p -t "$this_pane" '#{pane_left}')"

    log_it "column_zoom: pane=$this_pane window=$window_id col_left=$col_left"

    # Check if this column is already zoomed.
    local record
    record="$(find_record "$window_id" "$col_left")"

    if [[ -n "$record" ]]; then
        # -------------------------------------------------------------------
        # Unzoom: restore the saved layout exactly.
        # Layout body is field 4 onwards (it may contain colons).
        # -------------------------------------------------------------------
        local saved_layout
        saved_layout="$(echo "$record" | cut -d: -f4-)"

        log_it "unzoom: restoring layout for column $col_left in window $window_id"

        apply_layout "$window_id" "$saved_layout"
        remove_record "$window_id" "$col_left"
        return
    fi

    # Collect all panes in this column, sorted top to bottom.
    local col_panes=()
    while IFS= read -r line; do
        col_panes+=("$line")
    done < <($TMUX_BIN list-panes -t "$window_id" \
        -F '#{pane_id} #{pane_left} #{pane_top} #{pane_height}' \
        | awk -v col="$col_left" '$2 == col { print $1, $3, $4 }' \
        | sort -k2 -n)

    local num_panes="${#col_panes[@]}"
    log_it "panes in column: $num_panes"

    if [[ "$num_panes" -le 1 ]]; then
        log_it "only pane in column, doing nothing"
        return
    fi

    # -----------------------------------------------------------------------
    # Zoom: build a new layout string atomically via layout_zoom.py
    # -----------------------------------------------------------------------
    log_it "zoom: expanding pane $this_pane in column $col_left"

    # Save the current full layout body before modifying anything.
    local saved_layout full_layout
    full_layout="$($TMUX_BIN display-message -p -t "$window_id" '#{window_layout}')"
    if [[ "$full_layout" == \{* ]]; then
        saved_layout="$full_layout"
    else
        saved_layout="${full_layout#*,}"  # strip legacy leading checksum
    fi

    # Calculate total column height.
    local total_h=0
    for entry in "${col_panes[@]}"; do
        local ph
        read -r _ _ ph <<< "$entry"
        total_h=$(( total_h + ph ))
    done

    local num_siblings=$(( num_panes - 1 ))
    # total_h is sum of pane heights (no dividers). Window height = total_h + num_siblings.
    # Target: siblings at 1 row each. zoomed_h = window_height - num_siblings*1(min) - num_siblings*1(divider)
    #       = (total_h + num_siblings) - num_siblings*2 = total_h - num_siblings
    local zoomed_h=$(( total_h - num_siblings ))

    # Layout nodes store pane_index, not the numeric part of pane_id.
    local zoomed_index
    zoomed_index="$($TMUX_BIN display-message -p -t "$this_pane" '#{pane_index}')"

    # Build the new layout by rewriting the column block atomically.
    local new_layout
    new_layout="$(python3 "$D_SCRIPTS/layout_zoom.py" zoom \
        "$saved_layout" "$col_left" "$zoomed_index" "$zoomed_h")"

    apply_layout "$window_id" "$new_layout"

    # Save state with the pre-zoom layout for exact restore.
    local new_record="${window_id}:${col_left}:${this_pane}:${saved_layout}"
    local current_state
    current_state="$(read_state)"
    if [[ -z "$current_state" ]]; then
        write_state "$new_record"
    else
        write_state "$current_state $new_record"
    fi
}

column_zoom "$1"

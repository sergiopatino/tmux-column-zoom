# tmux-column-zoom

https://github.com/spatino/tmux-column-zoom

Zoom a pane to fill its vertical column, leaving all other columns untouched.
Press the same key again to restore.

Works with any number of vertical splits. Each column can be independently
zoomed, and multiple columns can be zoomed simultaneously.

## Requirements

- tmux
- python3 (used to compute layout strings)

## Behavior

Given a layout with N vertical columns, where one or more columns have
horizontal splits:

- **`<prefix> z`** — zoom the current pane to fill its column (collapses
  sibling panes in the same column to 1 row). Does nothing if the pane is the
  only one in its column.
- **`<prefix> z`** again — restore all sibling panes to their original heights.
- **`<prefix> Z`** — native tmux full-window zoom (`resize-pane -Z`). This
  plugin always rebinds `Z` to `resize-pane -Z`, regardless of whether
  power-zoom is installed.

## Configuration

| Option                  | Default | Description                        |
| ----------------------- | ------- | ---------------------------------- |
| `@column_zoom_trigger`  | `z`     | Key that toggles column zoom       |

## Installation

Add to your `tmux.conf`:

```tmux
run-shell /path/to/tmux-column-zoom/column-zoom.tmux
```

If using [tmux-power-zoom](https://github.com/jaclu/tmux-power-zoom), load
this plugin **after** power-zoom so that the `Z` rebinding takes effect last,
or configure power-zoom to use a different trigger key (e.g. `+`):

```tmux
set -g @power_zoom_trigger "+"
run-shell /path/to/tmux-power-zoom/power-zoom.tmux
run-shell /path/to/tmux-column-zoom/column-zoom.tmux
```

## Debugging

To enable debug logging, edit `scripts/utils.sh` and uncomment the `log_file`
line:

```bash
log_file=~/tmp/tmux-column-zoom.log
```

All zoom/unzoom operations and state transitions will be logged there.

## How It Works

Zoom state is stored in the tmux session option `@column_zoom_state` as a
space-separated list of records keyed by window ID and column position. On
zoom, the full pre-zoom layout string is saved; on unzoom, it is restored
exactly via `select-layout`. This approach atomically resizes all panes in a
column without tmux redistributing space between sequential `resize-pane`
calls.

#!/usr/bin/env python3
"""
Manipulate a tmux layout string to zoom one column.

Usage:
  layout_zoom.py zoom   <layout_body> <col_left> <zoomed_pane_index> <num_siblings>
  layout_zoom.py checksum <layout_body>

zoom:    prints new layout body with siblings collapsed to 1 row
checksum: prints the 4-hex-digit tmux layout checksum for layout_body
"""

import re
import json
import sys


def checksum(layout):
    # tmux 3.8+ uses a JSON subset for layouts and accepts it directly.
    if layout.lstrip().startswith('{'):
        return layout
    c = 0
    for ch in layout:
        c = (c >> 1) | ((c & 1) << 15)
        c += ord(ch)
    return '%04x' % c


def zoom_column(layout, col_left, zoomed_index, zoomed_h):
    """
    In layout, find the vertical split block for col_left and rewrite
    each pane entry: zoomed_index gets zoomed_h rows, others get 1 row.
    Recalculates Y offsets within the block accordingly.
    """
    col_left = int(col_left)
    zoomed_index = int(zoomed_index)
    zoomed_h = int(zoomed_h)

    if layout.lstrip().startswith('{'):
        root = json.loads(layout)
        matches = []

        def find_vertical_columns(node):
            if not isinstance(node, dict):
                return
            children = node.get('c', [])
            if (node.get('t') == 'v' and node.get('x') == col_left
                    and len(children) > 1
                    and all(child.get('t') == 'p'
                            and child.get('x') == col_left
                            for child in children)):
                matches.append(node)
            for child in children:
                find_vertical_columns(child)

        find_vertical_columns(root.get('L', root))
        if not matches:
            return layout

        block = matches[0]
        y = block['y']
        for pane in block['c']:
            pane['h'] = zoomed_h if pane.get('i') == zoomed_index else 1
            pane['y'] = y
            y += pane['h'] + 1
        return json.dumps(root, separators=(',', ':'))

    def rewrite_block(m):
        block = m.group(0)
        # Extract the header: WxH,X,Y
        header_m = re.match(r'(\d+)x(\d+),(\d+),(\d+)\[', block)
        if not header_m:
            return block
        bw, bh, bx, by = header_m.groups()
        # Find all pane entries inside [...]: WxH,X,Y,index
        panes = re.findall(r'\d+x\d+,\d+,\d+,\d+', block)
        new_panes = []
        y = int(by)
        for pane in panes:
            pw, ph, px, py, pidx = map(int, re.split(r'x|,', pane))
            new_h = zoomed_h if pidx == zoomed_index else 1
            new_panes.append(f'{pw}x{new_h},{px},{y},{pidx}')
            y += new_h + 1  # +1 for divider
        return f'{bw}x{bh},{bx},{by}[' + ','.join(new_panes) + ']'

    # Match vertical split blocks at the target column x position.
    pattern = r'\d+x\d+,' + str(col_left) + r',\d+\[[^\]]*\]'
    return re.sub(pattern, rewrite_block, layout, count=1)


if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'checksum':
        print(checksum(sys.argv[2]))
    elif cmd == 'zoom':
        layout, col_left, zoomed_index, zoomed_h = sys.argv[2:6]
        print(zoom_column(layout, col_left, zoomed_index, zoomed_h))

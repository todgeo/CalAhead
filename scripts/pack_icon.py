#!/usr/bin/env python3
"""Package original PNG renditions as an ICNS container (no image transformation)."""
import struct
from pathlib import Path
root = Path('.build/AppIcon.iconset')
slots = {'icp4':'16x16', 'icp5':'32x32', 'icp6':'32x32@2x', 'ic07':'128x128', 'ic08':'256x256', 'ic09':'512x512', 'ic10':'512x512@2x', 'ic11':'16x16@2x', 'ic12':'32x32@2x', 'ic13':'128x128@2x', 'ic14':'256x256@2x'}
parts = []
for tag, name in slots.items():
    data = (root / ('icon_' + name + '.png')).read_bytes()
    parts.append(tag.encode() + struct.pack('>I', len(data) + 8) + data)
body = b''.join(parts)
Path('Resources/AppIcon.icns').write_bytes(b'icns' + struct.pack('>I', len(body) + 8) + body)

"""Original geometric app icon, drawn with the Python standard library."""
import math
import struct
import zlib
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1] / 'Resources' / 'Assets.xcassets'
target = root / 'AppIcon.appiconset'
target.mkdir(parents=True, exist_ok=True)
size = 1024
rows = []
for y in range(size):
    row = bytearray([0])
    for x in range(size):
        r = math.hypot(x - 512, y - 490)
        glow = max(0, 1 - r / 650)
        color = (int(9 + 5 * glow), int(16 + 19 * glow), int(20 + 14 * glow))
        if 298 < r < 301 or 350 < r < 353:
            color = (43, 77, 69)
        # Two offset book spines, with original mint/amber accents.
        if 325 <= x <= 451 and 292 <= y <= 682:
            color = (128, 224, 189)
        if 480 <= x <= 606 and 292 <= y <= 682:
            color = (87, 173, 147)
        if 340 <= x <= 436 and (338 <= y <= 348 or 619 <= y <= 629):
            color = (27, 66, 56)
        if 495 <= x <= 591 and (338 <= y <= 348 or 619 <= y <= 629):
            color = (27, 66, 56)
        if math.hypot(x - 670, y - 675) < 39:
            color = (241, 183, 99)
        row.extend(color)
    rows.append(bytes(row))
def chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', size, size, 8, 2, 0, 0, 0))
png += chunk(b'IDAT', zlib.compress(b''.join(rows), 9)) + chunk(b'IEND', b'')
(target / 'AppIcon.png').write_bytes(png)
(root / 'Contents.json').write_text(json.dumps({'info': {'author': 'xcode', 'version': 1}}))
(target / 'Contents.json').write_text(json.dumps({'images': [{'filename': 'AppIcon.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'}], 'info': {'author': 'xcode', 'version': 1}}))

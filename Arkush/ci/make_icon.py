"""Original app icon from geometric primitives; no third-party assets."""
import struct, zlib, json
from pathlib import Path
root = Path(__file__).resolve().parents[1] / 'Resources' / 'Assets.xcassets'
dest = root / 'AppIcon.appiconset'
dest.mkdir(parents=True, exist_ok=True)
rows = []
for y in range(1024):
    row = bytearray([0])
    for x in range(1024):
        c = (244, 245, 241)
        if 255 <= x <= 770 and 175 <= y <= 854:
            c = (218, 224, 247)
        if 238 <= x <= 753 and 156 <= y <= 835:
            c = (255, 255, 255)
        if (238 <= x <= 251 or 740 <= x <= 753) and 156 <= y <= 835 or (156 <= y <= 169 or 822 <= y <= 835) and 238 <= x <= 753:
            c = (53, 84, 222)
        if 328 <= x <= 663 and (318 <= y <= 345 or 389 <= y <= 416 or 460 <= y <= 487):
            c = (53, 84, 222)
        if 327 <= x <= 467 and 592 <= y <= 683 or 502 <= x <= 642 and 592 <= y <= 683:
            c = (243, 180, 114)
        row.extend(c)
    rows.append(bytes(row))
def chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', 1024, 1024, 8, 2, 0, 0, 0))
png += chunk(b'IDAT', zlib.compress(b''.join(rows), 9)) + chunk(b'IEND', b'')
(dest / 'AppIcon.png').write_bytes(png)
(root / 'Contents.json').write_text(json.dumps({'info': {'author': 'xcode', 'version': 1}}))
(dest / 'Contents.json').write_text(json.dumps({'images': [{'filename':'AppIcon.png','idiom':'universal','platform':'ios','size':'1024x1024'}],'info':{'author':'xcode','version':1}}))

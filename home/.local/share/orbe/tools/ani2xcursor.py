#!/usr/bin/env python3
"""Converte cursores do Windows (.ani/.cur) para Xcursor (Linux), sem dependências além do Pillow.
uso: ani2xcursor.py entrada.ani saida [tamanhos...]   (ex.: 24 32 48)"""
import io, struct, sys
from PIL import Image

def chunks(data, off, end):
    while off + 8 <= end:
        cid, size = data[off:off+4], struct.unpack_from('<I', data, off+4)[0]
        yield cid, off + 8, size
        off += 8 + size + (size & 1)

def read_cur(blob):
    """Devolve lista de (Image RGBA, xhot, yhot) — uma por tamanho contido no .cur/.ico."""
    _, typ, n = struct.unpack_from('<HHH', blob, 0)
    out = []
    for i in range(n):
        w, h, _, _, hx, hy, size, off = struct.unpack_from('<BBBBHHII', blob, 6 + 16*i)
        w, h = w or 256, h or 256
        sub = blob[off:off+size]
        if sub[:8] == b'\x89PNG\r\n\x1a\n':
            img = Image.open(io.BytesIO(sub)).convert('RGBA')
        else:  # monta um .ico de um só ícone para o Pillow ler o BMP
            ico = struct.pack('<HHH', 0, 1, 1) + struct.pack('<BBBBHHII', w % 256, h % 256, 0, 0, 1, 32, size, 22) + sub
            img = Image.open(io.BytesIO(ico)).convert('RGBA')
        if typ != 2: hx, hy = 0, 0
        out.append((img, hx, hy))
    return max(out, key=lambda t: t[0].width)

def load(path):
    data = open(path, 'rb').read()
    if data[:4] != b'RIFF':  # .cur estático
        img, hx, hy = read_cur(data); return [(img, hx, hy, 50)]
    frames, rate, seq, disp = [], None, None, 6
    def walk(off, end):
        nonlocal rate, seq, disp
        for cid, o, s in chunks(data, off, end):
            if cid == b'anih': disp = struct.unpack_from('<9I', data, o)[7] or 6
            elif cid == b'rate': rate = list(struct.unpack_from(f'<{s//4}I', data, o))
            elif cid == b'seq ': seq = list(struct.unpack_from(f'<{s//4}I', data, o))
            elif cid == b'icon': frames.append(read_cur(data[o:o+s]))
            elif cid == b'LIST': walk(o + 4, o + s)
    walk(12, len(data))
    seq = seq or list(range(len(frames)))
    return [(*frames[f], int((rate[i] if rate else disp) * 1000 / 60)) for i, f in enumerate(seq)]

def premul(img):
    px = bytearray()
    for r, g, b, a in img.get_flattened_data():
        px += struct.pack('<I', (a << 24) | ((r*a//255) << 16) | ((g*a//255) << 8) | (b*a//255))
    return bytes(px)

def write(frames, out, sizes):
    base = frames[0][0].width
    imgs = []
    for nominal in sizes:
        k = nominal / base
        for img, hx, hy, delay in frames:
            im = img if k == 1 else img.resize((max(1, round(img.width*k)), max(1, round(img.height*k))), Image.LANCZOS)
            hxs, hys = min(round(hx*k), im.width-1), min(round(hy*k), im.height-1)
            imgs.append((nominal, struct.pack('<9I', 36, 0xfffd0002, nominal, 1, im.width, im.height, hxs, hys, max(delay, 1)) + premul(im)))
    n = len(imgs); pos = 16 + 12*n
    hdr = b'Xcur' + struct.pack('<III', 16, 0x10000, n); toc = b''; body = b''
    for nominal, blob in imgs:
        toc += struct.pack('<III', 0xfffd0002, nominal, pos + len(body)); body += blob
    open(out, 'wb').write(hdr + toc + body)

if __name__ == '__main__':
    src, dst = sys.argv[1], sys.argv[2]
    sizes = [int(s) for s in sys.argv[3:]] or [24, 32, 48]
    fr = load(src)
    write(fr, dst, sizes)
    print(f'{src}: {len(fr)} quadro(s), {fr[0][0].size}, hotspot {fr[0][1:3]}')

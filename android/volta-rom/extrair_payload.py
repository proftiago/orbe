# Extrai partições de uma OTA A/B completa (zip com payload.bin) sem
# dependências: só REPLACE, REPLACE_BZ, REPLACE_XZ e ZERO, que é o que as
# ROMs completas usam. Confere o hash de cada partição.
#   python3 extrair_payload.py ROM.zip init_boot,boot PASTA_DE_SAIDA
import bz2, hashlib, lzma, os, struct, sys, zipfile


def varint(b, i):
    r = s = 0
    while True:
        c = b[i]; i += 1
        r |= (c & 0x7f) << s; s += 7
        if c < 0x80:
            return r, i


def campos(b):
    i, out = 0, []
    while i < len(b):
        k, i = varint(b, i); f, t = k >> 3, k & 7
        if t == 0:
            v, i = varint(b, i)
        elif t == 2:
            n, i = varint(b, i); v = b[i:i + n]; i += n
        elif t == 1:
            v = b[i:i + 8]; i += 8
        elif t == 5:
            v = b[i:i + 4]; i += 4
        else:
            raise ValueError(t)
        out.append((f, v))
    return out


def inicio_payload(zipf):
    # payload.bin fica guardado sem compressão: acha onde começam os dados dele
    with zipfile.ZipFile(zipf) as z:
        info = z.getinfo('payload.bin')
    with open(zipf, 'rb') as f:
        f.seek(info.header_offset)
        cab = f.read(30)
        n, e = struct.unpack('<HH', cab[26:30])
        return info.header_offset + 30 + n + e


zipf, alvos, saida = sys.argv[1], sys.argv[2].split(','), sys.argv[3]
os.makedirs(saida, exist_ok=True)
base = inicio_payload(zipf)
with open(zipf, 'rb') as z:
    z.seek(base)
    cab = z.read(24)
    assert cab[:4] == b'CrAU', 'não é um payload.bin'
    _, msize, ssize = struct.unpack('>QQI', cab[4:24])
    man = z.read(msize)
    dados0 = base + 24 + msize + ssize
    bs = next((v for f, v in campos(man) if f == 3), 4096)
    for f, v in campos(man):
        if f != 13:
            continue
        p = campos(v)
        nome = next(x for g, x in p if g == 1).decode()
        if nome not in alvos:
            continue
        info = [campos(x) for g, x in p if g == 7]
        tam = next((x for g, x in info[0] if g == 1), None) if info else None
        h = next((x for g, x in info[0] if g == 2), None) if info else None
        arq = os.path.join(saida, nome + '.img')
        with open(arq, 'wb') as o:
            for g, op in p:
                if g != 8:
                    continue
                c, exts = {}, []
                for a, b in campos(op):
                    if a == 6:
                        exts.append(dict(campos(b)))
                    else:
                        c[a] = b
                tipo = c.get(1, 0)
                z.seek(dados0 + c.get(2, 0)); d = z.read(c.get(3, 0))
                if tipo == 1:
                    d = bz2.decompress(d)
                elif tipo == 8:
                    d = lzma.decompress(d)
                elif tipo == 6:
                    d = None
                elif tipo != 0:
                    sys.exit(f'{nome}: tipo de operação {tipo} não suportado')
                for e in exts:
                    n = e.get(2, 0) * bs
                    o.seek(e.get(1, 0) * bs)
                    o.write(d[:n] if d is not None else b'\0' * n)
                    if d is not None:
                        d = d[n:]
            if tam:
                o.truncate(tam)
        dig = hashlib.sha256(open(arq, 'rb').read()).digest()
        print(nome, 'ok' if h in (None, dig) else 'HASH DIFERENTE')
        if h not in (None, dig):
            sys.exit(1)

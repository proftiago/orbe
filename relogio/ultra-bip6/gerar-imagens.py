#!/usr/bin/env python3
"""Gera o mostrador "Ultra" para o Amazfit Bip 6 (390×450): hora gigante em
números altos e finos, data pequena em cima, marcações em volta da borda e
três círculos embaixo (passos, bateria, batimentos).

    python3 gerar-imagens.py     (depois: zeus build / zeus preview)

Gera assets/bip6/images/*, watchface/bip6/layout.js e previa-grande.png.
"""
import json
import math
import os
from PIL import Image, ImageDraw, ImageFont

AQUI = os.path.dirname(os.path.abspath(__file__))
IMG = os.path.join(AQUI, "assets", "bip6", "images")
FONTES = os.path.expanduser("~/.local/share/fonts")
FONTE_HORA = os.path.join(FONTES, "orbe-clock/Oswald[wght].ttf")
FONTE = os.path.join(FONTES, "orbe-clock/Inter[opsz,wght].ttf")
FONTE_ICONE = "/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Regular.ttf"

W, H = 390, 450
CANTO = 86              # raio dos cantos da tela do Bip 6
S = 4

PRETO = "#000000"
BRANCO = "#ededed"
CINZA = "#9a9a9a"
MARCA = "#5c5c5c"
MARCA_FORTE = "#bdbdbd"
CIRCULO = "#141414"
TRILHO = "#333333"
CINZA_AOD = "#6f6f6f"

HORA_Y = 82             # topo da hora
HORA_ALT = 210          # altura dos números (esticados na vertical)
CIRC_Y = 362
CIRC_R = 36
CIRC_X = (110, 195, 280)


def fonte(caminho, tam, peso=None):
    f = ImageFont.truetype(caminho, tam)
    if peso:
        eixos = f.get_variation_axes()
        f.set_variation_by_axes([min(32, max(14, tam)), peso] if len(eixos) == 2 else [peso])
    return f


def fonte_altura(caminho, altura, peso=None):
    t = altura
    for _ in range(30):
        f = fonte(caminho, t, peso)
        b = f.getbbox("0")
        h = b[3] - b[1]
        if h == altura:
            break
        t = max(4, round(t * altura / h))
    return f


def salvar(im, rel):
    p = os.path.join(IMG, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    im.save(p)
    return "images/" + rel


def texto_img(texto, f, cor, alt=None, topo=None, pad=2):
    b = f.getbbox(texto)
    if topo is None:
        topo, alt = b[1], b[3] - b[1]
    im = Image.new("RGBA", (b[2] - b[0] + 2 * pad, alt + 2 * pad), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((pad - b[0], pad - topo), texto, font=f, fill=cor)
    return im


def conjunto(pasta, f, cor, extras=(), esticar=1.0):
    """0–9 em células iguais; `esticar` alonga na vertical (números altos)."""
    caixas = {c: f.getbbox(c) for c in "0123456789"}
    larg = max(b[2] - b[0] for b in caixas.values()) + 4
    topo = min(b[1] for b in caixas.values())
    alt = max(b[3] for b in caixas.values()) - topo + 4
    arr = []
    for c, b in caixas.items():
        im = Image.new("RGBA", (larg, alt), (0, 0, 0, 0))
        ImageDraw.Draw(im).text(((larg - (b[2] - b[0])) / 2 - b[0], 2 - topo), c, font=f, fill=cor)
        if esticar != 1.0:
            im = im.resize((larg, round(alt * esticar)), Image.LANCZOS)
        arr.append(salvar(im, f"{pasta}/{c}.png"))
    out = {"arr": arr, "w": larg, "h": round(alt * esticar)}
    for nome, texto in extras:
        out[nome] = salvar(texto_img(texto, f, cor, alt - 4, topo), f"{pasta}/{nome}.png")
    return out


def icone_img(glifo, cor, tam):
    f = ImageFont.truetype(FONTE_ICONE, tam)
    b = f.getbbox(glifo)
    im = Image.new("RGBA", (b[2] - b[0] + 2, b[3] - b[1] + 2), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((1 - b[0], 1 - b[1]), glifo, font=f, fill=cor)
    return im


def dentro(x, y, m):
    """Ponto dentro do retângulo arredondado da tela, recuado m px."""
    x0, y0, x1, y1, r = m, m, W - m, H - m, CANTO - m
    if not (x0 <= x <= x1 and y0 <= y <= y1):
        return False
    cx = min(max(x, x0 + r), x1 - r)
    cy = min(max(y, y0 + r), y1 - r)
    return (x - cx) ** 2 + (y - cy) ** 2 <= r * r


def borda(ang, m):
    """Onde um raio saindo do centro (ângulo a partir das 12 h) cruza a borda recuada."""
    a = math.radians(ang)
    dx, dy = math.sin(a), -math.cos(a)
    d = 0.0
    while dentro(W / 2 + dx * (d + 0.5), H / 2 + dy * (d + 0.5), m):
        d += 0.5
    return d, dx, dy


def fundo(cor_forte, cor_fraca, circulos):
    big = Image.new("RGBA", (W * S, H * S), PRETO)
    d = ImageDraw.Draw(big)
    # 60 marcações (uma por segundo) apontando para o centro, na borda da tela
    for i in range(60):
        ang = i * 6
        dist, dx, dy = borda(ang, 7)
        forte = i % 5 == 0
        comp = 16 if forte else 10
        p0 = (W / 2 + dx * (dist - comp), H / 2 + dy * (dist - comp))
        p1 = (W / 2 + dx * dist, H / 2 + dy * dist)
        d.line([(p0[0] * S, p0[1] * S), (p1[0] * S, p1[1] * S)], fill=cor_forte if forte else cor_fraca,
               width=round((3 if forte else 2) * S))
    if circulos:
        for cx in CIRC_X:
            r = CIRC_R
            d.ellipse([(cx - r) * S, (CIRC_Y - r) * S, (cx + r) * S, (CIRC_Y + r) * S], fill=CIRCULO)
    return big.resize((W, H), Image.LANCZOS)


def main():
    os.makedirs(IMG, exist_ok=True)
    L = {"W": W, "H": H, "CIRC_Y": CIRC_Y, "CIRC_R": CIRC_R, "CIRC_X": CIRC_X,
         "BRANCO": int(BRANCO[1:], 16), "TRILHO": int(TRILHO[1:], 16)}

    bg = fundo(MARCA_FORTE, MARCA, True)
    # Ícones fixos dentro dos círculos (passos e coração)
    ic_p = icone_img("\U000f0583", BRANCO, 30)
    bg.alpha_composite(ic_p, (CIRC_X[0] - ic_p.width // 2, CIRC_Y - ic_p.height // 2))
    ic_c = icone_img("\U000f02d1", "#ff4f5e", 15)
    L["fundo"] = salvar(bg.convert("RGB"), "fundo.png")
    L["fundo_aod"] = salvar(fundo("#3a3a3a", "#1f1f1f", False).convert("RGB"), "fundo_aod.png")

    # Hora: Oswald fino, esticado na vertical
    fh = fonte_altura(FONTE_HORA, 112, 300)
    hora = conjunto("hora", fh, BRANCO, esticar=HORA_ALT / 116)
    aod = conjunto("hora_aod", fh, CINZA_AOD, esticar=HORA_ALT / 116)
    def pontos(cor):
        im = Image.new("RGBA", (26, hora["h"]), (0, 0, 0, 0))
        dp = ImageDraw.Draw(im)
        for yy in (hora["h"] * 0.36, hora["h"] * 0.66):
            dp.ellipse([8, yy - 5, 18, yy + 5], fill=cor)
        return im
    larg = 4 * hora["w"] + 26
    L["hora"] = {"x": round(W / 2 - larg / 2), "y": HORA_Y, "w": hora["w"], "arr": hora["arr"],
                 "dp": salvar(pontos(BRANCO), "hora/dp.png"), "aod": aod["arr"],
                 "aod_dp": salvar(pontos(CINZA_AOD), "hora_aod/dp.png")}

    # Data em cima: "QUA 14 OUT" em cinza (semana + dia + mês em imagens)
    fd = fonte_altura(FONTE, 16, 650)
    dia = conjunto("dia", fd, CINZA)
    semana = [texto_img(t, fd, CINZA) for t in ["SEG", "TER", "QUA", "QUI", "SEX", "SÁB", "DOM"]]
    meses = [texto_img(t, fd, CINZA) for t in ["JAN", "FEV", "MAR", "ABR", "MAI", "JUN",
                                                  "JUL", "AGO", "SET", "OUT", "NOV", "DEZ"]]
    sw = max(i.width for i in semana)
    mw = max(i.width for i in meses)
    tot = sw + 8 + 2 * dia["w"] + 8 + mw
    x0 = round(W / 2 - tot / 2)
    yd = HORA_Y - dia["h"] - 14
    L["data"] = {
        "semana": [salvar(im, f"semana/{i}.png") for i, im in enumerate(semana)], "semana_x": x0 + sw - semana[0].width,
        "dia": dia["arr"], "dia_x": x0 + sw + 8, "y": yd,
        "mes": [salvar(im, f"mes/{i}.png") for i, im in enumerate(meses)], "mes_x": x0 + sw + 8 + 2 * dia["w"] + 8,
    }

    # Números dos círculos do meio (bateria) e da direita (batimentos)
    fn = fonte_altura(FONTE, 22, 650)
    num = conjunto("num", fn, BRANCO, [("traco", "–")])
    L["bateria"] = {"x": CIRC_X[1] - 34, "y": CIRC_Y - num["h"] // 2, "w": 68, "arr": num["arr"]}
    L["coracao"] = {"x": CIRC_X[2] - 34, "y": CIRC_Y - num["h"] // 2 + 7, "w": 68, "arr": num["arr"],
                    "traco": num["traco"], "icone": salvar(ic_c, "icones/coracao.png"),
                    "icone_x": CIRC_X[2] - ic_c.width // 2, "icone_y": CIRC_Y - num["h"] // 2 - 14}

    js = ("// Gerado por gerar-imagens.py: não editar à mão.\n"
          "export const L = " + json.dumps(L, ensure_ascii=False, indent=1) + "\n")
    open(os.path.join(AQUI, "watchface/bip6/layout.js"), "w").write(js)
    previa(L)


def previa(L):
    """09:47, quarta 14 de outubro, 56% de bateria, 74 bpm."""
    abre = lambda p: Image.open(os.path.join(AQUI, "assets/bip6", p)).convert("RGBA")
    im = abre(L["fundo"])
    d = ImageDraw.Draw(im)

    def numero(cfg, valor):
        gs = [abre(cfg["arr"][int(c)]) for c in valor]
        x = cfg["x"] + (cfg["w"] - sum(g.width for g in gs)) // 2
        for g in gs:
            im.alpha_composite(g, (x, cfg["y"]))
            x += g.width

    for cx, frac in zip(CIRC_X, (0.55, 0.56, 0.4)):
        r = CIRC_R - 5
        d.arc([cx - r, CIRC_Y - r, cx + r, CIRC_Y + r], 0, 360, fill=TRILHO, width=4)
        d.arc([cx - r, CIRC_Y - r, cx + r, CIRC_Y + r], -90, -90 + 360 * frac, fill=BRANCO, width=4)
    h = L["hora"]
    x = h["x"]
    for c in "09:47":
        g = abre(h["dp"] if c == ":" else h["arr"][int(c)])
        im.alpha_composite(g, (x, h["y"]))
        x += g.width
    dt = L["data"]
    im.alpha_composite(abre(dt["semana"][2]), (dt["semana_x"], dt["y"]))
    x = dt["dia_x"]
    for c in "14":
        g = abre(dt["dia"][int(c)])
        im.alpha_composite(g, (x, dt["y"]))
        x += g.width
    im.alpha_composite(abre(dt["mes"][9]), (dt["mes_x"], dt["y"]))
    numero(L["bateria"], "56")
    numero(L["coracao"], "74")
    im.alpha_composite(abre(L["coracao"]["icone"]), (L["coracao"]["icone_x"], L["coracao"]["icone_y"]))

    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, W - 1, H - 1], CANTO, fill=255)
    out = Image.new("RGBA", (W, H), (30, 30, 30, 255))
    out.paste(im, (0, 0), m)
    out.save(os.path.join(AQUI, "previa-grande.png"))
    salvar(im.resize((266, 307), Image.LANCZOS), "preview.png")


if __name__ == "__main__":
    main()

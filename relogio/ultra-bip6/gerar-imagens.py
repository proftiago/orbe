#!/usr/bin/env python3
"""Gera o mostrador "Ultra" para o Amazfit Bip 6 (390×450): hora gigante em
números altos e finos, data pequena em cima, marcações em volta da borda e
três círculos embaixo (passos, bateria, batimentos).

    python3 gerar-imagens.py     (depois: zeus build / zeus preview)

Cada cor de CORES vira um conjunto de imagens (assets/bip6/images/cN/): a hora,
as marcações maiores e os anéis ficam na cor. A cor se troca tocando no botão
de cor do mostrador (L.botao_cor).
Gera também watchface/bip6/layout.js, previa-grande.png e previa-cores.png.
"""
import json
import math
import os
import sys
from PIL import Image, ImageDraw

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(AQUI, "..", "comum"))
import zepp  # noqa: E402
from zepp import W, H, S, CANTO, INTER, FONTES, fonte, fonte_altura, texto_img, conjunto, icone_img  # noqa: E402

FONTE_HORA = os.path.join(FONTES, "orbe-clock/Oswald[wght].ttf")

CORES = [
    {"nome": "Branco",  "cor": "#ededed"},
    {"nome": "Laranja", "cor": "#ff9f0a"},
    {"nome": "Limão",   "cor": "#c6f432"},
    {"nome": "Azul",    "cor": "#5ac8fa"},
    {"nome": "Rosa",    "cor": "#ff6482"},
]

PRETO = "#000000"
BRANCO = "#ededed"
CINZA = "#9a9a9a"
MARCA = "#5c5c5c"
CIRCULO = "#141414"
TRILHO = "#333333"
CINZA_AOD = "#6f6f6f"

HORA_Y = 82
HORA_ALT = 210
CIRC_Y = 362
CIRC_R = 36
CIRC_X = (110, 195, 280)

out = zepp.Saida(AQUI)


def dentro(x, y, m):
    """Ponto dentro do retângulo arredondado da tela, recuado m px."""
    x0, y0, x1, y1, r = m, m, W - m, H - m, CANTO - m
    if not (x0 <= x <= x1 and y0 <= y <= y1):
        return False
    cx = min(max(x, x0 + r), x1 - r)
    cy = min(max(y, y0 + r), y1 - r)
    return (x - cx) ** 2 + (y - cy) ** 2 <= r * r


def borda(ang, m):
    """Onde um raio saindo do centro cruza a borda recuada."""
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
        dist, dx, dy = borda(i * 6, 7)
        forte = i % 5 == 0
        comp = 16 if forte else 10
        p0 = (W / 2 + dx * (dist - comp), H / 2 + dy * (dist - comp))
        p1 = (W / 2 + dx * dist, H / 2 + dy * dist)
        d.line([(p0[0] * S, p0[1] * S), (p1[0] * S, p1[1] * S)], fill=cor_forte if forte else cor_fraca,
               width=round((3 if forte else 2) * S))
    if circulos:
        for cx in CIRC_X:
            d.ellipse([(cx - CIRC_R) * S, (CIRC_Y - CIRC_R) * S, (cx + CIRC_R) * S, (CIRC_Y + CIRC_R) * S], fill=CIRCULO)
    return big.resize((W, H), Image.LANCZOS)


def main():
    L = {"W": W, "H": H, "CIRC_Y": CIRC_Y, "CIRC_R": CIRC_R, "CIRC_X": CIRC_X,
         "TRILHO": zepp.hexint(TRILHO)}

    # ---- partes neutras
    fh = fonte_altura(FONTE_HORA, 112, 300)
    esticar = HORA_ALT / 116
    aod = conjunto(out, "hora_aod", fh, CINZA_AOD, esticar=esticar, folga=4)

    def pontos(cor, alt):
        im = Image.new("RGBA", (26, alt), (0, 0, 0, 0))
        for yy in (alt * 0.36, alt * 0.66):
            ImageDraw.Draw(im).ellipse([8, yy - 5, 18, yy + 5], fill=cor)
        return im
    larg = 4 * aod["w"] + 26
    L["hora"] = {"x": round(W / 2 - larg / 2), "y": HORA_Y, "w": aod["w"], "aod": aod["arr"],
                 "aod_dp": out.salvar(pontos(CINZA_AOD, aod["h"]), "hora_aod/dp.png")}
    L["fundo_aod"] = out.salvar(fundo("#3a3a3a", "#1f1f1f", False).convert("RGB"), "fundo_aod.png")

    fd = fonte_altura(INTER, 16, 650)
    dia = conjunto(out, "dia", fd, CINZA)
    semana = [texto_img(t, fd, CINZA) for t in ["SEG", "TER", "QUA", "QUI", "SEX", "SÁB", "DOM"]]
    meses = [texto_img(t, fd, CINZA) for t in ["JAN", "FEV", "MAR", "ABR", "MAI", "JUN",
                                                  "JUL", "AGO", "SET", "OUT", "NOV", "DEZ"]]
    sw, mw = max(i.width for i in semana), max(i.width for i in meses)
    x0 = round(W / 2 - (sw + 8 + 2 * dia["w"] + 8 + mw) / 2)
    L["data"] = {
        "semana": [out.salvar(im, f"semana/{i}.png") for i, im in enumerate(semana)], "semana_x": x0 + sw - semana[0].width,
        "dia": dia["arr"], "dia_x": x0 + sw + 8, "y": HORA_Y - dia["h"] - 14,
        "mes": [out.salvar(im, f"mes/{i}.png") for i, im in enumerate(meses)], "mes_x": x0 + sw + 8 + 2 * dia["w"] + 8,
    }

    num = conjunto(out, "num", fonte_altura(INTER, 22, 650), BRANCO, [("traco", "–")])
    L["bateria"] = {"x": CIRC_X[1] - 34, "y": CIRC_Y - num["h"] // 2, "w": 68, "arr": num["arr"]}
    ic_c = icone_img("\U000f02d1", "#ff4f5e", 15)
    L["coracao"] = {"x": CIRC_X[2] - 34, "y": CIRC_Y - num["h"] // 2 + 7, "w": 68, "arr": num["arr"],
                    "traco": num["traco"], "icone": out.salvar(ic_c, "coracao.png"),
                    "icone_x": CIRC_X[2] - ic_c.width // 2, "icone_y": CIRC_Y - num["h"] // 2 - 14}

    # ---- uma versão por cor
    L["cores"] = []
    for i, pal in enumerate(CORES):
        c = f"c{i + 1}"
        cor = pal["cor"]
        C = {"nome": pal["nome"], "cor": zepp.hexint(cor)}
        bg = fundo(cor, MARCA, True)
        ic_p = icone_img("\U000f0583", cor, 30)
        bg.alpha_composite(ic_p, (CIRC_X[0] - ic_p.width // 2, CIRC_Y - ic_p.height // 2))
        C["fundo"] = out.salvar(bg.convert("RGB"), f"{c}/fundo.png")
        hora = conjunto(out, f"{c}/hora", fh, cor, esticar=esticar, folga=4)
        C["hora"] = hora["arr"]
        C["dp"] = out.salvar(pontos(cor, hora["h"]), f"{c}/hora/dp.png")
        L["cores"].append(C)

    # Toques: os três círculos
    L["toques"] = [
        {"x": cx - CIRC_R - 4, "y": CIRC_Y - CIRC_R - 4, "w": 2 * CIRC_R + 8, "h": 2 * CIRC_R + 8, "tipo": tipo,
         "src": zepp.zona_toque(out, nome, 2 * CIRC_R + 8, 2 * CIRC_R + 8, True)}
        for cx, tipo, nome in zip(CIRC_X, ("STEP", "BATTERY", "HEART"), ("passos", "bateria", "coracao"))
    ]

    # Botão invisível que troca a cor (tocar nele passa para a próxima)
    b = {"x": 110, "y": 40, "w": 170, "h": 50}
    b["src"] = zepp.invisivel(out, "cor", b["w"], b["h"])
    L["botao_cor"] = b

    lado = Image.new("RGBA", (W * len(CORES) + 20 * (len(CORES) - 1), H), (0, 0, 0, 0))
    for i in range(len(CORES)):
        im = previa(L, i)
        lado.alpha_composite(zepp.cantos(im), (i * (W + 20), 0))
        if i == 0:
            zepp.cantos(im).save(os.path.join(AQUI, "previa-grande.png"))
            out.salvar(im.resize((266, 307), Image.LANCZOS), "preview.png")
    lado.save(os.path.join(AQUI, "previa-cores.png"))

    js = ("// Gerado por gerar-imagens.py: não editar à mão.\n"
          "export const L = " + json.dumps(L, ensure_ascii=False, indent=1) + "\n")
    open(os.path.join(AQUI, "watchface/bip6/layout.js"), "w").write(js)


def previa(L, i):
    """09:47, quarta 14 de outubro, 56% de bateria, 74 bpm, na cor i."""
    C = L["cores"][i]
    ab = out.abrir
    im = ab(C["fundo"])
    d = ImageDraw.Draw(im)
    cor = "#%06x" % C["cor"]

    def numero(cfg, valor):
        gs = [ab(cfg["arr"][int(c)]) for c in valor]
        x = cfg["x"] + (cfg["w"] - sum(g.width for g in gs)) // 2
        for g in gs:
            im.alpha_composite(g, (x, cfg["y"]))
            x += g.width

    for cx, frac in zip(CIRC_X, (0.55, 0.56, 0.4)):
        r = CIRC_R - 5
        d.arc([cx - r, CIRC_Y - r, cx + r, CIRC_Y + r], 0, 360, fill=TRILHO, width=4)
        d.arc([cx - r, CIRC_Y - r, cx + r, CIRC_Y + r], -90, -90 + 360 * frac, fill=cor, width=4)
    h = L["hora"]
    x = h["x"]
    for c in "09:47":
        g = ab(C["dp"] if c == ":" else C["hora"][int(c)])
        im.alpha_composite(g, (x, h["y"]))
        x += g.width
    dt = L["data"]
    im.alpha_composite(ab(dt["semana"][2]), (dt["semana_x"], dt["y"]))
    x = dt["dia_x"]
    for c in "14":
        g = ab(dt["dia"][int(c)])
        im.alpha_composite(g, (x, dt["y"]))
        x += g.width
    im.alpha_composite(ab(dt["mes"][9]), (dt["mes_x"], dt["y"]))
    numero(L["bateria"], "56")
    numero(L["coracao"], "74")
    im.alpha_composite(ab(L["coracao"]["icone"]), (L["coracao"]["icone_x"], L["coracao"]["icone_y"]))
    return im


if __name__ == "__main__":
    main()

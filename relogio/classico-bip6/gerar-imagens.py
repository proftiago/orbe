#!/usr/bin/env python3
"""Gera o mostrador "Clássico" para o Amazfit Bip 6 (390×450): analógico com
faixa de números grandes, ponteiros vazados e ponteiro de segundos colorido,
data em "pílulas", passos, calorias em curva e bateria com arco.

    python3 gerar-imagens.py     (depois: zeus build / zeus preview)

Cada cor de CORES vira um conjunto de imagens (assets/bip6/images/cN/); a
cor se troca tocando no botão de cor do mostrador (L.botao_cor).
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
from zepp import W, H, S, INTER, FONTES, fonte, fonte_altura, ponto, texto_img, conjunto  # noqa: E402

FONTE_NUMERAIS = os.path.join(FONTES, "orbe-clock/Righteous-Regular.ttf")
CX, CY = 195, 232

# Cores (a primeira é a padrão): destaque, fundo escuro das pílulas/arco, texto na pílula de hoje
CORES = [
    {"nome": "Azul",     "cor": "#2f8cff", "escuro": "#0f2a4d", "sobre": "#06203f"},
    {"nome": "Laranja",  "cor": "#ff9f0a", "escuro": "#4a2f06", "sobre": "#2a1a00"},
    {"nome": "Verde",    "cor": "#30d158", "escuro": "#0d3a1a", "sobre": "#062010"},
    {"nome": "Vermelho", "cor": "#ff453a", "escuro": "#4a1210", "sobre": "#2a0605"},
    {"nome": "Branco",   "cor": "#e8e8e8", "escuro": "#3a3a3a", "sobre": "#111111"},
]

PRETO = "#000000"
FAIXA = "#1b1c22"
BRANCO = "#f4f4f6"
CINZA_AOD = "#7a7a7a"

R_FORA = 162
R_DENTRO = 108
R_NUMEROS = 135
R_ARCO = 184
CURVO_R = 181

out = zepp.Saida(AQUI)


def P0(ang, r, c=(CX, CY)):
    return ponto(ang, r, c)


def mistura(a, b, t):
    ca = [int(a[i:i + 2], 16) for i in (1, 3, 5)]
    cb = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x + (y - x) * t):02x}" for x, y in zip(ca, cb))


# ---------------------------------------------------------------- ponteiros
def ponteiro_vazado(comprimento, largura, haste, cor, borda=3):
    """Ponteiro em pé (12 h): haste fina saindo do centro e cápsula vazada."""
    w, h = largura + 8, comprimento + 12
    big = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    cx, piv = w * S / 2, h - 6
    d.line([(cx, piv * S), (cx, (piv - haste) * S)], fill=cor, width=round(3.5 * S))
    topo = piv - comprimento
    d.rounded_rectangle([cx - largura * S / 2, topo * S, cx + largura * S / 2, (piv - haste + 2) * S],
                        radius=largura * S / 2, outline=cor, width=borda * S, fill=PRETO)
    return big.resize((w, h), Image.LANCZOS), (w // 2, piv)


def ponteiro_segundos(comprimento, cauda, cor):
    w, h = 12, comprimento + cauda + 4
    big = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
    ImageDraw.Draw(big).line([(w * S / 2, 2 * S), (w * S / 2, (comprimento + 2 + cauda) * S)], fill=cor, width=round(2.5 * S))
    return big.resize((w, h), Image.LANCZOS), (w // 2, comprimento + 2)


def centro(cor, r):
    big = Image.new("RGBA", (2 * r * S, 2 * r * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.ellipse([0, 0, 2 * r * S - 1, 2 * r * S - 1], fill=cor)
    d.ellipse([r * S - 2 * S, r * S - 2 * S, r * S + 2 * S, r * S + 2 * S], fill=PRETO)
    return big.resize((2 * r, 2 * r), Image.LANCZOS)


def aneis(tam, cor, escuro):
    """Ícone dos três anéis de atividade, em tons da cor."""
    big = Image.new("RGBA", (tam * S, tam * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    for i, (fim, c) in enumerate(((300, cor), (220, mistura(cor, "#ffffff", 0.35)), (140, mistura(cor, "#ffffff", 0.65)))):
        m = (2 + i * 6) * S
        d.arc([m, m, tam * S - m, tam * S - m], 0, 360, fill=escuro, width=4 * S)
        d.arc([m, m, tam * S - m, tam * S - m], -90, fim - 90, fill=c, width=4 * S)
    return big.resize((tam, tam), Image.LANCZOS)


# ---------------------------------------------------------------- fundo
def fundo(cor_num, pal=None):
    big = Image.new("RGBA", (W * S, H * S), PRETO)
    d = ImageDraw.Draw(big)
    d.ellipse([(CX - R_FORA) * S, (CY - R_FORA) * S, (CX + R_FORA) * S, (CY + R_FORA) * S], fill=FAIXA)
    d.ellipse([(CX - R_DENTRO) * S, (CY - R_DENTRO) * S, (CX + R_DENTRO) * S, (CY + R_DENTRO) * S], fill=PRETO)
    im = big.resize((W, H), Image.LANCZOS)

    fn = fonte_altura(FONTE_NUMERAIS, 36)
    for n in range(1, 13):
        t = texto_img(str(n), fn, cor_num, pad=2)
        x, y = P0(n * 30, R_NUMEROS)
        im.alpha_composite(t, (round(x - t.width / 2), round(y - t.height / 2)))

    ang = None
    if pal:
        cor = pal["cor"]
        t1 = texto_img("O R B E", fonte(INTER, 22, 700), cor)
        t2 = texto_img("F A S T   O S", fonte(INTER, 11, 600), cor)
        im.alpha_composite(t1, (CX - t1.width // 2, CY - 70))
        im.alpha_composite(t2, (CX - t2.width // 2, CY - 70 + t1.height + 2))
        a = aneis(36, cor, pal["escuro"])
        im.alpha_composite(a, (40 - a.width // 2, 404 - a.height // 2))
    return im


# ---------------------------------------------------------------- tudo
def main():
    L = {"W": W, "H": H, "CX": CX, "CY": CY, "R_ARCO": R_ARCO}

    # ---- partes neutras
    hora, (hx, hy) = ponteiro_vazado(80, 13, 22, BRANCO)
    minuto, (mx, my) = ponteiro_vazado(128, 13, 22, BRANCO)
    hora_a, _ = ponteiro_vazado(80, 13, 22, CINZA_AOD)
    minuto_a, _ = ponteiro_vazado(128, 13, 22, CINZA_AOD)
    L["ponteiros"] = {
        "hora": out.salvar(hora, "ponteiros/hora.png"), "hora_x": hx, "hora_y": hy,
        "minuto": out.salvar(minuto, "ponteiros/minuto.png"), "minuto_x": mx, "minuto_y": my,
        "hora_aod": out.salvar(hora_a, "ponteiros/hora_aod.png"), "minuto_aod": out.salvar(minuto_a, "ponteiros/minuto_aod.png"),
        "centro_aod": out.salvar(centro(CINZA_AOD, 7), "ponteiros/centro_aod.png"),
        "centro_x": CX - 7, "centro_y": CY - 7,
    }
    L["fundo_aod"] = out.salvar(fundo(CINZA_AOD).convert("RGB"), "fundo_aod.png")
    semana = [out.salvar(texto_img(t, fonte(INTER, 24, 750), BRANCO), f"semana/{i}.png")
              for i, t in enumerate(["SEG", "TER", "QUA", "QUI", "SEX", "SÁB", "DOM"])]
    L["semana"] = {"x": 40, "y": 24, "arr": semana}
    L["pilulas"] = {"x": 26, "y": 56, "w": 36, "h": 24, "gap": 4}
    fb = fonte_altura(INTER, 24, 700)
    bat = conjunto(out, "bat", fb, BRANCO, [("pct", "%")])
    L["bateria"] = {"x": 250, "y": 404, "w": 100, "arr": bat["arr"], "pct": bat["pct"]}
    fp = fonte_altura(INTER, 22, 700)
    rot_w = texto_img("PASSOS", fonte(INTER, 17, 700), BRANCO).width

    # ---- uma versão por cor
    L["cores"] = []
    for i, pal in enumerate(CORES):
        c = f"c{i + 1}"
        cor = pal["cor"]
        C = {"nome": pal["nome"], "cor": zepp.hexint(cor), "escuro": zepp.hexint(pal["escuro"]),
             "sobre": zepp.hexint(pal["sobre"])}
        bg = fundo(BRANCO, pal)
        fc = fonte(INTER, 18, 700)
        # 4 posições alinhadas à direita: o número termina sempre antes de " KCAL"
        larg = max(fc.getbbox(dd)[2] - fc.getbbox(dd)[0] for dd in "0123456789") + 1
        passo = math.degrees((larg + 1) / CURVO_R)
        C["calorias"], ang, _ = zepp.digitos_curvos(out, f"{c}/curvo", fc, cor, 205.0 + 4 * passo, CURVO_R, (CX, CY), 4)
        zepp.letras_curvas(bg, " KCAL", fc, ang, CURVO_R, (CX, CY), cor)
        C["fundo"] = out.salvar(bg.convert("RGB"), f"{c}/fundo.png")
        seg, (sx, sy) = ponteiro_segundos(140, 26, cor)
        C["segundo"] = out.salvar(seg, f"{c}/segundo.png")
        C["segundo_x"], C["segundo_y"] = sx, sy
        C["centro"] = out.salvar(centro(cor, 7), f"{c}/centro.png")
        passos = conjunto(out, f"{c}/passos", fp, cor)
        C["passos"] = {"x": W - 28 - 150, "y": 26, "w": 150, "arr": passos["arr"]}
        rot = texto_img("PASSOS", fonte(INTER, 17, 700), cor)
        C["passos_rotulo"] = {"src": out.salvar(rot, f"{c}/passos_rotulo.png"), "x": W - 28 - rot_w, "y": 26 + passos["h"] + 4}
        bol = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        ImageDraw.Draw(bol).ellipse([0, 0, 15, 15], fill=cor)
        C["passos_bolinha"] = {"src": out.salvar(bol, f"{c}/bolinha.png"), "x": W - 28 - rot_w - 22, "y": 26 + passos["h"] + 6}
        L["cores"].append(C)

    # Toques: passos, calorias, bateria e o centro (batimentos)
    L["toques"] = [
        {"x": W - 190, "y": 14, "w": 180, "h": 70, "tipo": "STEP", "src": zepp.zona_toque(out, "passos", 180, 70)},
        {"x": 8, "y": 330, "w": 170, "h": 112, "tipo": "CAL", "src": zepp.zona_toque(out, "calorias", 170, 112)},
        {"x": 230, "y": 380, "w": 140, "h": 64, "tipo": "BATTERY", "src": zepp.zona_toque(out, "bateria", 140, 64)},
        {"x": CX - 80, "y": CY - 80, "w": 160, "h": 160, "tipo": "HEART",
         "src": zepp.zona_toque(out, "centro", 160, 160, True)},
    ]

    # Botão invisível que troca a cor (tocar nele passa para a próxima)
    b = {"x": 14, "y": 14, "w": 140, "h": 74}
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
    """10:09:35, domingo 28, 6482 passos, 398 kcal, 80%, na cor i."""
    C = L["cores"][i]
    ab = out.abrir
    im = ab(C["fundo"])
    d = ImageDraw.Draw(im)
    cor, esc, sobre = ("#%06x" % C[k] for k in ("cor", "escuro", "sobre"))

    def numero(cfg, arr, valor, alinha, extras=()):
        gs = [ab(arr[int(c)]) for c in valor] + [ab(e) for e in extras]
        tot = sum(g.width for g in gs)
        x = cfg["x"] if alinha == "esq" else cfg["x"] + cfg["w"] - tot if alinha == "dir" else cfg["x"] + (cfg["w"] - tot) // 2
        for g in gs:
            im.alpha_composite(g, (x, cfg["y"]))
            x += g.width

    r = R_ARCO
    d.arc([CX - r, CY - r, CX + r, CY + r], 118 - 90, 168 - 90, fill=esc, width=10)
    d.arc([CX - r, CY - r, CX + r, CY + r], 168 - 50 * 0.8 - 90, 168 - 90, fill=cor, width=10)
    im.alpha_composite(ab(L["semana"]["arr"][6]), (L["semana"]["x"], L["semana"]["y"]))
    p = L["pilulas"]
    fpil = fonte(INTER, 15, 700)
    for k, n in enumerate(("27", "28", "29")):
        x = p["x"] + k * (p["w"] + p["gap"])
        d.rounded_rectangle([x, p["y"], x + p["w"], p["y"] + p["h"]], 8, fill=cor if k == 1 else esc)
        d.text((x + p["w"] / 2, p["y"] + p["h"] / 2), n, font=fpil, fill=sobre if k == 1 else cor, anchor="mm")
    numero(C["passos"], C["passos"]["arr"], "6482", "dir")
    for k in ("passos_rotulo", "passos_bolinha"):
        im.alpha_composite(ab(C[k]["src"]), (C[k]["x"], C[k]["y"]))
    numero(L["bateria"], L["bateria"]["arr"], "80", "meio", [L["bateria"]["pct"]])
    for slot, c in zip(C["calorias"][1:], "398"):
        im.alpha_composite(ab(slot["arr"][int(c)]), (slot["x"], slot["y"]))
    pt = L["ponteiros"]
    zepp.girar_ponteiro(im, ab(pt["hora"]), (pt["hora_x"], pt["hora_y"]), (10 + 9 / 60) * 30, (CX, CY))
    zepp.girar_ponteiro(im, ab(pt["minuto"]), (pt["minuto_x"], pt["minuto_y"]), 9 * 6 + 3.5, (CX, CY))
    zepp.girar_ponteiro(im, ab(C["segundo"]), (C["segundo_x"], C["segundo_y"]), 35 * 6, (CX, CY))
    im.alpha_composite(ab(C["centro"]), (pt["centro_x"], pt["centro_y"]))
    return im


if __name__ == "__main__":
    main()

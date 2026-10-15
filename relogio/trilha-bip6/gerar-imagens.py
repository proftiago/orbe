#!/usr/bin/env python3
"""Gera o mostrador "Trilha" para o Amazfit Bip 6 (390×450), no estilo do
Wayfinder do Apple Watch Ultra: anel de marcações, bateria e batimentos nos
cantos com arcos, hora grande, mostrador de temperatura e passos em curva.

    python3 gerar-imagens.py     (depois: zeus build / zeus preview)

Cada cor de CORES vira um conjunto de imagens (assets/bip6/images/cN/);
a cor se troca tocando no botão de cor do mostrador (L.botao_cor).
Gera também watchface/bip6/layout.js, previa-grande.png (cor 1) e
previa-cores.png (todas as cores lado a lado).
"""
import json
import os
import sys
from PIL import Image, ImageDraw

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(AQUI, "..", "comum"))
import zepp  # noqa: E402
from zepp import W, H, S, INTER, fonte, fonte_altura, ponto, texto_img, conjunto, icone_img  # noqa: E402

CX, CY = 195, 226

# Cores (a primeira é a padrão): principal, trilho escuro, bloco do topo, bolinha
CORES = [
    {"nome": "Vermelho", "cor": "#ff5a3c", "escuro": "#5a1d14", "bloco": "#c9483a", "bolinha": "#ff8a3c"},
    {"nome": "Laranja",  "cor": "#ff9f0a", "escuro": "#5a3a08", "bloco": "#c97c0e", "bolinha": "#ffc04d"},
    {"nome": "Verde",    "cor": "#30d158", "escuro": "#0f4a20", "bloco": "#23a345", "bolinha": "#7ee89a"},
    {"nome": "Azul",     "cor": "#3a9bff", "escuro": "#0f2f55", "bloco": "#2c74c4", "bolinha": "#86c2ff"},
    {"nome": "Branco",   "cor": "#f0f0f0", "escuro": "#3a3a3a", "bloco": "#8e8e8e", "bolinha": "#ffffff"},
]

PRETO = "#000000"
BRANCO = "#ffffff"
MARCA = "#e4e4f2"
CINZA_AOD = "#8a8a8a"

R_MARCAS = 166
R_INTERNO = 118
R_ARCO_CANTO = 182
SUB = (270, 326)
SUB_R = 50
CURVO_R = 181

out = zepp.Saida(AQUI)


def P0(ang, r, c=(CX, CY)):
    return ponto(ang, r, c)


# ---------------------------------------------------------------- fundo
def fundo(pal):
    cor = pal["cor"]
    big = Image.new("RGBA", (W * S, H * S), PRETO)
    d = ImageDraw.Draw(big)
    s = lambda v: v * S
    P = lambda ang, r, c=(CX, CY): tuple(v * S for v in P0(ang, r, c))

    d.polygon([P(a, r) for a, r in ((-11, 150), (11, 150), (11, 128), (-11, 128))], fill=pal["bloco"])

    cardeais = {0: "N", 90: "L", 180: "S", 270: "O"}
    for i in range(72):
        a = i * 5
        if a in cardeais:
            continue
        maior = a % 30 == 0
        d.line([P(a, R_MARCAS - (15 if maior else 9)), P(a, R_MARCAS)], fill=MARCA, width=s(3 if maior else 2))

    d.ellipse([s(CX - R_INTERNO), s(CY - R_INTERNO), s(CX + R_INTERNO), s(CY + R_INTERNO)], outline=cor, width=s(2))
    for i in range(60):
        a = i * 6
        d.line([P(a, R_INTERNO + 5), P(a, R_INTERNO + (19 if a % 30 == 0 else 12))], fill=cor, width=s(2))

    d.polygon([P(0, R_MARCAS + 6), (s(CX - 7), s(CY - R_MARCAS - 18)), (s(CX + 7), s(CY - R_MARCAS - 18))], fill=cor)
    oy = CY - R_MARCAS - 34
    d.ellipse([s(CX - 11), s(oy - 11), s(CX + 11), s(oy + 11)], fill=pal["bolinha"])
    d.arc([s(CX - 6), s(oy - 6), s(CX + 6), s(oy + 6)], -60, 220, fill=PRETO, width=s(2))
    d.ellipse([s(CX - 2), s(oy - 2), s(CX + 2), s(oy + 2)], fill=PRETO)

    sx, sy = SUB
    d.ellipse([s(sx - 66), s(sy - 66), s(sx + 66), s(sy + 66)], fill=PRETO)
    for i in range(17):
        a = 240 + i * 6           # só em cima à esquerda (embaixo ficam a mínima e a máxima)
        d.line([P(a, SUB_R + 9, SUB), P(a, SUB_R + (17 if i % 5 == 0 else 13), SUB)], fill=cor, width=s(2))

    im = big.resize((W, H), Image.LANCZOS)

    fl = fonte(INTER, 17, 700)
    for a, t in cardeais.items():
        if a == 0:
            continue          # o N fica atrás do bloco, como no original
        letra = texto_img(t, fl, cor, pad=4).rotate(-a, resample=Image.BICUBIC, expand=True)
        x, y = P0(a, R_MARCAS - 8)
        im.alpha_composite(letra, (round(x - letra.width / 2), round(y - letra.height / 2)))

    ang = zepp.letras_curvas(im, "PASSOS ·", fonte(INTER, 19, 700), 246.0, CURVO_R, (CX, CY), cor)
    return im, ang


# ---------------------------------------------------------------- tudo
def main():
    L = {"W": W, "H": H, "CX": CX, "CY": CY, "R_ARCO_CANTO": R_ARCO_CANTO, "SUB": SUB, "SUB_R": SUB_R}

    # ---- partes neutras (iguais em todas as cores)
    fh = fonte_altura(INTER, 60, 560)
    hora = conjunto(out, "hora", fh, BRANCO)
    aod = conjunto(out, "hora_aod", fh, CINZA_AOD)

    def pontos(cor):
        im = Image.new("RGBA", (22, hora["h"]), (0, 0, 0, 0))
        for yy in (hora["h"] * 0.33, hora["h"] * 0.70):
            ImageDraw.Draw(im).ellipse([6, yy - 5, 16, yy + 5], fill=cor)
        return im
    larg_hora = 4 * hora["w"] + 22
    L["hora"] = {"x": round(CX - larg_hora / 2), "y": round(CY - hora["h"] / 2) + 4, "w": hora["w"],
                 "arr": hora["arr"], "dp": out.salvar(pontos(BRANCO), "hora/dp.png"),
                 "aod": aod["arr"], "aod_dp": out.salvar(pontos(CINZA_AOD), "hora_aod/dp.png")}

    fb = fonte_altura(INTER, 30, 700)
    bat = conjunto(out, "bat", fb, BRANCO, [("pct", "%", fonte_altura(INTER, 26, 700))])
    L["bateria"] = {"x": 20, "y": 34, "w": 130, "arr": bat["arr"], "pct": bat["pct"]}
    bpm = conjunto(out, "bpm", fb, BRANCO, [("traco", "–")])
    L["coracao"] = {"x": W - 150, "y": 34, "w": 130, "arr": bpm["arr"], "traco": bpm["traco"],
                    "icone_y": 34 + bpm["h"] + 6}

    fd = fonte_altura(INTER, 22, 650)
    dia = conjunto(out, "dia", fd, BRANCO)
    ft = fonte_altura(INTER, 38, 650)
    temp = conjunto(out, "temp", ft, BRANCO, [("grau", "°"), ("menos", "-")])
    sx, sy = SUB
    L["temp"] = {"x": sx - 60, "y": sy - temp["h"] // 2, "w": 120, "arr": temp["arr"], "grau": temp["grau"],
                 "menos": temp["menos"]}

    nomes_semana = ["SEG", "TER", "QUA", "QUI", "SEX", "SÁB", "DOM"]
    fs = fonte(INTER, 28, 700)
    sem_w = max(fs.getbbox(t)[2] - fs.getbbox(t)[0] + 4 for t in nomes_semana)
    dx = round(CX - (2 * dia["w"] + 10 + sem_w) / 2)
    L["data"] = {"x": dx, "y": L["hora"]["y"] - dia["h"] - 14, "arr": dia["arr"],
                 "semana_x": dx + 2 * dia["w"] + 10, "semana_y": L["hora"]["y"] - dia["h"] - 15}
    L["distancia"] = {"x": 70, "y": L["hora"]["y"] + hora["h"] + 14, "w": 140}
    lx, ly = P0(-150, SUB_R - 6, SUB)
    hx, hy = P0(150, SUB_R - 6, SUB)
    L["minima"] = {"x": round(lx) - 50, "y": round(ly) + 4, "w": 50}
    L["maxima"] = {"x": round(hx), "y": round(hy) + 4, "w": 50}

    # ---- uma versão por cor
    L["cores"] = []
    for i, pal in enumerate(CORES):
        c = f"c{i + 1}"
        cor = pal["cor"]
        bg, ang_fim = fundo(pal)
        C = {"nome": pal["nome"], "cor": zepp.hexint(cor), "escuro": zepp.hexint(pal["escuro"])}
        C["fundo"] = out.salvar(bg.convert("RGB"), f"{c}/fundo.png")
        C["semana"] = [out.salvar(texto_img(t, fs, cor), f"{c}/semana/{k}.png") for k, t in enumerate(nomes_semana)]
        ic = icone_img("\U000f02d1", cor, 26)
        C["coracao_icone"] = out.salvar(ic, f"{c}/coracao.png")
        C["coracao_icone_x"] = W - 24 - ic.width
        dist = conjunto(out, f"{c}/dist", fonte_altura(INTER, 17, 700), cor, [("ponto", ","), ("km", " KM")])
        C["dist"] = {"arr": dist["arr"], "ponto": dist["ponto"], "km": dist["km"]}
        mm = conjunto(out, f"{c}/minmax", fonte_altura(INTER, 18, 700), cor, [("menos", "-")])
        C["minmax"] = {"arr": mm["arr"], "menos": mm["menos"]}
        C["passos"], _, _ = zepp.digitos_curvos(out, f"{c}/curvo", fonte(INTER, 19, 700), cor, ang_fim,
                                               CURVO_R, (CX, CY), 5)
        pic = icone_img("\U000f0583", cor, 30)
        C["passos_icone"] = {"src": out.salvar(pic, f"{c}/passos.png"), "x": 40 - pic.width // 2, "y": 404 - pic.height // 2}
        L["cores"].append(C)

    # Áreas de toque: abrem o app do dado (o tipo vira hmUI.data_type[tipo])
    L["toques"] = [
        {"x": 6, "y": 14, "w": 150, "h": 90, "tipo": "BATTERY", "src": zepp.zona_toque(out, "bateria", 150, 90)},
        {"x": W - 156, "y": 14, "w": 150, "h": 110, "tipo": "HEART", "src": zepp.zona_toque(out, "coracao", 150, 110)},
        {"x": sx - 64, "y": sy - 64, "w": 128, "h": 128, "tipo": "WEATHER_CURRENT",
         "src": zepp.zona_toque(out, "clima", 128, 128, True)},
        {"x": 8, "y": 300, "w": 150, "h": 140, "tipo": "STEP", "src": zepp.zona_toque(out, "passos", 150, 140)},
        {"x": 60, "y": L["distancia"]["y"] - 8, "w": 130, "h": 40, "tipo": "DISTANCE",
         "src": zepp.zona_toque(out, "distancia", 130, 40)},
    ]

    # Prévias: a grande (cor 1) e todas as cores lado a lado
    # Botão invisível que troca a cor (tocar nele passa para a próxima)
    b = {"x": CX - 40, "y": 0, "w": 80, "h": 64}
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
    """Mostrador montado com valores de exemplo, na cor i."""
    C = L["cores"][i]
    ab = out.abrir
    im = ab(C["fundo"])
    d = ImageDraw.Draw(im)
    cor = "#%06x" % C["cor"]
    esc = "#%06x" % C["escuro"]

    def numero(cfg, arr, valor, alinha="esq", extras=()):
        gs = [ab(arr[int(c)]) for c in valor] + [ab(e) for e in extras]
        tot = sum(g.width for g in gs)
        x = cfg["x"] if alinha == "esq" else cfg["x"] + cfg["w"] - tot if alinha == "dir" else cfg["x"] + (cfg["w"] - tot) // 2
        for g in gs:
            im.alpha_composite(g, (x, cfg["y"]))
            x += g.width

    def arco(c, r, a0, a1, cr, larg):
        d.arc([c[0] - r, c[1] - r, c[0] + r, c[1] + r], a0 - 90, a1 - 90, fill=cr, width=larg)

    arco((CX, CY), R_ARCO_CANTO, -78, -18, esc, 10)
    arco((CX, CY), R_ARCO_CANTO, -78, -78 + 60 * 0.98, cor, 10)
    arco((CX, CY), R_ARCO_CANTO, 18, 78, esc, 10)
    arco((CX, CY), R_ARCO_CANTO, 18, 18 + 60 * 0.3, cor, 10)
    arco(SUB, SUB_R, -150, 150, cor, 9)

    h = L["hora"]
    x = h["x"]
    for c in "12:13":
        g = ab(h["dp"] if c == ":" else h["arr"][int(c)])
        im.alpha_composite(g, (x, h["y"]))
        x += g.width
    numero(L["bateria"], L["bateria"]["arr"], "98", "esq", [L["bateria"]["pct"]])
    numero(L["coracao"], L["coracao"]["arr"], "72", "dir")
    im.alpha_composite(ab(C["coracao_icone"]), (C["coracao_icone_x"], L["coracao"]["icone_y"]))
    dt = L["data"]
    numero(dt, dt["arr"], "14")
    im.alpha_composite(ab(C["semana"][1]), (dt["semana_x"], dt["semana_y"]))
    numero(L["distancia"], C["dist"]["arr"], "32", "esq", [C["dist"]["km"]])
    numero(L["temp"], L["temp"]["arr"], "9", "meio", [L["temp"]["grau"]])
    numero(L["minima"], C["minmax"]["arr"], "7", "dir")
    numero(L["maxima"], C["minmax"]["arr"], "10", "esq")
    for slot, c in zip(C["passos"], "6482"):
        im.alpha_composite(ab(slot["arr"][int(c)]), (slot["x"], slot["y"]))
    pi = C["passos_icone"]
    im.alpha_composite(ab(pi["src"]), (pi["x"], pi["y"]))
    return im


if __name__ == "__main__":
    main()

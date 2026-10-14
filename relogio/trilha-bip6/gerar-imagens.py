#!/usr/bin/env python3
"""Gera o mostrador "Trilha" para o Amazfit Bip 6 (390×450), no estilo do
Wayfinder do Apple Watch Ultra: anel de marcações, bateria e batimentos nos
cantos com arcos, hora grande, mostrador de temperatura e passos em curva.

    python3 gerar-imagens.py     (depois: zeus build / zeus preview)

Gera assets/bip6/images/* (fundo, números, ícones), watchface/bip6/layout.js
(posições usadas pelo index.js) e previa-grande.png.
"""
import json
import math
import os
from PIL import Image, ImageDraw, ImageFont

AQUI = os.path.dirname(os.path.abspath(__file__))
IMG = os.path.join(AQUI, "assets", "bip6", "images")
FONTES = os.path.expanduser("~/.local/share/fonts")
FONTE = os.path.join(FONTES, "orbe-clock/Inter[opsz,wght].ttf")
FONTE_ICONE = "/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Regular.ttf"

W, H = 390, 450
CX, CY = 195, 226
S = 4                                   # superamostragem do fundo (bordas suaves)

PRETO = "#000000"
BRANCO = "#ffffff"
MARCA = "#e4e4f2"                       # marcações claras (leve tom lilás, como no original)
VERMELHO = "#ff5a3c"
VERMELHO_ESCURO = "#5a1d14"
VERMELHO_BLOCO = "#c9483a"
CINZA_AOD = "#8a8a8a"

# Anéis
R_MARCAS = 166          # borda de fora das marcações claras
R_INTERNO = 118         # círculo vermelho fino
R_ARCO_CANTO = 182      # arcos da bateria e dos batimentos
SUB = (270, 326)        # centro do mostrador de temperatura
SUB_R = 50
TEXTO_CURVO_R = 181     # meio das letras de "PASSOS"


def fonte(tam, peso=600):
    f = ImageFont.truetype(FONTE, tam)
    f.set_variation_by_axes([min(32, max(14, tam)), peso])
    return f


def fonte_altura(altura, peso=600):
    """Fonte em que o "0" tem a altura pedida."""
    t = altura
    for _ in range(30):
        f = fonte(t, peso)
        b = f.getbbox("0")
        h = b[3] - b[1]
        if abs(h - altura) <= 0:
            break
        t = max(4, round(t * altura / h))
    return f


def ponto(ang, r, c=(CX, CY)):
    """Ângulo em graus no sentido horário a partir das 12 h."""
    a = math.radians(ang)
    return c[0] + r * math.sin(a), c[1] - r * math.cos(a)


def salvar(im, rel):
    p = os.path.join(IMG, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    im.save(p)
    return "images/" + rel


def texto_img(texto, f, cor, alt=None, topo=None, pad=2):
    """Texto numa imagem justa (mesma altura para todo o conjunto se alt/topo vierem)."""
    b = f.getbbox(texto)
    if topo is None:
        topo, alt = b[1], b[3] - b[1]
    im = Image.new("RGBA", (b[2] - b[0] + 2 * pad, alt + 2 * pad), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((pad - b[0], pad - topo), texto, font=f, fill=cor)
    return im


def conjunto(pasta, f, cor, extras=()):
    """0–9 em células de largura igual + extras (%, °, -, ., unidades)."""
    caixas = {c: f.getbbox(c) for c in "0123456789"}
    larg = max(b[2] - b[0] for b in caixas.values()) + 2
    topo = min(b[1] for b in caixas.values())
    alt = max(b[3] for b in caixas.values()) - topo
    arr = []
    for c, b in caixas.items():
        im = Image.new("RGBA", (larg, alt + 4), (0, 0, 0, 0))
        ImageDraw.Draw(im).text(((larg - (b[2] - b[0])) / 2 - b[0], 2 - topo), c, font=f, fill=cor)
        arr.append(salvar(im, f"{pasta}/{c}.png"))
    out = {"arr": arr, "w": larg, "h": alt + 4}
    for nome, texto, fx, cx in extras:
        im = texto_img(texto, fx or f, cx or cor, alt, topo)
        out[nome] = salvar(im, f"{pasta}/{nome}.png")
        out[nome + "_w"] = im.width
    return out


def icone(rel, glifo, cor, tam):
    f = ImageFont.truetype(FONTE_ICONE, tam)
    b = f.getbbox(glifo)
    im = Image.new("RGBA", (b[2] - b[0] + 2, b[3] - b[1] + 2), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((1 - b[0], 1 - b[1]), glifo, font=f, fill=cor)
    return salvar(im, rel), im.size


# ---------------------------------------------------------------- fundo
def letra_rodada(d_im, texto, f, cor, ang, r):
    """Letra no anel, com o topo virado para o centro (como no original)."""
    im = texto_img(texto, f, cor, pad=4)
    rot = im.rotate(-ang, resample=Image.BICUBIC, expand=True)
    x, y = ponto(ang, r)
    d_im.alpha_composite(rot, (round(x - rot.width / 2), round(y - rot.height / 2)))


def fundo():
    big = Image.new("RGBA", (W * S, H * S), PRETO)
    d = ImageDraw.Draw(big)
    s = lambda v: v * S
    P = lambda ang, r, c=(CX, CY): tuple(v * S for v in ponto(ang, r, c))

    # Bloco vermelho embaixo do ponteiro (trapézio no topo)
    pts = [P(a, r) for a, r in ((-11, 150), (11, 150), (11, 128), (-11, 128))]
    d.polygon(pts, fill=VERMELHO_BLOCO)

    # Marcações claras a cada 5°, maiores a cada 30°; letras nos pontos cardeais
    cardeais = {0: "N", 90: "L", 180: "S", 270: "O"}
    for i in range(72):
        a = i * 5
        if a in cardeais:
            continue
        maior = a % 30 == 0
        r1 = R_MARCAS - (15 if maior else 9)
        d.line([P(a, r1), P(a, R_MARCAS)], fill=MARCA, width=s(3 if maior else 2))

    # Círculo interno vermelho e as marcações vermelhas por fora dele
    d.ellipse([s(CX - R_INTERNO), s(CY - R_INTERNO), s(CX + R_INTERNO), s(CY + R_INTERNO)],
              outline=VERMELHO, width=s(2))
    for i in range(60):
        a = i * 6
        maior = a % 30 == 0
        d.line([P(a, R_INTERNO + 5), P(a, R_INTERNO + (19 if maior else 12))], fill=VERMELHO, width=s(2))

    # Ponteiro (triângulo) e a bolinha do Orbe em cima
    d.polygon([P(0, R_MARCAS + 6), (s(CX - 7), s(CY - R_MARCAS - 18)), (s(CX + 7), s(CY - R_MARCAS - 18))], fill=VERMELHO)
    oy = CY - R_MARCAS - 34
    d.ellipse([s(CX - 11), s(oy - 11), s(CX + 11), s(oy + 11)], fill="#ff8a3c")
    d.arc([s(CX - 6), s(oy - 6), s(CX + 6), s(oy + 6)], -60, 220, fill=PRETO, width=s(2))
    d.ellipse([s(CX - 2), s(oy - 2), s(CX + 2), s(oy + 2)], fill=PRETO)

    # Mostrador da temperatura: disco preto por cima do anel + marcações à esquerda
    sx, sy = SUB
    d.ellipse([s(sx - 66), s(sy - 66), s(sx + 66), s(sy + 66)], fill=PRETO)
    for i in range(0, 17):
        a = 240 + i * 6           # só no lado de cima à esquerda (embaixo ficam a mínima e a máxima)
        d.line([P(a, SUB_R + 9, SUB), P(a, SUB_R + (17 if i % 5 == 0 else 13), SUB)], fill=VERMELHO, width=s(2))

    im = big.resize((W, H), Image.LANCZOS)

    # Letras (desenhadas já no tamanho final, giradas)
    fl = fonte(17, 700)
    for a, t in cardeais.items():
        if a == 0:
            continue          # o N fica escondido pelo bloco/ponteiro, como no original
        letra_rodada(im, t, fl, VERMELHO, a, R_MARCAS - 8)

    # "PASSOS ·" em curva no canto de baixo à esquerda (lê da esquerda para a direita)
    fc = fonte(19, 700)
    ang = 246.0
    for ch in "PASSOS ·":
        larg = fc.getlength(ch)
        meio = ang - math.degrees((larg / 2) / TEXTO_CURVO_R)
        if ch != " ":
            # embaixo do círculo: topo para o centro = girar (ângulo − 180) no horário
            c = texto_img(ch, fc, VERMELHO, pad=3)
            rot = c.rotate(-(meio - 180), resample=Image.BICUBIC, expand=True)
            x, y = ponto(meio, TEXTO_CURVO_R)
            im.alpha_composite(rot, (round(x - rot.width / 2), round(y - rot.height / 2)))
        ang -= math.degrees((larg + 1.5) / TEXTO_CURVO_R)
    return im, ang


def digitos_curvos(ang0, fc, n=5):
    """Para cada posição depois de "PASSOS ·", os 10 dígitos já girados."""
    caixas = {c: fc.getbbox(c) for c in "0123456789"}
    larg = max(b[2] - b[0] for b in caixas.values()) + 1
    topo = min(b[1] for b in caixas.values())
    alt = max(b[3] for b in caixas.values()) - topo
    slots = []
    ang = ang0
    for i in range(n):
        meio = ang - math.degrees((larg / 2) / TEXTO_CURVO_R)
        x, y = ponto(meio, TEXTO_CURVO_R)
        arr = []
        for c in "0123456789":
            b = caixas[c]
            im = Image.new("RGBA", (larg + 6, alt + 6), (0, 0, 0, 0))
            ImageDraw.Draw(im).text(((larg + 6 - (b[2] - b[0])) / 2 - b[0], 3 - topo), c, font=fc, fill=VERMELHO)
            rot = im.rotate(-(meio - 180), resample=Image.BICUBIC, expand=True)
            arr.append(salvar(rot, f"curvo/{i}_{c}.png"))
        slots.append({"x": round(x - rot.width / 2), "y": round(y - rot.height / 2), "arr": arr})
        ang -= math.degrees((larg + 1) / TEXTO_CURVO_R)
    return slots


# ---------------------------------------------------------------- tudo
def main():
    os.makedirs(IMG, exist_ok=True)
    L = {"W": W, "H": H, "CX": CX, "CY": CY, "R_ARCO_CANTO": R_ARCO_CANTO, "SUB": SUB, "SUB_R": SUB_R,
         "VERMELHO": int(VERMELHO[1:], 16), "VERMELHO_ESCURO": int(VERMELHO_ESCURO[1:], 16)}

    bg, ang_fim = fundo()
    L["fundo"] = salvar(bg.convert("RGB"), "fundo.png")

    # Hora grande
    fh = fonte_altura(60, 560)
    hora = conjunto("hora", fh, BRANCO)
    aod = conjunto("hora_aod", fh, CINZA_AOD)
    pts = Image.new("RGBA", (22, hora["h"]), (0, 0, 0, 0))
    dp = ImageDraw.Draw(pts)
    for yy in (hora["h"] * 0.33, hora["h"] * 0.70):
        dp.ellipse([6, yy - 5, 16, yy + 5], fill=BRANCO)
    hora["dp"] = salvar(pts, "hora/dp.png")
    pa = pts.copy()
    ImageDraw.Draw(pa).rectangle([0, 0, 22, hora["h"]], fill=(0, 0, 0, 0))
    for yy in (hora["h"] * 0.33, hora["h"] * 0.70):
        ImageDraw.Draw(pa).ellipse([6, yy - 5, 16, yy + 5], fill=CINZA_AOD)
    aod["dp"] = salvar(pa, "hora_aod/dp.png")
    larg_hora = 4 * hora["w"] + 22
    L["hora"] = {"x": round(CX - larg_hora / 2), "y": round(CY - hora["h"] / 2) + 4, "w": hora["w"],
                 "arr": hora["arr"], "dp": hora["dp"], "aod": aod["arr"], "aod_dp": aod["dp"]}

    # Bateria (canto de cima à esquerda) e batimentos (direita)
    fb = fonte_altura(30, 700)
    bat = conjunto("bat", fb, BRANCO, [("pct", "%", fonte_altura(26, 700), None)])
    L["bateria"] = {"x": 20, "y": 34, "w": 130, "arr": bat["arr"], "pct": bat["pct"]}
    cor_ic, (cw, ch) = icone("icones/coracao.png", "\U000f02d1", VERMELHO, 26)
    bpm = conjunto("bpm", fb, BRANCO, [("traco", "–", None, None)])
    L["coracao"] = {"x": W - 20 - 130, "y": 34, "w": 130, "arr": bpm["arr"], "traco": bpm["traco"],
                    "icone": cor_ic, "icone_x": W - 24 - cw, "icone_y": 34 + bpm["h"] + 6}

    # Data: dia branco + dia da semana vermelho
    fd = fonte_altura(22, 650)
    dia = conjunto("dia", fd, BRANCO)
    semana = []
    for i, t in enumerate(["SEG", "TER", "QUA", "QUI", "SEX", "SÁB", "DOM"]):
        semana.append(salvar(texto_img(t, fonte(28, 700), VERMELHO), f"semana/{i}.png"))
    sem_w = max(Image.open(os.path.join(IMG, f"semana/{i}.png")).width for i in range(7))
    total = 2 * dia["w"] + 10 + sem_w
    dx = round(CX - total / 2)
    L["data"] = {"x": dx, "y": L["hora"]["y"] - dia["h"] - 14, "arr": dia["arr"], "w": dia["w"],
                 "semana": semana, "semana_x": dx + 2 * dia["w"] + 10, "semana_y": L["hora"]["y"] - dia["h"] - 15}

    # Distância (como o "R 500 M" do original), à esquerda embaixo da hora
    fr = fonte_altura(17, 700)
    dist = conjunto("dist", fr, VERMELHO, [("ponto", ",", None, None), ("km", " KM", None, None)])
    L["distancia"] = {"x": 70, "y": L["hora"]["y"] + hora["h"] + 14, "w": 140, "arr": dist["arr"],
                      "ponto": dist["ponto"], "km": dist["km"]}

    # Temperatura: atual no meio, mínima e máxima nas pontas do arco
    ft = fonte_altura(38, 650)
    temp = conjunto("temp", ft, BRANCO, [("grau", "°", None, None), ("menos", "-", None, None)])
    fm = fonte_altura(18, 700)
    mm = conjunto("minmax", fm, VERMELHO, [("menos", "-", None, None)])
    sx, sy = SUB
    L["temp"] = {"x": sx - 60, "y": sy - temp["h"] // 2, "w": 120, "arr": temp["arr"], "grau": temp["grau"],
                 "menos": temp["menos"]}
    lx, ly = ponto(-150, SUB_R - 6, SUB)
    hx, hy = ponto(150, SUB_R - 6, SUB)
    L["minima"] = {"x": round(lx) - 50, "y": round(ly) + 4, "w": 50, "arr": mm["arr"], "menos": mm["menos"]}
    L["maxima"] = {"x": round(hx), "y": round(hy) + 4, "w": 50, "arr": mm["arr"], "menos": mm["menos"]}

    # Passos em curva + ícone no canto
    L["passos"] = digitos_curvos(ang_fim, fonte(19, 700))
    pic, (pw, ph) = icone("icones/passos.png", "\U000f0583", VERMELHO, 30)
    L["passos_icone"] = {"src": pic, "x": 40 - pw // 2, "y": 404 - ph // 2}

    js = ("// Gerado por gerar-imagens.py: não editar à mão.\n"
          "export const L = " + json.dumps(L, ensure_ascii=False, indent=1) + "\n")
    open(os.path.join(AQUI, "watchface/bip6/layout.js"), "w").write(js)

    previa(L)


def previa(L):
    """Mostrador montado com valores de exemplo (como no original)."""
    abre = lambda p: Image.open(os.path.join(AQUI, "assets/bip6", p)).convert("RGBA")
    im = abre(L["fundo"])
    d = ImageDraw.Draw(im)

    def numero(cfg, valor, alinha="esq", extras=()):
        gs = [abre(cfg["arr"][int(c)]) for c in valor] + [abre(e) for e in extras]
        tot = sum(g.width for g in gs)
        x = cfg["x"] if alinha == "esq" else cfg["x"] + cfg["w"] - tot if alinha == "dir" else cfg["x"] + (cfg["w"] - tot) // 2
        for g in gs:
            im.alpha_composite(g, (x, cfg["y"]))
            x += g.width

    def arco(c, r, a0, a1, cor, larg):
        d.arc([c[0] - r, c[1] - r, c[0] + r, c[1] + r], a0 - 90, a1 - 90, fill=cor, width=larg)

    arco((CX, CY), R_ARCO_CANTO, -78, -18, VERMELHO_ESCURO, 10)
    arco((CX, CY), R_ARCO_CANTO, -78, -78 + 60 * 0.98, VERMELHO, 10)
    arco((CX, CY), R_ARCO_CANTO, 18, 78, VERMELHO_ESCURO, 10)
    arco((CX, CY), R_ARCO_CANTO, 18, 18 + 60 * 0.3, VERMELHO, 10)
    arco(SUB, SUB_R, -150, 150, VERMELHO_ESCURO, 9)
    arco(SUB, SUB_R, -150, 150, VERMELHO, 9)

    h = L["hora"]
    x = h["x"]
    for c in "12:13":
        g = abre(h["dp"] if c == ":" else h["arr"][int(c)])
        im.alpha_composite(g, (x, h["y"]))
        x += g.width
    numero(L["bateria"], "98", "esq", [L["bateria"]["pct"]])
    numero(L["coracao"], "72", "dir")
    im.alpha_composite(abre(L["coracao"]["icone"]), (L["coracao"]["icone_x"], L["coracao"]["icone_y"]))
    dt = L["data"]
    numero(dt, "14")
    im.alpha_composite(abre(dt["semana"][1]), (dt["semana_x"], dt["semana_y"]))
    numero(L["distancia"], "32", "esq", [L["distancia"]["km"]])
    numero(L["temp"], "9", "meio", [L["temp"]["grau"]])
    numero(L["minima"], "7", "dir")
    numero(L["maxima"], "10", "esq")
    for slot, c in zip(L["passos"], "6482"):
        im.alpha_composite(abre(slot["arr"][int(c)]), (slot["x"], slot["y"]))
    pi = L["passos_icone"]
    im.alpha_composite(abre(pi["src"]), (pi["x"], pi["y"]))

    # Cantos arredondados da tela (só para a prévia)
    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, W - 1, H - 1], 86, fill=255)
    out = Image.new("RGBA", (W, H), (30, 30, 30, 255))
    out.paste(im, (0, 0), m)
    out.save(os.path.join(AQUI, "previa-grande.png"))
    salvar(im.resize((266, 307), Image.LANCZOS), "preview.png")


if __name__ == "__main__":
    main()

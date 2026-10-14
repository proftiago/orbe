#!/usr/bin/env python3
"""Gera o mostrador "Clássico" para o Amazfit Bip 6 (390×450): analógico com
faixa de números grandes, ponteiros vazados e ponteiro de segundos azul, data
em "pílulas", passos, calorias em curva e bateria com arco.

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
FONTE_NUMERAIS = os.path.join(FONTES, "orbe-clock/Righteous-Regular.ttf")
FONTE = os.path.join(FONTES, "orbe-clock/Inter[opsz,wght].ttf")
FONTE_ICONE = "/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Regular.ttf"

W, H = 390, 450
CX, CY = 195, 232
S = 4

PRETO = "#000000"
FAIXA = "#1b1c22"
BRANCO = "#f4f4f6"
AZUL = "#2f8cff"
AZUL_ESCURO = "#0f2a4d"
CINZA_AOD = "#7a7a7a"

R_FORA = 162            # faixa dos números
R_DENTRO = 108
R_NUMEROS = 135
R_ARCO = 184            # arco da bateria
CURVO_R = 181           # meio das letras das calorias


def fonte(caminho, tam, peso=None):
    f = ImageFont.truetype(caminho, tam)
    if peso:
        eixos = f.get_variation_axes()
        f.set_variation_by_axes([min(32, max(14, tam)), peso] if len(eixos) == 2 else [peso])
    return f


def fonte_altura(caminho, altura, peso=None, ref="0"):
    t = altura
    for _ in range(30):
        f = fonte(caminho, t, peso)
        b = f.getbbox(ref)
        h = b[3] - b[1]
        if h == altura:
            break
        t = max(4, round(t * altura / h))
    return f


def ponto(ang, r, c=(CX, CY)):
    a = math.radians(ang)
    return c[0] + r * math.sin(a), c[1] - r * math.cos(a)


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


def conjunto(pasta, f, cor, extras=()):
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
    for nome, texto in extras:
        out[nome] = salvar(texto_img(texto, f, cor, alt, topo), f"{pasta}/{nome}.png")
    return out


def icone_img(glifo, cor, tam):
    f = ImageFont.truetype(FONTE_ICONE, tam)
    b = f.getbbox(glifo)
    im = Image.new("RGBA", (b[2] - b[0] + 2, b[3] - b[1] + 2), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((1 - b[0], 1 - b[1]), glifo, font=f, fill=cor)
    return im


# ---------------------------------------------------------------- ponteiros
def ponteiro_vazado(comprimento, largura, haste, cor, borda=3):
    """Ponteiro em pé (apontando para as 12 h): haste fina saindo do centro e
    uma cápsula vazada (só o contorno), como no original. Devolve imagem e pivô."""
    w = largura + 8
    h = comprimento + 12
    big = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    cx = w * S / 2
    piv = h - 6                              # pivô perto do pé da imagem
    d.line([(cx, piv * S), (cx, (piv - haste) * S)], fill=cor, width=round(3.5 * S))
    topo = piv - comprimento
    d.rounded_rectangle([cx - largura * S / 2, topo * S, cx + largura * S / 2, (piv - haste + 2) * S],
                        radius=largura * S / 2, outline=cor, width=borda * S, fill=PRETO)
    im = big.resize((w, h), Image.LANCZOS)
    return im, (w // 2, piv)


def ponteiro_segundos(comprimento, cauda, cor):
    w, h = 12, comprimento + cauda + 4
    big = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    cx, piv = w * S / 2, (comprimento + 2) * S
    d.line([(cx, 2 * S), (cx, piv + cauda * S)], fill=cor, width=round(2.5 * S))
    return big.resize((w, h), Image.LANCZOS), (w // 2, comprimento + 2)


def centro(cor, r):
    big = Image.new("RGBA", (2 * r * S, 2 * r * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.ellipse([0, 0, 2 * r * S - 1, 2 * r * S - 1], fill=cor)
    d.ellipse([r * S - 2 * S, r * S - 2 * S, r * S + 2 * S, r * S + 2 * S], fill=PRETO)
    return big.resize((2 * r, 2 * r), Image.LANCZOS)


def aneis(tam):
    """Ícone dos três anéis de atividade (azuis), desenhado à mão."""
    big = Image.new("RGBA", (tam * S, tam * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    for i, (fim, cor) in enumerate(((300, AZUL), (220, "#6fb2ff"), (140, "#b9d9ff"))):
        m = (2 + i * 6) * S
        caixa = [m, m, tam * S - m, tam * S - m]
        d.arc(caixa, 0, 360, fill=AZUL_ESCURO, width=4 * S)
        d.arc(caixa, -90, fim - 90, fill=cor, width=4 * S)
    return big.resize((tam, tam), Image.LANCZOS)


# ---------------------------------------------------------------- fundo
def fundo(cor_num, nome):
    big = Image.new("RGBA", (W * S, H * S), PRETO)
    d = ImageDraw.Draw(big)
    d.ellipse([(CX - R_FORA) * S, (CY - R_FORA) * S, (CX + R_FORA) * S, (CY + R_FORA) * S], fill=FAIXA)
    d.ellipse([(CX - R_DENTRO) * S, (CY - R_DENTRO) * S, (CX + R_DENTRO) * S, (CY + R_DENTRO) * S], fill=PRETO)
    im = big.resize((W, H), Image.LANCZOS)

    # Números de 1 a 12 em pé, centrados no meio da faixa
    fn = fonte_altura(FONTE_NUMERAIS, 36)
    for n in range(1, 13):
        t = texto_img(str(n), fn, cor_num, pad=2)
        x, y = ponto(n * 30, R_NUMEROS)
        im.alpha_composite(t, (round(x - t.width / 2), round(y - t.height / 2)))

    # "ORBE" no lugar da marca, em azul
    if nome:
        f1 = fonte(FONTE, 22, 700)
        f2 = fonte(FONTE, 11, 600)
        t1 = texto_img("O R B E", f1, AZUL)
        t2 = texto_img("F A S T   O S", f2, AZUL)
        im.alpha_composite(t1, (CX - t1.width // 2, CY - 70))
        im.alpha_composite(t2, (CX - t2.width // 2, CY - 70 + t1.height + 2))
    return im


def curvo(texto_depois, fc, ang_fim, n=4):
    """Calorias em curva no canto de baixo à esquerda: n posições alinhadas à
    direita (o número termina sempre no mesmo lugar) e depois " KCAL" fixo.
    Devolve as posições e a imagem do rótulo para pôr no fundo."""
    caixas = {c: fc.getbbox(c) for c in "0123456789"}
    larg = max(b[2] - b[0] for b in caixas.values()) + 1
    topo = min(b[1] for b in caixas.values())
    alt = max(b[3] for b in caixas.values()) - topo
    passo = math.degrees((larg + 1) / CURVO_R)
    inicio = ang_fim + n * passo                 # lê da esquerda para a direita = ângulo diminuindo
    slots = []
    ang = inicio
    for i in range(n):
        meio = ang - passo / 2
        x, y = ponto(meio, CURVO_R)
        arr = []
        for c in "0123456789":
            b = caixas[c]
            im = Image.new("RGBA", (larg + 6, alt + 6), (0, 0, 0, 0))
            ImageDraw.Draw(im).text(((larg + 6 - (b[2] - b[0])) / 2 - b[0], 3 - topo), c, font=fc, fill=AZUL)
            rot = im.rotate(-(meio - 180), resample=Image.BICUBIC, expand=True)
            arr.append(salvar(rot, f"curvo/{i}_{c}.png"))
        slots.append({"x": round(x - rot.width / 2), "y": round(y - rot.height / 2), "arr": arr})
        ang -= passo
    return slots, ang


def letras_curvas(im, texto, fc, ang, cor):
    for ch in texto:
        larg = fc.getlength(ch)
        meio = ang - math.degrees((larg / 2) / CURVO_R)
        if ch != " ":
            c = texto_img(ch, fc, cor, pad=3)
            rot = c.rotate(-(meio - 180), resample=Image.BICUBIC, expand=True)
            x, y = ponto(meio, CURVO_R)
            im.alpha_composite(rot, (round(x - rot.width / 2), round(y - rot.height / 2)))
        ang -= math.degrees((larg + 1.5) / CURVO_R)


# ---------------------------------------------------------------- tudo
def main():
    os.makedirs(IMG, exist_ok=True)
    L = {"W": W, "H": H, "CX": CX, "CY": CY, "R_ARCO": R_ARCO,
         "AZUL": int(AZUL[1:], 16), "AZUL_ESCURO": int(AZUL_ESCURO[1:], 16)}

    bg = fundo(BRANCO, True)
    fc = fonte(FONTE, 18, 700)
    slots, ang = curvo(" KCAL", fc, 205.0)
    letras_curvas(bg, " KCAL", fc, ang, AZUL)
    L["calorias"] = slots
    anel = aneis(36)
    bg.alpha_composite(anel, (40 - anel.width // 2, 404 - anel.height // 2))
    L["fundo"] = salvar(bg.convert("RGB"), "fundo.png")
    L["fundo_aod"] = salvar(fundo(CINZA_AOD, False).convert("RGB"), "fundo_aod.png")

    # Ponteiros
    hora, (hx, hy) = ponteiro_vazado(80, 13, 22, BRANCO)
    minuto, (mx, my) = ponteiro_vazado(128, 13, 22, BRANCO)
    seg, (sx, sy) = ponteiro_segundos(140, 26, AZUL)
    hora_a, _ = ponteiro_vazado(80, 13, 22, CINZA_AOD)
    minuto_a, _ = ponteiro_vazado(128, 13, 22, CINZA_AOD)
    cent = centro(AZUL, 7)
    cent_a = centro(CINZA_AOD, 7)
    L["ponteiros"] = {
        "hora": salvar(hora, "ponteiros/hora.png"), "hora_x": hx, "hora_y": hy,
        "minuto": salvar(minuto, "ponteiros/minuto.png"), "minuto_x": mx, "minuto_y": my,
        "segundo": salvar(seg, "ponteiros/segundo.png"), "segundo_x": sx, "segundo_y": sy,
        "hora_aod": salvar(hora_a, "ponteiros/hora_aod.png"), "minuto_aod": salvar(minuto_a, "ponteiros/minuto_aod.png"),
        "centro": salvar(cent, "ponteiros/centro.png"), "centro_aod": salvar(cent_a, "ponteiros/centro_aod.png"),
        "centro_x": CX - 7, "centro_y": CY - 7,
    }

    # Dia da semana (branco) em cima à esquerda; as pílulas de data são texto
    semana = [salvar(texto_img(t, fonte(FONTE, 24, 750), BRANCO), f"semana/{i}.png")
              for i, t in enumerate(["SEG", "TER", "QUA", "QUI", "SEX", "SÁB", "DOM"])]
    L["semana"] = {"x": 40, "y": 24, "arr": semana}
    L["pilulas"] = {"x": 26, "y": 56, "w": 36, "h": 24, "gap": 4}

    # Passos em cima à direita (azul): número + "PASSOS"
    fp = fonte_altura(FONTE, 22, 700)
    passos = conjunto("passos", fp, AZUL)
    L["passos"] = {"x": W - 28 - 150, "y": 26, "w": 150, "arr": passos["arr"]}
    rot = texto_img("PASSOS", fonte(FONTE, 17, 700), AZUL)
    L["passos_rotulo"] = {"src": salvar(rot, "passos/rotulo.png"), "x": W - 28 - rot.width, "y": 26 + passos["h"] + 4}
    bol = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    ImageDraw.Draw(bol).ellipse([0, 0, 15, 15], fill=AZUL)
    L["passos_bolinha"] = {"src": salvar(bol, "passos/bolinha.png"), "x": W - 28 - rot.width - 22, "y": 26 + passos["h"] + 6}

    # Bateria embaixo à direita: arco + "80%"
    fb = fonte_altura(FONTE, 24, 700)
    bat = conjunto("bat", fb, BRANCO, [("pct", "%")])
    L["bateria"] = {"x": 250, "y": 404, "w": 100, "arr": bat["arr"], "pct": bat["pct"]}

    js = ("// Gerado por gerar-imagens.py: não editar à mão.\n"
          "export const L = " + json.dumps(L, ensure_ascii=False, indent=1) + "\n")
    open(os.path.join(AQUI, "watchface/bip6/layout.js"), "w").write(js)
    previa(L)


def previa(L):
    """10:09:35, domingo 28, 6482 passos, 398 kcal, 80% (como no original)."""
    abre = lambda p: Image.open(os.path.join(AQUI, "assets/bip6", p)).convert("RGBA")
    im = abre(L["fundo"])
    d = ImageDraw.Draw(im)

    def numero(cfg, valor, alinha, extras=()):
        gs = [abre(cfg["arr"][int(c)]) for c in valor] + [abre(e) for e in extras]
        tot = sum(g.width for g in gs)
        x = cfg["x"] if alinha == "esq" else cfg["x"] + cfg["w"] - tot if alinha == "dir" else cfg["x"] + (cfg["w"] - tot) // 2
        for g in gs:
            im.alpha_composite(g, (x, cfg["y"]))
            x += g.width

    r = R_ARCO
    d.arc([CX - r, CY - r, CX + r, CY + r], 118 - 90, 168 - 90, fill=AZUL_ESCURO, width=10)
    d.arc([CX - r, CY - r, CX + r, CY + r], 168 - 50 * 0.8 - 90, 168 - 90, fill=AZUL, width=10)

    im.alpha_composite(abre(L["semana"]["arr"][6]), (L["semana"]["x"], L["semana"]["y"]))
    p = L["pilulas"]
    fpil = fonte(FONTE, 15, 700)
    for i, n in enumerate(("27", "28", "29")):
        x = p["x"] + i * (p["w"] + p["gap"])
        d.rounded_rectangle([x, p["y"], x + p["w"], p["y"] + p["h"]], 8, fill=AZUL if i == 1 else AZUL_ESCURO)
        d.text((x + p["w"] / 2, p["y"] + p["h"] / 2), n, font=fpil, fill="#06203f" if i == 1 else AZUL, anchor="mm")
    numero(L["passos"], "6482", "dir")
    for k in ("passos_rotulo", "passos_bolinha"):
        im.alpha_composite(abre(L[k]["src"]), (L[k]["x"], L[k]["y"]))
    numero(L["bateria"], "80", "meio", [L["bateria"]["pct"]])
    for slot, c in zip(L["calorias"][1:], "398"):
        im.alpha_composite(abre(slot["arr"][int(c)]), (slot["x"], slot["y"]))

    pt = L["ponteiros"]
    for nome, ang in (("hora", (10 + 9 / 60) * 30), ("minuto", 9 * 6 + 35 / 10), ("segundo", 35 * 6)):
        g = abre(pt[nome])
        px, py = pt[nome + "_x"], pt[nome + "_y"]
        # gira em volta do pivô: põe o pivô no centro de uma tela maior
        tam = 2 * max(g.width, g.height) + 4
        tela = Image.new("RGBA", (tam, tam), (0, 0, 0, 0))
        tela.alpha_composite(g, (tam // 2 - px, tam // 2 - py))
        tela = tela.rotate(-ang, resample=Image.BICUBIC)
        im.alpha_composite(tela, (CX - tam // 2, CY - tam // 2))
    im.alpha_composite(abre(pt["centro"]), (pt["centro_x"], pt["centro_y"]))

    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, W - 1, H - 1], 86, fill=255)
    out = Image.new("RGBA", (W, H), (30, 30, 30, 255))
    out.paste(im, (0, 0), m)
    out.save(os.path.join(AQUI, "previa-grande.png"))
    salvar(im.resize((266, 307), Image.LANCZOS), "preview.png")


if __name__ == "__main__":
    main()

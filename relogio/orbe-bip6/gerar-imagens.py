#!/usr/bin/env python3
"""Gera as imagens do mostrador Orbe para o Amazfit Bip 6 (tela 390×450).

    python3 gerar-imagens.py

Números da hora (normal e tela sempre ligada), números pequenos dos anéis,
ícones e a prévia. Cores e fonte ficam aqui em cima; depois de trocar, rode
de novo e faça `zeus build`.
"""
import os
from PIL import Image, ImageDraw, ImageFont

AQUI = os.path.dirname(os.path.abspath(__file__))
IMG = os.path.join(AQUI, "assets", "bip6", "images")
FONTES = os.path.expanduser("~/.local/share/fonts")

FONTE_HORA = os.path.join(FONTES, "Comfortaa/Comfortaa[wght].ttf")
PESO_HORA = 700
FONTE_NUM = os.path.join(FONTES, "Rubik/Rubik[wght].ttf")
PESO_NUM = 600
FONTE_ICONE = "/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Regular.ttf"

BRANCO = "#ffffff"
CINZA_AOD = "#7a7a7a"
DESTAQUE = "#fe8019"       # laranja (Gruvbox escuro, par do tema atual do Orbe)
PASSOS = DESTAQUE
BATERIA = "#b8bb26"
CORACAO = "#fb4934"
TRILHO = "#262626"

ALTURA_HORA = 98           # altura dos números grandes (4 células + ":" cabem em 390 px)
ALTURA_NUM = 22


def fonte(caminho, tamanho, peso=None):
    f = ImageFont.truetype(caminho, tamanho)
    if peso:
        try:
            f.set_variation_by_axes([peso])
        except OSError:
            pass                       # fonte sem eixo de peso
    return f


def tamanho_para_altura(caminho, peso, altura):
    """Tamanho da fonte em que o "0" tem a altura pedida."""
    t = altura
    for _ in range(40):
        f = fonte(caminho, t, peso)
        b = f.getbbox("0")
        h = b[3] - b[1]
        if abs(h - altura) <= 1:
            break
        t = max(4, round(t * altura / h))
    return f


def digitos(pasta, f, cor, extra=None):
    """0–9 em células de largura igual (a hora não "pula" quando muda)."""
    os.makedirs(pasta, exist_ok=True)
    caixas = {c: f.getbbox(c) for c in "0123456789"}
    larg = max(b[2] - b[0] for b in caixas.values()) + 4
    topo = min(b[1] for b in caixas.values())
    base = max(b[3] for b in caixas.values())
    alt = base - topo + 4
    for c, b in caixas.items():
        im = Image.new("RGBA", (larg, alt), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        x = (larg - (b[2] - b[0])) / 2 - b[0]
        d.text((x, 2 - topo), c, font=f, fill=cor)
        im.save(os.path.join(pasta, f"{c}.png"))
    for nome, (texto, cor_extra) in (extra or {}).items():
        b = f.getbbox(texto)
        im = Image.new("RGBA", (b[2] - b[0] + 8, alt), (0, 0, 0, 0))
        ImageDraw.Draw(im).text((4 - b[0], 2 - topo), texto, font=f, fill=cor_extra)
        im.save(os.path.join(pasta, f"{nome}.png"))
    return larg, alt


def icone(nome, glifo, cor, tam=36):
    f = ImageFont.truetype(FONTE_ICONE, tam)
    b = f.getbbox(glifo)
    im = Image.new("RGBA", (b[2] - b[0] + 2, b[3] - b[1] + 2), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((1 - b[0], 1 - b[1]), glifo, font=f, fill=cor)
    im.save(os.path.join(IMG, "icones", nome + ".png"))
    return im.size


def previa(cel):
    """Mostrador montado com as próprias imagens (10:08, 6 482 passos, 76%, 72 bpm),
    no tamanho de prévia do Bip 6 (266×307)."""
    abre = lambda p: Image.open(os.path.join(IMG, p)).convert("RGBA")
    im = Image.new("RGBA", (390, 450), "#000000")
    d = ImageDraw.Draw(im)
    fd = fonte(FONTE_NUM, 28, 500)
    d.text((195, 66), "TER  14  OUT", font=fd, fill="#a8a8a8", anchor="mm")
    x0 = (390 - (4 * cel + 32)) // 2
    x = x0
    for c in "10:08":
        g = abre("hora/dois_pontos.png" if c == ":" else f"hora/{c}.png")
        im.alpha_composite(g, (x, 104))
        x += g.width
    for cx, cor, ic, nivel, valor in ((75, PASSOS, "passos", 0.81, "6482"), (195, BATERIA, "bateria", 0.76, "76"),
                                      (315, CORACAO, "coracao", 0.23, "72")):
        caixa = (cx - 44, 318 - 44, cx + 44, 318 + 44)
        # Zepp: 0° = 12 h; Pillow: 0° = 3 h
        d.arc(caixa, -140 - 90, 140 - 90, fill=TRILHO, width=9)
        d.arc(caixa, -140 - 90, -140 - 90 + 280 * nivel, fill=cor, width=9)
        g = abre(f"icones/{ic}.png")
        im.alpha_composite(g, (cx - g.width // 2, 318 - g.height // 2))
        gs = [abre(f"num/{c}.png") for c in valor]
        x = cx - sum(g.width for g in gs) // 2
        for g in gs:
            im.alpha_composite(g, (x, 318 + 44 + 14))
            x += g.width
    im.save(os.path.join(AQUI, "previa-grande.png"))
    im.resize((266, 307), Image.LANCZOS).save(os.path.join(IMG, "preview.png"))


def main():
    os.makedirs(os.path.join(IMG, "icones"), exist_ok=True)
    fh = tamanho_para_altura(FONTE_HORA, PESO_HORA, ALTURA_HORA)
    lh, ah = digitos(os.path.join(IMG, "hora"), fh, BRANCO, {"dois_pontos": (":", DESTAQUE)})
    digitos(os.path.join(IMG, "hora_aod"), fh, CINZA_AOD, {"dois_pontos": (":", CINZA_AOD)})
    fn = tamanho_para_altura(FONTE_NUM, PESO_NUM, ALTURA_NUM)
    ln, an = digitos(os.path.join(IMG, "num"), fn, BRANCO, {"traco": ("-", BRANCO)})
    icone("passos", "\U000f0583", PASSOS)     # nf-md-shoe_print
    icone("bateria", "\U000f0079", BATERIA)   # nf-md-battery
    icone("coracao", "\U000f02d1", CORACAO)   # nf-md-heart
    previa(lh)
    print(f"hora: célula {lh}×{ah}  números: {ln}×{an}")


if __name__ == "__main__":
    main()

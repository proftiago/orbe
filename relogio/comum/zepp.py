"""Funções comuns dos geradores de mostradores do Bip 6 (Trilha, Clássico, Ultra).

Cada gerar-imagens.py faz `sys.path.insert(0, "../comum")` e `import zepp`.
"""
import math
import os
from PIL import Image, ImageDraw, ImageFont

FONTES = os.path.expanduser("~/.local/share/fonts")
INTER = os.path.join(FONTES, "orbe-clock/Inter[opsz,wght].ttf")
FONTE_ICONE = "/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Regular.ttf"
W, H, CANTO = 390, 450, 86          # tela do Bip 6
S = 4                               # superamostragem


class Saida:
    """Pasta de imagens do projeto (assets/bip6/images)."""

    def __init__(self, aqui):
        self.aqui = aqui
        self.img = os.path.join(aqui, "assets", "bip6", "images")
        os.makedirs(self.img, exist_ok=True)

    def salvar(self, im, rel):
        p = os.path.join(self.img, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        im.save(p)
        return "images/" + rel

    def abrir(self, rel):
        return Image.open(os.path.join(self.aqui, "assets/bip6", rel)).convert("RGBA")


def fonte(caminho, tam, peso=None):
    f = ImageFont.truetype(caminho, tam)
    if peso:
        eixos = f.get_variation_axes()
        f.set_variation_by_axes([min(32, max(14, tam)), peso] if len(eixos) == 2 else [peso])
    return f


def fonte_altura(caminho, altura, peso=None, ref="0"):
    """Fonte em que `ref` tem a altura pedida em pixels."""
    t = altura
    for _ in range(30):
        f = fonte(caminho, t, peso)
        b = f.getbbox(ref)
        h = b[3] - b[1]
        if h == altura:
            break
        t = max(4, round(t * altura / h))
    return f


def ponto(ang, r, c):
    """Ângulo em graus no sentido horário a partir das 12 h."""
    a = math.radians(ang)
    return c[0] + r * math.sin(a), c[1] - r * math.cos(a)


def texto_img(texto, f, cor, alt=None, topo=None, pad=2):
    b = f.getbbox(texto)
    if topo is None:
        topo, alt = b[1], b[3] - b[1]
    im = Image.new("RGBA", (b[2] - b[0] + 2 * pad, alt + 2 * pad), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((pad - b[0], pad - topo), texto, font=f, fill=cor)
    return im


def conjunto(saida, pasta, f, cor, extras=(), esticar=1.0, folga=2):
    """0–9 em células de largura igual (+ extras do mesmo tamanho de linha)."""
    caixas = {c: f.getbbox(c) for c in "0123456789"}
    larg = max(b[2] - b[0] for b in caixas.values()) + folga
    topo = min(b[1] for b in caixas.values())
    alt = max(b[3] for b in caixas.values()) - topo + 4
    arr = []
    for c, b in caixas.items():
        im = Image.new("RGBA", (larg, alt), (0, 0, 0, 0))
        ImageDraw.Draw(im).text(((larg - (b[2] - b[0])) / 2 - b[0], 2 - topo), c, font=f, fill=cor)
        if esticar != 1.0:
            im = im.resize((larg, round(alt * esticar)), Image.LANCZOS)
        arr.append(saida.salvar(im, f"{pasta}/{c}.png"))
    out = {"arr": arr, "w": larg, "h": round(alt * esticar)}
    for item in extras:
        nome, texto = item[0], item[1]
        fx = item[2] if len(item) > 2 and item[2] else f
        cx = item[3] if len(item) > 3 and item[3] else cor
        out[nome] = saida.salvar(texto_img(texto, fx, cx, alt - 4, topo), f"{pasta}/{nome}.png")
    return out


def icone_img(glifo, cor, tam):
    f = ImageFont.truetype(FONTE_ICONE, tam)
    b = f.getbbox(glifo)
    im = Image.new("RGBA", (b[2] - b[0] + 2, b[3] - b[1] + 2), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((1 - b[0], 1 - b[1]), glifo, font=f, fill=cor)
    return im


def letras_curvas(im, texto, f, ang, r, c, cor):
    """Texto em curva na parte de baixo de um círculo (topo das letras para o
    centro, lendo da esquerda para a direita). Devolve o ângulo onde terminou."""
    for ch in texto:
        larg = f.getlength(ch)
        meio = ang - math.degrees((larg / 2) / r)
        if ch != " ":
            t = texto_img(ch, f, cor, pad=3)
            rot = t.rotate(-(meio - 180), resample=Image.BICUBIC, expand=True)
            x, y = ponto(meio, r, c)
            im.alpha_composite(rot, (round(x - rot.width / 2), round(y - rot.height / 2)))
        ang -= math.degrees((larg + 1.5) / r)
    return ang


def digitos_curvos(saida, pasta, f, cor, ang0, r, c, n):
    """n posições em curva a partir de ang0; cada uma com os 10 dígitos já girados."""
    caixas = {d: f.getbbox(d) for d in "0123456789"}
    larg = max(b[2] - b[0] for b in caixas.values()) + 1
    topo = min(b[1] for b in caixas.values())
    alt = max(b[3] for b in caixas.values()) - topo
    passo = math.degrees((larg + 1) / r)
    slots, ang = [], ang0
    for i in range(n):
        meio = ang - passo / 2
        x, y = ponto(meio, r, c)
        arr = []
        for d in "0123456789":
            b = caixas[d]
            im = Image.new("RGBA", (larg + 6, alt + 6), (0, 0, 0, 0))
            ImageDraw.Draw(im).text(((larg + 6 - (b[2] - b[0])) / 2 - b[0], 3 - topo), d, font=f, fill=cor)
            rot = im.rotate(-(meio - 180), resample=Image.BICUBIC, expand=True)
            arr.append(saida.salvar(rot, f"{pasta}/{i}_{d}.png"))
        slots.append({"x": round(x - rot.width / 2), "y": round(y - rot.height / 2), "arr": arr})
        ang -= passo
    return slots, ang, passo


def cantos(im):
    """Prévia com os cantos arredondados da tela."""
    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, W - 1, H - 1], CANTO, fill=255)
    out = Image.new("RGBA", (W, H), (30, 30, 30, 255))
    out.paste(im, (0, 0), m)
    return out


def girar_ponteiro(im, img, piv, ang, c):
    """Cola um ponteiro (em pé, pivô `piv`) girado `ang` graus em volta de `c`."""
    tam = 2 * max(img.width, img.height) + 4
    tela = Image.new("RGBA", (tam, tam), (0, 0, 0, 0))
    tela.alpha_composite(img, (tam // 2 - piv[0], tam // 2 - piv[1]))
    tela = tela.rotate(-ang, resample=Image.BICUBIC)
    im.alpha_composite(tela, (round(c[0] - tam / 2), round(c[1] - tam / 2)))


# ------------------------------------------------------------ toque e edição
def invisivel(saida, nome, w, h):
    """Imagem totalmente transparente para áreas de toque (IMG_CLICK e o botão de
    cor mostram a imagem o tempo todo, então ela não pode ter nada visível)."""
    return saida.salvar(Image.new("RGBA", (w, h), (0, 0, 0, 0)), f"toque/{nome}.png")


def zona_toque(saida, nome, w, h, redondo=False):
    return invisivel(saida, nome, w, h)


def hexint(c):
    return int(c.lstrip("#"), 16)

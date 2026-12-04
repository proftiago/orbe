#!/usr/bin/env python3
"""Ícones dos apps do Orbe no estilo novo (2026-11-21): quadrado arredondado com
degradê vivo + símbolo branco simples (mesmo estilo dos ícones do Caderno e do Conversas).

  python3 gerar.py            -> gera os SVGs aqui (~/.local/share/orbe/icones)
  python3 gerar.py --instalar -> também copia para o tema hicolor, refaz os PNGs,
                                 o cache de ícones e os ícones uniformes da dock

O apply-theme usa os SVGs desta pasta quando existem (não volta para os antigos).
"""
import json, os, subprocess, sys

AQUI = os.path.dirname(os.path.abspath(__file__))
HOME = os.path.expanduser("~")
HICOLOR = os.path.join(HOME, ".local/share/icons/hicolor")

W = 'fill="none" stroke="#fff" stroke-linecap="round" stroke-linejoin="round"'


def base(c1, c2, corpo):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{c1}"/><stop offset="1" stop-color="{c2}"/></linearGradient>
    <linearGradient id="hl" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".28"/><stop offset=".5" stop-color="#fff" stop-opacity="0"/></linearGradient>
  </defs>
  <rect x="32" y="32" width="448" height="448" rx="112" fill="url(#g)"/>
  <rect x="32" y="32" width="448" height="448" rx="112" fill="url(#hl)"/>
{corpo}
</svg>
'''


ENG = "".join(f'<rect x="-24" y="-150" width="48" height="64" rx="12" transform="rotate({i * 45})"/>' for i in range(8))

ICONES = {
    # Fast Fluent
    "fastfluent-gestao": ("#4C6FFF", "#1E2A78", f'''  <path d="M150 360 V290 M222 360 V240 M294 360 V200 M366 360 V150" {W} stroke-width="44"/>
  <path d="M140 228 L222 176 L290 196 L376 120" {W} stroke-width="20" opacity=".55"/>'''),
    "fastfluent-portal": ("#A78BFA", "#5B21B6", f'''  <path d="M256 170 C 214 140, 160 136, 122 150 V 362 C 160 348, 214 352, 256 382 C 298 352, 352 348, 390 362 V 150 C 352 136, 298 140, 256 170 Z" {W} stroke-width="30"/>
  <path d="M256 172 V 380" {W} stroke-width="26"/>'''),
    # Sistema
    "orbe-files": ("#5AB2FF", "#1C64E0", '''  <path d="M120 176 a28 28 0 0 1 28 -28 h74 l34 34 h108 a28 28 0 0 1 28 28 v126 a28 28 0 0 1 -28 28 h-216 a28 28 0 0 1 -28 -28z" fill="#fff"/>
  <rect x="120" y="214" width="272" height="16" fill="#1C64E0" opacity=".18"/>'''),
    "orbe-settings": ("#9AA0AE", "#4A4F5C", f'''  <g transform="translate(256 256)" fill="#fff">{ENG}<circle r="104"/></g>
  <circle cx="256" cy="256" r="46" fill="#5C6170"/>'''),
    "orbe-keybinds": ("#7C8BA3", "#334155", '''  <rect x="104" y="160" width="304" height="192" rx="34" fill="#fff"/>
  <g fill="#334155"><rect x="142" y="198" width="38" height="34" rx="9"/><rect x="198" y="198" width="38" height="34" rx="9"/><rect x="254" y="198" width="38" height="34" rx="9"/><rect x="310" y="198" width="60" height="34" rx="9"/>
  <rect x="142" y="250" width="60" height="34" rx="9"/><rect x="220" y="250" width="38" height="34" rx="9"/><rect x="276" y="250" width="38" height="34" rx="9"/><rect x="332" y="250" width="38" height="34" rx="9"/>
  <rect x="186" y="302" width="140" height="22" rx="9"/></g>'''),
    "orbe-calc": ("#FFB547", "#F0700F", '''  <rect x="150" y="112" width="212" height="288" rx="40" fill="#fff"/>
  <rect x="180" y="142" width="152" height="62" rx="16" fill="#F0700F" opacity=".25"/>
  <g fill="#F0700F"><circle cx="200" cy="250" r="17"/><circle cx="256" cy="250" r="17"/><circle cx="312" cy="250" r="17"/>
  <circle cx="200" cy="304" r="17"/><circle cx="256" cy="304" r="17"/><circle cx="312" cy="304" r="17"/>
  <circle cx="200" cy="358" r="17"/><circle cx="256" cy="358" r="17"/><rect x="295" y="341" width="34" height="34" rx="17"/></g>'''),
    "orbe-monitor": ("#9BE15D", "#2E8B0F", f'''  <path d="M96 268 H178 L212 182 L262 344 L300 228 L326 268 H416" {W} stroke-width="38"/>'''),
    "orbe-mixer": ("#34E3C9", "#0F766E", f'''  <path d="M176 140 V372 M256 140 V372 M336 140 V372" {W} stroke-width="22" opacity=".55"/>
  <g fill="#fff"><rect x="146" y="286" width="60" height="40" rx="20"/><rect x="226" y="176" width="60" height="40" rx="20"/><rect x="306" y="238" width="60" height="40" rx="20"/></g>'''),
    "orbe-scan": ("#3FDDF5", "#0E7490", f'''  <path d="M140 200 V160 a20 20 0 0 1 20 -20 H200 M312 140 H352 a20 20 0 0 1 20 20 V200 M372 312 V352 a20 20 0 0 1 -20 20 H312 M200 372 H160 a20 20 0 0 1 -20 -20 V312" {W} stroke-width="32"/>
  <path d="M160 256 H352" {W} stroke-width="28"/>'''),
    "orbe-store": ("#7C83FF", "#3730A3", f'''  <path d="M150 200 H362 L346 382 a20 20 0 0 1 -20 18 H186 a20 20 0 0 1 -20 -18 Z" fill="#fff"/>
  <path d="M206 214 V180 a50 50 0 0 1 100 0 V214" {W} stroke-width="28"/>'''),
    # Mídia
    "orbe-music": ("#FF5C7A", "#C2184B", '''  <path d="M224 140 L352 112 V318" fill="none" stroke="#fff" stroke-width="30" stroke-linejoin="round"/>
  <path d="M224 140 V346" fill="none" stroke="#fff" stroke-width="30"/>
  <ellipse cx="188" cy="352" rx="52" ry="42" fill="#fff"/><ellipse cx="316" cy="324" rx="52" ry="42" fill="#fff"/>'''),
    "orbe-photos": ("#FFC46B", "#FF5A5F", '''  <circle cx="330" cy="184" r="38" fill="#fff"/>
  <path d="M104 368 L204 236 L270 318 L316 262 L408 368 Z" fill="#fff"/>'''),
    "orbe-games": ("#FF6FB0", "#B5179E", f'''  <path d="M168 196 H344 a72 72 0 0 1 70 88 l-14 58 a40 40 0 0 1 -68 16 l-30 -36 H210 l-30 36 a40 40 0 0 1 -68 -16 l-14 -58 a72 72 0 0 1 70 -88z" fill="#fff"/>
  <path d="M190 252 V308 M162 280 H218" stroke="#B5179E" stroke-width="20" stroke-linecap="round"/>
  <circle cx="326" cy="262" r="15" fill="#B5179E"/><circle cx="356" cy="298" r="15" fill="#B5179E"/>'''),
    "orbe-reader": ("#FBBF24", "#B45309", f'''  <path d="M164 116 H302 L360 174 V376 a20 20 0 0 1 -20 20 H164 a20 20 0 0 1 -20 -20 V136 a20 20 0 0 1 20 -20z" fill="#fff"/>
  <path d="M302 116 V174 H360" fill="#fff" stroke="#B45309" stroke-opacity=".35" stroke-width="10" stroke-linejoin="round"/>
  <path d="M190 232 H314 M190 278 H314 M190 324 H270" stroke="#B45309" stroke-width="20" stroke-linecap="round"/>'''),
    "orbe-correio": ("#7AA2FF", "#4338CA", '''  <rect x="108" y="150" width="296" height="212" rx="36" fill="#fff"/>
  <path d="M130 178 L256 270 L382 178" fill="none" stroke="#4338CA" stroke-width="24" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="380" cy="160" r="40" fill="#FF5C7A" stroke="#4F46E5" stroke-width="0"/>'''),
    "orbe-navegador": ("#5EE7DF", "#2563EB", '''  <circle cx="256" cy="256" r="140" fill="none" stroke="#fff" stroke-width="26"/>
  <path d="M256 116 C 206 170, 206 342, 256 396 M256 116 C 306 170, 306 342, 256 396 M124 210 H388 M124 302 H388" fill="none" stroke="#fff" stroke-width="18" stroke-linecap="round" opacity=".85"/>'''),
    # Escritório
    "orbe-texto": ("#60A5FA", "#1D4ED8", '''  <rect x="140" y="112" width="232" height="288" rx="30" fill="#fff"/>
  <path d="M182 176 H330 M182 226 H330 M182 276 H330 M182 326 H272" stroke="#1D4ED8" stroke-width="22" stroke-linecap="round"/>'''),
    "orbe-slides": ("#FF9F43", "#E2541B", f'''  <rect x="112" y="136" width="288" height="196" rx="26" fill="#fff"/>
  <path d="M256 332 V384 M206 392 H306" {W} stroke-width="26"/>
  <path d="M168 288 L218 236 L256 266 L320 196" fill="none" stroke="#E2541B" stroke-width="22" stroke-linecap="round" stroke-linejoin="round"/>'''),
    "orbe-planilhas": ("#4ADE80", "#15803D", '''  <rect x="124" y="124" width="264" height="264" rx="30" fill="#fff"/>
  <path d="M124 200 H388 M124 264 H388 M124 328 H388 M212 124 V388 M300 124 V388" stroke="#15803D" stroke-width="14" opacity=".7"/>
  <rect x="124" y="124" width="264" height="76" rx="30" fill="#15803D" opacity=".85"/>'''),
}
# Caderno e Conversas: desenhados à mão antes (ficam como estão nesta pasta)
EXTRAS = {"orbe-caderno-app": "orbe-caderno-app.svg", "orbe-caderno": "orbe-caderno-app.svg", "orbe-conversas": "orbe-conversas.svg"}


def main():
    for nome, (c1, c2, corpo) in ICONES.items():
        open(os.path.join(AQUI, nome + ".svg"), "w").write(base(c1, c2, corpo))
    print(len(ICONES), "SVGs gerados em", AQUI)
    if "--instalar" not in sys.argv:
        return
    sc = os.path.join(HICOLOR, "scalable/apps")
    todos = {n: n + ".svg" for n in ICONES} | EXTRAS
    for nome, arq in todos.items():
        src = os.path.join(AQUI, arq)
        subprocess.run(["cp", src, os.path.join(sc, nome + ".svg")], check=True)
        for tam in (256, 512):  # PNGs antigos com o mesmo nome têm prioridade: refaz
            png = os.path.join(HICOLOR, f"{tam}x{tam}/apps/{nome}.png")
            if os.path.exists(png):
                subprocess.run(["magick", "-background", "none", "-density", "384", src, "-resize", f"{tam}x{tam}", png], check=True)
    subprocess.run(["gtk-update-icon-cache", "-f", "-t", HICOLOR], capture_output=True)
    # dock: ícones uniformes (cache por tema) — apaga os destes apps e refaz
    cache = os.path.join(HOME, ".cache/orbe/uniform-icons")
    for d in os.listdir(cache) if os.path.isdir(cache) else []:
        for nome in todos:
            p = os.path.join(cache, d, nome + ".png")
            if os.path.exists(p):
                os.remove(p)
    subprocess.run(["python3", "-I", os.path.join(HOME, ".config/hypr/scripts/orbe-uniform-icons")], capture_output=True)
    cur = os.path.join(cache, "current.json")
    if os.path.exists(cur):
        json.dump(json.load(open(cur)), open(cur, "w"))  # o shell recarrega quando o arquivo muda
    print("instalado:", len(todos), "ícones")


main()

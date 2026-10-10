"""Conversão entre .docx (Word) e o HTML do editor do Orbe Texto.

    docx_to_html(caminho) -> (html, ajustes)
    html_to_docx(html, ajustes, caminho)

O HTML do editor usa um conjunto pequeno de elementos:
  blocos   p (classes: title, subtitle, nospace), h1–h3, blockquote, ul/ol > li,
           table > tr > td, div.page-break, img (dentro de p)
  texto    b/strong, i/em, u, s/strike, sup, sub, a[href] e span[style] com
           font-family, font-size (pt), color, background-color
  bloco    style: text-align, margin-left (cm), text-indent (cm), line-height,
           margin-top/margin-bottom (pt)
Ajustes da página: {"size": "A4"|"Letter"|"Legal", "orientation": "portrait"|"landscape",
  "margins": {"top","bottom","left","right"} em cm, "header": str, "footer": str,
  "pageNumbers": "none"|"footer-center"|"footer-right"|"header-right"}
"""
import base64
import copy
import html as htmlmod
import io
import re
from html.parser import HTMLParser

from docx import Document
from docx.enum.section import WD_ORIENT
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK, WD_COLOR_INDEX
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Emu, Pt, RGBColor

SIZES = {"A4": (21.0, 29.7), "Letter": (21.59, 27.94), "Legal": (21.59, 35.56)}
DEFAULT_SETTINGS = {
    "size": "A4", "orientation": "portrait",
    "margins": {"top": 2.5, "bottom": 2.5, "left": 3.0, "right": 2.0},
    "header": "", "footer": "", "pageNumbers": "none",
}
DEFAULT_FONT = "Calibri"
DEFAULT_SIZE = 12

ALIGN_TO_CSS = {WD_ALIGN_PARAGRAPH.CENTER: "center", WD_ALIGN_PARAGRAPH.RIGHT: "right",
                WD_ALIGN_PARAGRAPH.JUSTIFY: "justify", WD_ALIGN_PARAGRAPH.LEFT: "left"}
CSS_TO_ALIGN = {"center": WD_ALIGN_PARAGRAPH.CENTER, "right": WD_ALIGN_PARAGRAPH.RIGHT,
                "justify": WD_ALIGN_PARAGRAPH.JUSTIFY, "left": WD_ALIGN_PARAGRAPH.LEFT,
                "start": WD_ALIGN_PARAGRAPH.LEFT, "end": WD_ALIGN_PARAGRAPH.RIGHT}

# Cores do marca-texto do Word (só existem estas 16)
HIGHLIGHTS = {
    WD_COLOR_INDEX.YELLOW: "#ffff00", WD_COLOR_INDEX.BRIGHT_GREEN: "#00ff00",
    WD_COLOR_INDEX.TURQUOISE: "#00ffff", WD_COLOR_INDEX.PINK: "#ff00ff",
    WD_COLOR_INDEX.BLUE: "#0000ff", WD_COLOR_INDEX.RED: "#ff0000",
    WD_COLOR_INDEX.DARK_BLUE: "#000080", WD_COLOR_INDEX.TEAL: "#008080",
    WD_COLOR_INDEX.GREEN: "#008000", WD_COLOR_INDEX.VIOLET: "#800080",
    WD_COLOR_INDEX.DARK_RED: "#800000", WD_COLOR_INDEX.DARK_YELLOW: "#808000",
    WD_COLOR_INDEX.GRAY_50: "#808080", WD_COLOR_INDEX.GRAY_25: "#c0c0c0",
    WD_COLOR_INDEX.BLACK: "#000000", WD_COLOR_INDEX.WHITE: "#ffffff",
}


# ======================================================================
#  .docx -> HTML
# ======================================================================

def _esc(s):
    return htmlmod.escape(s, quote=False)


def _run_html(run, part):
    """Um trecho (run) do Word em HTML, com imagens e quebras."""
    out = []
    el = run._r
    for child in el.iterchildren():
        tag = child.tag
        if tag == qn("w:t"):
            out.append(_esc(child.text or ""))
        elif tag == qn("w:tab"):
            out.append("&emsp;")
        elif tag == qn("w:br"):
            out.append('<span class="__pagebreak"></span>' if child.get(qn("w:type")) == "page" else "<br>")
        elif tag == qn("w:drawing"):
            out.append(_drawing_html(child, part))
    text = "".join(out)
    if not text:
        return ""
    if "<img" in text or "__pagebreak" in text:
        return text

    f = run.font
    style = []
    if f.name:
        style.append(f"font-family: '{f.name}'")
    if f.size:
        style.append(f"font-size: {round(f.size.pt, 1):g}pt")
    if f.color is not None and f.color.type is not None and f.color.rgb is not None:
        style.append(f"color: #{f.color.rgb}")
    if f.highlight_color in HIGHLIGHTS:
        style.append(f"background-color: {HIGHLIGHTS[f.highlight_color]}")
    else:
        shd = el.find(qn("w:rPr") + "/" + qn("w:shd")) if el.find(qn("w:rPr")) is not None else None
        fill = shd.get(qn("w:fill")) if shd is not None else None
        if fill and fill not in ("auto", "FFFFFF"):
            style.append(f"background-color: #{fill.lower()}")
    if style:
        text = f'<span style="{"; ".join(style)}">{text}</span>'
    if f.bold:
        text = f"<b>{text}</b>"
    if f.italic:
        text = f"<i>{text}</i>"
    if f.underline:
        text = f"<u>{text}</u>"
    if f.strike or f.double_strike:
        text = f"<s>{text}</s>"
    if f.superscript:
        text = f"<sup>{text}</sup>"
    if f.subscript:
        text = f"<sub>{text}</sub>"
    return text


def _drawing_html(drawing, part):
    blip = drawing.find(".//" + qn("a:blip"))
    if blip is None:
        return ""
    rid = blip.get(qn("r:embed"))
    try:
        img = part.related_parts[rid]
    except KeyError:
        return ""
    mime = img.content_type or "image/png"
    data = base64.b64encode(img.blob).decode()
    ext = drawing.find(".//" + qn("wp:extent"))
    w = ""
    if ext is not None:
        px = int(ext.get("cx", "0")) / 9525
        if px > 0:
            w = f' style="width: {round(px)}px"'
    return f'<img src="data:{mime};base64,{data}"{w}>'


def _para_inner(p, part):
    parts = []
    for child in p._p.iterchildren():
        if child.tag == qn("w:r"):
            from docx.text.run import Run
            parts.append(_run_html(Run(child, p), part))
        elif child.tag == qn("w:hyperlink"):
            from docx.text.run import Run
            rid = child.get(qn("r:id"))
            href = ""
            if rid and rid in part.rels:
                href = part.rels[rid].target_ref
            inner = "".join(_run_html(Run(r, p), part) for r in child.findall(qn("w:r")))
            parts.append(f'<a href="{htmlmod.escape(href)}">{inner}</a>' if href else inner)
    return "".join(parts)


def _para_style_css(p):
    pf = p.paragraph_format
    css = []
    if pf.alignment in ALIGN_TO_CSS and pf.alignment != WD_ALIGN_PARAGRAPH.LEFT:
        css.append(f"text-align: {ALIGN_TO_CSS[pf.alignment]}")
    if pf.left_indent:
        css.append(f"margin-left: {round(pf.left_indent.cm, 2):g}cm")
    if pf.first_line_indent:
        css.append(f"text-indent: {round(pf.first_line_indent.cm, 2):g}cm")
    if pf.line_spacing and isinstance(pf.line_spacing, float):
        css.append(f"line-height: {round(pf.line_spacing, 2):g}")
    if pf.space_before is not None:
        css.append(f"margin-top: {round(pf.space_before.pt):g}pt")
    if pf.space_after is not None:
        css.append(f"margin-bottom: {round(pf.space_after.pt):g}pt")
    pPr = p._p.pPr
    if pPr is not None:
        shd = pPr.find(qn("w:shd"))
        fill = shd.get(qn("w:fill")) if shd is not None else None
        if fill and fill not in ("auto", "FFFFFF"):
            css.append(f"background-color: #{fill.lower()}")
        bdr = pPr.find(qn("w:pBdr"))
        if bdr is not None:
            sides = [c.tag.split("}")[1] for c in bdr if c.get(qn("w:val")) not in (None, "nil", "none")]
            if len(sides) >= 4:
                css.append("border: 1px solid #000; padding: 4pt 6pt")
            else:
                css += [f"border-{k}: 1px solid #000" for k in sides if k in ("top", "bottom")]
    return ' style="' + "; ".join(css) + '"' if css else ""


def _is_answer_line(p):
    """Linha de resposta do Orbe: parágrafo vazio só com borda inferior e altura fixa."""
    if p.text.strip():
        return False
    pPr = p._p.pPr
    bdr = pPr.find(qn("w:pBdr")) if pPr is not None else None
    if bdr is None or [c.tag.split("}")[1] for c in bdr] != ["bottom"]:
        return False
    ls = p.paragraph_format.line_spacing
    return ls is not None and not isinstance(ls, float) and abs(ls.pt - 26) < 1


def _list_info(p, doc):
    """(tipo 'ul'|'ol', nível) se o parágrafo é item de lista."""
    pPr = p._p.pPr
    numPr = pPr.numPr if pPr is not None else None
    style = (p.style.name or "") if p.style is not None else ""
    if numPr is None or numPr.numId is None:
        # Estilos de lista sem numeração direta
        if style.startswith("List Bullet"):
            lvl = int(style[-1]) - 1 if style[-1].isdigit() else 0
            return "ul", lvl, None
        if style.startswith("List Number"):
            lvl = int(style[-1]) - 1 if style[-1].isdigit() else 0
            return "ol", lvl, None
        return None
    num_id = numPr.numId.val
    if num_id == 0:
        return None
    lvl = numPr.ilvl.val if numPr.ilvl is not None else 0
    kind = "ol"
    try:
        numbering = doc.part.numbering_part.element
        num = numbering.num_having_numId(num_id)
        abs_id = num.abstractNumId.val
        for an in numbering.findall(qn("w:abstractNum")):
            if an.get(qn("w:abstractNumId")) == str(abs_id):
                for lv in an.findall(qn("w:lvl")):
                    if lv.get(qn("w:ilvl")) == str(lvl):
                        fmt = lv.find(qn("w:numFmt"))
                        if fmt is not None and fmt.get(qn("w:val")) == "bullet":
                            kind = "ul"
                break
    except Exception:
        pass
    return kind, lvl, num_id


def _block_tag(p):
    name = (p.style.name or "").lower() if p.style is not None else ""
    if name in ("heading 1", "título 1"):
        return "h1", ""
    if name in ("heading 2", "título 2"):
        return "h2", ""
    if name.startswith("heading") or name.startswith("título "):
        return "h3", ""
    if name in ("title", "título"):
        return "p", ' class="title"'
    if name in ("subtitle", "subtítulo"):
        return "p", ' class="subtitle"'
    if name in ("quote", "intense quote", "citação"):
        return "blockquote", ""
    if name in ("no spacing", "sem espaçamento"):
        return "p", ' class="nospace"'
    return "p", ""


def _table_html(tbl, doc, part):
    rows = []
    for tr in tbl.rows:
        cells, seen = [], set()
        for cell in tr.cells:
            key = id(cell._tc)
            if key in seen:
                continue
            seen.add(key)
            span = cell._tc.grid_span or 1
            # vMerge "continue": a célula de cima já ocupa este espaço
            tcPr = cell._tc.tcPr
            vm = tcPr.find(qn("w:vMerge")) if tcPr is not None else None
            if vm is not None and vm.get(qn("w:val")) in (None, "continue"):
                continue
            inner = _blocks_html(cell._tc, doc, part) or "<p><br></p>"
            attrs = f' colspan="{span}"' if span > 1 else ""
            shd = tcPr.find(qn("w:shd")) if tcPr is not None else None
            fill = shd.get(qn("w:fill")) if shd is not None else None
            if fill and fill not in ("auto", "FFFFFF"):
                attrs += f' style="background-color: #{fill.lower()}"'
            cells.append(f"<td{attrs}>{inner}</td>")
        rows.append("<tr>" + "".join(cells) + "</tr>")
    cls = "grid"
    try:
        style = (tbl.style.name or "") if tbl.style is not None else ""
        tblPr = tbl._tbl.tblPr
        borders = tblPr.find(qn("w:tblBorders")) if tblPr is not None else None
        if style in ("Normal Table", "Table Normal", "") and borders is None:
            cls = "nogrid"
    except Exception:
        pass
    return f'<table class="{cls}"><tbody>' + "".join(rows) + "</tbody></table>"


def _blocks_html(container, doc, part):
    from docx.table import Table
    from docx.text.paragraph import Paragraph
    out = []
    stack = []          # listas abertas: [(tipo, nível)]

    def close_lists(to=0):
        while len(stack) > to:
            out.append(f"</li></{stack.pop()[0]}>")

    for child in container.iterchildren():
        if child.tag == qn("w:p"):
            p = Paragraph(child, doc._body)
            inner = _para_inner(p, part)
            li = _list_info(p, doc)
            if li:
                kind, lvl, nid = li
                if lvl == 0 and stack and nid is not None and stack[0][1] not in (None, nid):
                    close_lists()                       # outra lista (numeração própria)
                if len(stack) > lvl + 1:
                    close_lists(lvl + 1)
                if len(stack) == lvl + 1 and stack[-1][0] != kind:
                    close_lists(lvl)
                if len(stack) == lvl + 1:
                    out.append("</li><li>" + (inner or "<br>"))
                else:
                    while len(stack) < lvl + 1:
                        out.append(f"<{kind}><li>")
                        stack.append((kind, nid if not stack else None))
                    out.append(inner or "<br>")
                continue
            close_lists()
            pPr = child.pPr
            if pPr is not None and pPr.find(qn("w:pageBreakBefore")) is not None:
                out.append('<div class="page-break" contenteditable="false"></div>')
            # Quebra de página dentro do parágrafo: vira um bloco próprio
            pieces = inner.split('<span class="__pagebreak"></span>')
            if _is_answer_line(p):
                out.append('<p class="line"><br></p>')
                continue
            tag, cls = _block_tag(p)
            css = _para_style_css(p)
            for i, piece in enumerate(pieces):
                if i > 0:
                    out.append('<div class="page-break" contenteditable="false"></div>')
                if piece.strip() or len(pieces) == 1:
                    out.append(f"<{tag}{cls}{css}>{piece or '<br>'}</{tag}>")
        elif child.tag == qn("w:tbl"):
            close_lists()
            out.append(_table_html(Table(child, doc._body), doc, part))
    close_lists()
    return "".join(out)


def _section_settings(doc):
    s = copy.deepcopy(DEFAULT_SETTINGS)
    try:
        sec = doc.sections[0]
        w, h = sec.page_width.cm, sec.page_height.cm
        landscape = sec.orientation == WD_ORIENT.LANDSCAPE or w > h
        short, long_ = min(w, h), max(w, h)
        best = min(SIZES, key=lambda k: abs(SIZES[k][0] - short) + abs(SIZES[k][1] - long_))
        s["size"] = best
        s["orientation"] = "landscape" if landscape else "portrait"
        s["margins"] = {k: round(getattr(sec, f"{k}_margin").cm, 2) for k in ("top", "bottom", "left", "right")}
        def text_of(hf):
            if hf.is_linked_to_previous:
                return ""
            # parágrafos só com o campo de página (PAGE) ficam de fora
            return "\n".join(p.text for p in hf.paragraphs
                             if p.text.strip() and not ("PAGE" in p._p.xml and p.text.strip().isdigit()))
        hdr, ftr = text_of(sec.header), text_of(sec.footer)
        s["header"], s["footer"] = hdr, ftr
        xml = sec.footer._element.xml if not sec.footer.is_linked_to_previous else ""
        hxml = sec.header._element.xml if not sec.header.is_linked_to_previous else ""
        if "PAGE" in xml:
            s["pageNumbers"] = "footer-right" if 'w:val="right"' in xml else "footer-center"
        elif "PAGE" in hxml:
            s["pageNumbers"] = "header-right"
    except Exception:
        pass
    return s


def _default_font(doc):
    try:
        st = doc.styles["Normal"].font
        return st.name or DEFAULT_FONT, (st.size.pt if st.size else 11)
    except Exception:
        return DEFAULT_FONT, 11


def docx_to_html(path):
    doc = Document(path)
    body = _blocks_html(doc.element.body, doc, doc.part)
    settings = _section_settings(doc)
    font, size = _default_font(doc)
    settings["font"], settings["fontSize"] = font, round(size, 1)
    return body or "<p><br></p>", settings


# ======================================================================
#  HTML -> .docx
# ======================================================================

class Node:
    def __init__(self, tag, attrs=None, parent=None):
        self.tag, self.attrs, self.parent, self.children = tag, dict(attrs or {}), parent, []

    def style(self):
        out = {}
        for part in (self.attrs.get("style") or "").split(";"):
            if ":" in part:
                k, v = part.split(":", 1)
                out[k.strip().lower()] = v.strip()
        return out


VOID = {"br", "img", "hr", "meta", "input", "col", "wbr"}


class TreeBuilder(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.root = Node("root")
        self.cur = self.root

    def handle_starttag(self, tag, attrs):
        n = Node(tag, attrs, self.cur)
        self.cur.children.append(n)
        if tag not in VOID:
            self.cur = n

    def handle_startendtag(self, tag, attrs):
        self.cur.children.append(Node(tag, attrs, self.cur))

    def handle_endtag(self, tag):
        n = self.cur
        while n is not None and n.tag != tag:
            n = n.parent
        if n is not None and n.parent is not None:
            self.cur = n.parent

    def handle_data(self, data):
        if data:
            self.cur.children.append(data)


def parse_html(s):
    b = TreeBuilder()
    b.feed(s)
    b.close()
    return b.root


def _color(v):
    v = (v or "").strip().lower()
    if not v or v in ("transparent", "inherit", "initial"):
        return None
    m = re.match(r"#([0-9a-f]{6})", v)
    if m:
        return m.group(1)
    m = re.match(r"#([0-9a-f]{3})$", v)
    if m:
        return "".join(c * 2 for c in m.group(1))
    m = re.match(r"rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)(?:\s*,\s*([\d.]+))?", v)
    if m:
        if m.group(4) is not None and float(m.group(4)) == 0:
            return None
        return "".join(f"{int(m.group(i)):02x}" for i in (1, 2, 3))
    names = {"black": "000000", "white": "ffffff", "red": "ff0000", "blue": "0000ff", "green": "008000",
             "yellow": "ffff00", "gray": "808080", "grey": "808080", "orange": "ffa500"}
    return names.get(v)


def _length_pt(v):
    v = (v or "").strip().lower()
    m = re.match(r"([\d.]+)\s*(pt|px|cm|mm|em|in)?", v)
    if not m:
        return None
    n, u = float(m.group(1)), m.group(2) or "px"
    return {"pt": n, "px": n * 0.75, "cm": n * 28.3465, "mm": n * 2.83465, "in": n * 72, "em": n * 12}[u]


def _nearest_highlight(hexcolor):
    r, g, b = (int(hexcolor[i:i + 2], 16) for i in (0, 2, 4))
    best, dist = None, 1e9
    for idx, hx in HIGHLIGHTS.items():
        R, G, B = (int(hx[i:i + 2], 16) for i in (1, 3, 5))
        d = (r - R) ** 2 + (g - G) ** 2 + (b - B) ** 2
        if d < dist:
            best, dist = idx, d
    return best


def _set_cell_shading(cell, hexcolor):
    tcPr = cell._tc.get_or_add_tcPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), hexcolor.upper())
    tcPr.append(shd)


def _add_hyperlink(paragraph, url, runs_fmt):
    part = paragraph.part
    rid = part.relate_to(url, "http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink",
                         is_external=True)
    link = OxmlElement("w:hyperlink")
    link.set(qn("r:id"), rid)
    paragraph._p.append(link)
    return link


def _field(paragraph, code):
    """Campo do Word (PAGE, NUMPAGES) num parágrafo."""
    run = paragraph.add_run()
    for kind, text in (("begin", None), (None, code), ("separate", None), (None, "1"), ("end", None)):
        if kind:
            fc = OxmlElement("w:fldChar")
            fc.set(qn("w:fldCharType"), kind)
            run._r.append(fc)
        elif text == code:
            it = OxmlElement("w:instrText")
            it.set(qn("xml:space"), "preserve")
            it.text = f" {code} "
            run._r.append(it)
        else:
            t = OxmlElement("w:t")
            t.text = text
            run._r.append(t)
    return run


class Writer:
    def __init__(self, doc):
        self.doc = doc
        self.num_cache = {}

    # --- listas: cada <ol> de primeiro nível recomeça em 1 -------------
    def _new_num(self, style_name):
        numbering = self.doc.part.numbering_part.element
        style = self.doc.styles[style_name]
        numPr = style.element.pPr.numPr if style.element.pPr is not None else None
        if numPr is None:
            return None
        base = numbering.num_having_numId(numPr.numId.val)
        abs_id = base.abstractNumId.val
        num = numbering.add_num(abs_id)
        ov = OxmlElement("w:lvlOverride")
        ov.set(qn("w:ilvl"), "0")
        so = OxmlElement("w:startOverride")
        so.set(qn("w:val"), "1")
        ov.append(so)
        num.append(ov)
        return num.numId

    def _apply_list(self, p, kind, level, num_id):
        lvl = min(level, 2)
        name = ("List Bullet" if kind == "ul" else "List Number") + ("" if lvl == 0 else f" {lvl + 1}")
        try:
            p.style = self.doc.styles[name]
        except KeyError:
            p.style = self.doc.styles["List Paragraph"]
        if kind == "ol" and num_id is not None and lvl == 0:
            pPr = p._p.get_or_add_pPr()
            numPr = pPr.get_or_add_numPr()
            numPr.get_or_add_ilvl().val = 0
            numPr.get_or_add_numId().val = num_id

    # --- trechos de texto --------------------------------------------
    def inline(self, p, node, fmt, link=None):
        for ch in node.children:
            if isinstance(ch, str):
                text = ch.replace(" ", " ")
                text = re.sub(r"[ \t\r\n]+", " ", text)
                if not text:
                    continue
                self._run(p, text, fmt, link)
                continue
            tag = ch.tag
            f = dict(fmt)
            st = ch.style()
            if tag in ("b", "strong") or st.get("font-weight") in ("bold", "700", "800", "900"):
                f["bold"] = True
            if st.get("font-weight") in ("normal", "400"):
                f["bold"] = False
            if tag in ("i", "em") or st.get("font-style") == "italic":
                f["italic"] = True
            deco = st.get("text-decoration", "") + " " + st.get("text-decoration-line", "")
            if tag == "u" or "underline" in deco:
                f["underline"] = True
            if tag in ("s", "strike", "del") or "line-through" in deco:
                f["strike"] = True
            if tag == "sup" or st.get("vertical-align") == "super":
                f["sup"] = True
            if tag == "sub" or st.get("vertical-align") == "sub":
                f["sub"] = True
            if st.get("font-family"):
                f["font"] = st["font-family"].split(",")[0].strip().strip("'\"")
            if tag == "font" and ch.attrs.get("face"):
                f["font"] = ch.attrs["face"]
            if st.get("font-size"):
                pt = _length_pt(st["font-size"])
                if pt:
                    f["size"] = pt
            if _color(st.get("color")):
                f["color"] = _color(st.get("color"))
            if tag == "font" and _color(ch.attrs.get("color")):
                f["color"] = _color(ch.attrs.get("color"))
            if _color(st.get("background-color")):
                f["bg"] = _color(st.get("background-color"))
            if tag == "br":
                r = self._run(p, "", fmt, link)
                r.add_break()
                continue
            if tag == "img":
                self._image(p, ch)
                continue
            if tag == "a" and ch.attrs.get("href"):
                lk = _add_hyperlink(p, ch.attrs["href"], f)
                f.setdefault("color", "0563c1")
                f["underline"] = True
                self.inline(p, ch, f, lk)
                continue
            self.inline(p, ch, f, link)

    def _run(self, p, text, f, link=None):
        if link is not None:
            from docx.text.run import Run
            r_el = OxmlElement("w:r")
            link.append(r_el)
            r = Run(r_el, p)
            r.text = text
        else:
            r = p.add_run(text)
        font = r.font
        if f.get("bold"):
            font.bold = True
        if f.get("italic"):
            font.italic = True
        if f.get("underline"):
            font.underline = True
        if f.get("strike"):
            font.strike = True
        if f.get("sup"):
            font.superscript = True
        if f.get("sub"):
            font.subscript = True
        if f.get("font"):
            font.name = f["font"]
            rPr = r._r.get_or_add_rPr()
            rFonts = rPr.find(qn("w:rFonts"))
            if rFonts is not None:
                rFonts.set(qn("w:eastAsia"), f["font"])
                rFonts.set(qn("w:cs"), f["font"])
        if f.get("size"):
            font.size = Pt(round(f["size"] * 2) / 2)
        if f.get("color"):
            font.color.rgb = RGBColor.from_string(f["color"].upper())
        if f.get("bg"):
            font.highlight_color = _nearest_highlight(f["bg"])
        return r

    def _image(self, p, node):
        src = node.attrs.get("src", "")
        m = re.match(r"data:image/[\w+.-]+;base64,(.*)", src, re.S)
        if not m:
            return
        data = io.BytesIO(base64.b64decode(m.group(1)))
        st = node.style()
        width = None
        if st.get("width") and st["width"].endswith("px"):
            width = Emu(int(float(st["width"][:-2]) * 9525))
        elif node.attrs.get("width"):
            try:
                width = Emu(int(float(node.attrs["width"]) * 9525))
            except ValueError:
                pass
        max_w = self.doc.sections[0].page_width - self.doc.sections[0].left_margin - self.doc.sections[0].right_margin
        if width is None or width > max_w:
            width = max_w if width is not None else None
        try:
            run = p.add_run()
            run.add_picture(data, width=width)
            if width is None:
                shape = run._r.find(".//" + qn("wp:extent"))
                if shape is not None and int(shape.get("cx")) > max_w:
                    ratio = max_w / int(shape.get("cx"))
                    shape.set("cx", str(int(max_w)))
                    shape.set("cy", str(int(int(shape.get("cy")) * ratio)))
                    for ext in run._r.iter(qn("a:ext")):
                        ext.set("cx", shape.get("cx"))
                        ext.set("cy", shape.get("cy"))
        except Exception:
            pass

    # --- formatação do parágrafo -------------------------------------
    def para_format(self, p, node):
        st = node.style()
        pf = p.paragraph_format
        al = st.get("text-align") or node.attrs.get("align")
        if al in CSS_TO_ALIGN:
            pf.alignment = CSS_TO_ALIGN[al]
        if st.get("margin-left"):
            pt = _length_pt(st["margin-left"])
            if pt:
                pf.left_indent = Pt(pt)
        if st.get("padding-left") and not st.get("margin-left"):
            pt = _length_pt(st["padding-left"])
            if pt:
                pf.left_indent = Pt(pt)
        if st.get("text-indent"):
            pt = _length_pt(st["text-indent"])
            if pt is not None:
                pf.first_line_indent = Pt(pt)
        if st.get("line-height"):
            try:
                pf.line_spacing = float(st["line-height"])
            except ValueError:
                pt = _length_pt(st["line-height"])
                if pt:
                    pf.line_spacing = Pt(pt)
        if st.get("margin-top"):
            pt = _length_pt(st["margin-top"])
            if pt is not None:
                pf.space_before = Pt(pt)
        if st.get("margin-bottom"):
            pt = _length_pt(st["margin-bottom"])
            if pt is not None:
                pf.space_after = Pt(pt)
        pPr = p._p.get_or_add_pPr()
        bg = _color(st.get("background-color"))
        if bg:
            shd = OxmlElement("w:shd")
            for k, v in (("val", "clear"), ("color", "auto"), ("fill", bg.upper())):
                shd.set(qn("w:" + k), v)
            pPr.append(shd)
        sides = []
        if st.get("border"):
            sides = ["top", "left", "bottom", "right"]
        else:
            sides = [k for k in ("top", "bottom") if st.get("border-" + k)]
        if "line" in (node.attrs.get("class") or "").split():
            sides = ["bottom"]
            pf.space_before, pf.space_after = Pt(0), Pt(0)
            pf.line_spacing = Pt(26)
        if sides:
            bdr = OxmlElement("w:pBdr")
            for side in sides:
                el = OxmlElement("w:" + side)
                for k, v in (("val", "single"), ("sz", "6"), ("space", "4" if len(sides) == 4 else "1"), ("color", "000000")):
                    el.set(qn("w:" + k), v)
                bdr.append(el)
            # pBdr vem antes de shd/spacing na ordem do schema: insere no começo útil
            pPr.insert_element_before(bdr, "w:shd", "w:tabs", "w:suppressAutoHyphens", "w:kinsoku", "w:wordWrap",
                                      "w:overflowPunct", "w:topLinePunct", "w:autoSpaceDE", "w:autoSpaceDN", "w:bidi",
                                      "w:adjustRightInd", "w:snapToGrid", "w:spacing", "w:ind", "w:contextualSpacing",
                                      "w:mirrorIndents", "w:suppressOverlap", "w:jc", "w:textDirection",
                                      "w:textAlignment", "w:textboxTightWrap", "w:outlineLvl", "w:divId", "w:cnfStyle",
                                      "w:rPr", "w:sectPr", "w:pPrChange")

    # --- blocos -------------------------------------------------------
    def blocks(self, container, node, list_ctx=None, in_cell=False):
        """container: Document ou célula (_Cell); node: Node com filhos."""
        pending_inline = []
        prev_table = last_table = False

        def flush():
            if not pending_inline:
                return
            if all(isinstance(x, str) and not x.strip() for x in pending_inline):
                pending_inline.clear()
                return
            tmp = Node("p")
            tmp.children = list(pending_inline)
            pending_inline.clear()
            p = container.add_paragraph()
            self.inline(p, tmp, {})

        for ch in node.children:
            if isinstance(ch, str) or ch.tag in ("b", "strong", "i", "em", "u", "s", "span", "a", "font", "sup",
                                                 "sub", "br", "img", "strike", "code", "mark", "small"):
                pending_inline.append(ch)
                continue
            flush()
            tag = ch.tag
            cls = ch.attrs.get("class", "")
            prev_table, last_table = last_table, tag == "table"
            if tag == "div" and "toc" in cls.split():
                self.toc(container, ch)
                continue
            if tag in ("p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "blockquote", "pre") and "page-break" not in cls:
                # div com blocos dentro: desce
                if tag in ("div", "blockquote") and any(not isinstance(c, str) and c.tag in
                                                       ("p", "h1", "h2", "h3", "ul", "ol", "table", "div")
                                                       for c in ch.children):
                    self.blocks(container, ch, list_ctx, in_cell)
                    continue
                p = container.add_paragraph()
                style = None
                if tag == "h1":
                    style = "Heading 1"
                elif tag == "h2":
                    style = "Heading 2"
                elif tag in ("h3", "h4", "h5", "h6"):
                    style = "Heading 3"
                elif tag == "blockquote":
                    style = "Quote"
                elif "title" in cls.split():
                    style = "Title"
                elif "subtitle" in cls.split():
                    style = "Subtitle"
                elif "nospace" in cls.split():
                    style = "No Spacing"
                if style:
                    try:
                        p.style = self.doc.styles[style]
                    except KeyError:
                        pass
                self.para_format(p, ch)
                self.inline(p, ch, {})
            elif "page-break" in cls or tag == "hr" and "page-break" in cls:
                p = container.add_paragraph()
                p.add_run().add_break(WD_BREAK.PAGE)
            elif tag == "hr":
                p = container.add_paragraph()
                pPr = p._p.get_or_add_pPr()
                bdr = OxmlElement("w:pBdr")
                bottom = OxmlElement("w:bottom")
                for k, v in (("val", "single"), ("sz", "6"), ("space", "1"), ("color", "auto")):
                    bottom.set(qn("w:" + k), v)
                bdr.append(bottom)
                pPr.append(bdr)
            elif tag in ("ul", "ol"):
                self.list_block(container, ch, 0 if list_ctx is None else list_ctx + 1)
            elif tag == "table":
                # duas tabelas seguidas: o Word as juntaria sem um parágrafo entre elas
                if prev_table and not in_cell:
                    container.add_paragraph()
                if in_cell:
                    # tabela dentro de célula: o python-docx não aninha bem; vira texto
                    p = container.add_paragraph()
                    self.inline(p, ch, {})
                else:
                    self.table(ch)
            else:
                self.blocks(container, ch, list_ctx, in_cell)
        flush()

    def toc(self, container, node):
        sec = self.doc.sections[0]
        width = sec.page_width - sec.left_margin - sec.right_margin
        for p_node in node.children:
            if isinstance(p_node, str) or p_node.tag != "p":
                continue
            cls = (p_node.attrs.get("class") or "").split()
            p = container.add_paragraph()
            if "toc-title" in cls:
                try:
                    p.style = self.doc.styles["Heading 1"]
                except KeyError:
                    pass
                self.inline(p, p_node, {})
                continue
            lvl = 1
            for c in cls:
                if c.startswith("t") and c[1:].isdigit():
                    lvl = int(c[1:])
            p.paragraph_format.left_indent = Cm(lvl - 1)
            p.paragraph_format.space_after = Pt(3)
            tabs = OxmlElement("w:tabs")
            tab = OxmlElement("w:tab")
            tab.set(qn("w:val"), "right")
            tab.set(qn("w:leader"), "dot")
            tab.set(qn("w:pos"), str(int(width / 635)))     # EMU -> twips
            tabs.append(tab)
            p._p.get_or_add_pPr().append(tabs)
            spans = [c for c in p_node.children if not isinstance(c, str)]
            if spans:
                self.inline(p, spans[0], {})
            p.add_run("\t" + (spans[-1].children[0] if spans and spans[-1].children else ""))

    def list_block(self, container, node, level):
        kind = node.tag
        num_id = self._new_num("List Number") if kind == "ol" and level == 0 else None
        for li in node.children:
            if not isinstance(li, str) and li.tag in ("ul", "ol"):
                self.list_block(container, li, level + 1)
                continue
            if isinstance(li, str) or li.tag != "li":
                continue
            inline = Node("li")
            nested = []
            for c in li.children:
                if not isinstance(c, str) and c.tag in ("ul", "ol"):
                    nested.append(c)
                elif not isinstance(c, str) and c.tag in ("p", "div"):
                    inline.children.extend(c.children)
                else:
                    inline.children.append(c)
            p = container.add_paragraph()
            self._apply_list(p, kind, level, num_id)
            self.para_format(p, li)
            self.inline(p, inline, {})
            for n in nested:
                self.list_block(container, n, level + 1)

    def table(self, node):
        rows = []

        def collect(n):
            for c in n.children:
                if isinstance(c, str):
                    continue
                if c.tag == "tr":
                    rows.append([td for td in c.children if not isinstance(td, str) and td.tag in ("td", "th")])
                elif c.tag in ("tbody", "thead", "tfoot"):
                    collect(c)
        collect(node)
        if not rows:
            return
        ncols = max(sum(int(td.attrs.get("colspan", 1) or 1) for td in r) for r in rows)
        t = self.doc.add_table(rows=len(rows), cols=ncols)
        if "nogrid" not in (node.attrs.get("class") or "").split():
            try:
                t.style = self.doc.styles["Table Grid"]
            except KeyError:
                pass
        t.alignment = WD_TABLE_ALIGNMENT.CENTER
        for ri, r in enumerate(rows):
            ci = 0
            for td in r:
                span = int(td.attrs.get("colspan", 1) or 1)
                if ci >= ncols:
                    break
                cell = t.cell(ri, ci)
                if span > 1 and ci + span - 1 < ncols:
                    cell = cell.merge(t.cell(ri, ci + span - 1))
                # célula nova vem com um parágrafo vazio: usa-o
                first = cell.paragraphs[0]
                self.blocks(cell, td, in_cell=True)
                if len(cell.paragraphs) > 1 and not first.text and not first._p.findall(".//" + qn("w:drawing")):
                    first._p.getparent().remove(first._p)
                bg = _color(td.style().get("background-color"))
                if bg:
                    _set_cell_shading(cell, bg)
                if td.tag == "th":
                    for p in cell.paragraphs:
                        for run in p.runs:
                            run.font.bold = True
                ci += span


def _setup_page(doc, s):
    sec = doc.sections[0]
    w, h = SIZES.get(s.get("size"), SIZES["A4"])
    if s.get("orientation") == "landscape":
        sec.orientation = WD_ORIENT.LANDSCAPE
        sec.page_width, sec.page_height = Cm(h), Cm(w)
    else:
        sec.orientation = WD_ORIENT.PORTRAIT
        sec.page_width, sec.page_height = Cm(w), Cm(h)
    m = s.get("margins") or DEFAULT_SETTINGS["margins"]
    sec.top_margin, sec.bottom_margin = Cm(m["top"]), Cm(m["bottom"])
    sec.left_margin, sec.right_margin = Cm(m["left"]), Cm(m["right"])

    pn = s.get("pageNumbers", "none")
    if s.get("header") or pn == "header-right":
        hp = sec.header.paragraphs[0]
        hp.text = s.get("header", "")
        if pn == "header-right":
            hp.alignment = WD_ALIGN_PARAGRAPH.RIGHT if not s.get("header") else hp.alignment
            if s.get("header"):
                hp = sec.header.add_paragraph()
                hp.alignment = WD_ALIGN_PARAGRAPH.RIGHT
            _field(hp, "PAGE")
    if s.get("footer") or pn.startswith("footer"):
        fp = sec.footer.paragraphs[0]
        fp.text = s.get("footer", "")
        if pn.startswith("footer"):
            if s.get("footer"):
                fp = sec.footer.add_paragraph()
            fp.alignment = WD_ALIGN_PARAGRAPH.CENTER if pn == "footer-center" else WD_ALIGN_PARAGRAPH.RIGHT
            _field(fp, "PAGE")


def html_to_docx(html, settings, path):
    s = copy.deepcopy(DEFAULT_SETTINGS)
    s.update(settings or {})
    doc = Document()
    # Fonte padrão do documento (Normal)
    normal = doc.styles["Normal"]
    normal.font.name = s.get("font") or DEFAULT_FONT
    normal.font.size = Pt(float(s.get("fontSize") or DEFAULT_SIZE))
    rpr = normal.element.get_or_add_rPr()
    rf = rpr.find(qn("w:rFonts"))
    if rf is not None:
        for k in ("w:eastAsia", "w:cs", "w:hAnsi"):
            rf.set(qn(k), normal.font.name)
    _setup_page(doc, s)
    # Remove o parágrafo vazio inicial do modelo
    body = doc.element.body
    for p in list(body.findall(qn("w:p"))):
        body.remove(p)
    w = Writer(doc)
    w.blocks(doc, parse_html(html))
    # O Word exige ao menos um parágrafo depois da última tabela
    if body.findall(qn("w:p")) == [] or body[-2].tag == qn("w:tbl"):
        doc.add_paragraph()
    # sectPr precisa ser o último filho do body
    sect = body.find(qn("w:sectPr"))
    if sect is not None:
        body.remove(sect)
        body.append(sect)
    doc.save(path)


# ======================================================================
#  Outros formatos
# ======================================================================

def text_to_html(text):
    paras = text.replace("\r\n", "\n").split("\n")
    return "".join(f"<p>{_esc(p) or '<br>'}</p>" for p in paras)


def markdown_to_html(text):
    try:
        import markdown
        return markdown.markdown(text, extensions=["tables", "sane_lists"])
    except Exception:
        return text_to_html(text)


def html_to_text(html):
    root = parse_html(html)
    out = []

    def walk(n):
        for c in n.children:
            if isinstance(c, str):
                out.append(c)
            else:
                if c.tag == "br":
                    out.append("\n")
                walk(c)
                if c.tag in ("p", "h1", "h2", "h3", "li", "blockquote", "div", "tr"):
                    out.append("\n")
                elif c.tag == "td":
                    out.append("\t")
    walk(root)
    return re.sub(r"\n{3,}", "\n\n", "".join(out)).strip() + "\n"

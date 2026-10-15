// Mostrador "Ultra" para o Amazfit Bip 6 (390×450): hora gigante em números
// altos e finos, data pequena em cima, marcações na borda (no fundo) e três
// círculos embaixo: passos (anel da meta), bateria e batimentos.
// Tocar na data troca a cor da hora, das marcações maiores e dos anéis (fica
// salva no arquivo "cor"). Tocar num círculo abre o app do dado.
// Na tela sempre ligada (AOD) ficam só a hora e as marcações, em cinza.
// Posições e imagens vêm de layout.js (gerado por gerar-imagens.py).
import { L } from './layout'

const NORMAL = hmUI.show_level.ONLY_NORMAL
const AOD = hmUI.show_level.ONLY_AOD
const ARQ_COR = 'cor'

let indice = 0
let C = L.cores[0]
let ws = []
let aneis = []
let sensores = {}

// ---------- cor salva (1 byte no arquivo "cor" da pasta /data do mostrador)
function lerCor() {
  try {
    const [, err] = hmFS.stat(ARQ_COR)
    if (err === 0) {
      const fd = hmFS.open(ARQ_COR, hmFS.O_RDONLY)
      const buf = new ArrayBuffer(1)
      hmFS.read(fd, buf, 0, 1)
      hmFS.close(fd)
      const v = new Uint8Array(buf)[0]
      if (v < L.cores.length) return v
    }
  } catch (e) {}
  return 0
}

function salvarCor(i) {
  try {
    const fd = hmFS.open(ARQ_COR, hmFS.O_WRONLY | hmFS.O_CREAT | hmFS.O_TRUNC)
    hmFS.write(fd, new Uint8Array([i]).buffer, 0, 1)
    hmFS.close(fd)
  } catch (e) {}
}

// Troca a cor depois do toque (fora do click_func, que pertence a um widget que vai ser apagado)
function proximaCor() {
  const t = timer.createTimer(30, 100000, () => {
    timer.stopTimer(t)
    ws.forEach((w) => hmUI.deleteWidget(w))
    ws = []
    aneis = []
    indice = (indice + 1) % L.cores.length
    salvarCor(indice)
    desenhar()
    atualizar()
  }, {})
}

function novo(tipo, opcoes) {
  const w = hmUI.createWidget(tipo, opcoes)
  ws.push(w)
  return w
}

function nivel(valor, total) {
  if (!total || total <= 0) return 0
  return Math.max(0, Math.min(100, Math.round((valor / total) * 100)))
}

function atualizar() {
  if (aneis.length < 3) return
  const p = sensores.passos
  const b = sensores.bateria
  const c = sensores.coracao
  if (p) aneis[0].setProperty(hmUI.prop.LEVEL, nivel(p.current, p.target || 8000))
  if (b) aneis[1].setProperty(hmUI.prop.LEVEL, nivel(b.current, 100))
  // Batimentos: o anel vai de 40 a 180 bpm
  if (c) aneis[2].setProperty(hmUI.prop.LEVEL, c.last > 0 ? nivel(c.last - 40, 140) : 0)
}

function numero(cfg, tipo, extras) {
  return novo(hmUI.widget.TEXT_IMG, Object.assign({
    x: cfg.x, y: cfg.y, w: cfg.w, font_array: cfg.arr, h_space: 0,
    align_h: hmUI.align.CENTER_H, type: tipo, show_level: NORMAL
  }, extras || {}))
}

function desenhar() {
  C = L.cores[indice]
  novo(hmUI.widget.IMG, { x: 0, y: 0, src: C.fundo, show_level: NORMAL })
  novo(hmUI.widget.IMG, { x: 0, y: 0, src: L.fundo_aod, show_level: AOD })

  // Hora (normal na cor, AOD em cinza)
  const h = L.hora
  for (const [arr, dp, nivelTela] of [[C.hora, C.dp, NORMAL], [h.aod, h.aod_dp, AOD]]) {
    novo(hmUI.widget.IMG_TIME, {
      hour_zero: 1,
      hour_startX: h.x, hour_startY: h.y,
      hour_array: arr,
      hour_space: 0,
      hour_unit_sc: dp, hour_unit_tc: dp, hour_unit_en: dp,
      hour_align: hmUI.align.LEFT,
      minute_zero: 1,
      minute_follow: 1,
      minute_startX: h.x + 2 * h.w + 26, minute_startY: h.y,
      minute_array: arr,
      minute_space: 0,
      minute_align: hmUI.align.LEFT,
      show_level: nivelTela
    })
  }

  // Data: "QUA 14 OUT"
  const d = L.data
  novo(hmUI.widget.IMG_WEEK, {
    x: d.semana_x, y: d.y, week_en: d.semana, week_tc: d.semana, week_sc: d.semana, show_level: NORMAL
  })
  novo(hmUI.widget.IMG_DATE, {
    day_startX: d.dia_x, day_startY: d.y,
    day_sc_array: d.dia, day_tc_array: d.dia, day_en_array: d.dia,
    day_zero: 1, day_space: 0, day_align: hmUI.align.LEFT,
    month_startX: d.mes_x, month_startY: d.y,
    month_sc_array: d.mes, month_tc_array: d.mes, month_en_array: d.mes,
    month_is_character: true,
    show_level: NORMAL
  })

  // Três círculos: trilho + anel na cor
  L.CIRC_X.forEach((cx) => {
    const base = { center_x: cx, center_y: L.CIRC_Y, radius: L.CIRC_R - 5, start_angle: 0, end_angle: 360, line_width: 4, show_level: NORMAL }
    novo(hmUI.widget.ARC_PROGRESS, Object.assign({}, base, { color: L.TRILHO, level: 100 }))
    aneis.push(novo(hmUI.widget.ARC_PROGRESS, Object.assign({}, base, { color: C.cor, level: 0 })))
  })
  numero(L.bateria, hmUI.data_type.BATTERY)
  numero(L.coracao, hmUI.data_type.HEART, { invalid_image: L.coracao.traco })
  novo(hmUI.widget.IMG, { x: L.coracao.icone_x, y: L.coracao.icone_y, src: L.coracao.icone, show_level: NORMAL })

  // Toques: cada círculo abre o app do dado (imagens transparentes)
  for (const t of L.toques) {
    novo(hmUI.widget.IMG_CLICK, {
      x: t.x, y: t.y, w: t.w, h: t.h, src: t.src,
      type: hmUI.data_type[t.tipo],
      show_level: NORMAL
    })
  }

  // Data: troca a cor
  const b = L.botao_cor
  novo(hmUI.widget.BUTTON, {
    x: b.x, y: b.y, w: b.w, h: b.h, text: '',
    normal_src: b.src, press_src: b.src,
    click_func: proximaCor,
    show_level: NORMAL
  })
}

WatchFace({
  init_view() {
    indice = lerCor()
    desenhar()

    sensores.passos = hmSensor.createSensor(hmSensor.id.STEP)
    sensores.bateria = hmSensor.createSensor(hmSensor.id.BATTERY)
    sensores.coracao = hmSensor.createSensor(hmSensor.id.HEART)
    sensores.passos.addEventListener(hmSensor.event.CHANGE, atualizar)
    sensores.bateria.addEventListener(hmSensor.event.CHANGE, atualizar)
    sensores.coracao.addEventListener(hmSensor.event.LAST, atualizar)

    hmUI.createWidget(hmUI.widget.WIDGET_DELEGATE, { resume_call: atualizar })
    atualizar()
  },

  onInit() {},

  build() {
    this.init_view()
  },

  onDestroy() {}
})

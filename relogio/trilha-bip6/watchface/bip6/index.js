// Mostrador "Trilha" para o Amazfit Bip 6 (390×450), no estilo do Wayfinder.
// O fundo (anéis, marcações, letras e "PASSOS ·" em curva) é uma imagem por
// cor. Tocar na bolinha do topo troca a cor (fica salva no arquivo "cor").
// Tocar na bateria, nos batimentos, na temperatura, na distância ou nos passos
// abre o app do relógio. Na tela sempre ligada (AOD) aparece só a hora em cinza.
// Posições e imagens vêm de layout.js, gerado por gerar-imagens.py.
import { L } from './layout'

const NORMAL = hmUI.show_level.ONLY_NORMAL
const ARCO_CANTO = 10
const ARQ_COR = 'cor'

let indice = 0
let C = L.cores[0]
let ws = []                 // widgets da tela (apagados e refeitos ao trocar a cor)
let arcoBateria = null
let arcoCoracao = null
let slotsPassos = []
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
    indice = (indice + 1) % L.cores.length
    salvarCor(indice)
    desenhar()
    atualizar()
  }, {})
}

// ---------- desenho
function novo(tipo, opcoes) {
  const w = hmUI.createWidget(tipo, opcoes)
  ws.push(w)
  return w
}

function arco(c, r, a0, a1, cor, nivel, largura) {
  return novo(hmUI.widget.ARC_PROGRESS, {
    center_x: c[0], center_y: c[1], radius: r,
    start_angle: a0, end_angle: a1,
    color: cor, line_width: largura, level: nivel,
    show_level: NORMAL
  })
}

// Número que o próprio relógio atualiza (type = dado do sistema)
function numero(cfg, arr, tipo, alinha, extras) {
  return novo(hmUI.widget.TEXT_IMG, Object.assign({
    x: cfg.x, y: cfg.y, w: cfg.w,
    font_array: arr,
    h_space: 0,
    align_h: alinha,
    type: tipo,
    show_level: NORMAL
  }, extras || {}))
}

function nivel(valor, total) {
  if (!total || total <= 0) return 0
  return Math.max(0, Math.min(100, Math.round((valor / total) * 100)))
}

function atualizar() {
  const b = sensores.bateria
  if (b && arcoBateria) arcoBateria.setProperty(hmUI.prop.LEVEL, nivel(b.current, 100))
  // Batimentos: o arco vai de 40 a 180 bpm
  const c = sensores.coracao
  if (c && arcoCoracao) arcoCoracao.setProperty(hmUI.prop.LEVEL, c.last > 0 ? nivel(c.last - 40, 140) : 0)
  // Passos em curva: cada posição tem os 10 dígitos já girados
  const p = sensores.passos
  if (p) {
    const txt = String(Math.min(99999, Math.max(0, p.current || 0)))
    slotsPassos.forEach((w, i) => {
      if (i < txt.length) {
        w.setProperty(hmUI.prop.SRC, C.passos[i].arr[Number(txt[i])])
        w.setProperty(hmUI.prop.VISIBLE, true)
      } else {
        w.setProperty(hmUI.prop.VISIBLE, false)
      }
    })
  }
}

function desenhar() {
  C = L.cores[indice]
  novo(hmUI.widget.FILL_RECT, { x: 0, y: 0, w: L.W, h: L.H, color: 0x000000 })
  novo(hmUI.widget.IMG, { x: 0, y: 0, src: C.fundo, show_level: NORMAL })

  // Arcos dos cantos (trilho escuro + cor) e o do mostrador de temperatura
  const centro = [L.CX, L.CY]
  arco(centro, L.R_ARCO_CANTO, -78, -18, C.escuro, 100, ARCO_CANTO)
  arcoBateria = arco(centro, L.R_ARCO_CANTO, -78, -18, C.cor, 0, ARCO_CANTO)
  arco(centro, L.R_ARCO_CANTO, 18, 78, C.escuro, 100, ARCO_CANTO)
  arcoCoracao = arco(centro, L.R_ARCO_CANTO, 18, 78, C.cor, 0, ARCO_CANTO)
  arco(L.SUB, L.SUB_R, -150, 150, C.cor, 100, 9)

  // Hora (normal e AOD)
  const h = L.hora
  for (const [arr, dp, nivelTela] of [[h.arr, h.dp, NORMAL], [h.aod, h.aod_dp, hmUI.show_level.ONLY_AOD]]) {
    novo(hmUI.widget.IMG_TIME, {
      hour_zero: 1,
      hour_startX: h.x, hour_startY: h.y,
      hour_array: arr,
      hour_space: 0,
      hour_unit_sc: dp, hour_unit_tc: dp, hour_unit_en: dp,
      hour_align: hmUI.align.LEFT,
      minute_zero: 1,
      minute_follow: 1,
      minute_startX: h.x + 2 * h.w + 22, minute_startY: h.y,
      minute_array: arr,
      minute_space: 0,
      minute_align: hmUI.align.LEFT,
      show_level: nivelTela
    })
  }

  // Data: dia (branco) + dia da semana (na cor)
  const d = L.data
  novo(hmUI.widget.IMG_DATE, {
    day_startX: d.x, day_startY: d.y,
    day_sc_array: d.arr, day_tc_array: d.arr, day_en_array: d.arr,
    day_zero: 1, day_space: 0, day_align: hmUI.align.LEFT,
    show_level: NORMAL
  })
  novo(hmUI.widget.IMG_WEEK, {
    x: d.semana_x, y: d.semana_y,
    week_en: C.semana, week_tc: C.semana, week_sc: C.semana,
    show_level: NORMAL
  })

  // Cantos de cima: bateria (esquerda) e batimentos (direita)
  numero(L.bateria, L.bateria.arr, hmUI.data_type.BATTERY, hmUI.align.LEFT,
    { unit_sc: L.bateria.pct, unit_tc: L.bateria.pct, unit_en: L.bateria.pct })
  numero(L.coracao, L.coracao.arr, hmUI.data_type.HEART, hmUI.align.RIGHT, { invalid_image: L.coracao.traco })
  novo(hmUI.widget.IMG, { x: C.coracao_icone_x, y: L.coracao.icone_y, src: C.coracao_icone, show_level: NORMAL })

  // Distância (km) embaixo da hora
  numero(L.distancia, C.dist.arr, hmUI.data_type.DISTANCE, hmUI.align.LEFT,
    { dot_image: C.dist.ponto, unit_sc: C.dist.km, unit_tc: C.dist.km, unit_en: C.dist.km })

  // Temperatura: atual no meio, mínima e máxima nas pontas do arco
  numero(L.temp, L.temp.arr, hmUI.data_type.WEATHER_CURRENT, hmUI.align.CENTER_H,
    { unit_sc: L.temp.grau, unit_tc: L.temp.grau, unit_en: L.temp.grau, negative_image: L.temp.menos, invalid_image: L.temp.menos })
  numero(L.minima, C.minmax.arr, hmUI.data_type.WEATHER_LOW, hmUI.align.RIGHT, { negative_image: C.minmax.menos, invalid_image: C.minmax.menos })
  numero(L.maxima, C.minmax.arr, hmUI.data_type.WEATHER_HIGH, hmUI.align.LEFT, { negative_image: C.minmax.menos, invalid_image: C.minmax.menos })

  // Passos em curva e o ícone no canto
  slotsPassos = C.passos.map((s) => novo(hmUI.widget.IMG, { x: s.x, y: s.y, src: s.arr[0], show_level: NORMAL }))
  novo(hmUI.widget.IMG, { x: C.passos_icone.x, y: C.passos_icone.y, src: C.passos_icone.src, show_level: NORMAL })

  // Toques: cada área abre o app do dado (imagens transparentes)
  for (const t of L.toques) {
    novo(hmUI.widget.IMG_CLICK, {
      x: t.x, y: t.y, w: t.w, h: t.h, src: t.src,
      type: hmUI.data_type[t.tipo],
      show_level: NORMAL
    })
  }

  // Bolinha do topo: troca a cor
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

    sensores.bateria = hmSensor.createSensor(hmSensor.id.BATTERY)
    sensores.coracao = hmSensor.createSensor(hmSensor.id.HEART)
    sensores.passos = hmSensor.createSensor(hmSensor.id.STEP)
    sensores.bateria.addEventListener(hmSensor.event.CHANGE, atualizar)
    sensores.passos.addEventListener(hmSensor.event.CHANGE, atualizar)
    sensores.coracao.addEventListener(hmSensor.event.LAST, atualizar)

    // Ao acender a tela, relê tudo
    hmUI.createWidget(hmUI.widget.WIDGET_DELEGATE, { resume_call: atualizar })
    atualizar()
  },

  onInit() {},

  build() {
    this.init_view()
  },

  onDestroy() {}
})

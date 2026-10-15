// Mostrador "Clássico" para o Amazfit Bip 6 (390×450): analógico com faixa de
// números, ponteiros vazados e segundos na cor escolhida. Em cima: dia da
// semana e as pílulas ontem/hoje/amanhã (esquerda) e passos (direita); embaixo:
// calorias em curva (esquerda) e bateria com arco (direita).
// Tocar no dia da semana/pílulas troca a cor (fica salva no arquivo "cor").
// Tocar nos passos, nas calorias, na bateria ou no centro (batimentos) abre o
// app do relógio. Na tela sempre ligada (AOD): fundo cinza e só hora e minuto.
// Posições e imagens vêm de layout.js (gerado por gerar-imagens.py).
import { L } from './layout'

const NORMAL = hmUI.show_level.ONLY_NORMAL
const AOD = hmUI.show_level.ONLY_AOD
const ARQ_COR = 'cor'

let indice = 0
let C = L.cores[0]
let ws = []
let arcoBateria = null
let pilulas = []
let slotsCal = []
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
    pilulas = []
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
  // Pílulas: ontem, hoje, amanhã
  const t = sensores.tempo
  if (t) {
    const hoje = new Date(t.year, t.month - 1, t.day)
    pilulas.forEach((p, i) => {
      const d = new Date(hoje.getTime() + (i - 1) * 86400000)
      p.setProperty(hmUI.prop.TEXT, String(d.getDate()))
    })
  }
  const b = sensores.bateria
  if (b && arcoBateria) arcoBateria.setProperty(hmUI.prop.LEVEL, nivel(b.current, 100))
  // Calorias em curva, alinhadas à direita (terminam sempre antes do " KCAL")
  const c = sensores.calorias
  if (c) {
    const txt = String(Math.min(9999, Math.max(0, c.current || 0)))
    const ini = slotsCal.length - txt.length
    slotsCal.forEach((w, i) => {
      if (i >= ini) {
        w.setProperty(hmUI.prop.SRC, C.calorias[i].arr[Number(txt[i - ini])])
        w.setProperty(hmUI.prop.VISIBLE, true)
      } else {
        w.setProperty(hmUI.prop.VISIBLE, false)
      }
    })
  }
}

function desenhar() {
  C = L.cores[indice]
  novo(hmUI.widget.IMG, { x: 0, y: 0, src: C.fundo, show_level: NORMAL })
  novo(hmUI.widget.IMG, { x: 0, y: 0, src: L.fundo_aod, show_level: AOD })

  // Bateria: trilho escuro + arco que enche da esquerda para a direita
  novo(hmUI.widget.ARC_PROGRESS, {
    center_x: L.CX, center_y: L.CY, radius: L.R_ARCO, start_angle: 168, end_angle: 118,
    color: C.escuro, line_width: 10, level: 100, show_level: NORMAL
  })
  arcoBateria = novo(hmUI.widget.ARC_PROGRESS, {
    center_x: L.CX, center_y: L.CY, radius: L.R_ARCO, start_angle: 168, end_angle: 118,
    color: C.cor, line_width: 10, level: 0, show_level: NORMAL
  })
  novo(hmUI.widget.TEXT_IMG, {
    x: L.bateria.x, y: L.bateria.y, w: L.bateria.w, font_array: L.bateria.arr, h_space: 0,
    align_h: hmUI.align.CENTER_H, type: hmUI.data_type.BATTERY,
    unit_sc: L.bateria.pct, unit_tc: L.bateria.pct, unit_en: L.bateria.pct, show_level: NORMAL
  })

  // Dia da semana e pílulas
  novo(hmUI.widget.IMG_WEEK, {
    x: L.semana.x, y: L.semana.y, week_en: L.semana.arr, week_tc: L.semana.arr, week_sc: L.semana.arr,
    show_level: NORMAL
  })
  const p = L.pilulas
  for (let i = 0; i < 3; i++) {
    const x = p.x + i * (p.w + p.gap)
    novo(hmUI.widget.FILL_RECT, {
      x, y: p.y, w: p.w, h: p.h, radius: 8, color: i === 1 ? C.cor : C.escuro, show_level: NORMAL
    })
    pilulas.push(novo(hmUI.widget.TEXT, {
      x, y: p.y, w: p.w, h: p.h, text: '', text_size: 17,
      color: i === 1 ? C.sobre : C.cor,
      align_h: hmUI.align.CENTER_H, align_v: hmUI.align.CENTER_V, show_level: NORMAL
    }))
  }

  // Passos em cima à direita
  novo(hmUI.widget.TEXT_IMG, {
    x: C.passos.x, y: C.passos.y, w: C.passos.w, font_array: C.passos.arr, h_space: 0,
    align_h: hmUI.align.RIGHT, type: hmUI.data_type.STEP, show_level: NORMAL
  })
  for (const k of ['passos_rotulo', 'passos_bolinha']) {
    novo(hmUI.widget.IMG, { x: C[k].x, y: C[k].y, src: C[k].src, show_level: NORMAL })
  }

  // Calorias em curva
  slotsCal = C.calorias.map((s) => novo(hmUI.widget.IMG, { x: s.x, y: s.y, src: s.arr[0], show_level: NORMAL }))

  // Toques que abrem apps (imagens transparentes)
  for (const t of L.toques) {
    novo(hmUI.widget.IMG_CLICK, {
      x: t.x, y: t.y, w: t.w, h: t.h, src: t.src,
      type: hmUI.data_type[t.tipo],
      show_level: NORMAL
    })
  }

  // Ponteiros: normal (com segundos na cor) e AOD (cinza, sem segundos)
  const pt = L.ponteiros
  novo(hmUI.widget.TIME_POINTER, {
    hour_centerX: L.CX, hour_centerY: L.CY, hour_posX: pt.hora_x, hour_posY: pt.hora_y, hour_path: pt.hora,
    minute_centerX: L.CX, minute_centerY: L.CY, minute_posX: pt.minuto_x, minute_posY: pt.minuto_y, minute_path: pt.minuto,
    second_centerX: L.CX, second_centerY: L.CY, second_posX: C.segundo_x, second_posY: C.segundo_y, second_path: C.segundo,
    second_cover_path: C.centro, second_cover_x: pt.centro_x, second_cover_y: pt.centro_y,
    show_level: NORMAL
  })
  novo(hmUI.widget.TIME_POINTER, {
    hour_centerX: L.CX, hour_centerY: L.CY, hour_posX: pt.hora_x, hour_posY: pt.hora_y, hour_path: pt.hora_aod,
    minute_centerX: L.CX, minute_centerY: L.CY, minute_posX: pt.minuto_x, minute_posY: pt.minuto_y, minute_path: pt.minuto_aod,
    minute_cover_path: pt.centro_aod, minute_cover_x: pt.centro_x, minute_cover_y: pt.centro_y,
    show_level: AOD
  })

  // Dia da semana/pílulas: troca a cor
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
    sensores.tempo = hmSensor.createSensor(hmSensor.id.TIME)
    indice = lerCor()
    desenhar()

    sensores.bateria = hmSensor.createSensor(hmSensor.id.BATTERY)
    sensores.calorias = hmSensor.createSensor(hmSensor.id.CALORIE)
    sensores.bateria.addEventListener(hmSensor.event.CHANGE, atualizar)
    sensores.calorias.addEventListener(hmSensor.event.CHANGE, atualizar)

    hmUI.createWidget(hmUI.widget.WIDGET_DELEGATE, { resume_call: atualizar })
    atualizar()
  },

  onInit() {},

  build() {
    this.init_view()
  },

  onDestroy() {}
})

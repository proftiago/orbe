// Mostrador "Clássico" para o Amazfit Bip 6 (390×450): analógico com faixa de
// números, ponteiros vazados e segundos em azul. Em cima: dia da semana e as
// pílulas ontem/hoje/amanhã (esquerda) e passos (direita); embaixo: calorias em
// curva (esquerda) e bateria com arco (direita). Na tela sempre ligada (AOD):
// fundo cinza e só hora e minuto.
// Posições e imagens vêm de layout.js (gerado por gerar-imagens.py).
import { L } from './layout'

const NORMAL = hmUI.show_level.ONLY_NORMAL
const AOD = hmUI.show_level.ONLY_AOD

let arcoBateria = null
let pilulas = []
let slotsCal = []
let sensores = {}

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
        w.setProperty(hmUI.prop.SRC, L.calorias[i].arr[Number(txt[i - ini])])
        w.setProperty(hmUI.prop.VISIBLE, true)
      } else {
        w.setProperty(hmUI.prop.VISIBLE, false)
      }
    })
  }
}

WatchFace({
  init_view() {
    hmUI.createWidget(hmUI.widget.IMG, { x: 0, y: 0, src: L.fundo, show_level: NORMAL })
    hmUI.createWidget(hmUI.widget.IMG, { x: 0, y: 0, src: L.fundo_aod, show_level: AOD })

    // Bateria: trilho escuro + arco azul que enche da esquerda para a direita
    hmUI.createWidget(hmUI.widget.ARC_PROGRESS, {
      center_x: L.CX, center_y: L.CY, radius: L.R_ARCO, start_angle: 168, end_angle: 118,
      color: L.AZUL_ESCURO, line_width: 10, level: 100, show_level: NORMAL
    })
    arcoBateria = hmUI.createWidget(hmUI.widget.ARC_PROGRESS, {
      center_x: L.CX, center_y: L.CY, radius: L.R_ARCO, start_angle: 168, end_angle: 118,
      color: L.AZUL, line_width: 10, level: 0, show_level: NORMAL
    })
    hmUI.createWidget(hmUI.widget.TEXT_IMG, {
      x: L.bateria.x, y: L.bateria.y, w: L.bateria.w, font_array: L.bateria.arr, h_space: 0,
      align_h: hmUI.align.CENTER_H, type: hmUI.data_type.BATTERY,
      unit_sc: L.bateria.pct, unit_tc: L.bateria.pct, unit_en: L.bateria.pct, show_level: NORMAL
    })

    // Dia da semana e pílulas
    hmUI.createWidget(hmUI.widget.IMG_WEEK, {
      x: L.semana.x, y: L.semana.y, week_en: L.semana.arr, week_tc: L.semana.arr, week_sc: L.semana.arr,
      show_level: NORMAL
    })
    const p = L.pilulas
    for (let i = 0; i < 3; i++) {
      const x = p.x + i * (p.w + p.gap)
      hmUI.createWidget(hmUI.widget.FILL_RECT, {
        x, y: p.y, w: p.w, h: p.h, radius: 8, color: i === 1 ? L.AZUL : L.AZUL_ESCURO, show_level: NORMAL
      })
      pilulas.push(hmUI.createWidget(hmUI.widget.TEXT, {
        x, y: p.y, w: p.w, h: p.h, text: '', text_size: 17,
        color: i === 1 ? 0x06203f : L.AZUL,
        align_h: hmUI.align.CENTER_H, align_v: hmUI.align.CENTER_V, show_level: NORMAL
      }))
    }

    // Passos em cima à direita
    hmUI.createWidget(hmUI.widget.TEXT_IMG, {
      x: L.passos.x, y: L.passos.y, w: L.passos.w, font_array: L.passos.arr, h_space: 0,
      align_h: hmUI.align.RIGHT, type: hmUI.data_type.STEP, show_level: NORMAL
    })
    for (const k of ['passos_rotulo', 'passos_bolinha']) {
      hmUI.createWidget(hmUI.widget.IMG, { x: L[k].x, y: L[k].y, src: L[k].src, show_level: NORMAL })
    }

    // Calorias em curva
    slotsCal = L.calorias.map((s) => hmUI.createWidget(hmUI.widget.IMG, { x: s.x, y: s.y, src: s.arr[0], show_level: NORMAL }))

    // Ponteiros: normal (com segundos) e AOD (cinza, sem segundos)
    const pt = L.ponteiros
    hmUI.createWidget(hmUI.widget.TIME_POINTER, {
      hour_centerX: L.CX, hour_centerY: L.CY, hour_posX: pt.hora_x, hour_posY: pt.hora_y, hour_path: pt.hora,
      minute_centerX: L.CX, minute_centerY: L.CY, minute_posX: pt.minuto_x, minute_posY: pt.minuto_y, minute_path: pt.minuto,
      second_centerX: L.CX, second_centerY: L.CY, second_posX: pt.segundo_x, second_posY: pt.segundo_y, second_path: pt.segundo,
      second_cover_path: pt.centro, second_cover_x: pt.centro_x, second_cover_y: pt.centro_y,
      show_level: NORMAL
    })
    hmUI.createWidget(hmUI.widget.TIME_POINTER, {
      hour_centerX: L.CX, hour_centerY: L.CY, hour_posX: pt.hora_x, hour_posY: pt.hora_y, hour_path: pt.hora_aod,
      minute_centerX: L.CX, minute_centerY: L.CY, minute_posX: pt.minuto_x, minute_posY: pt.minuto_y, minute_path: pt.minuto_aod,
      minute_cover_path: pt.centro_aod, minute_cover_x: pt.centro_x, minute_cover_y: pt.centro_y,
      show_level: AOD
    })

    sensores.tempo = hmSensor.createSensor(hmSensor.id.TIME)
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

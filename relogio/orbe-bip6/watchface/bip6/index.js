// Mostrador Orbe para o Amazfit Bip 6 (tela 390×450, Zepp OS).
// Fundo preto, data em cima, hora grande (Comfortaa) com ":" no destaque e
// três anéis embaixo: passos, bateria e batimentos. Na tela sempre ligada (AOD)
// fica só a hora em cinza. As imagens saem de gerar-imagens.py.

const LARGURA = 390
const img = (p) => 'images/' + p
const numeros = (pasta) => Array.from({ length: 10 }, (_, i) => img(`${pasta}/${i}.png`))

const DIAS = ['SEG', 'TER', 'QUA', 'QUI', 'SEX', 'SÁB', 'DOM']
const MESES = ['JAN', 'FEV', 'MAR', 'ABR', 'MAI', 'JUN', 'JUL', 'AGO', 'SET', 'OUT', 'NOV', 'DEZ']

// Hora: 4 células de 86 px + ":" de 32 px = 376 px, centralizado
const CEL = 86
const DOIS_PONTOS = 32
const HORA_X = Math.round((LARGURA - (4 * CEL + DOIS_PONTOS)) / 2)
const HORA_Y = 104

// Anéis
const ANEL_Y = 318
const ANEL_R = 44
const ANEL_LINHA = 9
const ANEL_X = [75, 195, 315]
const VALOR_Y = ANEL_Y + ANEL_R + 14
const TRILHO = 0x262626

let dataTxt = null
let arcos = {}
let sensores = {}

function anel(i, cor, icone, larguraIcone, alturaIcone, tipo, invalido) {
  const cx = ANEL_X[i]
  hmUI.createWidget(hmUI.widget.ARC_PROGRESS, {
    center_x: cx, center_y: ANEL_Y, radius: ANEL_R,
    start_angle: -140, end_angle: 140,
    color: TRILHO, line_width: ANEL_LINHA, level: 100,
    show_level: hmUI.show_level.ONLY_NORMAL
  })
  const arco = hmUI.createWidget(hmUI.widget.ARC_PROGRESS, {
    center_x: cx, center_y: ANEL_Y, radius: ANEL_R,
    start_angle: -140, end_angle: 140,
    color: cor, line_width: ANEL_LINHA, level: 0,
    show_level: hmUI.show_level.ONLY_NORMAL
  })
  hmUI.createWidget(hmUI.widget.IMG, {
    x: cx - Math.round(larguraIcone / 2), y: ANEL_Y - Math.round(alturaIcone / 2),
    src: img(`icones/${icone}.png`),
    show_level: hmUI.show_level.ONLY_NORMAL
  })
  // Valor embaixo do anel (o sistema atualiza sozinho pelo "type")
  const opcoes = {
    x: cx - 60, y: VALOR_Y, w: 120,
    font_array: numeros('num'),
    h_space: 0,
    align_h: hmUI.align.CENTER_H,
    type: tipo,
    show_level: hmUI.show_level.ONLY_NORMAL
  }
  if (invalido) opcoes.invalid_image = img('num/traco.png')
  hmUI.createWidget(hmUI.widget.TEXT_IMG, opcoes)
  return arco
}

function nivel(valor, total) {
  if (!total || total <= 0) return 0
  return Math.max(0, Math.min(100, Math.round((valor / total) * 100)))
}

function atualizar() {
  const t = sensores.tempo
  if (t && dataTxt) {
    const dia = DIAS[((t.week || 1) - 1) % 7]
    dataTxt.setProperty(hmUI.prop.TEXT, `${dia}  ${t.day}  ${MESES[(t.month || 1) - 1]}`)
  }
  const p = sensores.passos
  if (p && arcos.passos) arcos.passos.setProperty(hmUI.prop.LEVEL, nivel(p.current, p.target || 8000))
  const b = sensores.bateria
  if (b && arcos.bateria) arcos.bateria.setProperty(hmUI.prop.LEVEL, nivel(b.current, 100))
  // Batimentos: o anel vai de 40 a 180 bpm
  const c = sensores.coracao
  if (c && arcos.coracao) arcos.coracao.setProperty(hmUI.prop.LEVEL, c.last > 0 ? nivel(c.last - 40, 140) : 0)
}

WatchFace({
  init_view() {
    hmUI.createWidget(hmUI.widget.FILL_RECT, { x: 0, y: 0, w: LARGURA, h: 450, color: 0x000000 })

    dataTxt = hmUI.createWidget(hmUI.widget.TEXT, {
      x: 0, y: 46, w: LARGURA, h: 40,
      color: 0xa8a8a8, text_size: 28,
      align_h: hmUI.align.CENTER_H, align_v: hmUI.align.CENTER_V,
      text: '',
      show_level: hmUI.show_level.ONLY_NORMAL
    })

    for (const [pasta, nivelTela] of [['hora', hmUI.show_level.ONLY_NORMAL], ['hora_aod', hmUI.show_level.ONLY_AOD]]) {
      const pontos = img(`${pasta}/dois_pontos.png`)
      hmUI.createWidget(hmUI.widget.IMG_TIME, {
        hour_zero: 1,
        hour_startX: HORA_X, hour_startY: HORA_Y,
        hour_array: numeros(pasta),
        hour_space: 0,
        hour_unit_sc: pontos, hour_unit_tc: pontos, hour_unit_en: pontos,
        hour_align: hmUI.align.LEFT,
        minute_zero: 1,
        minute_follow: 1,
        minute_startX: HORA_X + 2 * CEL + DOIS_PONTOS, minute_startY: HORA_Y,
        minute_array: numeros(pasta),
        minute_space: 0,
        minute_align: hmUI.align.LEFT,
        show_level: nivelTela
      })
    }

    arcos.passos = anel(0, 0xfe8019, 'passos', 24, 36, hmUI.data_type.STEP, false)
    arcos.bateria = anel(1, 0xb8bb26, 'bateria', 24, 33, hmUI.data_type.BATTERY, false)
    arcos.coracao = anel(2, 0xfb4934, 'coracao', 32, 30, hmUI.data_type.HEART, true)

    sensores.tempo = hmSensor.createSensor(hmSensor.id.TIME)
    sensores.passos = hmSensor.createSensor(hmSensor.id.STEP)
    sensores.bateria = hmSensor.createSensor(hmSensor.id.BATTERY)
    sensores.coracao = hmSensor.createSensor(hmSensor.id.HEART)
    sensores.passos.addEventListener(hmSensor.event.CHANGE, atualizar)
    sensores.bateria.addEventListener(hmSensor.event.CHANGE, atualizar)
    sensores.coracao.addEventListener(hmSensor.event.LAST, atualizar)

    // Ao acender a tela, relê tudo (a data muda à meia-noite)
    hmUI.createWidget(hmUI.widget.WIDGET_DELEGATE, {
      resume_call: atualizar
    })
    atualizar()
  },

  onInit() {},

  build() {
    this.init_view()
  },

  onDestroy() {}
})

// Conteúdo da ilha durante uma atividade passageira (Island.activity):
// volume, brilho, carregador, bateria fraca, notificação, captura, timer.
import QtQuick
import Quickshell
import Quickshell.Widgets
import "../services"

Item {
    id: root
    property var act: null
    readonly property string kind: act?.kind ?? ""

    implicitWidth: loader.item?.implicitWidth ?? 0
    implicitHeight: 34

    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property color green: ShellState.green
    readonly property color red: ShellState.red

    Loader {
        id: loader
        anchors.verticalCenter: parent.verticalCenter
        sourceComponent: root.kind === "volume" || root.kind === "brightness" ? levelView
                       : root.kind === "charging" || root.kind === "lowBattery" ? batteryView
                       : root.kind === "notif" ? notifView
                       : root.kind === "shot" ? shotView
                       : root.kind === "timerDone" ? timerView
                       : root.kind === "updates" || root.kind === "updated" ? updatesView
                       : root.kind === "recorded" ? recordedView
                       : root.kind === "focus" ? focusView
                       : root.kind === "event" ? eventView
                       : root.kind === "sharing" ? sharingView
                       : root.kind === "ocr" ? ocrView
                       : root.kind === "display" ? displayView
                       : root.kind === "lockKey" ? lockKeyView
                       : root.kind === "reminder" ? reminderView
                       : root.kind === "noteSaved" ? noteSavedView
                       : root.kind === "doctor" || root.kind === "recovered" ? doctorView
                       : root.kind === "rain" ? rainView
                       : root.kind === "cleaned" ? cleanedView
                       : root.kind === "pomodoro" ? pomodoroView
                       : root.kind === "device" ? deviceView
                       : root.kind === "usb" ? usbView
                       : root.kind === "sent" || root.kind === "dropHint" ? sendView
                       : root.kind === "greeting" ? greetingView
                       : root.kind === "nowplaying" ? playingView
                       : root.kind === "health" ? healthView
                       : root.kind === "weekly" ? weeklyView
                       : root.kind === "game" ? gameView : null
    }

    component Glyph: Text {
        font.family: root.iconFont
        anchors.verticalCenter: parent?.verticalCenter
    }
    component Label: Text {
        font.family: ShellState.uiFont
        font.pixelSize: 13
        color: ShellState.fg
        anchors.verticalCenter: parent?.verticalCenter
    }

    // ---- Volume / brilho: ícone, barra e número ----
    Component {
        id: levelView
        Row {
            id: lv
            spacing: 12
            readonly property real v: Math.max(0, Math.min(1, root.act?.value ?? 0))
            readonly property bool muted: root.act?.muted ?? false
            Glyph {
                width: 20
                horizontalAlignment: Text.AlignHCenter
                text: root.kind === "brightness"
                    ? (lv.v > 0.66 ? "󰃠" : lv.v > 0.33 ? "󰃟" : "󰃞")
                    : lv.muted ? "󰝟" : lv.v > 0.6 ? "󰕾" : lv.v > 0.2 ? "󰖀" : "󰕿"
                color: ShellState.fg
                font.pixelSize: 17
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 150; height: 5; radius: 2.5
                color: ShellState.s4
                Rectangle {
                    width: parent.width * lv.v
                    height: parent.height; radius: 2.5
                    color: lv.muted ? ShellState.textFaint : ShellState.accent
                    Behavior on width { SpringAnimation { spring: ShellState.springClose; damping: ShellState.dampClose; epsilon: 0.25 } }
                }
            }
            Label {
                width: 28
                horizontalAlignment: Text.AlignRight
                text: Math.round(lv.v * 100)
                color: lv.muted ? ShellState.textFaint : ShellState.fg
            }
        }
    }

    // ---- Carregador / bateria fraca ----
    Component {
        id: batteryView
        Row {
            id: bv
            readonly property bool low: root.kind === "lowBattery"
            readonly property color tint: low ? root.red : root.green
            readonly property real pct: Island.batPct
            Row {
                spacing: 6
                anchors.verticalCenter: parent.verticalCenter
                Glyph { text: bv.low ? "󰂃" : "󱐋"; color: bv.tint; font.pixelSize: 15 }
                Label { text: bv.low ? I18n.t("Bateria fraca") : I18n.t("Carregando"); color: bv.tint }
            }
            Item { width: 70; height: 1 }
            Row {
                spacing: 8
                anchors.verticalCenter: parent.verticalCenter
                Label { text: Math.round(bv.pct * 100) + "%" }
                // Bateria desenhada: enche ao aparecer
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    Rectangle {
                        id: shell
                        width: 26; height: 13; radius: 4
                        color: "transparent"
                        border.width: 1.5
                        border.color: "#80ffffff"
                        Rectangle {
                            x: 2.5; y: 2.5
                            height: shell.height - 5
                            radius: 2
                            color: bv.tint
                            width: 0
                            Component.onCompleted: width = (shell.width - 5) * Math.max(0.08, bv.pct)
                            Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
                        }
                    }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 2; height: 5; radius: 1; color: "#80ffffff" }
                }
            }
        }
    }

    // ---- Notificação nova: ícone do app, nome e resumo ----
    Component {
        id: notifView
        Row {
            spacing: 9
            IconImage {
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 20
                visible: status === Image.Ready
                source: {
                    const i = root.act?.icon ?? ""
                    return i === "" ? "" : i.startsWith("/") ? "file://" + i : i.includes("://") ? i : Quickshell.iconPath(i, true)
                }
            }
            Label { text: root.act?.app ?? ""; font.weight: Font.DemiBold }
            Label {
                width: Math.min(implicitWidth, 220)
                elide: Text.ElideRight
                text: root.act?.summary ?? ""
                color: ShellState.textDim
            }
        }
    }

    // ---- Captura de tela ----
    Component {
        id: shotView
        Row {
            spacing: 9
            Glyph { text: "󰄀"; color: ShellState.fg; font.pixelSize: 16 }
            Label { text: I18n.t("Captura salva") }
            ClippingRectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 34; height: 22; radius: ShellState.rXs
                color: ShellState.s4
                Image {
                    anchors.fill: parent
                    source: root.act?.path ? "file://" + root.act.path : ""
                    sourceSize.width: 68
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
        }
    }

    // ---- Atualizações encontradas / sistema atualizado ----
    Component {
        id: updatesView
        Row {
            spacing: 9
            readonly property bool done: root.kind === "updated"
            Glyph { text: parent.done ? "󰄬" : "󰚰"; color: parent.done ? root.green : ShellState.accent; font.pixelSize: 16 }
            Label {
                text: parent.done ? I18n.t("Sistema atualizado")
                    : (root.act?.count ?? 0) + " " + ((root.act?.count ?? 0) === 1 ? I18n.t("atualização") : I18n.t("atualizações"))
                font.weight: Font.DemiBold
            }
            Label { visible: !parent.done; text: I18n.t("toque para atualizar"); color: ShellState.textDim; font.pixelSize: 12 }
        }
    }

    // ---- Compromisso chegando ----
    Component {
        id: eventView
        Row {
            spacing: 9
            readonly property int mins: root.act?.minutes ?? 0
            readonly property int ending: root.act?.ending ?? 0
            readonly property bool hasLink: (root.act?.link ?? "") !== "" && ending === 0
            Glyph { text: "󰃭"; color: parent.ending > 0 ? ShellState.orange : parent.mins > 0 ? ShellState.accent : root.green; font.pixelSize: 16 }
            Label {
                width: Math.min(implicitWidth, 220)
                elide: Text.ElideRight
                // Compartilhando a tela: sem o nome do compromisso
                text: ScreenShare.active ? I18n.t("Compromisso") : (root.act?.title ?? "")
                font.weight: Font.DemiBold
            }
            Label {
                text: parent.ending > 0 ? I18n.t("termina em") + " " + parent.ending + " min"
                    : parent.mins > 0 ? I18n.t("em ") + parent.mins + " min" : I18n.t("agora")
                color: parent.ending > 0 ? ShellState.orange : parent.mins > 0 ? ShellState.textDim : root.green
                font.pixelSize: 12
            }
            // Link da reunião: um toque na ilha entra
            Rectangle {
                visible: parent.hasLink
                anchors.verticalCenter: parent.verticalCenter
                width: joinText.implicitWidth + 20; height: 24; radius: 12
                color: root.green
                Label {
                    id: joinText
                    anchors.centerIn: parent
                    text: I18n.t("Entrar")
                    color: "#000000"
                    font.pixelSize: 12; font.bold: true
                }
            }
        }
    }

    // ---- Orbe Doctor (problema novo) / a ilha foi reaberta ----
    Component {
        id: doctorView
        Row {
            spacing: 9
            readonly property bool recovered: root.kind === "recovered"
            readonly property bool error: root.act?.level === "error"
            Glyph {
                text: parent.recovered ? "󰑓" : "󰀦"
                color: parent.recovered ? ShellState.accent : parent.error ? root.red : ShellState.orange
                font.pixelSize: 16
            }
            Label {
                width: Math.min(implicitWidth, 300)
                elide: Text.ElideRight
                text: parent.recovered ? (root.act?.hang ? I18n.t("A ilha travou e foi reaberta") : I18n.t("A ilha fechou e foi reaberta"))
                                       : root.act?.name ?? ""
                font.weight: Font.DemiBold
            }
            Label {
                visible: !parent.recovered
                width: Math.min(implicitWidth, 220)
                elide: Text.ElideRight
                text: (root.act?.detail ?? "") + ((root.act?.more ?? 0) > 0 ? " · +" + root.act.more : "")
                color: ShellState.textDim
                font.pixelSize: 12
            }
        }
    }

    // ---- Nota rápida salva ----
    Component {
        id: noteSavedView
        Row {
            spacing: 9
            Glyph { text: "󰎚"; color: ShellState.accent; font.pixelSize: 16 }
            Label { text: I18n.t("Nota salva"); font.weight: Font.DemiBold }
            Label {
                width: Math.min(implicitWidth, 240)
                elide: Text.ElideRight
                text: root.act?.text ?? ""
                color: ShellState.textDim
                font.pixelSize: 12
            }
        }
    }

    // ---- Lembrete: marcado / chegou a hora ----
    Component {
        id: reminderView
        Row {
            spacing: 9
            readonly property bool scheduled: root.act?.scheduled ?? false
            Glyph { text: "󰀠"; color: parent.scheduled ? ShellState.accent : ShellState.orange; font.pixelSize: 16 }
            Label {
                width: Math.min(implicitWidth, 260)
                elide: Text.ElideRight
                text: root.act?.text ?? ""
                font.weight: Font.DemiBold
            }
            Label {
                visible: parent.scheduled
                text: Reminders.when(root.act?.at ?? 0)
                color: ShellState.textDim
                font.pixelSize: 12
            }
        }
    }

    // ---- Monitor externo: conectou / duplicando / estendendo ----
    Component {
        id: displayView
        Row {
            spacing: 9
            readonly property bool connected: root.act?.connected ?? false
            readonly property bool mirror: root.act?.mirror ?? false
            Glyph { text: parent.mirror ? "󰍺" : "󰍹"; color: ShellState.accent; font.pixelSize: 16 }
            Label {
                width: Math.min(implicitWidth, 220)
                elide: Text.ElideRight
                text: root.act?.name ?? ""
                font.weight: Font.DemiBold
            }
            Label {
                text: parent.connected ? I18n.t("toque para duplicar a tela")
                    : parent.mirror ? I18n.t("duplicando a tela") : I18n.t("estendendo a tela")
                color: ShellState.textDim
                font.pixelSize: 12
            }
        }
    }

    // ---- Caps Lock / Num Lock ----
    Component {
        id: lockKeyView
        Row {
            spacing: 9
            readonly property bool caps: root.act?.which !== "numLock"
            readonly property bool on: root.act?.on ?? false
            Glyph {
                text: parent.caps ? "󰘲" : "󰎠"
                color: parent.on ? ShellState.accent : ShellState.textFaint
                font.pixelSize: 16
            }
            Label {
                text: parent.caps ? "Caps Lock" : "Num Lock"
                font.weight: Font.DemiBold
            }
            Label {
                text: parent.on ? I18n.t("ligado") : I18n.t("desligado")
                color: parent.on ? ShellState.accent : ShellState.textDim
                font.pixelSize: 12
            }
        }
    }

    // ---- Texto copiado de uma imagem (OCR) ----
    Component {
        id: ocrView
        Row {
            spacing: 9
            readonly property int chars: root.act?.chars ?? 0
            Glyph { text: parent.chars ? "󰊄" : "󰀦"; color: parent.chars ? root.green : ShellState.orange; font.pixelSize: 16 }
            Label {
                text: parent.chars ? I18n.t("Texto copiado") : I18n.t("Nenhum texto encontrado")
                font.weight: Font.DemiBold
            }
            Label {
                visible: parent.chars > 0
                text: parent.chars + " " + I18n.t("caracteres")
                color: ShellState.textDim
                font.pixelSize: 12
            }
        }
    }

    // ---- Compartilhando a tela: o que fica escondido ----
    Component {
        id: sharingView
        Row {
            spacing: 9
            readonly property bool on: root.act?.on ?? false
            Glyph { text: parent.on ? "󰍹" : "󰶐"; color: parent.on ? ShellState.blue : ShellState.fg; font.pixelSize: 16 }
            Label {
                text: parent.on ? I18n.t("Tela compartilhada") : I18n.t("Compartilhamento encerrado")
                font.weight: Font.DemiBold
            }
            Label {
                visible: parent.on
                text: I18n.t("notificações e agenda ocultas")
                color: ShellState.textDim
                font.pixelSize: 12
            }
        }
    }

    // ---- "Bom dia, Tiago · 24° · 3 compromissos, o 1º às 8:00" ----
    Component {
        id: greetingView
        Row {
            spacing: 9
            Glyph { visible: text !== ""; text: root.act?.glyph ?? ""; color: ShellState.accent; font.pixelSize: 16 }
            Label { text: (root.act?.hello ?? "") + ((root.act?.name ?? "") ? ", " + root.act.name : ""); font.weight: Font.DemiBold }
            Label {
                color: ShellState.textDim
                text: {
                    const a = root.act ?? {}
                    const parts = []
                    if (a.temp !== undefined && a.temp !== null) parts.push(a.temp + "°")
                    if (a.count > 0) {
                        const t = a.first.toLocaleTimeString(I18n.locale, ShellState.clock24 ? "HH:mm" : "h:mm AP")
                        parts.push(a.count + " " + (a.count === 1 ? I18n.t("compromisso hoje") : I18n.t("compromissos hoje"))
                                   + ", " + I18n.t("o 1º às") + " " + t)
                    } else if (Info.calendarConfigured) {
                        parts.push(I18n.t("agenda livre hoje"))
                    }
                    return parts.join(" · ")
                }
            }
        }
    }

    // ---- Saiu do modo jogo: quanto tempo jogou ----
    Component {
        id: gameView
        Row {
            spacing: 9
            Glyph { text: "󰊴"; color: ShellState.accent; font.pixelSize: 16 }
            Label {
                width: Math.min(implicitWidth, 200)
                elide: Text.ElideRight
                text: root.act?.name ?? ""
                font.weight: Font.DemiBold
            }
            Label {
                text: ScreenTime.fmt((root.act?.played ?? 0) / 1000) + " " + I18n.t("jogando")
                color: ShellState.textDim; font.pixelSize: 12
            }
        }
    }

    // ---- Resumo da semana (sexta à tarde) ----
    Component {
        id: weeklyView
        Row {
            spacing: 9
            Glyph { text: "󱎫"; color: ShellState.accent; font.pixelSize: 16 }
            Label { text: I18n.t("Esta semana"); font.weight: Font.DemiBold }
            Label {
                color: ShellState.textDim
                text: {
                    const a = root.act ?? {}
                    const parts = []
                    if (a.events > 0) parts.push(a.events + " " + (a.events === 1 ? I18n.t("compromisso") : I18n.t("compromissos")))
                    parts.push(ScreenTime.fmt(a.secs ?? 0) + " " + I18n.t("no computador"))
                    if (a.top) parts.push(I18n.t("mais usado:") + " " + a.top)
                    return parts.join(" · ")
                }
            }
        }
    }

    // ---- Checagem depois da atualização ----
    Component {
        id: healthView
        Row {
            spacing: 9
            readonly property bool running: root.act?.running ?? false
            readonly property bool ok: root.act?.ok ?? false
            Glyph {
                text: parent.running ? "󰑓" : parent.ok ? "󰄬" : "󰀦"
                color: parent.running ? ShellState.accent : parent.ok ? root.green : root.red
                font.pixelSize: 16
                RotationAnimation on rotation { running: parent.parent.running; loops: Animation.Infinite; from: 0; to: 360; duration: 1200 }
            }
            Label {
                text: parent.running ? I18n.t("Conferindo o sistema…")
                    : parent.ok ? I18n.t("Tudo certo depois da atualização")
                    : I18n.t("Problema depois da atualização")
                font.weight: Font.DemiBold
            }
            Label {
                visible: !parent.running && text !== ""
                width: Math.min(implicitWidth, 260)
                elide: Text.ElideRight
                text: parent.ok ? (root.act?.notes?.[0] ?? "") : (root.act?.failed ?? []).join(", ") + " · " + I18n.t("toque para ver")
                color: parent.ok ? ShellState.textDim : "#ffb4ab"
                font.pixelSize: 12
            }
        }
    }

    // ---- Música nova tocando: capa, título e artista ----
    Component {
        id: playingView
        Row {
            spacing: 9
            ClippingRectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 22; radius: ShellState.rXs
                color: ShellState.s4
                Image {
                    anchors.fill: parent
                    source: root.act?.art ?? ""
                    sourceSize.width: 44
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
            Label {
                width: Math.min(implicitWidth, 220)
                elide: Text.ElideRight
                text: root.act?.title ?? ""
                font.weight: Font.DemiBold
            }
            Label {
                visible: text !== ""
                width: Math.min(implicitWidth, 140)
                elide: Text.ElideRight
                text: root.act?.artist ?? ""
                color: ShellState.textDim
                font.pixelSize: 12
            }
        }
    }

    // ---- Celular / fone conectou (ou bateria baixa) ----
    Component {
        id: deviceView
        Row {
            spacing: 9
            readonly property string k: root.act?.dev ?? ""
            readonly property int bat: root.act?.battery ?? -1
            readonly property bool low: root.act?.low ?? false
            Glyph {
                text: parent.k === "phone" ? "󰄜" : /speaker/.test(parent.k) ? "󰓃" : /headset|headphone|audio/.test(parent.k) ? "󰋋" : "󰂯"
                color: parent.low ? root.red : ShellState.fg
                font.pixelSize: 16
            }
            Label {
                width: Math.min(implicitWidth, 200)
                elide: Text.ElideRight
                text: root.act?.name ?? ""
                font.weight: Font.DemiBold
            }
            // Bateria: número + pilha que enche
            Row {
                visible: parent.bat >= 0
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Label {
                    text: parent.parent.bat + "%"
                    color: parent.parent.low ? root.red : parent.parent.bat > 20 ? root.green : root.red
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22; height: 11; radius: 3.5
                    color: "transparent"
                    border.width: 1.4; border.color: "#80ffffff"
                    Rectangle {
                        x: 2; y: 2
                        height: parent.height - 4; radius: 1.5
                        width: (parent.width - 4) * Math.max(0.08, parent.parent.parent.bat / 100)
                        color: parent.parent.parent.bat > 20 ? root.green : root.red
                    }
                }
            }
        }
    }

    // ---- Pendrive: plugou (toque abre), removido, pode tirar ----
    Component {
        id: usbView
        Row {
            spacing: 9
            readonly property bool removed: root.act?.removed ?? false
            readonly property bool safe: root.act?.safe ?? false
            Glyph {
                text: parent.safe ? "󰄬" : root.act?.encrypted ? "󰯄" : "󰕓"
                color: parent.safe ? root.green : ShellState.fg
                font.pixelSize: 16
            }
            Label {
                width: Math.min(implicitWidth, 180)
                elide: Text.ElideRight
                text: root.act?.name ?? ""
                font.weight: Font.DemiBold
            }
            Label {
                text: parent.safe ? I18n.t("pode tirar")
                    : parent.removed ? I18n.t("removido")
                    : (root.act?.size ? root.act.size + " · " : "") + (root.act?.encrypted ? I18n.t("toque para destrancar") : I18n.t("toque para abrir"))
                color: "#b3ffffff"
            }
        }
    }

    // ---- Arquivos para o celular ----
    Component {
        id: sendView
        Row {
            spacing: 9
            readonly property bool hint: root.kind === "dropHint"
            Glyph { text: parent.hint ? "󰄜" : "󰄬"; color: parent.hint ? ShellState.accent : root.green; font.pixelSize: 16 }
            Label {
                text: parent.hint ? I18n.t("Solte para enviar ao ") + (root.act?.name ?? "")
                                  : I18n.t("Enviado para ") + (root.act?.name ?? "")
                font.weight: Font.DemiBold
            }
        }
    }

    // ---- Pomodoro: troca de fase ----
    Component {
        id: pomodoroView
        Row {
            spacing: 9
            readonly property bool rest: root.act?.phase === "break"
            Glyph { text: parent.rest ? "󰅶" : "󱎫"; color: parent.rest ? root.green : ShellState.accent; font.pixelSize: 16 }
            Label { text: parent.rest ? I18n.t("Hora da pausa") : I18n.t("De volta ao foco"); font.weight: Font.DemiBold }
            Label { text: (root.act?.minutes ?? 0) + " min"; color: ShellState.textDim; font.pixelSize: 12 }
        }
    }

    // ---- Limpeza semanal ----
    Component {
        id: cleanedView
        Row {
            spacing: 9
            readonly property real mb: (root.act?.bytes ?? 0) / 1048576
            Glyph { text: "󰃢"; color: root.green; font.pixelSize: 16 }
            Label {
                text: I18n.t("Liberados") + " " + (mb >= 1024 ? (mb / 1024).toLocaleString(I18n.locale, "f", 1) + " GB" : Math.round(mb) + " MB")
                font.weight: Font.DemiBold
            }
            Label { text: I18n.t("limpeza semanal"); color: ShellState.textDim; font.pixelSize: 12 }
        }
    }

    // ---- Chuva chegando ----
    Component {
        id: rainView
        Row {
            spacing: 9
            Glyph { text: "󰖗"; color: ShellState.cyan; font.pixelSize: 16 }
            Label { text: (root.act?.desc ?? "") + " " + I18n.t("às") + " " + (root.act?.time ?? ""); font.weight: Font.DemiBold }
            Label { text: (root.act?.prob ?? 0) + "%"; color: ShellState.textDim; font.pixelSize: 12 }
        }
    }

    // ---- Modo de foco ligado/desligado ----
    Component {
        id: focusView
        Row {
            spacing: 9
            readonly property bool on: (root.act?.mode ?? "off") !== "off"
            Glyph {
                text: parent.on ? (Focus.modes[root.act.mode]?.glyph ?? "") : "󰂚"
                color: parent.on ? ShellState.accent : ShellState.textDim
                font.pixelSize: 16
            }
            Label {
                text: parent.on ? I18n.t("Foco: ") + (Focus.modes[root.act.mode]?.name ?? "") : I18n.t("Foco desligado")
                font.weight: Font.DemiBold
            }
        }
    }

    // ---- Gravação de tela salva ----
    Component {
        id: recordedView
        Row {
            spacing: 9
            Glyph { text: "󰕧"; color: ShellState.fg; font.pixelSize: 16 }
            Label { text: I18n.t("Gravação salva"); font.weight: Font.DemiBold }
            Label { text: I18n.t("toque para abrir"); color: ShellState.textDim; font.pixelSize: 12 }
        }
    }

    // ---- Timer acabou (fica até clicar) ----
    Component {
        id: timerView
        Row {
            spacing: 10
            Glyph {
                text: "󱎫"
                color: ShellState.accent
                font.pixelSize: 16
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.3; duration: 500 }
                    NumberAnimation { to: 1; duration: 500 }
                }
            }
            Label { text: I18n.t("Tempo esgotado"); font.weight: Font.DemiBold }
            Label { text: I18n.t("clique para parar"); color: ShellState.textDim; font.pixelSize: 12 }
        }
    }
}

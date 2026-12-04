// Diálogos do app Arquivos: renomear, compactar, abrir com, propriedades e
// apagar definitivamente. Aparecem num cartão por cima; Esc fecha.
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

Item {
    id: dl
    property var fm
    visible: fm.dialog !== ""
    z: 85
    readonly property var d: fm.dialogData

    Rectangle { anchors.fill: parent; color: Finder.bg; opacity: 0.6 }
    MouseArea { anchors.fill: parent; onClicked: dl.fm.closeDialog() }

    component Btn: Rectangle {
        id: b
        property string label
        property bool primary: false
        property bool danger: false
        signal activated()
        implicitWidth: bt.implicitWidth + 32; implicitHeight: 38; radius: 19
        color: danger ? (ba.containsMouse ? Finder.red : Finder.red)
             : primary ? (ba.containsMouse ? Qt.darker(Finder.accent, 1.12) : Finder.accent)
             : (ba.containsMouse ? Finder.s4 : Finder.s2)
        Text { id: bt; anchors.centerIn: parent; text: b.label; color: b.danger ? Finder.fg : b.primary ? Finder.accentText : Finder.fg; font.family: dl.fm.font; font.pixelSize: 13; font.bold: true }
        MouseArea { id: ba; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.activated() }
    }
    component Field: Rectangle {
        id: fld
        property alias input: ti
        signal down()
        signal up()
        signal tab()
        Layout.fillWidth: true
        implicitHeight: 42; radius: 21
        color: Finder.s0
        border.width: 1; border.color: ti.activeFocus ? Finder.accent : Finder.s3
        TextInput {
            id: ti
            anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
            verticalAlignment: TextInput.AlignVCenter
            color: Finder.fg; selectionColor: Finder.accent; selectedTextColor: Finder.accentText
            font.family: dl.fm.font; font.pixelSize: 14; clip: true
            selectByMouse: true
            Keys.onEscapePressed: dl.fm.closeDialog()
            Keys.onDownPressed: fld.down()
            Keys.onUpPressed: fld.up()
            Keys.onTabPressed: fld.tab()
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: dl.fm.dialog === "ai" ? Math.min(640, dl.width - 60) : dl.fm.dialog === "batch" || dl.fm.dialog === "info" ? 480 : 440
        height: body.implicitHeight + 44
        radius: 28
        color: Finder.s1
        border.width: 1; border.color: Finder.s2
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: body
            x: 22; y: 22
            width: parent.width - 44
            spacing: 14

            Text {
                visible: dl.fm.dialog !== "info"
                Layout.fillWidth: true; wrapMode: Text.Wrap
                text: ({ rename: I18n.t("Renomear"), compress: I18n.t("Compactar"), openwith: I18n.t("Abrir com"),
                         delete: dl.d === "all" ? I18n.t("Esvaziar a lixeira?") : I18n.t("Apagar definitivamente?"),
                         conflict: dl.d?.conflicts?.length > 1 ? dl.d.conflicts.length + I18n.t(" itens com o mesmo nome já existem aqui")
                                 : I18n.t("Já existe um item chamado “") + (dl.d?.conflicts?.[0]?.name ?? "") + I18n.t("” neste local"),
                         batch: I18n.t("Renomear ") + (Array.isArray(dl.d) ? dl.d.length : 0) + I18n.t(" itens"),
                         luks: I18n.t("Destravar “") + (dl.d?.vol?.name ?? "") + "”",
                         goto: I18n.t("Ir para a pasta"), connect: I18n.t("Conectar ao servidor"), savesearch: I18n.t("Salvar busca"),
                         extension: I18n.t("Mudar a extensão?"), tagname: dl.d?.id ? I18n.t("Renomear etiqueta") : I18n.t("Nova etiqueta"), folderlook: I18n.t("Personalizar pasta"),
                         ai: "󰚩  " + (dl.d?.paths?.length > 1 ? dl.d.paths.length + I18n.t(" itens") : (dl.d?.paths?.[0] ?? "").split("/").pop()) })[dl.fm.dialog] ?? ""
                color: Finder.fg; font.family: dl.fm.font; font.pixelSize: 17; font.bold: true
            }

            // ---- Conflito ao copiar/mover ----
            Text {
                visible: dl.fm.dialog === "conflict"
                Layout.fillWidth: true; wrapMode: Text.Wrap
                text: (dl.d?.move ? I18n.t("Deseja substituir pelo que você está movendo?") : I18n.t("Deseja substituir pelo que você está copiando?"))
                      + I18n.t(" O item antigo vai para a Lixeira.")
                color: Finder.fgSoft; font.family: dl.fm.font; font.pixelSize: 13
            }
            Text {
                visible: dl.fm.dialog === "conflict" && (dl.d?.conflicts?.length ?? 0) > 1
                Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight
                text: (dl.d?.conflicts ?? []).map(c => c.name).join(", ")
                color: Finder.text2; font.family: dl.fm.font; font.pixelSize: 12
            }

            // ---- Mudar extensão ----
            Text {
                visible: dl.fm.dialog === "extension"
                Layout.fillWidth: true; wrapMode: Text.Wrap
                readonly property string oldExt: dl.fm.dialog === "extension" ? dl.d.entry.name.split(".").pop() : ""
                readonly property string newExt: dl.fm.dialog === "extension" && dl.d.name.lastIndexOf(".") > 0 ? dl.d.name.split(".").pop() : ""
                text: newExt ? I18n.t("Mudar de “.") + oldExt + I18n.t("” para “.") + newExt + I18n.t("” pode fazer o arquivo abrir em outro app.")
                             : I18n.t("Tirar a extensão “.") + oldExt + I18n.t("” pode fazer o arquivo não abrir mais no app certo.")
                color: Finder.fgSoft; font.family: dl.fm.font; font.pixelSize: 13
            }

            // ---- Renomear vários (como o do Finder) ----
            ColumnLayout {
                visible: dl.fm.dialog === "batch"
                Layout.fillWidth: true
                spacing: 10
                Row {
                    spacing: 6
                    Repeater {
                        model: [["replace", I18n.t("Substituir texto")], ["add", I18n.t("Adicionar texto")], ["format", I18n.t("Formatar")]]
                        Rectangle {
                            required property var modelData
                            readonly property bool sel: dl.bMode === modelData[0]
                            width: bmT.implicitWidth + 24; height: 30; radius: 8
                            color: sel ? Finder.accent : Finder.s2
                            Text { id: bmT; anchors.centerIn: parent; text: parent.modelData[1]; color: parent.sel ? Finder.accentText : Finder.fg; font.family: dl.fm.font; font.pixelSize: 12 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: dl.bMode = parent.modelData[0] }
                        }
                    }
                }
                Field { id: bA; Layout.fillWidth: true; input.onTextChanged: dl.bTick++; input.onAccepted: dl.batchNow()
                    Text { anchors.verticalCenter: parent.verticalCenter; x: 16; visible: !bA.input.text; color: Finder.text3; font.family: dl.fm.font; font.pixelSize: 14
                        text: dl.bMode === "replace" ? I18n.t("Encontrar") : dl.bMode === "add" ? I18n.t("Texto a adicionar") : I18n.t("Nome personalizado (ex.: Foto)") } }
                Field { id: bB; visible: dl.bMode !== "add"; Layout.fillWidth: true; input.onTextChanged: dl.bTick++; input.onAccepted: dl.batchNow()
                    Text { anchors.verticalCenter: parent.verticalCenter; x: 16; visible: !bB.input.text; color: Finder.text3; font.family: dl.fm.font; font.pixelSize: 14
                        text: dl.bMode === "replace" ? I18n.t("Substituir por") : I18n.t("Começar em (número)") } }
                Row {
                    visible: dl.bMode !== "replace"
                    spacing: 6
                    Repeater {
                        model: dl.bMode === "add" ? [["after", I18n.t("Depois do nome")], ["before", I18n.t("Antes do nome")]]
                                                  : [["index", I18n.t("Nome e número")], ["counter", I18n.t("Nome e 001")], ["date", I18n.t("Nome e data")]]
                        Rectangle {
                            required property var modelData
                            readonly property bool sel: dl.bWhere === modelData[0]
                            width: bwT.implicitWidth + 20; height: 28; radius: 8
                            color: sel ? Qt.alpha(Finder.accent, 0.25) : Finder.s2
                            border.width: sel ? 1 : 0; border.color: Finder.accent
                            Text { id: bwT; anchors.centerIn: parent; text: parent.modelData[1]; color: Finder.fg; font.family: dl.fm.font; font.pixelSize: 12 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { dl.bWhere = parent.modelData[0]; dl.bTick++ } }
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true; elide: Text.ElideMiddle
                    text: I18n.t("Exemplo: ") + (dl.batchPlan()[0]?.[1] ?? "")
                    color: Finder.text2; font.family: dl.fm.font; font.pixelSize: 12
                }
            }

            // ---- Ir para a pasta (Ctrl+Shift+G) ----
            Field {
                id: gotoField
                visible: dl.fm.dialog === "goto"
                input.onTextEdited: dl.fm.request("complete", { prefix: input.text }, r => dl.suggest = r, () => dl.suggest = [])
                input.onAccepted: { const t = dl.suggestIdx >= 0 && dl.suggest[dl.suggestIdx] ? dl.suggest[dl.suggestIdx] : input.text; dl.fm.closeDialog(); dl.fm.goToPath(t) }
                onDown: dl.suggestIdx = Math.min(dl.suggest.length - 1, dl.suggestIdx + 1)
                onUp: dl.suggestIdx = Math.max(-1, dl.suggestIdx - 1)
                onTab: if (dl.suggest.length) { input.text = (dl.suggest[Math.max(0, dl.suggestIdx)]).replace(dl.fm.home, "~") + "/"; dl.suggestIdx = -1; input.textEdited() }
            }
            Column {
                visible: dl.fm.dialog === "goto" && dl.suggest.length > 0
                Layout.fillWidth: true
                Repeater {
                    model: dl.fm.dialog === "goto" ? dl.suggest : []
                    Rectangle {
                        required property string modelData
                        required property int index
                        width: parent.width; height: 30; radius: 8
                        color: index === dl.suggestIdx ? Finder.accent : sgA.containsMouse ? Finder.s2 : "transparent"
                        Text {
                            x: 12; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 24; elide: Text.ElideMiddle
                            text: "󰉋  " + parent.modelData.replace(dl.fm.home, "~")
                            color: index === dl.suggestIdx ? Finder.accentText : Finder.fg; font.family: dl.fm.font; font.pixelSize: 13
                        }
                        MouseArea { id: sgA; anchors.fill: parent; hoverEnabled: true; onClicked: { const p = parent.modelData; dl.fm.closeDialog(); dl.fm.navigate(p) } }
                    }
                }
            }
            Text {
                visible: dl.fm.dialog === "goto"
                text: I18n.t("Tab completa · ↑↓ escolhe · também aceita smb://, sftp://…")
                color: Finder.text3; font.family: dl.fm.font; font.pixelSize: 12
            }

            // ---- Disco criptografado (LUKS) ----
            Text {
                visible: dl.fm.dialog === "luks"
                Layout.fillWidth: true; wrapMode: Text.Wrap
                text: I18n.t("Este disco é criptografado. Digite a senha para abrir.")
                color: Finder.fgSoft; font.family: dl.fm.font; font.pixelSize: 13
            }
            Field {
                id: luksField
                visible: dl.fm.dialog === "luks"
                input.echoMode: TextInput.Password
                input.enabled: !(dl.d?.busy ?? false)
                input.onAccepted: dl.unlockNow()
                Text { anchors.verticalCenter: parent.verticalCenter; x: 16; visible: !luksField.input.text; text: I18n.t("Senha do disco"); color: Finder.text3; font.family: dl.fm.font; font.pixelSize: 14 }
            }
            Text {
                visible: dl.fm.dialog === "luks" && ((dl.d?.wrong ?? false) || (dl.d?.busy ?? false))
                text: dl.d?.busy ? I18n.t("Destravando…") : I18n.t("Senha incorreta. Tente de novo.")
                color: dl.d?.busy ? Finder.text2 : Finder.red; font.family: dl.fm.font; font.pixelSize: 12
            }
            Row {
                visible: dl.fm.dialog === "luks"
                spacing: 8
                Rectangle {
                    width: 18; height: 18; radius: 5; anchors.verticalCenter: parent.verticalCenter
                    color: dl.luksRemember ? Finder.accent : "transparent"
                    border.width: dl.luksRemember ? 0 : 1.5; border.color: Finder.text3
                    Text { anchors.centerIn: parent; visible: dl.luksRemember; text: "✓"; color: Finder.accentText; font.pixelSize: 12; font.bold: true }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Lembrar a senha até eu sair da sessão"); color: Finder.fg; font.family: dl.fm.font; font.pixelSize: 13 }
                TapHandler { onTapped: dl.luksRemember = !dl.luksRemember }
            }

            // ---- Conectar ao servidor (Ctrl+K) ----
            Field { id: srvField; visible: dl.fm.dialog === "connect"; input.onAccepted: dl.connectNow() }
            Text {
                visible: dl.fm.dialog === "connect" && !dl.d?.needAuth
                Layout.fillWidth: true; wrapMode: Text.Wrap
                text: I18n.t("Exemplos: smb://servidor/pasta · sftp://usuario@192.168.0.10 · ftp://… · davs://…")
                color: Finder.text3; font.family: dl.fm.font; font.pixelSize: 12
            }
            Text {
                visible: dl.fm.dialog === "connect" && (dl.d?.needAuth ?? false)
                text: I18n.t("Este servidor pede usuário e senha:")
                color: Finder.fgSoft; font.family: dl.fm.font; font.pixelSize: 13
            }
            Field { id: userField; visible: dl.fm.dialog === "connect" && (dl.d?.needAuth ?? false); input.onAccepted: passField.input.forceActiveFocus()
                Text { anchors.verticalCenter: parent.verticalCenter; x: 16; visible: !userField.input.text; text: I18n.t("Usuário"); color: Finder.text3; font.family: dl.fm.font; font.pixelSize: 14 } }
            Field { id: passField; visible: dl.fm.dialog === "connect" && (dl.d?.needAuth ?? false); input.echoMode: TextInput.Password; input.onAccepted: dl.connectNow()
                Text { anchors.verticalCenter: parent.verticalCenter; x: 16; visible: !passField.input.text; text: I18n.t("Senha"); color: Finder.text3; font.family: dl.fm.font; font.pixelSize: 14 } }
            Column {
                visible: dl.fm.dialog === "connect" && dl.fm.recentServers.length > 0
                Layout.fillWidth: true
                Text { text: I18n.t("Servidores recentes"); color: Finder.text2; font.family: dl.fm.font; font.pixelSize: 12; bottomPadding: 4 }
                Repeater {
                    model: dl.fm.dialog === "connect" ? dl.fm.recentServers : []
                    Rectangle {
                        required property string modelData
                        width: parent.width; height: 30; radius: 8
                        color: rsA.containsMouse ? Finder.s2 : "transparent"
                        Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: "󰒋  " + parent.modelData; color: Finder.fg; font.family: dl.fm.font; font.pixelSize: 13 }
                        MouseArea { id: rsA; anchors.fill: parent; hoverEnabled: true; onClicked: srvField.input.text = parent.modelData; onDoubleClicked: dl.connectNow() }
                    }
                }
            }

            // ---- IA: resumo / pergunta ----
            Field {
                id: aiField
                visible: dl.fm.dialog === "ai"
                input.onAccepted: if (input.text.trim()) dl.fm.runAI(input.text.trim())
                Text { anchors.verticalCenter: parent.verticalCenter; x: 16; visible: !aiField.input.text; text: I18n.t("Pergunte algo sobre o arquivo e aperte Enter"); color: Finder.text3; font.family: dl.fm.font; font.pixelSize: 14 }
            }
            Row {
                visible: dl.fm.dialog === "ai" && !(dl.d?.loading ?? false) && !(dl.d?.text ?? "")
                spacing: 6
                Repeater {
                    model: [I18n.t("Resuma"), I18n.t("Quais são as datas e prazos?"), I18n.t("Liste as tarefas"), I18n.t("Traduza para o português")]
                    Rectangle {
                        required property string modelData
                        width: aiS.implicitWidth + 20; height: 28; radius: 14
                        color: aiSA.containsMouse ? Finder.s3 : Finder.s2
                        Text { id: aiS; anchors.centerIn: parent; text: parent.modelData; color: Finder.fg; font.family: dl.fm.font; font.pixelSize: 12 }
                        MouseArea { id: aiSA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { aiField.input.text = parent.modelData; dl.fm.runAI(parent.modelData) } }
                    }
                }
            }
            Text {
                visible: dl.fm.dialog === "ai" && (dl.d?.loading ?? false)
                text: I18n.t("Lendo o arquivo e pensando…")
                color: Finder.text2; font.family: dl.fm.font; font.pixelSize: 13
            }
            Flickable {
                visible: dl.fm.dialog === "ai" && ((dl.d?.text ?? "") !== "" || (dl.d?.error ?? "") !== "")
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(aiOut.implicitHeight, dl.height * 0.5)
                contentHeight: aiOut.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                TextEdit {
                    id: aiOut
                    width: parent.width
                    readOnly: true; selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.MarkdownText
                    text: dl.d?.error ? "⚠ " + dl.d.error : (dl.d?.text ?? "")
                    color: dl.d?.error ? Finder.red : Finder.fg
                    font.family: dl.fm.font; font.pixelSize: 13
                    selectionColor: Finder.accent; selectedTextColor: Finder.accentText
                }
            }

            // ---- Personalizar pasta: cor e símbolo (macOS 26) ----
            Row {
                visible: dl.fm.dialog === "folderlook"
                spacing: 8
                Repeater {
                    model: Finder.folderColors
                    Image {
                        required property string modelData
                        width: 40; height: 40
                        sourceSize: Qt.size(80, 80)
                        source: "file:///usr/share/icons/MacTahoe-" + modelData + (Finder.light ? "" : "-dark") + "/places/scalable/folder.svg"
                        Rectangle {
                            anchors.fill: parent; anchors.margins: -3; radius: 8; color: "transparent"
                            border.width: 2
                            border.color: (dl.fm.dialog === "folderlook" && (dl.fm.folderLooks[dl.d[0]]?.color ?? "blue") === parent.modelData) ? Finder.accent : "transparent"
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: dl.fm.setFolderLook(dl.d, { color: parent.modelData === "blue" ? "" : parent.modelData }) }
                    }
                }
            }
            Text { visible: dl.fm.dialog === "folderlook"; text: I18n.t("Símbolo (emoji):"); color: Finder.text2; font.family: dl.fm.font; font.pixelSize: 12 }
            Flow {
                visible: dl.fm.dialog === "folderlook"
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: ["", "📚", "🎓", "💼", "📝", "📷", "🎵", "🎬", "💰", "🏠", "⭐", "❤️", "🔒", "🧾", "📦", "🛠️", "🎮", "✈️", "🌎", "💡"]
                    Rectangle {
                        required property string modelData
                        width: 34; height: 34; radius: 8
                        readonly property bool on: dl.fm.dialog === "folderlook" && (dl.fm.folderLooks[dl.d[0]]?.symbol ?? "") === modelData
                        color: on ? Qt.alpha(Finder.accent, 0.3) : emA.containsMouse ? Finder.s2 : "transparent"
                        Text { anchors.centerIn: parent; text: parent.modelData || "∅"; color: Finder.text2; font.pixelSize: 18 }
                        MouseArea { id: emA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: dl.fm.setFolderLook(dl.d, { symbol: parent.modelData }) }
                    }
                }
            }

            // ---- Etiqueta: nome (e cor, se for nova ou criada pelo usuário) ----
            Field {
                id: tagField
                visible: dl.fm.dialog === "tagname"
                input.onAccepted: dl.saveTag()
            }
            Flow {
                visible: dl.fm.dialog === "tagname" && !(dl.d?.id ?? "").match(/^(red|orange|yellow|green|blue|purple|gray)$/)
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: dl.fm.tagColorChoices
                    Rectangle {
                        required property string modelData
                        width: 24; height: 24; radius: 12
                        color: modelData
                        border.width: dl.tagColor === modelData ? 3 : 0; border.color: Finder.fg
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: dl.tagColor = parent.modelData }
                    }
                }
            }

            // ---- Salvar busca ----
            Field { id: ssField; visible: dl.fm.dialog === "savesearch"; input.onAccepted: { dl.fm.saveSearch(input.text); dl.fm.closeDialog() } }

            // ---- Renomear ----
            Field {
                id: renameField
                visible: dl.fm.dialog === "rename"
                input.onAccepted: { dl.fm.doRename(dl.d, input.text.trim()); dl.fm.closeDialog() }
            }
            // ---- Compactar ----
            Field {
                id: zipName
                visible: dl.fm.dialog === "compress"
                input.onAccepted: compressNow()
            }
            Row {
                visible: dl.fm.dialog === "compress"
                spacing: 6
                Repeater {
                    model: ["zip", "tar.gz", "7z"]
                    Rectangle {
                        required property string modelData
                        readonly property bool sel: dl.zipFmt === modelData
                        width: 72; height: 32; radius: 16
                        color: sel ? Finder.accent : Finder.s2
                        Text { anchors.centerIn: parent; text: "." + parent.modelData; color: parent.sel ? Finder.accentText : Finder.fg; font.family: dl.fm.font; font.pixelSize: 12 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: dl.zipFmt = parent.modelData }
                    }
                }
            }
            Field {
                id: zipPass
                visible: dl.fm.dialog === "compress" && dl.zipFmt !== "tar.gz"
                input.echoMode: TextInput.Password
                input.onAccepted: compressNow()
                Text { anchors.verticalCenter: parent.verticalCenter; x: 16; visible: !zipPass.input.text; text: I18n.t("Senha (opcional)"); color: Finder.text3; font.family: dl.fm.font; font.pixelSize: 14 }
            }
            // ---- Abrir com ----
            Text {
                visible: dl.fm.dialog === "openwith"
                Layout.fillWidth: true; elide: Text.ElideMiddle
                text: dl.fm.dialog === "openwith" ? dl.d.entry.name + "  ·  " + dl.d.desc : ""
                color: Finder.text2; font.family: dl.fm.font; font.pixelSize: 12
            }
            ListView {
                visible: dl.fm.dialog === "openwith"
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight, 300)
                clip: true
                model: dl.fm.dialog === "openwith" ? dl.d.apps : []
                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width; height: 44; radius: ShellState.rMd
                    color: aArea.containsMouse ? Finder.s2 : "transparent"
                    Image {
                        id: aIcon
                        x: 10; anchors.verticalCenter: parent.verticalCenter
                        width: 28; height: 28
                        source: Finder.icon(parent.modelData.icon[0] ?? "application-x-executable", "application-x-executable")
                        sourceSize: Qt.size(56, 56)
                    }
                    Text {
                        anchors.left: aIcon.right; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData.name + (parent.modelData.default ? I18n.t("  ·  padrão") : "")
                        color: Finder.fg; font.family: dl.fm.font; font.pixelSize: 13
                    }
                    MouseArea {
                        id: aArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const app = parent.modelData.id, p = dl.d.entry.path
                            if (dl.always) dl.fm.request("set_default", { path: p, app: app })
                            dl.fm.request("open", { paths: [p], app: app })
                            dl.fm.closeDialog()
                        }
                    }
                }
            }
            Text {
                visible: dl.fm.dialog === "openwith" && (dl.d?.apps.length ?? 0) === 0
                text: I18n.t("Nenhum app instalado abre este tipo de arquivo")
                color: Finder.text2; font.family: dl.fm.font; font.pixelSize: 13
            }
            RowLayout {
                visible: dl.fm.dialog === "openwith"
                Rectangle {
                    implicitWidth: 22; implicitHeight: 22; radius: ShellState.rXs
                    color: dl.always ? Finder.accent : "transparent"
                    border.width: 2; border.color: dl.always ? Finder.accent : Finder.text3
                    Text { anchors.centerIn: parent; visible: dl.always; text: "󰄬"; color: Finder.accentText; font.family: dl.fm.iconFont; font.pixelSize: 13 }
                    MouseArea { anchors.fill: parent; onClicked: dl.always = !dl.always }
                }
                Text { text: I18n.t("Usar sempre para este tipo de arquivo"); color: Finder.fg; font.family: dl.fm.font; font.pixelSize: 13 }
            }
            // ---- Obter informações (como a janela do Finder) ----
            ColumnLayout {
                id: infoBox
                visible: dl.fm.dialog === "info"
                Layout.fillWidth: true
                spacing: 10
                readonly property var one: dl.fm.dialog === "info" && dl.d.items.length === 1 ? dl.d.items[0] : null
                readonly property var meta: dl.fm.dialog === "info" ? (dl.d.meta ?? {}) : {}
                readonly property var entry: one ? (dl.fm.entries.find(e => e.path === one.path) ?? { dir: one.dir, name: one.name, path: one.path, icon: [], type: one.type, image: (one.type || "").startsWith("image/") }) : null
                RowLayout {
                    spacing: 14
                    FileIcon { size: 56; e: infoBox.entry ?? { dir: false, icon: ["folder-documents"], name: "" } }
                    ColumnLayout {
                        spacing: 2
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true; elide: Text.ElideMiddle
                            text: infoBox.one ? infoBox.one.name : (dl.fm.dialog === "info" ? dl.d.items.length + I18n.t(" itens") : "")
                            color: Finder.fg; font.family: dl.fm.font; font.pixelSize: 16; font.bold: true
                        }
                        Text {
                            text: dl.fm.dialog === "info" ? dl.fm.human(dl.d.size) + (infoBox.one?.mtime ? I18n.t("  ·  Modificado: ") + dl.fm.when(infoBox.one.mtime) : "") : ""
                            color: Finder.text2; font.family: dl.fm.font; font.pixelSize: 12
                        }
                    }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: Finder.s3 }
                Text { text: I18n.t("Geral"); color: Finder.fg; font.family: dl.fm.font; font.pixelSize: 13; font.bold: true }
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2; columnSpacing: 16; rowSpacing: 6
                    component K: Text { Layout.alignment: Qt.AlignRight | Qt.AlignTop; color: Finder.text3; font.family: dl.fm.font; font.pixelSize: 12 }
                    component V: Text { Layout.fillWidth: true; wrapMode: Text.WrapAnywhere; color: Finder.fg; font.family: dl.fm.font; font.pixelSize: 12 }
                    K { text: I18n.t("Tipo:"); visible: infoBox.one !== null }
                    V { text: infoBox.one ? (infoBox.one.dir ? I18n.t("Pasta") : infoBox.one.desc) : ""; visible: infoBox.one !== null }
                    K { text: I18n.t("Tamanho:") }
                    V { text: dl.fm.dialog === "info" ? dl.fm.human(dl.d.size) + " (" + dl.d.size.toLocaleString(Qt.locale(), "f", 0) + " bytes)" + (dl.d.files ? I18n.t(" em ") + dl.d.files + I18n.t(" arquivos") : "") : "" }
                    K { text: I18n.t("Onde:") }
                    V { text: dl.fm.dialog === "info" ? dl.d.items[0].path.replace(/\/[^/]*$/, "").replace(dl.fm.home, "~") || "/" : "" }
                    K { text: I18n.t("Criado:"); visible: !!infoBox.meta.ctime }
                    V { text: infoBox.meta.ctime ? dl.fm.when(infoBox.meta.ctime) : ""; visible: !!infoBox.meta.ctime }
                    K { text: I18n.t("Modificado:"); visible: infoBox.one !== null }
                    V { text: infoBox.one ? dl.fm.when(infoBox.one.mtime) : ""; visible: infoBox.one !== null }
                    K { text: I18n.t("Último acesso:"); visible: !!infoBox.meta.atime }
                    V { text: infoBox.meta.atime ? dl.fm.when(infoBox.meta.atime) : ""; visible: !!infoBox.meta.atime }
                    K { text: I18n.t("Dimensões:"); visible: !!infoBox.meta.dims }
                    V { text: infoBox.meta.dims ?? ""; visible: !!infoBox.meta.dims }
                    K { text: I18n.t("Duração:"); visible: !!infoBox.meta.duration }
                    V { text: (infoBox.meta.duration ?? "") + (infoBox.meta.codecs ? "  ·  " + infoBox.meta.codecs : "") + (infoBox.meta.bitrate ? "  ·  " + infoBox.meta.bitrate : ""); visible: !!infoBox.meta.duration }
                    K { text: I18n.t("Páginas:"); visible: !!infoBox.meta.pages }
                    V { text: infoBox.meta.pages ?? ""; visible: !!infoBox.meta.pages }
                    K { text: I18n.t("Permissões:"); visible: (infoBox.one?.mode ?? "") !== "" }
                    V { text: infoBox.one ? infoBox.one.mode + "  ·  " + infoBox.one.owner + (infoBox.one.writable ? I18n.t("  ·  leitura e gravação") : I18n.t("  ·  só leitura")) : ""; visible: (infoBox.one?.mode ?? "") !== "" }
                }
                // Trancado (como o "Bloqueado" do Finder: tira a permissão de escrita)
                RowLayout {
                    visible: infoBox.one !== null && infoBox.meta.locked !== undefined
                    Rectangle {
                        implicitWidth: 18; implicitHeight: 18; radius: 4
                        color: infoBox.meta.locked ? Finder.accent : "transparent"
                        border.width: infoBox.meta.locked ? 0 : 1.5; border.color: Finder.text3
                        Text { anchors.centerIn: parent; visible: !!infoBox.meta.locked; text: "󰄬"; color: Finder.accentText; font.family: dl.fm.iconFont; font.pixelSize: 12 }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const on = !infoBox.meta.locked
                                dl.fm.request("set_locked", { path: infoBox.one.path, on: on }, () => { dl.fm.dialogData = Object.assign({}, dl.fm.dialogData, { meta: Object.assign({}, infoBox.meta, { locked: on }) }) })
                            }
                        }
                    }
                    Text { text: I18n.t("Trancado (não deixa alterar)"); color: Finder.fg; font.family: dl.fm.font; font.pixelSize: 13 }
                }
                // Etiquetas
                Row {
                    visible: infoBox.one !== null && (infoBox.entry?.path ?? "").startsWith("/")
                    spacing: 8
                    Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.t("Etiquetas:"); color: Finder.text3; font.family: dl.fm.font; font.pixelSize: 12 }
                    Repeater {
                        model: dl.fm.tagNames
                        Rectangle {
                            required property string modelData
                            readonly property bool on: (infoBox.entry?.tags ?? []).includes(modelData)
                            width: 18; height: 18; radius: 9
                            color: Finder.tagColor(modelData)
                            border.width: on ? 2 : 0; border.color: Finder.fg
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (infoBox.entry) dl.fm.toggleTag([infoBox.entry], parent.modelData) }
                        }
                    }
                    TagDots { id: infoTagPal; visible: false }
                }
                Text { visible: infoBox.one !== null && infoBox.one.path.startsWith("/"); text: I18n.t("Comentários"); color: Finder.fg; font.family: dl.fm.font; font.pixelSize: 13; font.bold: true }
                Field {
                    id: commentField
                    visible: infoBox.one !== null && infoBox.one.path.startsWith("/")
                    input.onEditingFinished: if (infoBox.one && input.text !== (infoBox.meta.comment ?? "")) dl.fm.request("set_comment", { path: infoBox.one.path, text: input.text }, () => {})
                    Text { anchors.verticalCenter: parent.verticalCenter; x: 16; visible: !commentField.input.text; text: I18n.t("Escreva um comentário"); color: Finder.text3; font.family: dl.fm.font; font.pixelSize: 14 }
                }
            }
            // ---- Apagar de vez ----
            Text {
                visible: dl.fm.dialog === "delete"
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: dl.d === "all" ? I18n.t("Todos os itens da lixeira serão apagados. Não dá para desfazer.")
                    : Array.isArray(dl.d) ? (dl.d.length === 1 ? "“" + dl.d[0].name + "”" : dl.d.length + I18n.t(" itens")) + I18n.t(" serão apagados. Não dá para desfazer.") : ""
                color: Finder.fgSoft; font.family: dl.fm.font; font.pixelSize: 13
            }

            // Botões
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                Item { Layout.fillWidth: true }
                Btn {
                    visible: dl.fm.dialog !== "conflict" && dl.fm.dialog !== "extension"
                    label: ["info", "ai", "folderlook"].includes(dl.fm.dialog) ? I18n.t("Fechar") : I18n.t("Cancelar")
                    onActivated: { if (dl.fm.dialog === "info") commentField.input.editingFinished(); dl.fm.closeDialog() }
                }
                // Conflito: Parar / Pular / Manter os dois / Juntar / Substituir
                Btn { visible: dl.fm.dialog === "conflict"; label: I18n.t("Parar"); onActivated: dl.fm.closeDialog() }
                Btn { visible: dl.fm.dialog === "conflict"; label: I18n.t("Pular"); onActivated: dl.resolve("skip") }
                Btn { visible: dl.fm.dialog === "conflict"; label: I18n.t("Manter os dois"); onActivated: dl.resolve("keep") }
                Btn { visible: dl.fm.dialog === "conflict" && (dl.d?.conflicts ?? []).some(c => c.dir); label: I18n.t("Juntar"); onActivated: dl.resolve("merge") }
                Btn { visible: dl.fm.dialog === "conflict"; primary: true; label: I18n.t("Substituir"); onActivated: dl.resolve("replace") }
                // Extensão
                Btn {
                    visible: dl.fm.dialog === "extension"
                    label: I18n.t("Manter “.") + (dl.fm.dialog === "extension" ? dl.d.entry.name.split(".").pop() : "") + "”"
                    onActivated: { const e = dl.d.entry; dl.fm.closeDialog() }
                }
                Btn {
                    visible: dl.fm.dialog === "extension"
                    primary: true
                    label: dl.fm.dialog === "extension" && dl.d.name.lastIndexOf(".") > 0 ? I18n.t("Usar “.") + dl.d.name.split(".").pop() + "”" : I18n.t("Tirar")
                    onActivated: { const e = dl.d.entry, n = dl.d.name; dl.fm.closeDialog(); dl.fm.doRename(e, n) }
                }
                Btn { visible: dl.fm.dialog === "batch"; primary: true; label: I18n.t("Renomear"); onActivated: dl.batchNow() }
                Btn { visible: dl.fm.dialog === "goto"; primary: true; label: I18n.t("Ir"); onActivated: gotoField.input.accepted() }
                Btn { visible: dl.fm.dialog === "connect"; primary: true; label: I18n.t("Conectar"); onActivated: dl.connectNow() }
                Btn { visible: dl.fm.dialog === "luks"; primary: true; label: I18n.t("Destravar"); onActivated: dl.unlockNow() }
                Btn {
                    visible: dl.fm.dialog === "ai" && (dl.d?.text ?? "") !== ""
                    label: I18n.t("Copiar")
                    onActivated: { Quickshell.execDetached(["wl-copy", dl.d.text]); dl.fm.showToast(I18n.t("Copiado")) }
                }
                Btn { visible: dl.fm.dialog === "tagname"; primary: true; label: dl.d?.id ? I18n.t("Renomear") : I18n.t("Criar"); onActivated: dl.saveTag() }
                Btn { visible: dl.fm.dialog === "savesearch"; primary: true; label: I18n.t("Salvar"); onActivated: { dl.fm.saveSearch(ssField.input.text); dl.fm.closeDialog() } }
                Btn {
                    visible: dl.fm.dialog === "rename"
                    primary: true; label: I18n.t("Renomear")
                    onActivated: { dl.fm.doRename(dl.d, renameField.input.text.trim()); dl.fm.closeDialog() }
                }
                Btn { visible: dl.fm.dialog === "compress"; primary: true; label: I18n.t("Compactar"); onActivated: dl.compressNow() }
                Btn {
                    visible: dl.fm.dialog === "delete"
                    danger: true; label: I18n.t("Apagar")
                    onActivated: {
                        if (dl.d === "all") dl.fm.request("empty_trash", {}, () => dl.fm.showToast(I18n.t("Lixeira esvaziada")))
                        else dl.fm.request("delete", { uris: dl.d.map(e => e.uri) }, () => dl.fm.showToast(I18n.t("Apagado")))
                        dl.fm.closeDialog()
                    }
                }
            }
        }
    }

    property string zipFmt: "zip"
    // Conflito: escolhe o que fazer com todos os nomes repetidos
    function resolve(policy) {
        const x = d
        fm.closeDialog()
        fm.request(x.move ? "move" : "copy", { sources: x.sources, dest: x.dest, policy: policy })
    }
    // Renomear vários
    property string bMode: "replace"
    property string bWhere: "after"
    property int bTick: 0
    onBModeChanged: bWhere = bMode === "add" ? "after" : "index"
    function batchPlan() {
        bTick
        if (fm.dialog !== "batch" || !Array.isArray(d)) return []
        const a = bA.input.text, b = bB.input.text
        const today = new Date().toLocaleDateString(Qt.locale(), "yyyy-MM-dd")
        const start = parseInt(b) || 1
        return d.map((e, i) => {
            const dot = e.dir ? -1 : e.name.lastIndexOf(".")
            const base = dot > 0 ? e.name.slice(0, dot) : e.name, ext = dot > 0 ? e.name.slice(dot) : ""
            let n = base
            if (bMode === "replace") n = a ? base.split(a).join(b) : base
            else if (bMode === "add") n = bWhere === "before" ? a + base : base + a
            else {
                const name = a || base
                const k = start + i
                n = bWhere === "counter" ? name + " " + String(k).padStart(3, "0") : bWhere === "date" ? name + " " + today + (d.length > 1 ? " " + k : "") : name + " " + k
            }
            return [e.path, n + ext]
        })
    }
    function batchNow() {
        const plan = batchPlan().filter((p, i) => p[1] !== d[i].name)
        if (!plan.length) { fm.closeDialog(); return }
        fm.request("rename_many", { pairs: plan }, done => {
            fm.pushUndo({ type: "renameMany", pairs: done, label: I18n.t("Renomear") })
            fm.showToast(done.length + I18n.t(" itens renomeados"), true)
            fm.reload()
        })
        fm.closeDialog()
    }
    // Etiquetas
    property string tagColor: ""
    function saveTag() {
        const n = tagField.input.text.trim()
        if (!n) return
        const x = d
        if (x.id) { fm.renameTag(x.id, n); if (x.id.startsWith("c:") && tagColor) fm.setTagColor(x.id, tagColor) }
        else fm.createTag(n, tagColor, x.apply)
        fm.closeDialog()
    }
    // Ir para a pasta
    property var suggest: []
    property int suggestIdx: -1
    // Conectar ao servidor
    function connectNow() {
        const u = srvField.input.text.trim()
        if (!u) return
        fm.connectTo(u, userField.input.text.trim(), passField.input.text)
        passField.input.text = ""
    }
    property bool always: false
    // Disco criptografado
    property bool luksRemember: false
    function unlockNow() {
        const pw = luksField.input.text
        if (!pw || dl.d?.busy) return
        luksField.input.text = ""
        fm.unlockVolume(dl.d.vol, pw, dl.luksRemember)
    }
    function compressNow() {
        const n = zipName.input.text.trim()
        if (!n) return
        const pw = zipFmt !== "tar.gz" ? zipPass.input.text : ""
        fm.request("compress", Object.assign({ paths: d, name: n, fmt: zipFmt }, pw ? { password: pw } : {}))
        zipPass.input.text = ""
        fm.closeDialog()
    }

    // Senha errada: o campo volta a receber o foco
    Connections {
        target: dl.fm
        function onDialogDataChanged() { if (dl.fm.dialog === "luks" && !(dl.fm.dialogData?.busy ?? false)) luksField.input.forceActiveFocus() }
    }
    // Comentário chega depois (files.py meta)
    Connections {
        target: dl.fm
        function onDialogDataChanged() {
            if (dl.fm.dialog === "info" && dl.fm.dialogData?.meta && !commentField.input.activeFocus)
                commentField.input.text = dl.fm.dialogData.meta.comment ?? ""
        }
    }
    // Preenche o campo ao abrir
    Connections {
        target: dl.fm
        function onDialogChanged() {
            dl.always = false
            if (dl.fm.dialog === "rename") {
                const n = dl.d.name
                renameField.input.text = n
                renameField.input.forceActiveFocus()
                // Seleciona o nome sem a extensão (como no macOS)
                const dot = dl.d.dir ? -1 : n.lastIndexOf(".")
                renameField.input.select(0, dot > 0 ? dot : n.length)
            } else if (dl.fm.dialog === "goto") {
                gotoField.input.text = dl.d.text
                dl.suggest = []; dl.suggestIdx = -1
                gotoField.input.forceActiveFocus()
                gotoField.input.cursorPosition = gotoField.input.text.length
                dl.fm.request("complete", { prefix: dl.d.text }, r => dl.suggest = r, () => {})
            } else if (dl.fm.dialog === "luks") {
                luksField.input.text = ""
                luksField.input.forceActiveFocus()
            } else if (dl.fm.dialog === "connect") {
                srvField.input.text = dl.d.uri
                if (dl.d.needAuth) userField.input.forceActiveFocus()
                else { srvField.input.forceActiveFocus(); srvField.input.selectAll() }
            } else if (dl.fm.dialog === "tagname") {
                tagField.input.text = dl.d.name ?? ""
                dl.tagColor = dl.d.id ? (dl.fm.customTags.find(t => t.id === dl.d.id)?.color ?? "") : dl.fm.tagColorChoices[dl.fm.customTags.length % dl.fm.tagColorChoices.length]
                tagField.input.forceActiveFocus(); tagField.input.selectAll()
            } else if (dl.fm.dialog === "ai") {
                aiField.input.text = dl.d.question ?? ""
                aiField.input.forceActiveFocus()
            } else if (dl.fm.dialog === "savesearch") {
                ssField.input.text = dl.d.name
                ssField.input.forceActiveFocus(); ssField.input.selectAll()
            } else if (dl.fm.dialog === "batch") {
                bA.input.text = ""; bB.input.text = ""; dl.bMode = "replace"; dl.bWhere = "index"
                bA.input.forceActiveFocus()
            } else if (dl.fm.dialog === "info") {
                commentField.input.text = ""
            } else if (dl.fm.dialog === "compress") {
                const list = dl.d
                zipName.input.text = list.length === 1 ? list[0].split("/").pop().replace(/\.[^.]+$/, "") : I18n.t("Arquivos")
                zipName.input.forceActiveFocus()
                zipName.input.selectAll()
            }
        }
    }
}

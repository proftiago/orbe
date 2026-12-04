// Criador de web apps (botão "+" do lançador): digite o nome do app e ele é
// procurado na internet (ou cole o endereço). Escolha o resultado: o ícone é
// baixado do próprio site, o nome pode ser editado, e "Criar" gera o atalho do
// sistema (abre numa janela própria do Chrome e aparece no lançador).
// "Outro ícone" aceita a URL de uma imagem (como o Omarchy). O formato dos
// atalhos é o do Omarchy; rede e arquivos ficam em ~/.config/hypr/scripts/webapp.py.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../services"
import "../kit"

Item {
    id: root
    signal closeRequested()
    property bool active: false
    property string initialQuery: ""

    readonly property string font: ShellState.uiFont
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string script: Paths.lib + "/webapp.py"
    readonly property string previewPath: Quickshell.cachePath("webapp-icon.png")

    width: 360
    implicitWidth: width
    implicitHeight: col.implicitHeight

    readonly property alias queryInput: queryField.input
    readonly property alias nameInput: nameField.input
    readonly property alias iconUrlInput: iconUrlField.input
    property bool customIcon: false     // mostrando o campo I18n.t("outro ícone")

    property var results: []
    property bool searched: false
    property var picked: null          // { name, url, host } escolhido
    property bool hasIcon: false
    property int iconVersion: 0
    property string status: ""
    property bool statusError: false
    property var apps: []
    property string armed: ""          // web app com o apagar armado (segundo clique confirma)

    function looksLikeUrl(q) { return /^(https?:\/\/)?[^\s\/]+\.[a-z]{2,}(\/\S*)?$/i.test(q.trim()) }
    function hostOf(url) { return url.replace(/^[a-z]+:\/\//i, "").split(/[\/?#]/)[0].replace(/^www\./, "") }
    function nameFromHost(url) {
        const parts = hostOf(url).split(".")
        const main = parts.length > 2 && parts[0].length <= 4 ? parts[1] : parts[0]
        return main ? main.charAt(0).toUpperCase() + main.slice(1) : ""
    }

    onActiveChanged: {
        if (!active) return
        results = []; searched = false; picked = null; hasIcon = false
        status = ""; armed = ""
        queryInput.text = initialQuery
        lister.running = true
        focusLater.restart()
        if (initialQuery.trim() !== "") submit()
    }
    Timer { id: focusLater; interval: 60; onTriggered: root.queryInput.forceActiveFocus() }

    // Enter no campo: procura na internet. Um endereço digitado vem como
    // primeiro resultado se o site existir (senão é tratado como nome)
    function submit() {
        const q = queryInput.text.trim()
        if (q === "" || searchJob.running) return
        status = ""; searched = false; results = []
        searchJob.command = ["python3", script, "search", q]
        searchJob.running = true
    }
    function pick(r) {
        picked = r
        hasIcon = false
        customIcon = false
        iconUrlInput.text = ""
        status = ""
        nameInput.text = r.name || nameFromHost(r.url)
        iconJob.command = ["python3", script, "icon", r.url, previewPath]
        iconJob.running = true
    }
    function back() { picked = null; queryInput.forceActiveFocus() }
    // Ícone a partir da URL de uma imagem (ou de outro site)
    function useIconUrl() {
        const u = iconUrlInput.text.trim()
        if (u === "" || iconJob.running) return
        hasIcon = false
        iconJob.command = ["python3", script, "icon", u, previewPath]
        iconJob.running = true
    }
    function create() {
        if (!picked || createJob.running) return
        const name = nameInput.text.trim() || nameFromHost(picked.url)
        status = I18n.t("Criando..."); statusError = false
        createJob.command = ["python3", script, "create", name, picked.url].concat(hasIcon ? [previewPath] : [])
        createJob.running = true
    }

    Process {
        id: searchJob
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.results = JSON.parse(text) } catch (e) { root.results = [] }
                root.searched = true
            }
        }
    }
    Process {
        id: iconJob
        onExited: code => { root.hasIcon = code === 0; root.iconVersion++ }
    }
    Process {
        id: createJob
        stderr: StdioCollector { id: createErr }
        onExited: code => {
            if (code === 0) {
                root.status = "“" + root.nameInput.text.trim() + I18n.t("” criado — já está no lançador")
                root.statusError = false
                root.picked = null; root.results = []; root.searched = false
                root.queryInput.text = ""
            } else {
                root.status = I18n.t("Erro ao criar: ") + createErr.text.trim().split("\n").pop()
                root.statusError = true
            }
            lister.running = true
        }
    }
    Process {
        id: lister
        command: ["python3", root.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.apps = JSON.parse(text) } catch (e) { root.apps = [] } }
        }
    }
    Process { id: deleter; onExited: lister.running = true }
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }

    // ---------- Componentes ----------
    component Field: Rectangle {
        id: fld
        property alias input: ti
        property string placeholder
        property string icon: ""
        property bool busy: false
        Layout.fillWidth: true
        implicitHeight: 42
        radius: 21
        color: ShellState.s0
        border.width: ti.activeFocus ? 1 : 0
        border.color: ShellState.s5
        Text {
            id: fldIcon
            visible: fld.icon !== ""
            x: 14; anchors.verticalCenter: parent.verticalCenter
            text: fld.icon
            color: ShellState.textDim
            font.family: root.iconFont; font.pixelSize: 16
            SequentialAnimation on opacity {
                running: fld.busy; loops: Animation.Infinite
                onRunningChanged: if (!running) fldIcon.opacity = 1
                NumberAnimation { to: 0.25; duration: 450 } NumberAnimation { to: 1; duration: 450 }
            }
        }
        TextInput {
            id: ti
            anchors.fill: parent
            anchors.leftMargin: fld.icon !== "" ? 40 : 14; anchors.rightMargin: 14
            verticalAlignment: TextInput.AlignVCenter
            color: ShellState.fg
            selectionColor: ShellState.s5
            font.family: root.font; font.pixelSize: 13
            clip: true
            Keys.onEscapePressed: root.closeRequested()
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: ti.text === ""
                text: fld.placeholder
                color: ShellState.textFaint
                font: ti.font
            }
        }
    }

    component PillButton: Rectangle {
        id: pb
        property string label
        property string icon: ""
        property bool primary: false
        property bool busy: false
        signal activated()
        implicitWidth: pbRow.implicitWidth + 28
        implicitHeight: 36
        radius: 18
        opacity: enabled ? 1 : 0.4
        color: primary ? (pbArea.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent)
                       : (pbArea.containsMouse ? ShellState.s5 : ShellState.s4)
        Behavior on color { ColorAnimation { duration: Kit.durFast } }
        Row {
            id: pbRow
            anchors.centerIn: parent
            spacing: 6
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: pb.icon !== ""
                text: pb.icon
                color: pb.primary ? ShellState.onAccent : ShellState.fg
                font.family: root.iconFont; font.pixelSize: 15
                RotationAnimation on rotation {
                    running: pb.busy; loops: Animation.Infinite; from: 0; to: 360; duration: 900
                    onRunningChanged: if (!running) parent.rotation = 0
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: pb.label
                color: pb.primary ? ShellState.onAccent : ShellState.fg
                font.family: root.font; font.pixelSize: 12; font.bold: true
            }
        }
        MouseArea {
            id: pbArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pb.activated()
        }
    }

    // ---------- Layout ----------
    ColumnLayout {
        id: col
        width: parent.width
        spacing: 10

        Text {
            Layout.leftMargin: 4
            text: I18n.t("Criar web app")
            color: ShellState.fg
            font.family: root.font; font.pixelSize: 16; font.bold: true
        }

        // ---- 1. Busca ----
        Field {
            id: queryField
            visible: root.picked === null
            icon: "󰍉"
            busy: searchJob.running
            placeholder: I18n.t("Nome do app ou endereço (ex.: Notion)")
            input.onAccepted: root.submit()
        }
        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            visible: root.picked === null && (searchJob.running || (root.searched && root.results.length === 0))
            text: searchJob.running ? I18n.t("Procurando na internet...") : I18n.t("Nada encontrado. Tente o endereço do site.")
            color: ShellState.textDim
            font.family: root.font; font.pixelSize: 12
        }
        Repeater {
            model: root.picked === null ? root.results : []
            Rectangle {
                id: res
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: 50
                radius: ShellState.rMd
                color: resArea.containsMouse ? ShellState.s2 : "transparent"
                border.width: resArea.containsMouse ? 1 : 0
                border.color: ShellState.accent
                Behavior on color { ColorAnimation { duration: Kit.durFast } }
                Image {
                    id: fav
                    x: 12; anchors.verticalCenter: parent.verticalCenter
                    width: 24; height: 24
                    source: "https://www.google.com/s2/favicons?domain=" + res.modelData.host + "&sz=64"
                    sourceSize: Qt.size(48, 48)
                    asynchronous: true
                }
                Column {
                    anchors.left: fav.right; anchors.leftMargin: 12
                    anchors.right: parent.right; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: res.modelData.name + (res.modelData.description ? "  ·  " + res.modelData.description : "")
                        color: ShellState.fg
                        font.family: root.font; font.pixelSize: 13
                    }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: res.modelData.host
                        color: ShellState.textFaint
                        font.family: root.font; font.pixelSize: 12
                    }
                }
                MouseArea {
                    id: resArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.pick(res.modelData)
                }
            }
        }

        // ---- 2. Escolhido: ícone, nome editável e criar ----
        RowLayout {
            Layout.fillWidth: true
            visible: root.picked !== null
            spacing: 14

            ClippingRectangle {
                implicitWidth: 88; implicitHeight: 88
                radius: ShellState.rXl
                color: ShellState.s2
                Text {
                    anchors.centerIn: parent
                    visible: !root.hasIcon
                    text: "󰖟"
                    color: ShellState.s5
                    font.family: root.iconFont; font.pixelSize: 40
                    SequentialAnimation on opacity {
                        running: iconJob.running; loops: Animation.Infinite
                        NumberAnimation { to: 0.3; duration: 500 } NumberAnimation { to: 1; duration: 500 }
                    }
                }
                Image {
                    anchors.fill: parent
                    anchors.margins: 8
                    visible: root.hasIcon
                    source: root.hasIcon ? "file://" + root.previewPath + "?v=" + root.iconVersion : ""
                    cache: false
                    fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(144, 144)
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Field {
                    id: nameField
                    placeholder: I18n.t("Nome")
                    input.onAccepted: root.create()
                }
                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    elide: Text.ElideRight
                    text: root.picked ? root.picked.url.replace(/^https?:\/\//, "") : ""
                    color: ShellState.textFaint
                    font.family: root.font; font.pixelSize: 12
                }
                Text {
                    Layout.leftMargin: 4
                    text: iconJob.running ? I18n.t("Baixando ícone...")
                        : (root.hasIcon ? (root.customIcon ? I18n.t("Ícone escolhido") : I18n.t("Ícone do site")) : I18n.t("Sem ícone (usa um genérico)"))
                        + I18n.t("  ·  <u>outro ícone</u>")
                    textFormat: Text.StyledText
                    color: ShellState.textDim
                    font.family: root.font; font.pixelSize: 12
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { root.customIcon = true; root.iconUrlInput.forceActiveFocus() }
                    }
                }
            }
        }
        // Outro ícone: URL de uma imagem (ex.: dashboardicons.com) ou de outro site
        Field {
            id: iconUrlField
            visible: root.picked !== null && root.customIcon
            placeholder: I18n.t("URL do ícone (imagem .png/.svg ou site)")
            input.onAccepted: root.useIconUrl()
        }
        RowLayout {
            Layout.fillWidth: true
            visible: root.picked !== null
            spacing: 8
            PillButton {
                icon: "󰁍"
                label: I18n.t("Voltar")
                onActivated: root.back()
            }
            Item { Layout.fillWidth: true }
            PillButton {
                primary: true
                label: createJob.running ? I18n.t("Criando...") : I18n.t("Criar web app")
                enabled: !iconJob.running
                onActivated: root.create()
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            visible: root.status !== ""
            text: root.status
            color: root.statusError ? ShellState.red : ShellState.textDim
            font.family: root.font; font.pixelSize: 12
            wrapMode: Text.Wrap
        }

        // Web apps criados
        Rectangle { Layout.fillWidth: true; Layout.topMargin: 4; implicitHeight: 1; color: ShellState.s2; visible: root.apps.length > 0 }
        Text {
            Layout.leftMargin: 4
            visible: root.apps.length > 0
            text: I18n.t("Seus web apps")
            color: ShellState.textDim
            font.family: root.font; font.pixelSize: 12
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 3 * 50)
            visible: root.apps.length > 0
            clip: true
            spacing: 2
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            model: root.apps

            delegate: Rectangle {
                id: app
                required property var modelData
                readonly property bool isArmed: root.armed === modelData.id
                width: list.width
                height: 48
                radius: ShellState.rMd
                color: appArea.containsMouse ? ShellState.s1 : "transparent"
                Behavior on color { ColorAnimation { duration: Kit.durFast } }

                MouseArea {
                    id: appArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ShellState.launch(["google-chrome-stable", "--app=" + app.modelData.url])
                        root.closeRequested()
                    }
                }
                Image {
                    id: appIcon
                    x: 10; anchors.verticalCenter: parent.verticalCenter
                    width: 30; height: 30
                    source: (app.modelData.icon || "").startsWith("/") ? "file://" + app.modelData.icon
                          : Quickshell.iconPath(app.modelData.icon || "applications-internet", "applications-internet")
                    sourceSize: Qt.size(60, 60)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
                Column {
                    anchors.left: appIcon.right; anchors.leftMargin: 12
                    anchors.right: del.left; anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: app.modelData.name || app.modelData.id
                        color: ShellState.fg
                        font.family: root.font; font.pixelSize: 13
                    }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: app.isArmed ? I18n.t("Clique no × de novo para apagar")
                                          : (app.modelData.url || "").replace(/^https?:\/\//, "")
                        color: app.isArmed ? ShellState.red : ShellState.textFaint
                        font.family: root.font; font.pixelSize: 12
                    }
                }
                // Apagar (dois cliques)
                Rectangle {
                    id: del
                    anchors.right: parent.right; anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28; height: 28; radius: 14
                    color: app.isArmed ? ShellState.red : delArea.containsMouse ? ShellState.s4 : "transparent"
                    Behavior on color { ColorAnimation { duration: Kit.durFast } }
                    Text {
                        anchors.centerIn: parent
                        text: "󰅖"
                        color: app.isArmed || delArea.containsMouse ? ShellState.fg : ShellState.textFaint
                        font.family: root.iconFont; font.pixelSize: 15
                    }
                    MouseArea {
                        id: delArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!app.isArmed) { root.armed = app.modelData.id; disarm.restart(); return }
                            root.armed = ""
                            deleter.command = ["python3", root.script, "delete", app.modelData.id]
                            deleter.running = true
                        }
                    }
                }
            }
        }
    }
}

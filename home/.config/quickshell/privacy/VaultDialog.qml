// Janela do cofre (qs ipc call vault open, ou o "Cofre" nos Arquivos):
// - ainda não existe: explica e cria; mostra a chave de recuperação uma vez
// - fechado: tenta o rosto na hora; se não der, pede a senha de login
// Depois de conferido, o Privacy abre o cofre e mostra a pasta nos Arquivos.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pam
import "../services"
import "../lock"

Scope {
    id: root

    property string faceState: "idle"     // idle | scanning | failed | success
    property string password: ""
    property bool checking: false
    property bool passFailed: false
    property bool copied: false

    Connections {
        target: Privacy
        function onDialogShownChanged() {
            if (!Privacy.dialogShown) { if (faceCtx.active) faceCtx.abort(); return }
            root.password = ""; root.passFailed = false; root.checking = false; root.copied = false
            Privacy.recovery = ""
            Privacy.vaultStatus()
            faceLater.restart()
        }
    }
    Timer { id: faceLater; interval: 400; onTriggered: root.startFace() }
    function startFace() {
        if (!Privacy.vaultExists || Privacy.vaultOpen || faceCtx.active) return
        faceState = "scanning"
        if (!faceCtx.start()) faceState = "failed"
    }

    PamContext {
        id: faceCtx
        configDirectory: Quickshell.shellDir + "/lock/pam"
        config: "face"
        onPamMessage: if (responseRequired) abort()
        onCompleted: result => {
            if (result === PamResult.Success) { root.faceState = "success"; Privacy.unlockVault() }
            else root.faceState = "failed"
        }
        onError: root.faceState = "failed"
    }
    PamContext {
        id: passCtx
        config: "login"
        onPamMessage: if (responseRequired) respond(root.password)
        onCompleted: result => {
            root.checking = false
            if (result === PamResult.Success) Privacy.unlockVault()
            else { root.passFailed = true; root.password = "" }
        }
        onError: { root.checking = false; root.passFailed = true; root.password = "" }
    }
    function submit() {
        if (!password.length || checking) return
        checking = true; passFailed = false
        if (faceCtx.active) faceCtx.abort()
        if (!passCtx.start()) { checking = false; passFailed = true }
    }

    FloatingWindow {
        visible: Privacy.dialogShown
        title: I18n.t("Orbe Cofre")
        implicitWidth: 420
        implicitHeight: 440
        color: ShellState.bg
        onVisibleChanged: if (!visible) Privacy.dialogShown = false

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 32
            spacing: 14

            Item { Layout.fillHeight: true }
            // Ícone: cadeado (criar) ou o rosto (abrir)
            Item {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 72; implicitHeight: 72
                Text {
                    anchors.centerIn: parent
                    visible: !Privacy.vaultExists || Privacy.recovery !== ""
                    text: Privacy.recovery ? "󰌆" : "󰌾"
                    color: ShellState.accent
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 54
                }
                FaceIcon {
                    anchors.fill: parent
                    visible: Privacy.vaultExists && Privacy.recovery === ""
                    mode: root.faceState
                    tint: root.faceState === "failed" ? ShellState.red : root.faceState === "success" ? ShellState.green : ShellState.fg
                }
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Privacy.recovery ? I18n.t("Cofre criado")
                    : !Privacy.vaultExists ? I18n.t("Pasta cofre")
                    : I18n.t("Abrir o cofre")
                color: ShellState.fg
                font.family: ShellState.uiFont; font.pixelSize: 22; font.bold: true
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: Privacy.recovery ? I18n.t("Guarde esta chave de recuperação num lugar seguro. Ela abre o cofre se um dia o chaveiro do sistema se perder.")
                    : !Privacy.vaultExists ? I18n.t("Uma pasta criptografada em ~/Cofre. Abre com o seu rosto ou a sua senha e fecha sozinha ao bloquear a tela.")
                    : root.faceState === "scanning" ? I18n.t("Olhe para a câmera…")
                    : root.faceState === "success" ? I18n.t("Abrindo…")
                    : I18n.t("Use a sua senha de login")
                color: ShellState.textDim
                font.family: ShellState.uiFont; font.pixelSize: 13
            }

            // Chave de recuperação
            Rectangle {
                visible: Privacy.recovery !== ""
                Layout.fillWidth: true
                implicitHeight: keyText.implicitHeight + 24
                radius: ShellState.rLg
                color: ShellState.s1
                Text {
                    id: keyText
                    anchors.centerIn: parent
                    width: parent.width - 28
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WrapAnywhere
                    text: Privacy.recovery
                    color: ShellState.fg
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                }
            }

            // Senha (quando o rosto não deu)
            Rectangle {
                visible: Privacy.vaultExists && Privacy.recovery === "" && root.faceState === "failed"
                Layout.fillWidth: true
                implicitHeight: 44; radius: 22
                color: ShellState.s1
                border.width: root.passFailed ? 1 : 0
                border.color: ShellState.red
                TextInput {
                    id: pass
                    anchors.fill: parent
                    anchors.leftMargin: 18; anchors.rightMargin: 18
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    color: ShellState.fg
                    font.family: ShellState.uiFont; font.pixelSize: 14
                    text: root.password
                    onTextChanged: root.password = text
                    onAccepted: root.submit()
                    focus: visible
                    onVisibleChanged: if (visible) forceActiveFocus()
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !pass.text
                        text: root.passFailed ? I18n.t("Senha incorreta") : I18n.t("Senha")
                        color: root.passFailed ? ShellState.red : ShellState.textFaint
                        font: pass.font
                    }
                }
            }

            Item { Layout.fillHeight: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Button_ {
                    text: I18n.t("Cancelar")
                    visible: Privacy.recovery === ""
                    onClicked: Privacy.dialogShown = false
                }
                Item { Layout.fillWidth: true }
                Button_ {
                    visible: Privacy.recovery !== ""
                    text: root.copied ? I18n.t("Copiada") : I18n.t("Copiar chave")
                    onClicked: { Quickshell.execDetached(["wl-copy", "--", Privacy.recovery]); root.copied = true }
                }
                Button_ {
                    primary: true
                    text: Privacy.recovery ? I18n.t("Guardei") : !Privacy.vaultExists ? I18n.t("Criar cofre")
                        : root.faceState === "failed" ? I18n.t("Abrir") : I18n.t("Tentar o rosto")
                    enabled: !root.checking && root.faceState !== "scanning"
                    onClicked: {
                        if (Privacy.recovery) { Privacy.recovery = ""; Privacy.openVault() }
                        else if (!Privacy.vaultExists) Privacy.createVault()
                        else if (root.faceState === "failed" && root.password) root.submit()
                        else root.startFace()
                    }
                }
            }
        }
    }

    component Button_: Rectangle {
        id: b
        property string text
        property bool primary: false
        signal clicked()
        implicitWidth: bText.implicitWidth + 32; implicitHeight: 40; radius: 20
        opacity: enabled ? 1 : 0.4
        color: primary ? (bArea.containsMouse ? Qt.darker(ShellState.accent, 1.12) : ShellState.accent)
                       : (bArea.containsMouse ? ShellState.s4 : ShellState.s2)
        Text {
            id: bText
            anchors.centerIn: parent
            text: b.text
            color: b.primary ? ShellState.onAccent : ShellState.fg
            font.family: ShellState.uiFont; font.pixelSize: 13; font.bold: true
        }
        MouseArea { id: bArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
}

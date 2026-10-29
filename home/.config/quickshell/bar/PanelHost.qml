// Painel da ilha criado só quando abre. Fica na memória por 1 minuto depois
// de fechar (a animação de saída precisa dele) e então é destruído.
// O `active` do painel só liga depois do sinal ready, para quem precisa
// preparar um texto (busca, web app) fazer isso antes do painel "abrir".
//
// `settled` só fica verdadeiro quando o layout para de mudar, para a mola da
// ilha ir de uma vez ao tamanho real. Sem isso ela cresce até um chute e
// corrige no meio.
import QtQuick

Loader {
    id: host
    property bool open: false
    signal ready(Item panel)

    property real contentWidth: 0
    property real contentHeight: 0
    property bool settled: false
    property real pendingW: 0
    property real pendingH: 0
    property bool measuring: false
    property int tries: 0

    function readSize() {
        const it = item
        if (!it) return false
        const w = it.implicitWidth > 1 ? it.implicitWidth : it.width
        const h = it.implicitHeight > 1 ? it.implicitHeight : it.height
        if (!(w > 1 && h > 1)) return false
        pendingW = w
        pendingH = h
        return true
    }

    function publish() {
        if (!item || !readSize()) return
        contentWidth = pendingW
        contentHeight = pendingH
        settled = true
        measuring = false
    }

    // Antes de assentar, espera o layout sossegar. Depois acompanha na hora
    // (a busca do lançador cresce, como antes).
    function onGeometry() {
        if (!item) return
        if (settled) {
            if (readSize()) {
                contentWidth = pendingW
                contentHeight = pendingH
            }
            return
        }
        if (!readSize()) return
        if (!measuring) {
            measuring = true
            tries = 0
            deadline.restart()
        }
        quiet.restart()
    }

    asynchronous: false
    active: open || hold.running
    onOpenChanged: if (!open) hold.restart()
    onLoaded: {
        if (item) {
            item.implicitWidthChanged.connect(host.onGeometry)
            item.implicitHeightChanged.connect(host.onGeometry)
            item.widthChanged.connect(host.onGeometry)
            item.heightChanged.connect(host.onGeometry)
        }
        host.ready(item)
        if (item && item.active !== undefined)
            item.active = Qt.binding(() => host.open)
        onGeometry()
    }
    onItemChanged: if (!item) {
        settled = false
        measuring = false
        tries = 0
        contentWidth = 0
        contentHeight = 0
    }

    Timer {
        id: quiet
        interval: 16
        onTriggered: host.publish()
    }
    Timer {
        id: deadline
        interval: 48
        onTriggered: {
            if (host.settled) return
            if (host.readSize()) host.publish()
            else if (++host.tries < 8) deadline.restart()
        }
    }
    Timer { id: hold; interval: 60000 }
}

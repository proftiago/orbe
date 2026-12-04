// OrbeKit: as medidas que todo o Orbe usa (casca e apps). Cores, cantos e
// molas continuam no ShellState; aqui ficam os tamanhos de texto, as durações
// e o tamanho dos controles, para nenhum app inventar os seus.
// Uso: import "../kit" e Kit.fsBody, Kit.durBase, OSwitch { on; onToggled }.
pragma Singleton
import QtQuick
import Quickshell
import "../services"

Singleton {
    // ---- Texto (nada abaixo de 12 px) ----
    readonly property int fsCaption: 12   // legendas, dicas, detalhes
    readonly property int fsBody: 13      // texto normal, linhas de lista
    readonly property int fsLabel: 14     // rótulos de controle, títulos de linha
    readonly property int fsTitle: 16     // títulos de cartão
    readonly property int fsHead: 22      // títulos de página
    readonly property int fsMin: 12

    // ---- Movimento ----
    readonly property int durFast: 120    // cor, opacidade em hover
    readonly property int durBase: 180    // trocas de estado
    readonly property int durSlow: 320    // entradas de painel
    readonly property int easeOut: Easing.OutCubic

    // ---- Controles ----
    readonly property int ctlHeight: 32   // botões
    readonly property int iconBtn: 30     // botão só de ícone
    readonly property int switchW: 42
    readonly property int switchH: 24
    readonly property string iconFont: "JetBrainsMono Nerd Font"
}

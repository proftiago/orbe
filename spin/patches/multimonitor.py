#!/usr/bin/env python3
"""orbe-spin: barra Convex em todos os monitores.

O Minflair cria a barra uma vez só (uma tela). Aqui ela vira uma por monitor
(Variants sobre Quickshell.screens). Os painéis (central de controle, lançador…)
abrem só no monitor onde o usuário estava ao abrir: cada ConvexDesktop lê o
estado por um "portão" (orbeGate) que esconde tudo quando o monitor não é o dele.
"""
import re, sys, pathlib

qs = pathlib.Path(sys.argv[1])


def sub(path, old, new, count=1):
    p = qs / path
    s = p.read_text()
    if old not in s:
        sys.exit(f"multimonitor: trecho não encontrado em {path}: {old[:60]!r}")
    p.write_text(s.replace(old, new, count))


# 1) AppState lembra em qual monitor os painéis foram abertos
sub("Core/Services/AppState.qml", "import Quickshell\n", "import Quickshell\nimport Quickshell.Hyprland\n")
sub("Core/Services/AppState.qml", '    property string activeWidget: ""\n',
    '    property string activeWidget: ""\n'
    '    // orbe-spin: monitor onde os painéis aparecem (o focado quando um painel abre)\n'
    '    property string panelScreen: ""\n'
    '    function notePanelScreen() {\n'
    '        if (Hyprland.focusedMonitor)\n'
    '            panelScreen = Hyprland.focusedMonitor.name;\n'
    '    }\n'
    )
sub("Core/Services/AppState.qml", "        toggleWidgetInternal(widgetId);\n    }\n    onOpenWidget: (widgetId) => {\n        openWidgetInternal",
    "        notePanelScreen();\n        toggleWidgetInternal(widgetId);\n    }\n    onOpenWidget: (widgetId) => {\n        notePanelScreen();\n        openWidgetInternal")

# 2) Arquivos do estilo Convex leem o estado pelo portão; escritas só no monitor dos painéis
conv = qs / "Modules/Bar/Styles/Convex"
for p in conv.glob("*.qml"):
    s = p.read_text()
    s = re.sub(r"^(\s*)(AppState\.[A-Za-z]+\s*=[^=].*)$", r"\1if (orbeGate.here) \2", s, flags=re.M)
    s = re.sub(r"(?<!if \(orbeGate\.here\) )AppState\.(?=[A-Za-z])", "orbeGate.", s)
    s = s.replace("if (orbeGate.here) orbeGate.", "if (orbeGate.here) AppState.")
    p.write_text(s)

# o portão é um Item invisível dentro de cada arquivo: descobre o monitor pela
# janela em que está (QsWindow.window.screen), sem depender de ids de outros arquivos
(conv / "OrbeGate.qml").write_text('''// orbe-spin: estado dos painéis visto por este monitor (patches/multimonitor.py)
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Core.Services

Item {
    visible: false

    readonly property string screenName: (QsWindow.window && QsWindow.window.screen) ? QsWindow.window.screen.name : ""
    readonly property bool here: screenName === "" || (AppState.panelScreen !== "" ? AppState.panelScreen === screenName : (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name === screenName : true))
    readonly property string activeWidget: here ? AppState.activeWidget : ""
    readonly property var activeWidgetsList: here ? AppState.activeWidgetsList : []
    readonly property bool isConvexOpen: here && AppState.isConvexOpen
    readonly property bool isFocusWidgetOpen: here && AppState.isFocusWidgetOpen
    readonly property bool hasActiveNotification: here && AppState.hasActiveNotification
    readonly property real barConvexWidth: AppState.barConvexWidth
    readonly property real barConvexHeight: AppState.barConvexHeight
    readonly property real activeNotificationWidth: here ? AppState.activeNotificationWidth : 0
    readonly property real activeNotificationHeight: here ? AppState.activeNotificationHeight : 0
    readonly property var activeTrayItem: here ? AppState.activeTrayItem : null

    function isWidgetOpen(id) { return here && AppState.isWidgetOpen(id); }
    function closeWidget(id) { if (here) AppState.closeWidget(id); }
    function closeAllWidgets() { if (here) AppState.closeAllWidgets(); }
    function toggleWidget(id) { AppState.toggleWidget(id); }
    function openWidget(id) { AppState.openWidget(id); }
}
''')
for p in conv.glob("*.qml"):
    if p.name == "OrbeGate.qml" or "orbeGate." not in p.read_text():
        continue
    s2 = p.read_text()
    m = re.search(r"(?m)^(PanelWindow|Item|BaseNotifLayer) \{\n", s2)
    s2 = s2[:m.end()] + "    OrbeGate {\n        id: orbeGate\n    }\n\n" + s2[m.end():]
    p.write_text(s2)
qd = conv / "qmldir"
if qd.exists() and "OrbeGate" not in qd.read_text():
    qd.write_text(qd.read_text().rstrip("\n") + "\nOrbeGate 1.0 OrbeGate.qml\n")

# 3) shell.qml: barra (reserva de espaço) e ConvexDesktop por monitor
sh = qs / "shell.qml"
s = sh.read_text()
bar_start = s.index("    PanelWindow {\n        id: barSurface")
bar_end = s.index("    PanelWindow {\n        id: gamingBarSurface")
conv_start = s.index("    ConvexDesktop {")
conv_end = s.index("    GamingOverlay {")
bar = s[bar_start:bar_end]
conv = s[conv_start:conv_end]
bar_v = ("    Variants {\n        id: barSurfaces\n\n        model: Quickshell.screens\n\n"
         + re.sub(r"(?m)^", "    ", bar.rstrip("\n")).replace(
             "            id: barSurface\n", "            id: barSurface\n\n            required property var modelData\n\n            screen: modelData\n")
         + "\n    }\n\n")
conv_v = ("    Variants {\n        model: Quickshell.screens\n\n"
          + re.sub(r"(?m)^", "    ", conv.rstrip("\n")).replace(
              "            id: convexDesktopSurface\n", "            id: convexDesktopSurface\n\n            required property var modelData\n\n            screen: modelData\n")
          + "\n    }\n\n")
s = s[:bar_start] + bar_v + s[bar_end:conv_start] + conv_v + s[conv_end:]
# a BarOverlayWindow (estilo Island) continua usando a barra do primeiro monitor
s = s.replace("        barSurface: barSurface\n", "        barSurface: barSurfaces.instances[0] ?? null\n")
sh.write_text(s)
print("multimonitor: ok")

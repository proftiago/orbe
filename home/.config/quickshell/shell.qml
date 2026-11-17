// Ponto de entrada do Quickshell (comando `qs`).
// Cria em cada monitor a barra (ilha) e os pontinhos de workspace; e o OSD
// de volume/brilho, os balões de notificação e os apps Configurações e Arquivos, e a tela de bloqueio.
import Quickshell
import Quickshell.Io
import "bar"
import "osd"
import "notifications"
import "workspaces"
import "settings"
import "files"
import "lock"
import "screenshot"
import "keybinds"
import "welcome"
import "privacy"
import "monitor"
import "music"
import "store"
import "reader"
import "overview"
import "dock"
import "today"
import "scan"
import "viewer"
import "calc"
import "mixer"
import "theme"
import "photos"
import "games"
import "services"
import "common"

ShellRoot {
    // Serviços que precisam rodar desde o início (luz noturna, atualizações, gravação)
    readonly property var _services: [Night, Updates, Laptop, Recorder, Focus, Info, WallDay, Devices, Music, Health, ScreenTime, GameMode, ScreenShare, Zoom, Privacy, Snippets, Noise, Display, Reminders, LockLook, Futebol, WifiWatch, Hooks, Usb, DockState]

    Variants {
        model: Quickshell.screens
        Bar {}
    }
    // `qs ipc call island …`: vai para a ilha do monitor em foco
    IpcHandler {
        target: "island"
        function toggle(): void { Bars.focused()?.api.toggle() }
        function launcher(): void { Bars.focused()?.api.launcher() }
        function search(text: string): void { Bars.focused()?.api.search(text) }
        function style(): void { Bars.focused()?.api.style() }
        function webapps(query: string): void { Bars.focused()?.api.webapps(query) }
        function quickSettings(): void { Bars.focused()?.api.quickSettings() }
        function wifi(): void { Bars.focused()?.api.wifi() }
        function bluetooth(): void { Bars.focused()?.api.bluetooth() }
        function phone(): void { Bars.focused()?.api.phone() }
        function media(): void { Bars.focused()?.api.media() }
        function power(): void { Bars.focused()?.api.power() }
        function clipboard(): void { Bars.focused()?.api.clipboard() }
        function emoji(): void { Bars.focused()?.api.emoji() }
        function system(): void { Bars.focused()?.api.system() }
        function themes(): void { Bars.focused()?.api.themes() }
        function cleaned(bytes: string): void { Bars.focused()?.api.cleaned(bytes) }
        function switcher(step: int): void { Bars.focused()?.api.switcher(step) }
        function switcherDone(commit: int): void { Bars.focused()?.api.switcherDone(commit) }
    }
    LaunchpadWindow {}
    SpotlightWindow {}
    Variants {
        model: Quickshell.screens
        WorkspaceDots {}
    }
    Variants {
        model: Quickshell.screens
        EdgeScroll {}
    }
    Osd {}
    Notifications {}
    SettingsApp {}
    FilesApp {}
    Lock {}
    ShotPreview {}
    ShotEditor {}
    Keybinds {}
    Welcome {}
    VaultDialog {}
    Overview {}
    ThemePicker {}
    Dock {}
    Morning {}
    Widgets {}

    // Apps carregados só quando abertos (e descarregados 1 min depois de fechados)
    AppSlot { id: monitorApp; Monitor {} }
    AppSlot { id: musicApp; MusicApp {} }
    AppSlot { id: storeApp; Store {} }
    AppSlot { id: readerApp; Reader {} }
    AppSlot { id: photosApp; Photos {} }
    AppSlot { id: scanApp; Scan {} }
    AppSlot { id: calcApp; Calc {} }
    AppSlot { id: gamesApp; Games {} }
    AppSlot { id: mixerApp; Mixer {} }
    AppSlot { id: viewerApp; Viewer {} }
    IpcHandler {
        target: "monitor"
        function toggle(): void { monitorApp.get().ipc.toggle() }
        function tab(name: string): void { monitorApp.get().ipc.tab(name) }
    }
    IpcHandler {
        target: "music"
        function toggle(): void { musicApp.get().ipc.toggle() }
        function youtube(query: string): void { musicApp.get().ipc.youtube(query) }
        function play(query: string): void { YtMusic.playQuery(query) }
    }
    IpcHandler {
        target: "store"
        function toggle(): void { storeApp.get().ipc.toggle() }
        function search(text: string): void { storeApp.get().ipc.search(text) }
        function go(page: string, arg: string): void { storeApp.get().ipc.go(page, arg) }
        function app(source: string, id: string, name: string): void { storeApp.get().ipc.app(source, id, name) }
    }
    IpcHandler {
        target: "reader"
        function open(file: string): void { readerApp.get().ipc.open(file) }
        function toggle(): void { readerApp.get().ipc.toggle() }
        function demo(): void { readerApp.get().ipc.demo() }
        function save(): void { readerApp.get().ipc.save() }
        function printDialog(): void { readerApp.get().ipc.printDialog() }
    }
    IpcHandler {
        target: "photos"
        function toggle(): void { photosApp.get().ipc.toggle() }
        function open(file: string): void { photosApp.get().ipc.open(file) }
        function view(v: string): void { photosApp.get().ipc.view(v) }
        function viewer(i: int): void { photosApp.get().ipc.viewer(i) }
        function editDemo(): void { photosApp.get().ipc.editDemo() }
        function editFile(path: string): void { photosApp.get().ipc.editFile(path) }
    }
    IpcHandler {
        target: "viewer"
        function open(file: string): void { viewerApp.get().ipc.open(file) }
        function next(): void { viewerApp.get().ipc.next() }
        function state(): string { return viewerApp.get().ipc.state() }
        function close(): void { viewerApp.get().ipc.close() }
    }
    IpcHandler {
        target: "mixer"
        function toggle(): void { mixerApp.get().ipc.toggle() }
        function open(tab: string): void { mixerApp.get().ipc.open(tab) }
    }
    IpcHandler {
        target: "games"
        function toggle(): void { gamesApp.get().ipc.toggle() }
        function open(): void { gamesApp.get().ipc.open() }
        function settings(): void { gamesApp.get().ipc.settings() }
        function search(q: string): void { gamesApp.get().ipc.search(q) }
        function state(): string { return gamesApp.get().ipc.state() }
        function select(i: int): void { gamesApp.get().ipc.select(i) }
        function setTab(i: int): void { gamesApp.get().ipc.setTab(i) }
    }
    IpcHandler {
        target: "calc"
        function toggle(): void { calcApp.get().ipc.toggle() }
        function calc(e: string): string { return calcApp.get().ipc.calc(e) }
        function type(s: string): void { calcApp.get().ipc.type(s) }
        function equals(): void { calcApp.get().ipc.equals() }
        function state(): string { return calcApp.get().ipc.state() }
    }
    IpcHandler {
        target: "scan"
        function toggle(): void { scanApp.get().ipc.toggle() }
        function scanPage(): void { scanApp.get().ipc.scanPage() }
        function state(): string { return scanApp.get().ipc.state() }
        function saveAs(name: string): void { scanApp.get().ipc.saveAs(name) }
    }
}

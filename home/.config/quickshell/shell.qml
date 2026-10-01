// Ponto de entrada do Quickshell (comando `qs`).
// Cria em cada monitor a barra (ilha) e os pontinhos de workspace; e o OSD
// de volume/brilho, os balões de notificação e os apps Configurações e Arquivos, e a tela de bloqueio.
import Quickshell
import "bar"
import "osd"
import "notifications"
import "workspaces"
import "settings"
import "files"
import "lock"
import "screenshot"
import "keybinds"
import "annotate"
import "welcome"
import "privacy"
import "notes"
import "monitor"
import "music"
import "store"
import "reader"
import "agenda"
import "tasks"
import "photos"
import "wallpaper"
import "services"

ShellRoot {
    // Serviços que precisam rodar desde o início (luz noturna, atualizações, gravação)
    readonly property var _services: [Night, Updates, Laptop, Recorder, Focus, Info, WallDay, Devices, Music, Health, ScreenTime, GameMode, ScreenShare, Zoom, Privacy, Snippets, Noise, Display, Reminders]

    Variants {
        model: Quickshell.screens
        Bar {}
    }
    Variants {
        model: Quickshell.screens
        WorkspaceDots {}
    }
    Variants {
        model: Quickshell.screens
        WallpaperDim {}
    }
    Osd {}
    Notifications {}
    SettingsApp {}
    FilesApp {}
    Lock {}
    ShotPreview {}
    ShotEditor {}
    Keybinds {}
    Annotate {}
    Welcome {}
    VaultDialog {}
    Notes {}
    Monitor {}
    MusicApp {}
    Store {}
    Reader {}
    Agenda {}
    Tasks {}
    Photos {}
}

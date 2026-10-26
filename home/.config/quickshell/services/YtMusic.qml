// YouTube Music sem navegador (como o plugin yt-music do Noctalia): busca,
// álbuns, playlists, rádio, fila e downloads para ouvir offline. A busca vem do
// hypr/scripts/orbe-ytm; quem toca é um mpv sem janela (aberto só quando toca
// algo), comandado pelo socket dele. Pelo mpv-mpris ele aparece como um player
// qualquer: ilha, Orbe Música, letras e o widget da área de trabalho funcionam.
// A fila fica salva e volta depois de reiniciar (sem tocar sozinha).
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string script: Paths.lib + "/orbe-ytm"
    readonly property string sock: Quickshell.env("XDG_RUNTIME_DIR") + "/orbe-ytm.sock"

    // ---------- Fila ----------
    property var queue: []                 // [{ id, title, artist, album, dur, thumb, file? }]
    property int pos: -1
    property bool paused: false
    readonly property var current: pos >= 0 ? queue[pos] ?? null : null
    readonly property bool active: mpv.running

    function urlOf(t) { return t.file ? t.file : "https://music.youtube.com/watch?v=" + t.id }
    // Capa para o Media (o MPRIS do mpv não manda): pela faixa da fila
    function artFor(url) {
        if (!url) return ""
        let path = ""
        try { path = url.startsWith("file://") ? decodeURIComponent(url.slice(7)) : url } catch (e) {}
        const t = queue.find(x => urlOf(x) === url || (x.file && x.file === path)) ?? downloads.find(x => x.file === path)
        if (t) return t.thumb
        const m = url.match(/[?&]v=([\w-]+)/)
        return m ? "https://i.ytimg.com/vi/" + m[1] + "/hqdefault.jpg" : ""
    }

    // ---------- mpv ----------
    Process {
        id: mpv
        command: ["mpv", "--idle=yes", "--no-video", "--no-config", "--no-terminal",
                  "--script=/etc/mpv/scripts/mpris.so",
                  "--input-ipc-server=" + root.sock,
                  "--ytdl-format=bestaudio/best",
                  // o cliente web_music dá links que o mpv consegue abrir (os outros dão 403)
                  "--ytdl-raw-options=extractor-args=youtube:player_client=web_music",
                  "--prefetch-playlist=yes", "--cache=yes", "--volume=100",
                  "--title=Orbe Música"]
        onRunningChanged: {
            if (running) { tries = 0; connect.start() }
            else { ipc.connected = false; root.paused = false }
        }
        property int tries: 0
    }
    property var pending: []
    function ensure(fn) {
        if (mpv.running && ipc.connected) { fn(); return }
        pending = pending.concat([fn])
        if (!mpv.running) mpv.running = true
    }
    // O socket aparece um instante depois do mpv abrir
    Timer {
        id: connect
        interval: 250; repeat: true
        onTriggered: {
            if (ipc.connected || mpv.tries++ > 40) { stop(); return }
            ipc.connected = true
        }
    }
    Socket {
        id: ipc
        path: root.sock
        onConnectedChanged: {
            if (!connected) return
            connect.stop()
            root.send(["observe_property", 1, "playlist-pos"])
            root.send(["observe_property", 2, "pause"])
            const p = root.pending; root.pending = []
            for (const fn of p) fn()
        }
        parser: SplitParser {
            onRead: line => {
                let m
                try { m = JSON.parse(line) } catch (e) { return }
                if (m.event !== "property-change") return
                if (m.name === "playlist-pos" && typeof m.data === "number") { root.pos = m.data; root.save() }
                else if (m.name === "pause") root.paused = !!m.data
            }
        }
    }
    function send(cmd) {
        if (!ipc.connected) return
        ipc.write(JSON.stringify({ command: cmd }) + "\n")
        ipc.flush()
    }

    // ---------- Tocar ----------
    function setQueue(tracks, start) {
        if (!tracks.length) return
        queue = tracks
        ensure(() => {
            send(["playlist-clear"])
            send(["loadfile", urlOf(tracks[0]), "replace"])
            for (let i = 1; i < tracks.length; i++) send(["loadfile", urlOf(tracks[i]), "append"])
            if (start > 0) send(["playlist-play-index", start])
            send(["set_property", "pause", false])
        })
        save()
    }
    // Uma música: toca e emenda o rádio dela (como o YouTube Music faz)
    function play(t) {
        setQueue([t], 0)
        if (!t.file) { radioJob.seed = t.id; radioJob.command = [script, "radio", t.id]; radioJob.running = true }
    }
    function playFrom(tracks, i) { setQueue(tracks, i) }
    function playNext(t) {
        if (!mpv.running || pos < 0) { play(t); return }
        const q = queue.slice(); q.splice(pos + 1, 0, t); queue = q
        send(["loadfile", urlOf(t), "insert-next"])
        save()
    }
    function enqueue(t) {
        if (!mpv.running || !queue.length) { play(t); return }
        queue = queue.concat([t])
        send(["loadfile", urlOf(t), "append-play"])
        save()
    }
    function jump(i) {
        if (!mpv.running) { setQueue(queue, i); return }   // fila restaurada: começa daí
        send(["playlist-play-index", i]); send(["set_property", "pause", false])
    }
    function removeAt(i) {
        if (i === pos) return
        const q = queue.slice(); q.splice(i, 1); queue = q
        send(["playlist-remove", i])
        if (i < pos) pos--
        save()
    }
    function togglePause() { if (mpv.running) send(["cycle", "pause"]); else if (queue.length) setQueue(queue, Math.max(0, pos)) }
    function stop() { send(["quit"]); pos = -1; save() }
    function clearQueue() { if (mpv.running) send(["quit"]); queue = []; pos = -1; save() }

    Process {
        id: radioJob
        property string seed: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let r = {}
                try { r = JSON.parse(text) } catch (e) { return }
                // Só emenda se ainda é a mesma música sozinha na fila
                if (root.queue.length !== 1 || root.queue[0].id !== radioJob.seed) return
                const more = (r.tracks ?? []).filter(t => t.id !== radioJob.seed)
                root.queue = root.queue.concat(more)
                root.ensure(() => { for (const t of more) root.send(["loadfile", root.urlOf(t), "append"]) })
                root.save()
            }
        }
    }

    // ---------- Fila salva ----------
    FileView {
        id: stateFile
        path: Quickshell.statePath("ytm-queue.json")
        printErrors: false
        onLoaded: {
            try { const s = JSON.parse(text()); root.queue = s.queue ?? []; root.pos = Math.min(s.pos ?? -1, root.queue.length - 1) } catch (e) {}
        }
    }
    Timer { id: saveLater; interval: 800; onTriggered: stateFile.setText(JSON.stringify({ queue: root.queue.slice(0, 300), pos: root.pos })) }
    function save() { saveLater.restart() }

    // ---------- Busca, álbuns e playlists ----------
    property string query: ""
    property var results: ({ songs: [], albums: [], playlists: [] })
    property bool searching: false
    property string error: ""
    function search(q) {
        q = q.trim()
        if (!q) return
        // Link de playlist colado na busca: abre a playlist
        if (/[?&]list=/.test(q)) { open("playlist", q, ""); return }
        query = q; searching = true; error = ""
        searchJob.running = false
        searchJob.command = [script, "search", q]
        searchJob.running = true
    }
    // Busca e já toca a primeira (`qs ipc call music play "…"`, atalhos, lançador)
    property bool playFirst: false
    function playQuery(q) { playFirst = true; search(q) }
    Process {
        id: searchJob
        stdout: StdioCollector {
            onStreamFinished: {
                root.searching = false
                try {
                    const r = JSON.parse(text)
                    if (r.error) root.error = I18n.t("Sem conexão com o YouTube Music")
                    else {
                        root.results = r
                        if (root.playFirst && r.songs?.length) root.play(r.songs[0])
                    }
                    root.playFirst = false
                } catch (e) { root.error = I18n.t("Sem conexão com o YouTube Music") }
            }
        }
    }
    property var detail: null             // { kind, title, tracks } (álbum ou playlist aberto)
    property bool loadingDetail: false
    function open(kind, id, title) {
        detail = { kind: kind, title: title, tracks: [] }
        loadingDetail = true
        detailJob.running = false
        detailJob.command = [script, kind, id]
        detailJob.running = true
    }
    Process {
        id: detailJob
        stdout: StdioCollector {
            onStreamFinished: {
                root.loadingDetail = false
                try {
                    const r = JSON.parse(text)
                    if (r.error) { root.error = I18n.t("Não foi possível abrir"); root.detail = null; return }
                    root.detail = Object.assign({}, root.detail, { title: r.title || root.detail?.title, tracks: r.tracks ?? [] })
                } catch (e) { root.detail = null }
            }
        }
    }

    // ---------- Downloads (offline) ----------
    property var downloads: []            // baixadas (com "file")
    property var downloading: ({})        // id -> porcentagem
    property var dlQueue: []
    function refreshDownloads() { localJob.running = true }
    Process {
        id: localJob
        command: [root.script, "local"]
        stdout: StdioCollector { onStreamFinished: { try { root.downloads = JSON.parse(text).tracks ?? [] } catch (e) {} } }
    }
    Component.onCompleted: refreshDownloads()
    function isDownloaded(id) { return downloads.some(t => t.id === id) }
    function download(t) {
        if (!t?.id || isDownloaded(t.id) || t.id in downloading) return
        const d = Object.assign({}, downloading); d[t.id] = 0; downloading = d
        dlQueue = dlQueue.concat([t.id])
        if (!dlJob.running) nextDownload()
    }
    function downloadAll(tracks) { for (const t of tracks) download(t) }
    function nextDownload() {
        if (!dlQueue.length) return
        const id = dlQueue[0]; dlQueue = dlQueue.slice(1)
        dlJob.vid = id
        dlJob.command = [script, "download", id]
        dlJob.running = true
    }
    Process {
        id: dlJob
        property string vid: ""
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/^pct (\d+)/)
                if (m) { const d = Object.assign({}, root.downloading); d[dlJob.vid] = parseInt(m[1]); root.downloading = d }
            }
        }
        onExited: {
            const d = Object.assign({}, root.downloading); delete d[vid]; root.downloading = d
            root.refreshDownloads()
            root.nextDownload()
        }
    }
    function removeDownload(t) {
        if (!t.file) return
        Quickshell.execDetached(["gio", "trash", t.file])   // vai para a lixeira
        downloads = downloads.filter(x => x.id !== t.id)
    }

    function fmt(s) { s = Math.round(s || 0); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }
}

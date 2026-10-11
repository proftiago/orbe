package dev.orbe.ilha;

import android.app.Notification;
import android.app.NotificationManager;
import android.content.ComponentName;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.drawable.Drawable;
import android.media.MediaMetadata;
import android.media.session.MediaController;
import android.media.session.MediaSessionManager;
import android.media.session.PlaybackState;
import android.os.Handler;
import android.os.Looper;
import android.os.PowerManager;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Lê o que a ilha mostra: música (sessões de mídia), chamada e timer (pelas
 * notificações do telefone e do relógio) e os avisos de mensagens.
 */
public class NotifService extends NotificationListenerService {
    private final Handler ui = new Handler(Looper.getMainLooper());
    private MediaSessionManager msm;
    private MediaController current;
    private final Map<String, Long> recent = new HashMap<>();   // evita repetir o mesmo aviso
    private final Map<String, Long> seenKey = new HashMap<>();  // notificações já vistas (atualizações não contam)

    private final MediaController.Callback mediaCb = new MediaController.Callback() {
        @Override public void onPlaybackStateChanged(PlaybackState s) { mediaChanged(); }
        @Override public void onMetadataChanged(MediaMetadata m) { mediaChanged(); }
        @Override public void onSessionDestroyed() { pickSession(null); }
    };
    private final MediaSessionManager.OnActiveSessionsChangedListener sessionsCb = this::pickSession;

    @Override public void onListenerConnected() {
        Hub.I.ctx = getApplicationContext();
        msm = getSystemService(MediaSessionManager.class);
        ComponentName me = new ComponentName(this, NotifService.class);
        msm.addOnActiveSessionsChangedListener(sessionsCb, me, ui);
        pickSession(msm.getActiveSessions(me));
        for (StatusBarNotification sbn : getActiveNotifications()) track(sbn, false);
    }

    @Override public void onListenerDisconnected() {
        if (msm != null) msm.removeOnActiveSessionsChangedListener(sessionsCb);
        if (current != null) current.unregisterCallback(mediaCb);
    }

    // ---------------------------------------------------------------- música
    private void pickSession(List<MediaController> list) {
        if (list == null) list = msm.getActiveSessions(new ComponentName(this, NotifService.class));
        MediaController best = null;
        for (MediaController c : list) {
            PlaybackState s = c.getPlaybackState();
            if (s != null && s.getState() == PlaybackState.STATE_PLAYING) { best = c; break; }
            if (best == null) best = c;
        }
        if (current != null && (best == null || !best.getSessionToken().equals(current.getSessionToken()))) {
            current.unregisterCallback(mediaCb);
        }
        if (best == null) {
            current = null;
            Hub.I.media = null;
        } else if (current == null || !best.getSessionToken().equals(current.getSessionToken())) {
            current = best;
            current.registerCallback(mediaCb, ui);
            Hub.I.media = new Hub.Media(current);
        }
        Hub.I.changed();
    }

    private void mediaChanged() {
        if (Hub.I.media == null) return;
        boolean was = Hub.I.media.playing();
        Hub.I.media.read();
        Hub.I.changed();
    }

    // ---------------------------------------------------------- notificações
    @Override public void onNotificationPosted(StatusBarNotification sbn) { track(sbn, true); }

    @Override public void onNotificationRemoved(StatusBarNotification sbn) {
        Notification n = sbn.getNotification();
        if (Notification.CATEGORY_CALL.equals(n.category) && Hub.I.call != null) { Hub.I.call = null; Hub.I.changed(); }
        if (isTimer(sbn) && Hub.I.timer != null) { Hub.I.timer = null; Hub.I.changed(); }
        if (Hub.I.chrono != null && sbn.getKey().equals(chronoKey)) { Hub.I.chrono = null; chronoKey = null; Hub.I.changed(); }
    }

    private String chronoKey;

    /** Tempo contando para cima numa notificação fixa: cronômetro, gravação de tela, gravador. */
    private boolean isChrono(StatusBarNotification sbn) {
        Notification n = sbn.getNotification();
        if (!sbn.isOngoing() || Notification.CATEGORY_CALL.equals(n.category)) return false;
        if (n.extras.containsKey(Notification.EXTRA_MEDIA_SESSION)) return false;
        if (n.extras.getBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN)) return false;
        String pkg = sbn.getPackageName();
        if (n.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER)) return true;
        return isRecording(sbn) && n.when > 0;
    }

    private boolean isRecording(StatusBarNotification sbn) {
        String pkg = sbn.getPackageName();
        String ch = sbn.getNotification().getChannelId();
        return pkg.contains("recorder") || (ch != null && ch.toLowerCase().contains("record"));
    }

    private boolean isTimer(StatusBarNotification sbn) {
        Notification n = sbn.getNotification();
        return n.extras.getBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN)
                && n.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER)
                && sbn.getPackageName().contains("clock");
    }

    private void track(StatusBarNotification sbn, boolean announce) {
        Notification n = sbn.getNotification();
        String pkg = sbn.getPackageName();
        if (pkg.startsWith("dev.orbe")) return;

        // Chamada (tocando ou em andamento)
        if (Notification.CATEGORY_CALL.equals(n.category)) {
            if (Hub.I.call == null) Hub.I.call = new Hub.Call();
            Hub.I.call.from(n);
            Hub.I.changed();
            if (announce && Hub.I.call.since == 0 && Hub.I.island != null && Cfg.on(this, Cfg.CALLS)) Hub.I.island.expand(Hub.I.call);
            return;
        }
        // Timer do relógio
        if (isTimer(sbn)) {
            if (Hub.I.timer == null) Hub.I.timer = new Hub.Timer();
            Hub.I.timer.end = n.when;
            Hub.I.timer.open = n.contentIntent;
            CharSequence t = n.extras.getCharSequence(Notification.EXTRA_TITLE);
            if (t != null && t.length() < 30) Hub.I.timer.label = t.toString();
            Hub.I.changed();
            return;
        }
        // Cronômetro / gravação de tela / gravador de voz
        if (isChrono(sbn)) {
            Hub.Chrono ch = Hub.I.chrono;
            if (ch == null || !sbn.getKey().equals(chronoKey)) {
                if (ch != null && ch.recording && !isRecording(sbn)) return;      // gravação tem prioridade
                ch = new Hub.Chrono();
            }
            ch.recording = isRecording(sbn);
            ch.screen = ch.recording && pkg.equals("com.android.systemui");
            ch.base = n.when > 0 ? n.when : System.currentTimeMillis();
            ch.open = n.contentIntent;
            ch.label = ch.recording ? (ch.screen ? "Gravando a tela" : "Gravando áudio") : "Cronômetro";
            boolean isNew = Hub.I.chrono == null;
            Hub.I.chrono = ch;
            chronoKey = sbn.getKey();
            Hub.I.changed();
            return;
        }
        if (!announce || !Cfg.on(this, Cfg.BANNERS)) return;

        // Aviso rápido de mensagens e afins
        if (sbn.isOngoing() || (n.flags & Notification.FLAG_GROUP_SUMMARY) != 0) return;
        // serviços em segundo plano e notificações que só se atualizam (bateria, downloads…)
        if ((n.flags & (Notification.FLAG_FOREGROUND_SERVICE | Notification.FLAG_NO_CLEAR)) != 0) return;
        Long seen = seenKey.get(sbn.getKey());
        if ((n.flags & Notification.FLAG_ONLY_ALERT_ONCE) != 0 && seen != null) return;
        if (seen != null && System.currentTimeMillis() - seen < 120000 && sbn.getPostTime() - seen < 120000
                && !Notification.CATEGORY_MESSAGE.equals(n.category)) return;
        seenKey.put(sbn.getKey(), System.currentTimeMillis());
        if (seenKey.size() > 200) seenKey.clear();
        if (n.extras.containsKey(Notification.EXTRA_MEDIA_SESSION)) return;
        if (Notification.CATEGORY_PROGRESS.equals(n.category) || Notification.CATEGORY_TRANSPORT.equals(n.category)
                || Notification.CATEGORY_SERVICE.equals(n.category) || Notification.CATEGORY_SYSTEM.equals(n.category)) return;
        Ranking r = new Ranking();
        if (getCurrentRanking().getRanking(sbn.getKey(), r) && r.getImportance() < NotificationManager.IMPORTANCE_DEFAULT) return;
        if (!getSystemService(PowerManager.class).isInteractive()) return;

        CharSequence title = n.extras.getCharSequence(Notification.EXTRA_TITLE);
        CharSequence text = n.extras.getCharSequence(Notification.EXTRA_BIG_TEXT);
        if (text == null) text = n.extras.getCharSequence(Notification.EXTRA_TEXT);
        if (title == null && text == null) return;
        String key = sbn.getKey() + "|" + text;
        long now = System.currentTimeMillis();
        Long last = recent.get(key);
        if (last != null && now - last < 30000) return;
        recent.put(key, now);
        if (recent.size() > 60) recent.clear();

        Drawable icon = null;
        try {
            PackageManager pm = getPackageManager();
            icon = pm.getApplicationIcon(pkg);
        } catch (Exception ignored) { }
        Bitmap avatar = Hub.largeIcon(n);
        if (Hub.I.island != null) {
            Hub.I.island.banner(icon, avatar, Hub.s(title), Hub.s(text), n.contentIntent, 4200);
        }
    }
}

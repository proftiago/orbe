package dev.orbe.home;

import android.app.Notification;
import android.os.Handler;
import android.os.Looper;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;

import java.util.HashMap;
import java.util.Map;

/** Conta as notificações de cada app para as bolinhas vermelhas nos ícones. */
public class Badges extends NotificationListenerService {
    static volatile Map<String, Integer> counts = new HashMap<>();
    static volatile boolean connected;
    static Runnable listener;                      // o Home se registra aqui
    static volatile Badges instance;               // as Rotinas usam para o Não perturbe e o silêncio
    private static final Handler main = new Handler(Looper.getMainLooper());

    static int count(String pkg) {
        Integer n = counts.get(pkg);
        return n == null ? 0 : n;
    }

    @Override public void onListenerConnected() {
        connected = true;
        instance = this;
        Rotinas.init(this);
        Rotinas.applied = false;
        Rotinas.check();
        Live.refresh(this);
        recount();
        // Conversas (Tree): junta as mensagens que já estão na cortina
        TreeStore.init(this);
        TreeStore.connected = true;
        try {
            StatusBarNotification[] all = getActiveNotifications();
            if (all != null) for (StatusBarNotification s : all) TreeStore.onPosted(this, s, false);
            TreeStore.save();
        } catch (Exception ignored) {
        }
        TreeStore.changed();
    }

    @Override public void onListenerDisconnected() {
        connected = false;
        instance = null;
        Live.clear();
        counts = new HashMap<>();
        notifyHome();
    }

    @Override public void onNotificationPosted(StatusBarNotification sbn) {
        recount();
        TreeStore.init(this);
        TreeStore.onPosted(this, sbn, true);
        Rotinas.silence(this, sbn);
        Live.refresh(this);
    }

    @Override public void onNotificationRemoved(StatusBarNotification sbn, RankingMap rm, int reason) {
        recount();
        // Sumiu porque a pessoa leu no app, tocou ou dispensou: a conversa deixa de contar como não lida
        boolean seen = reason == REASON_APP_CANCEL || reason == REASON_CLICK || reason == REASON_CANCEL
            || reason == REASON_CANCEL_ALL || reason == REASON_GROUP_SUMMARY_CANCELED;
        TreeStore.onRemoved(sbn, seen);
        Live.refresh(this);
    }

    private void recount() {
        HashMap<String, Integer> m = new HashMap<>();
        try {
            StatusBarNotification[] all = getActiveNotifications();
            if (all != null) for (StatusBarNotification s : all) {
                if (s.isOngoing() || !s.isClearable()) continue;
                Notification n = s.getNotification();
                if ((n.flags & Notification.FLAG_GROUP_SUMMARY) != 0) continue;
                m.merge(s.getPackageName(), n.number > 0 ? n.number : 1, Integer::sum);
            }
        } catch (Exception ignored) {
        }
        counts = m;
        notifyHome();
    }

    private static void notifyHome() {
        main.post(() -> { if (listener != null) listener.run(); });
    }
}

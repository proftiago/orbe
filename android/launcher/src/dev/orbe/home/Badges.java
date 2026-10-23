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
    private static final Handler main = new Handler(Looper.getMainLooper());

    static int count(String pkg) {
        Integer n = counts.get(pkg);
        return n == null ? 0 : n;
    }

    @Override public void onListenerConnected() {
        connected = true;
        recount();
    }

    @Override public void onListenerDisconnected() {
        connected = false;
        counts = new HashMap<>();
        notifyHome();
    }

    @Override public void onNotificationPosted(StatusBarNotification sbn) { recount(); }

    @Override public void onNotificationRemoved(StatusBarNotification sbn) { recount(); }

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

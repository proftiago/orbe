package dev.orbe.ratio;

import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;

/** Lê as notificações de conversa para o Tree (acesso às notificações do Android). */
public class TreeListener extends NotificationListenerService {
    @Override public void onListenerConnected() {
        Ui.init(this);
        TreeStore.init(this);
        TreeStore.connected = true;
        try {
            StatusBarNotification[] all = getActiveNotifications();
            if (all != null) for (StatusBarNotification s : all) TreeStore.onPosted(this, s);
        } catch (Exception ignored) {
        }
        TreeStore.changed();
    }

    @Override public void onListenerDisconnected() {
        TreeStore.connected = false;
        TreeStore.changed();
    }

    @Override public void onNotificationPosted(StatusBarNotification sbn) {
        TreeStore.init(this);
        TreeStore.onPosted(this, sbn);
    }

    @Override public void onNotificationRemoved(StatusBarNotification sbn) { TreeStore.onRemoved(sbn); }
}

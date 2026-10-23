package dev.orbe.ratio;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** "Adiar": na hora marcada, lembra de responder a conversa. */
public class SnoozeReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context c, Intent i) {
        String title = i.getStringExtra("titulo");
        NotificationManager nm = c.getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel("adiar", "Conversas adiadas", NotificationManager.IMPORTANCE_DEFAULT));
        Intent open = new Intent(c, Ratio.class).setAction("dev.orbe.ratio.TREE").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        PendingIntent pi = PendingIntent.getActivity(c, 0, open, PendingIntent.FLAG_IMMUTABLE);
        Notification n = new Notification.Builder(c, "adiar")
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle("Responder " + title)
            .setContentText("Você adiou esta conversa no Tree")
            .setContentIntent(pi)
            .setAutoCancel(true)
            .build();
        nm.notify(title != null ? title.hashCode() : 1, n);
        TreeStore.changed();
    }
}

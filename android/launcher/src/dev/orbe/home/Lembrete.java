package dev.orbe.home;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** Conversa adiada: na hora marcada, lembra de responder. */
public class Lembrete extends BroadcastReceiver {
    @Override public void onReceive(Context c, Intent i) {
        String title = i.getStringExtra("titulo");
        NotificationManager nm = c.getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel("adiadas", Tr.t("Conversas adiadas"), NotificationManager.IMPORTANCE_DEFAULT));
        Intent open = new Intent(c, Home.class).setAction(Intent.ACTION_MAIN).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        PendingIntent pi = PendingIntent.getActivity(c, 0, open, PendingIntent.FLAG_IMMUTABLE);
        nm.notify(title != null ? title.hashCode() : 1, new Notification.Builder(c, "adiadas")
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle(Tr.t("Responder ") + title)
            .setContentText(Tr.t("Você pediu para lembrar desta conversa"))
            .setContentIntent(pi).setAutoCancel(true).build());
        TreeStore.changed();
    }
}

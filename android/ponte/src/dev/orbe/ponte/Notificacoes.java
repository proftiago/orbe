package dev.orbe.ponte;

import android.app.Notification;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.os.Bundle;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;

import org.json.JSONObject;

import java.nio.charset.StandardCharsets;

// Repete no PC as notificações do celular (mensagens, e-mails, lembretes…).
// Ignora as fixas (música, downloads), resumos de grupo e as do sistema.
public class Notificacoes extends NotificationListenerService {
    String ultima = "";
    long quando;

    @Override
    public void onNotificationPosted(StatusBarNotification sbn) {
        if (!Rede.prefs(this).getBoolean("notificacoes", true) || Rede.pc(this) == null) return;
        String pkg = sbn.getPackageName();
        if (pkg.equals(getPackageName()) || pkg.equals("android") || pkg.equals("com.android.systemui")) return;
        Notification n = sbn.getNotification();
        if (sbn.isOngoing() || (n.flags & Notification.FLAG_GROUP_SUMMARY) != 0
            || (n.flags & Notification.FLAG_LOCAL_ONLY) != 0) return;
        Bundle e = n.extras;
        CharSequence titulo = e.getCharSequence(Notification.EXTRA_TITLE);
        CharSequence texto = e.getCharSequence(Notification.EXTRA_BIG_TEXT);
        if (texto == null) texto = e.getCharSequence(Notification.EXTRA_TEXT);
        if (titulo == null && texto == null) return;
        String chave = pkg + titulo + texto;
        long agora = System.currentTimeMillis();
        if (chave.equals(ultima) && agora - quando < 10_000) return;   // atualizações repetidas
        ultima = chave;
        quando = agora;
        try {
            PackageManager pm = getPackageManager();
            ApplicationInfo ai = pm.getApplicationInfo(pkg, 0);
            JSONObject j = new JSONObject();
            j.put("app", pm.getApplicationLabel(ai).toString());
            j.put("titulo", titulo == null ? "" : titulo.toString());
            j.put("texto", texto == null ? "" : texto.toString());
            Rede.enviar(this, "/notif", j.toString().getBytes(StandardCharsets.UTF_8), null, null);
        } catch (Exception ignored) {
        }
    }
}

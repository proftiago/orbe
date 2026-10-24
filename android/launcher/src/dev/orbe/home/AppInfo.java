package dev.orbe.home;

import android.content.ComponentName;
import android.graphics.Bitmap;
import android.os.UserHandle;

/** Um app instalado (uma atividade de abertura). */
final class AppInfo {
    final String key;
    final ComponentName cn;
    final UserHandle user;
    String label = "";
    Bitmap icon;
    android.graphics.drawable.Drawable raw;   // ícone original (para desenhar grande)
    Bitmap bigIcon;
    long installed;
    long usage;              // tempo de uso nos últimos 14 dias (ms)
    String category = Tr.t("Outros");

    AppInfo(String key, ComponentName cn, UserHandle user) {
        this.key = key;
        this.cn = cn;
        this.user = user;
    }

    String pkg() { return cn.getPackageName(); }
}

package dev.orbe.controle;

import android.content.Context;
import android.content.res.Resources;
import android.graphics.drawable.Drawable;

/** Ícones dos botões: os mesmos da interface do sistema (SystemUI), para combinar com a ROM. */
final class Icone {
    private static Resources sysui;

    static Drawable get(Context c, String... names) {
        if (sysui == null) {
            try { sysui = c.createPackageContext("com.android.systemui", 0).getResources(); } catch (Exception ignored) { }
        }
        for (String n : names) {
            Drawable d = load(sysui, n, "com.android.systemui");
            if (d == null) d = load(Resources.getSystem(), n, "android");
            if (d != null) {
                return d.mutate();
            }
        }
        return null;
    }

    private static Drawable load(Resources r, String name, String pkg) {
        if (r == null) return null;
        try {
            int id = r.getIdentifier(name, "drawable", pkg);
            return id == 0 ? null : r.getDrawable(id, null);
        } catch (Exception e) {
            return null;
        }
    }
}

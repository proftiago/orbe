package dev.orbe.pastas;

import android.app.Activity;
import android.view.View;
import android.view.ViewGroup;

import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;

/** No launcher: aplica os ajustes novos (força do desfoque e redesenho das pastas). */
final class Settings {
    private static int lastBlur = -1;

    static void apply(Activity act) {
        try {
            int pct = Math.max(20, Math.min(100, Prefs.blurPct()));
            if (pct != lastBlur) {
                lastBlur = pct;
                // A força do desfoque é a do Axion (vale para o launcher todo)
                android.provider.Settings.Secure.putInt(act.getContentResolver(), "pulse_launcher_blur_radius_pct", pct);
            }
        } catch (Throwable t) {
            XposedBridge.log("OrbePastas: força do desfoque: " + t);
        }
        refreshIcons(act.getWindow().getDecorView());
    }

    private static void refreshIcons(View v) {
        String cn = v.getClass().getName();
        if (cn.equals("com.android.launcher3.Hotseat")) v.invalidate();
        if (cn.equals("com.android.launcher3.folder.FolderIcon")) {
            v.requestLayout();
            v.invalidate();
            try { XposedHelpers.callMethod(v, "updateTextVisibility"); } catch (Throwable ignored) { }
        }
        if (v instanceof ViewGroup) {
            ViewGroup g = (ViewGroup) v;
            for (int i = 0; i < g.getChildCount(); i++) refreshIcons(g.getChildAt(i));
        }
    }
}

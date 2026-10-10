package dev.orbe.ilha;

import android.content.Context;
import android.content.SharedPreferences;

/** Ajustes da Orbe Ilha (mesmo arquivo de ajustes do Orbe Configuration). */
final class Cfg {
    static final String SCALE = "ilha_scale";        // 60..100 (%)
    static final String MEDIA = "ilha_media", BANNERS = "ilha_banners", CHARGE = "ilha_charge",
            CALLS = "ilha_calls", TIMERS = "ilha_timers";

    private static SharedPreferences sp;

    static SharedPreferences prefs(Context c) {
        if (sp == null) {
            try { sp = c.getSharedPreferences("orbe", Context.MODE_WORLD_READABLE); }
            catch (SecurityException e) { sp = c.getSharedPreferences("orbe", Context.MODE_PRIVATE); }
        }
        return sp;
    }

    static float scale(Context c) { return Math.max(60, Math.min(100, prefs(c).getInt(SCALE, 100))) / 100f; }
    static boolean on(Context c, String key) { return prefs(c).getBoolean(key, true); }
}

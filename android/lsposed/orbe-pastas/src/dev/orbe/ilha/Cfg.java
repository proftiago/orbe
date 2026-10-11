package dev.orbe.ilha;

import android.content.Context;
import android.content.SharedPreferences;

/** Ajustes da Orbe Ilha (mesmo arquivo de ajustes do Orbe Configuration). */
final class Cfg {
    static final String SCALE = "ilha_scale";        // 35..100 (%)
    static final String COMPACT_W = "ilha_compact_w";  // largura da pílula com algo rolando (dp)
    static final String OFFSET_Y = "ilha_offset_y";
    static final String STYLE = "ilha_style";            // iphone (topo, preta) | coloros (embaixo, vidro)  // -30..30 dp: acerto fino da altura em relação à câmera
    static final String MEDIA = "ilha_media", BANNERS = "ilha_banners", CHARGE = "ilha_charge",
            CALLS = "ilha_calls", TIMERS = "ilha_timers", VOLUME = "orbe_volume",
            // eventos do sistema (como no PenguinOS)
            EV_SOUND = "ilha_ev_som", EV_AUDIO = "ilha_ev_fones", EV_TORCH = "ilha_ev_lanterna",
            EV_UNLOCK = "ilha_ev_desbloqueio", EV_ALARM = "ilha_ev_alarme", EV_NET = "ilha_ev_rede",
            EV_CHRONO = "ilha_ev_cronometro", EV_BATTERY = "ilha_ev_bateria";

    private static SharedPreferences sp;

    static SharedPreferences prefs(Context c) {
        if (sp == null) {
            try { sp = c.getSharedPreferences("orbe", Context.MODE_WORLD_READABLE); }
            catch (SecurityException e) { sp = c.getSharedPreferences("orbe", Context.MODE_PRIVATE); }
        }
        return sp;
    }

    static float scale(Context c) { return 1f; }
    static int compactW(Context c) { return Math.max(110, Math.min(260, prefs(c).getInt(COMPACT_W, 236))); }
    static boolean colorOS(Context c) { return "coloros".equals(prefs(c).getString(STYLE, "iphone")); }
    static int offsetY(Context c) { return Math.max(-30, Math.min(30, prefs(c).getInt(OFFSET_Y, 0))); }
    static boolean on(Context c, String key) { return prefs(c).getBoolean(key, true); }
}

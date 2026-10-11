package dev.orbe.pastas;

import de.robv.android.xposed.XSharedPreferences;

/**
 * Ajustes do Orbe Pastas. O app (SettingsActivity) grava; o launcher lê pelo
 * XSharedPreferences do Vector e relê quando o arquivo muda.
 */
final class Prefs {
    static final String FILE = "orbe";
    static final String GLASS_OPACITY = "glass_opacity";   // 0..100: quanto a cor cobre o desfoque
    static final String GLASS_TONE = "glass_tone";         // auto | dark | light
    static final String GLASS_EDGE = "glass_edge";         // borda clara de vidro
    static final String BLUR_PCT = "blur_pct";             // força do desfoque do Axion (20..100)
    static final String OPEN_BLUR = "open_blur";           // desfoque da pasta aberta (10..60)
    static final String SHOW_LABEL = "show_label";         // nome embaixo da pasta fechada
    static final String DOCK_GLASS = "dock_glass";         // barra de vidro atrás do dock
    static final String SPRING_OPEN = "spring_open";       // abrir apps com mola
    static final String QS_GLASS = "qs_glass";             // central de controle de vidro (SystemUI)
    static final String QS_GLASS_OPACITY = "qs_glass_opacity";  // 15..80 (%)
    static final String DOCK_FROST = "dock_frost";         // dock em vidro fosco claro (senão, igual às pastas)

    static final int D_GLASS_OPACITY = 30, D_BLUR_PCT = 100, D_OPEN_BLUR = 40;
    static final String D_GLASS_TONE = "auto";
    static final boolean D_GLASS_EDGE = true, D_SHOW_LABEL = false, D_DOCK_GLASS = true, D_SPRING_OPEN = true, D_DOCK_FROST = true;

    private static XSharedPreferences xp;
    private static int version;            // muda quando os ajustes mudam

    /** No launcher: relê se o app gravou algo novo. Devolve true se mudou. */
    static synchronized boolean refresh() {
        if (xp == null) {
            xp = new XSharedPreferences(BuildInfo.PACKAGE, FILE);
            version++;
            return true;
        }
        if (xp.hasFileChanged()) {
            xp.reload();
            version++;
            return true;
        }
        return false;
    }

    static int version() { return version; }

    private static synchronized void ensure() {
        if (xp == null) refresh();
    }

    static int glassOpacity() { ensure(); return xp.getInt(GLASS_OPACITY, D_GLASS_OPACITY); }
    static String glassTone() { ensure(); return xp.getString(GLASS_TONE, D_GLASS_TONE); }
    static boolean glassEdge() { ensure(); return xp.getBoolean(GLASS_EDGE, D_GLASS_EDGE); }
    static int blurPct() { ensure(); return xp.getInt(BLUR_PCT, D_BLUR_PCT); }
    static int openBlur() { ensure(); return xp.getInt(OPEN_BLUR, D_OPEN_BLUR); }
    static boolean qsGlass() { ensure(); return xp.getBoolean(QS_GLASS, true); }
    // widgets da tela de bloqueio (clima vem do app: Weather)
    static boolean lockWidgets() { ensure(); return xp.getBoolean("ls_widgets", true); }
    static int lockWidgetsY() { ensure(); return xp.getInt("ls_widgets_y", 0); }
    static long wxTime() { ensure(); return xp.getLong("wx_time", 0); }
    static int wxTemp() { ensure(); return xp.getInt("wx_temp", 0); }
    static int wxCode() { ensure(); return xp.getInt("wx_code", 0); }
    static boolean wxDay() { ensure(); return xp.getBoolean("wx_day", true); }
    static boolean powerIos() { ensure(); return xp.getBoolean("power_ios", true); }
    static boolean qsLight() { ensure(); return !"escuro".equals(xp.getString("qs_tone", "claro")); }
    static boolean qsPlayer() { ensure(); return xp.getBoolean("qs_player", true); }
    static boolean notifGlass() { ensure(); return xp.getBoolean("notif_glass", true); }
    static boolean qsGlassEdge() { ensure(); return xp.getBoolean("qs_glass_edge", true); }
    static int qsGlassOpacity() { ensure(); return Math.max(15, Math.min(80, xp.getInt(QS_GLASS_OPACITY, 38))); }
    static boolean dockFrost() { ensure(); return xp.getBoolean(DOCK_FROST, D_DOCK_FROST); }
    static boolean springOpen() { ensure(); return xp.getBoolean(SPRING_OPEN, D_SPRING_OPEN); }
    static boolean dockGlass() { ensure(); return xp.getBoolean(DOCK_GLASS, D_DOCK_GLASS); }
    static boolean showLabel() { ensure(); return xp.getBoolean(SHOW_LABEL, D_SHOW_LABEL); }

    static final class BuildInfo {
        static final String PACKAGE = "dev.orbe.pastas";
    }
}

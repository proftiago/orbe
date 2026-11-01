package dev.orbe.home;

import android.content.Context;
import android.content.SharedPreferences;

/** Ajustes do Orbe Início (Ajustes › no modo de edição). */
final class Prefs {
    static final String[] STYLES = {Tr.t("Padrão"), Tr.t("Escuro"), Tr.t("Tingido"), Tr.t("Transparente")};
    static final String[] MODES = {Tr.t("Automático"), Tr.t("Claro"), Tr.t("Escuro")};
    /** Cores para o Tingido (0 = a cor do papel de parede). */
    static final int[] TINTS = {0, 0xFF0A84FF, 0xFF5E5CE6, 0xFFBF5AF2, 0xFFFF375F, 0xFFFF453A, 0xFFFF9F0A, 0xFFFFD60A,
        0xFF30D158, 0xFF64D2FF, 0xFF8E8E93};
    static final String[] GRIDS = {Tr.t("4 × 6"), Tr.t("5 × 6"), Tr.t("4 × 7")};
    static final int[][] GRID_DIMS = {{4, 6}, {5, 6}, {4, 7}};
    static final String[] SIZES = {Tr.t("Pequeno"), Tr.t("Médio"), Tr.t("Grande")};
    static final int[] SIZE_DP = {54, 62, 70};

    private static SharedPreferences sp;

    static void init(Context c) { sp = c.getSharedPreferences("ajustes", Context.MODE_PRIVATE); }

    static int style() { return sp.getInt("estilo", 0); }          // 0 normal, 1 escuro, 2 tingido
    static boolean labels() { return sp.getBoolean("nomes", true); }
    static int grid() { return sp.getInt("grade", 0); }
    static int size() { return sp.getInt("tamanho", 1); }
    static final int ICON_MIN = 44, ICON_MAX = 84;
    /** Tamanho dos ícones em dp (barra em Ajustes › Ícones e nomes); antes eram só 3 tamanhos. */
    static int iconDp() { return Ui.clamp(sp.getInt("tamanhoDp", SIZE_DP[Ui.clamp(size(), 0, 2)]), ICON_MIN, ICON_MAX); }
    static String iconLabel(int dp) { return Math.round(100f * dp / SIZE_DP[1]) + "%"; }
    static boolean badges() { return sp.getBoolean("bolinhas", true); }
    static boolean anim() { return sp.getBoolean("animacao", true); }
    static boolean free() { return sp.getBoolean("livre", true); }
    static boolean standby() { return sp.getBoolean("standby", true); }  // relógio grande carregando na horizontal
    static int glass() { return sp.getInt("vidro", 50); }              // 0 transparente … 100 fosco
    static boolean dim() { return sp.getBoolean("escurecer", true); }  // escurecer o papel de parede no modo escuro
    static boolean spatial() { return sp.getBoolean("cena", true); }  // cena espacial: papel de parede em 3D
    static boolean smallClock() { return sp.getBoolean("relogioPequeno", false); }  // Hoje: hora ao lado da data (iOS 27)
    static boolean depth() { return sp.getBoolean("profundidade", true); }  // relógio com profundidade (Hoje)
    static int mode() { return sp.getInt("modo", 0); }                 // 0 automático, 1 claro, 2 escuro
    static int tint() { return sp.getInt("cor", 0); }                  // 0 = do papel de parede
    static int intensity() { return sp.getInt("intensidade", 70); }    // 0–100 (Tingido)
    static boolean searchPill() { return sp.getBoolean("pesquisar", true); }
    static boolean motion() { return sp.getBoolean("brilho", false); }  // brilho do vidro que segue o celular (o iOS 27 deixou parado)
    static String reopen() { return sp.getString("reabrir", null); }
    static void reopen(String s) { sp.edit().putString("reabrir", s).apply(); }

    static void put(String k, int v) { sp.edit().putInt(k, v).apply(); }
    static void put(String k, boolean v) { sp.edit().putBoolean(k, v).apply(); }
}

package dev.orbe.home;

import android.content.Context;
import android.content.SharedPreferences;

/** Ajustes do Orbe Início (Ajustes › no modo de edição). */
final class Prefs {
    static final String[] STYLES = {"Normal", "Escuro", "Tingido"};
    static final String[] GRIDS = {"4 × 6", "5 × 6", "4 × 7"};
    static final int[][] GRID_DIMS = {{4, 6}, {5, 6}, {4, 7}};
    static final String[] SIZES = {"Pequeno", "Médio", "Grande"};
    static final int[] SIZE_DP = {54, 62, 70};

    private static SharedPreferences sp;

    static void init(Context c) { sp = c.getSharedPreferences("ajustes", Context.MODE_PRIVATE); }

    static int style() { return sp.getInt("estilo", 0); }          // 0 normal, 1 escuro, 2 tingido
    static boolean labels() { return sp.getBoolean("nomes", true); }
    static int grid() { return sp.getInt("grade", 0); }
    static int size() { return sp.getInt("tamanho", 1); }
    static boolean badges() { return sp.getBoolean("bolinhas", true); }
    static boolean anim() { return sp.getBoolean("animacao", true); }
    static boolean free() { return sp.getBoolean("livre", true); }

    static void put(String k, int v) { sp.edit().putInt(k, v).apply(); }
    static void put(String k, boolean v) { sp.edit().putBoolean(k, v).apply(); }
}

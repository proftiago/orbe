package dev.orbe.controle;

import android.content.Context;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.util.TypedValue;
import android.view.HapticFeedbackConstants;
import android.view.View;
import android.widget.TextView;

import java.util.HashMap;
import java.util.Locale;

/** Medidas, cores e textos do painel (o mesmo jeito do Orbe Início). */
final class Ui {
    static float d = 3f;
    static final int WHITE = 0xFFFFFFFF;
    static final int GLASS = 0x2EFFFFFF;        // cartões e botões desligados
    static final int GLASS_EDGE = 0x1FFFFFFF;
    static int accent = 0xFF7AA2F7;             // botões ligados (cor do papel de parede)

    static void init(Context c) {
        d = c.getResources().getDisplayMetrics().density;
        try { accent = c.getColor(android.R.color.system_accent1_300); } catch (Exception ignored) { }
    }

    static int dp(float v) { return Math.round(v * d); }

    static GradientDrawable rounded(int color, float rDp) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(dp(rDp));
        return g;
    }

    /** Vidro: preenchimento translúcido com um fio claro na borda. */
    static GradientDrawable glass(float rDp) {
        GradientDrawable g = rounded(GLASS, rDp);
        g.setStroke(Math.max(1, dp(0.8f)), GLASS_EDGE);
        return g;
    }

    static TextView text(Context c, CharSequence s, float sp, int color, int weight) {
        TextView t = new TextView(c);
        t.setText(s);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTextColor(color);
        t.setTypeface(Typeface.create(Typeface.DEFAULT, weight, false));
        t.setIncludeFontPadding(false);
        return t;
    }

    static void haptic(View v) { v.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK); }

    static int clamp(int v, int lo, int hi) { return Math.max(lo, Math.min(hi, v)); }

    // ---------- Textos: português, ou inglês se o sistema estiver em outro idioma ----------

    private static final boolean PT = Locale.getDefault().getLanguage().equals("pt");
    private static final HashMap<String, String> EN = new HashMap<>();
    static {
        String[] p = {
            "Wi-Fi", "Wi-Fi", "Desligado", "Off", "Ligado", "On", "Dados móveis", "Mobile data",
            "Bluetooth", "Bluetooth", "Lanterna", "Flashlight", "Não perturbe", "Do not disturb",
            "Rotação", "Auto-rotate", "Modo avião", "Airplane mode", "Localização", "Location",
            "Economia", "Battery saver", "Tema escuro", "Dark theme", "Luz noturna", "Night light",
            "NFC", "NFC", "Captura", "Screenshot", "Bloquear", "Lock", "Nada tocando", "Nothing playing",
            "Toque num app de música", "Open a music app", "Sem chip", "No SIM", "Conectado", "Connected",
            "Sem rede", "No network",
        };
        for (int i = 0; i < p.length; i += 2) EN.put(p[i], p[i + 1]);
    }

    static String t(String s) {
        if (PT) return s;
        String e = EN.get(s);
        return e != null ? e : s;
    }

    static Locale loc() { return Locale.getDefault(); }
}

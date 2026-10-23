package dev.orbe.ratio;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.util.TypedValue;
import android.view.HapticFeedbackConstants;
import android.view.View;
import android.widget.TextView;

import java.text.Normalizer;

/** Medidas, cores do modo (Escuro/Claro/Sol) e ajudantes de interface. */
final class Ui {
    static float d = 3f;

    // ---------- Modos (a Ratio é preto e branco: só muda o que é claro e o que é escuro) ----------
    static final String[] MODES = {"Escuro", "Claro", "Sol", "Foco"};
    static boolean wallpaper;           // papel de parede atrás (só Escuro e Claro, como na Ratio 4)
    static int mode;
    static int bg, fg, dim, faint, card, line, press;

    static void init(Context c) {
        d = c.getResources().getDisplayMetrics().density;
        SharedPreferences sp = c.getSharedPreferences("ajustes", Context.MODE_PRIVATE);
        setMode(sp.getInt("modo", 0));
        wallpaper = sp.getBoolean("papel", false) && (mode == 0 || mode == 1);
    }

    static void setMode(int m) {
        mode = m;
        if (m == 0) {          // Escuro: o BllocMode original
            bg = 0xFF000000; fg = 0xFFFFFFFF; dim = 0x99FFFFFF; faint = 0x4DFFFFFF; card = 0xFF111111; line = 0x1FFFFFFF; press = 0x1AFFFFFF;
        } else if (m == 1) {   // Claro
            bg = 0xFFEFEFEF; fg = 0xFF000000; dim = 0x8C000000; faint = 0x4D000000; card = 0xFFFFFFFF; line = 0x1A000000; press = 0x14000000;
        } else if (m == 2) {   // Sol: contraste máximo para usar no sol
            bg = 0xFFFFFFFF; fg = 0xFF000000; dim = 0xD9000000; faint = 0x99000000; card = 0xFFFFFFFF; line = 0xFF000000; press = 0x26000000;
        } else {               // Foco: escuro e apagado, para mexer menos no celular
            bg = 0xFF0A0A0A; fg = 0xFFBDBDBD; dim = 0x80BDBDBD; faint = 0x45BDBDBD; card = 0xFF141414; line = 0x14FFFFFF; press = 0x12FFFFFF;
        }
    }

    static boolean light() { return mode == 1 || mode == 2; }

    static int dp(float v) { return Math.round(v * d); }

    static GradientDrawable rounded(int color, float rDp) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(dp(rDp));
        return g;
    }

    /** Cartão no modo atual (no modo Sol ganha contorno preto, como papel). */
    static GradientDrawable card(float rDp) {
        GradientDrawable g = rounded(card, rDp);
        if (mode == 2) g.setStroke(dp(1.5f), 0xFF000000);
        return g;
    }

    static GradientDrawable outline(float rDp) {
        GradientDrawable g = rounded(0, rDp);
        g.setStroke(dp(1.2f), mode == 2 ? fg : faint);
        return g;
    }

    static TextView text(Context c, CharSequence s, float sp, int color, int weight) {
        TextView t = new TextView(c);
        t.setText(s);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTextColor(color);
        t.setTypeface(Typeface.create(Typeface.DEFAULT, mode == 2 ? Math.min(900, weight + 100) : weight, false));
        t.setIncludeFontPadding(false);
        return t;
    }

    static String norm(String s) {
        if (s == null) return "";
        return Normalizer.normalize(s.toLowerCase(), Normalizer.Form.NFD).replaceAll("\\p{M}", "");
    }

    static void haptic(View v) { v.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS); }

    static int clamp(int v, int lo, int hi) { return Math.max(lo, Math.min(hi, v)); }

    static String initials(String n) {
        if (n == null || n.trim().isEmpty()) return "?";
        String[] p = n.trim().split("\\s+");
        String s = p[0].substring(0, 1);
        if (p.length > 1 && !p[p.length - 1].isEmpty()) s += p[p.length - 1].substring(0, 1);
        return s.toUpperCase();
    }
}

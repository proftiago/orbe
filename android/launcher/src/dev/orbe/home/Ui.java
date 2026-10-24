package dev.orbe.home;

import android.content.Context;
import android.graphics.Outline;
import android.graphics.Path;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.util.TypedValue;
import android.view.HapticFeedbackConstants;
import android.view.View;
import android.view.ViewOutlineProvider;
import android.widget.TextView;

import java.text.Normalizer;

/** Medidas, cores e pequenos ajudantes de interface. */
final class Ui {
    static float d = 3f;
    static final int WHITE = 0xFFFFFFFF;
    static final int BLUE = 0xFF0A84FF;
    static final int RED = 0xFFFF453A;
    // ---------- Cores do modo (claro/escuro): menus, folhas e vidro ----------
    static boolean light;
    static int GLASS = 0x38FFFFFF;      // vidro sobre o papel de parede
    static int SHEET = 0xF0232326;      // menus e folhas
    static int TEXT, TEXT2, CARD, FILL, FILL2, SEP, SEG, SEL_BG, SEL_FG, DIM, ON_GLASS, ON_GLASS2;

    /** Transparência do vidro (Ajustes › Vidro e movimento): 0,25× (bem transparente) a 1,75× (fosco). */
    static float glassF = 1f;

    /** A mesma cor com o alfa ajustado pela transparência escolhida. */
    static int glassy(int c) {
        int a = Math.min(255, Math.round((c >>> 24) * glassF));
        return (a << 24) | (c & 0x00FFFFFF);
    }

    static void theme(boolean isLight) {
        light = isLight;
        if (isLight) {
            GLASS = 0x80FFFFFF; SHEET = 0xF7F2F2F7; TEXT = 0xFF000000; TEXT2 = 0x99000000; CARD = 0xFFFFFFFF;
            FILL = 0x14000000; FILL2 = 0x1F000000; SEP = 0x1F000000; SEG = 0xFFFFFFFF; SEL_BG = 0xFF1C1C1E; SEL_FG = 0xFFFFFFFF;
            DIM = 0x40FFFFFF; ON_GLASS = 0xFF000000; ON_GLASS2 = 0x99000000;
        } else {
            // escuro: vidro fumê (escuro e transparente)
            GLASS = 0x73121216; SHEET = 0xF0232326; TEXT = 0xFFFFFFFF; TEXT2 = 0x99FFFFFF; CARD = 0xFF2C2C2E;
            FILL = 0x29FFFFFF; FILL2 = 0x40FFFFFF; SEP = 0x26FFFFFF; SEG = 0xFF636366; SEL_BG = 0xFFE5E5EA; SEL_FG = 0xFF000000;
            DIM = 0x47000000; ON_GLASS = 0xFFFFFFFF; ON_GLASS2 = 0xB3FFFFFF;
        }
        GLASS = glassy(GLASS);
    }

    static { theme(false); }

    static void init(Context c) { d = c.getResources().getDisplayMetrics().density; }

    static int dp(float v) { return Math.round(v * d); }

    static GradientDrawable rounded(int color, float rDp) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(dp(rDp));
        return g;
    }

    /** Vidro (Liquid Glass): preenchimento translúcido e borda com brilho que segue a inclinação do celular. */
    /** Miniatura de um arquivo de imagem (lado menor ≈ size px). */
    static android.graphics.Bitmap thumb(String path, int size) {
        android.graphics.BitmapFactory.Options o = new android.graphics.BitmapFactory.Options();
        o.inJustDecodeBounds = true;
        android.graphics.BitmapFactory.decodeFile(path, o);
        int s = 1;
        while (Math.min(o.outWidth, o.outHeight) / (s * 2) >= size) s *= 2;
        o.inJustDecodeBounds = false;
        o.inSampleSize = s;
        return android.graphics.BitmapFactory.decodeFile(path, o);
    }

    static android.graphics.drawable.Drawable glass(float rDp) { return new Glass(GLASS, dp(rDp)); }

    static TextView text(Context c, CharSequence s, float sp, int color, int weight) {
        TextView t = new TextView(c);
        t.setText(s);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTextColor(color);
        t.setTypeface(Typeface.create(Typeface.DEFAULT, weight, false));
        t.setIncludeFontPadding(false);
        return t;
    }

    static void shadow(TextView t) { t.setShadowLayer(dp(4), 0, dp(1), 0x8C000000); }

    /** Cantos arredondados de verdade (recorta o conteúdo). */
    static void roundClip(View v, float rDp) {
        v.setOutlineProvider(new ViewOutlineProvider() {
            @Override public void getOutline(View view, Outline o) {
                o.setRoundRect(0, 0, view.getWidth(), view.getHeight(), dp(rDp));
            }
        });
        v.setClipToOutline(true);
    }

    /** Superelipse: o formato "squircle" dos ícones do iPhone. */
    static Path squircle(float s) {
        Path p = new Path();
        int n = 120;
        double e = 2.0 / 4.2;
        float r = s / 2f;
        for (int i = 0; i < n; i++) {
            double a = 2 * Math.PI * i / n, c = Math.cos(a), sn = Math.sin(a);
            float x = (float) (r + r * Math.signum(c) * Math.pow(Math.abs(c), e));
            float y = (float) (r + r * Math.signum(sn) * Math.pow(Math.abs(sn), e));
            if (i == 0) p.moveTo(x, y); else p.lineTo(x, y);
        }
        p.close();
        return p;
    }

    /** Minúsculas e sem acentos, para buscar "configuracoes" e achar "Configurações". */
    static String norm(String s) {
        if (s == null) return "";
        return Normalizer.normalize(s.toLowerCase(), Normalizer.Form.NFD).replaceAll("\\p{M}", "");
    }

    static void haptic(View v) { v.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS); }

    /** Bolinha de seleção: vazia (1) ou marcada (2). */
    static void styleCheck(TextView t, int state) {
        if (state == 2) {
            t.setText("✓");
            GradientDrawable g = new GradientDrawable();
            g.setShape(GradientDrawable.OVAL);
            g.setColor(BLUE);
            g.setStroke(dp(2), WHITE);
            t.setBackground(g);
        } else {
            t.setText("");
            GradientDrawable g = new GradientDrawable();
            g.setShape(GradientDrawable.OVAL);
            g.setColor(0x40000000);
            g.setStroke(dp(2), WHITE);
            t.setBackground(g);
        }
    }

    static TextView check(Context c) {
        TextView t = text(c, "", 15, WHITE, 700);
        t.setGravity(android.view.Gravity.CENTER);
        t.setVisibility(View.GONE);
        t.setElevation(dp(4));
        return t;
    }

    static int clamp(int v, int lo, int hi) { return Math.max(lo, Math.min(hi, v)); }
}

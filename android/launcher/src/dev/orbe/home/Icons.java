package dev.orbe.home;

import android.graphics.Bitmap;
import android.graphics.BitmapShader;
import android.graphics.Shader;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffXfermode;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.drawable.AdaptiveIconDrawable;
import android.graphics.drawable.Drawable;

/** Desenha os ícones no formato squircle (iPhone) e a miniatura das pastas. */
final class Icons {
    static int style;                       // 0 normal, 1 escuro, 2 tingido (Prefs)
    static int tint = 0xFF7AA2F7;           // cor do papel de parede (modo tingido)
    static final int DARK_BG = 0xFF1C1C1E;

    static int mix(int a, int b, float t) {
        int r = Math.round(Color.red(a) + (Color.red(b) - Color.red(a)) * t);
        int g = Math.round(Color.green(a) + (Color.green(b) - Color.green(a)) * t);
        int bl = Math.round(Color.blue(a) + (Color.blue(b) - Color.blue(a)) * t);
        return Color.rgb(r, g, bl);
    }

    static Bitmap render(Drawable d, int s) {
        Bitmap b = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(b);
        Drawable mono = d instanceof AdaptiveIconDrawable ? ((AdaptiveIconDrawable) d).getMonochrome() : null;
        boolean tintedMono = style == 2 && mono != null;
        if (tintedMono) {
            // Tingido com o desenho monocromático do próprio app: fundo escuro na cor, desenho claro
            int o = Math.round(s * 0.25f);
            c.drawColor(mix(tint, Color.BLACK, 0.78f));
            Drawable m = mono.mutate();
            m.setTint(mix(tint, Color.WHITE, 0.35f));
            m.setBounds(-o, -o, s + o, s + o);
            m.draw(c);
        } else if (d instanceof AdaptiveIconDrawable) {
            // As camadas adaptativas têm 108 unidades e a parte visível 72: sobra 1/4 de cada lado
            AdaptiveIconDrawable a = (AdaptiveIconDrawable) d;
            int o = Math.round(s * 0.25f);
            Drawable bg = a.getBackground(), fg = a.getForeground();
            if (style != 0) c.drawColor(DARK_BG);        // escuro/tingido: fundo escuro, desenho por cima
            else if (bg != null) { bg.setBounds(-o, -o, s + o, s + o); bg.draw(c); }
            else c.drawColor(Color.WHITE);
            if (fg != null) { fg.setBounds(-o, -o, s + o, s + o); fg.draw(c); }
        } else if (d != null) {
            // Ícone antigo (sem camadas): fundo branco (ou escuro) e o desenho no meio
            c.drawColor(style != 0 ? DARK_BG : Color.WHITE);
            int m = Math.round(s * 0.16f);
            d.setBounds(m, m, s - m, s - m);
            d.draw(c);
        }
        // Recorta no squircle com borda suave: pinta o formato usando o desenho como textura
        Bitmap out = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888);
        Canvas oc = new Canvas(out);
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        p.setShader(new BitmapShader(b, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP));
        if (style == 2 && !tintedMono) {
            // Tingido sem desenho monocromático: tons de cinza levados para a cor do papel de parede
            float tr = Color.red(mix(tint, Color.WHITE, 0.3f)) / 255f, tg = Color.green(mix(tint, Color.WHITE, 0.3f)) / 255f,
                tb = Color.blue(mix(tint, Color.WHITE, 0.3f)) / 255f;
            android.graphics.ColorMatrix cm = new android.graphics.ColorMatrix(new float[]{
                0.299f * tr, 0.587f * tr, 0.114f * tr, 0, 0,
                0.299f * tg, 0.587f * tg, 0.114f * tg, 0, 0,
                0.299f * tb, 0.587f * tb, 0.114f * tb, 0, 0,
                0, 0, 0, 1, 0});
            p.setColorFilter(new android.graphics.ColorMatrixColorFilter(cm));
        }
        Path shape = Ui.squircle(s);
        oc.drawPath(shape, p);
        // Fio quase invisível na borda (separa ícones brancos de fundos claros)
        Paint e = new Paint(Paint.ANTI_ALIAS_FLAG);
        e.setStyle(Paint.Style.STROKE);
        e.setStrokeWidth(Math.max(1f, s / 120f));
        e.setColor(0x14000000);
        oc.drawPath(shape, e);
        b.recycle();
        return out;
    }

    /** Pasta: vidro claro com até 9 mini ícones em 3x3. */
    static Bitmap folder(Model m, Item f, int s) {
        Bitmap b = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(b);
        Path shape = Ui.squircle(s);
        Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG);
        bg.setColor(style != 0 ? 0x8C1C1C1E : 0x52FFFFFF);
        c.drawPath(shape, bg);
        float pad = s * 0.13f, gap = s * 0.055f, mini = (s - 2 * pad - 2 * gap) / 3f;
        Paint ip = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        int n = 0;
        for (String k : f.apps) {
            AppInfo a = m.app(k);
            if (a == null || a.icon == null) continue;
            float x = pad + (n % 3) * (mini + gap), y = pad + (n / 3) * (mini + gap);
            c.drawBitmap(a.icon, new Rect(0, 0, a.icon.getWidth(), a.icon.getHeight()), new RectF(x, y, x + mini, y + mini), ip);
            if (++n == 9) break;
        }
        return b;
    }
}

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
    static int style;                       // 0 padrão, 1 escuro, 2 tingido, 3 transparente (Prefs)
    static int tint = 0xFF7AA2F7;           // cor do Tingido (escolhida ou do papel de parede)
    static int wall = 0xFF7AA2F7;           // cor principal do papel de parede (pastas de vidro)
    static float intensity = 0.7f;          // força do Tingido (0–1)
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
        if (style == 3) return clear(d, mono, s);
        if (tintedMono) {
            // Tingido com o desenho monocromático do próprio app: fundo escuro na cor, desenho claro
            int o = Math.round(s * 0.25f);
            c.drawColor(mix(tint, Color.BLACK, 0.92f - 0.3f * intensity));
            Drawable m = mono.mutate();
            m.setTint(mix(tint, Color.WHITE, 0.6f - 0.4f * intensity));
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
            int tc = mix(Color.WHITE, mix(tint, Color.WHITE, 0.3f), intensity);
            float tr = Color.red(tc) / 255f, tg = Color.green(tc) / 255f, tb = Color.blue(tc) / 255f;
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
        glassLayers(oc, shape, s);
        b.recycle();
        return out;
    }

    /** Camadas de vidro do iOS 27 por cima do desenho: um véu claro bem leve no alto e um fio de
     *  luz por dentro da borda (forte em cima, quase some embaixo). Dá o ar mais nítido e "em camadas". */
    static void glassLayers(Canvas c, Path shape, int s) {
        Paint v = new Paint(Paint.ANTI_ALIAS_FLAG);
        v.setShader(new android.graphics.LinearGradient(0, 0, 0, s * 0.5f, 0x1FFFFFFF, 0x00FFFFFF, Shader.TileMode.CLAMP));
        c.drawPath(shape, v);
        Paint rim = new Paint(Paint.ANTI_ALIAS_FLAG);
        rim.setStyle(Paint.Style.STROKE);
        float w = Math.max(1f, s / 64f);
        rim.setStrokeWidth(w);
        rim.setShader(new android.graphics.LinearGradient(0, 0, 0, s, new int[]{0x66FFFFFF, 0x0DFFFFFF, 0x26FFFFFF},
            new float[]{0f, 0.6f, 1f}, Shader.TileMode.CLAMP));
        c.save();
        c.clipPath(shape);
        c.drawPath(shape, rim);         // metade de dentro do traço: fio de luz rente à borda
        c.restore();
    }

    /** Transparente (iOS 26): vidro claro ou escuro, o desenho em branco e uma borda de brilho. */
    static Bitmap clear(Drawable d, Drawable mono, int s) {
        Bitmap out = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(out);
        Path shape = Ui.squircle(s);
        Paint base = new Paint(Paint.ANTI_ALIAS_FLAG);
        base.setShader(new android.graphics.LinearGradient(0, 0, 0, s,
            Ui.light ? new int[]{0x8CFFFFFF, 0x4DFFFFFF} : new int[]{0x59FFFFFF, 0x26000000}, null, Shader.TileMode.CLAMP));
        c.drawPath(shape, base);
        int o = Math.round(s * 0.25f);
        Bitmap g = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888);
        Canvas gc = new Canvas(g);
        if (mono != null) {
            Drawable m = mono.mutate();
            m.setTint(Color.WHITE);
            m.setBounds(-o, -o, s + o, s + o);
            m.draw(gc);
        } else {
            Drawable fg = d instanceof AdaptiveIconDrawable ? ((AdaptiveIconDrawable) d).getForeground() : d;
            if (fg != null) {
                if (d instanceof AdaptiveIconDrawable) fg.setBounds(-o, -o, s + o, s + o);
                else { int m = Math.round(s * 0.18f); fg.setBounds(m, m, s - m, s - m); }
                fg.draw(gc);
            }
        }
        // O desenho vira branco (só a forma e a luminosidade ficam)
        Paint gp = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        gp.setColorFilter(new android.graphics.ColorMatrixColorFilter(new float[]{
            0, 0, 0, 0, 255, 0, 0, 0, 0, 255, 0, 0, 0, 0, 255, 0.10f, 0.25f, 0.05f, mono != null ? 1f : 0.55f, 0}));
        if (mono != null) gp.setColorFilter(null);
        Paint clip = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        clip.setShader(new BitmapShader(g, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP));
        clip.setColorFilter(gp.getColorFilter());
        c.drawPath(shape, clip);
        g.recycle();
        // Borda de brilho: clara em cima à esquerda, some embaixo
        Paint rim = new Paint(Paint.ANTI_ALIAS_FLAG);
        rim.setStyle(Paint.Style.STROKE);
        rim.setStrokeWidth(Math.max(1.5f, s / 70f));
        rim.setShader(new android.graphics.LinearGradient(0, 0, s, s, new int[]{0xCCFFFFFF, 0x1AFFFFFF, 0x59FFFFFF},
            new float[]{0f, 0.6f, 1f}, Shader.TileMode.CLAMP));
        c.drawPath(shape, rim);
        return out;
    }

    /** Pasta: vidro claro com até 9 mini ícones em 3x3. */
    static Bitmap folder(Model m, Item f, int s) {
        Bitmap b = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(b);
        Path shape = Ui.squircle(s);
        Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG);
        // Vidro fosco que pega a cor do papel de parede (iOS 26)
        int base = Ui.light ? mix(wall, Color.WHITE, 0.7f) : mix(wall, Color.BLACK, 0.85f);
        bg.setColor(Ui.glassy((base & 0x00FFFFFF) | (style == 3 ? 0x59000000 : Ui.light ? 0x99000000 : 0x8C000000)));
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

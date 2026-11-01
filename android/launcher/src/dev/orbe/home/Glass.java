package dev.orbe.home;

import android.graphics.Canvas;
import android.graphics.ColorFilter;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.drawable.Drawable;

import java.lang.ref.WeakReference;
import java.util.ArrayList;

/** Vidro do iOS 27 (Liquid Glass): fundo translúcido que difunde o que está atrás, uma borda
 *  escura por fora (separa do papel de parede) e o brilho em camadas por dentro: um fio claro
 *  forte do lado da luz, um reflexo fraco do lado oposto e um véu claro no alto.
 *  Com "Brilho do vidro: Se move" a luz segue a inclinação do celular. */
final class Glass extends Drawable {
    /** Inclinação atual (-1 a 1), atualizada pelo sensor no Home. */
    static float tiltX = 0.45f, tiltY = -0.7f;   // parado: luz do alto, pela esquerda
    private static final ArrayList<WeakReference<Glass>> all = new ArrayList<>();

    private final int fill;
    private final float radius;
    private final Paint fp = new Paint(Paint.ANTI_ALIAS_FLAG), rim = new Paint(Paint.ANTI_ALIAS_FLAG),
        edge = new Paint(Paint.ANTI_ALIAS_FLAG), veil = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF r = new RectF();
    private int veilH = -1, veilTop, veilMode;

    Glass(int fill, float radius) {
        this.fill = fill;
        this.radius = radius;
        fp.setColor(fill);
        rim.setStyle(Paint.Style.STROKE);
        rim.setStrokeWidth(Math.max(1.5f, Ui.dp(1.1f)));
        edge.setStyle(Paint.Style.STROKE);
        edge.setStrokeWidth(Math.max(1f, Ui.dp(0.8f)));
        synchronized (all) { all.add(new WeakReference<>(this)); }
    }

    /** O sensor mudou: redesenha todos os vidros vivos. */
    static void moved(float x, float y) {
        tiltX = x;
        tiltY = y;
        synchronized (all) {
            for (int i = all.size() - 1; i >= 0; i--) {
                Glass g = all.get(i).get();
                if (g == null) all.remove(i);
                else g.invalidateSelf();
            }
        }
    }

    @Override public void draw(Canvas c) {
        Rect b = getBounds();
        float e = edge.getStrokeWidth(), w = rim.getStrokeWidth();
        float rad = Math.min(radius, Math.min(b.width(), b.height()) / 2f);
        r.set(b.left + e / 2f, b.top + e / 2f, b.right - e / 2f, b.bottom - e / 2f);
        c.drawRoundRect(r, rad, rad, fp);
        // Véu: o alto do vidro um pouco mais claro e a base um pouco mais escura (o vidro "difunde")
        int mode = Ui.light ? 1 : 0;
        if (veilH != b.height() || veilTop != b.top || veilMode != mode) {
            veilH = b.height();
            veilTop = b.top;
            veilMode = mode;
            veil.setShader(new LinearGradient(0, b.top, 0, b.bottom,
                new int[]{Ui.light ? 0x26FFFFFF : 0x1AFFFFFF, 0x00FFFFFF, Ui.light ? 0x08000000 : 0x14000000},
                new float[]{0f, 0.45f, 1f}, Shader.TileMode.CLAMP));
        }
        c.drawRoundRect(r, rad, rad, veil);
        // Borda escura por fora: dá profundidade e separa o vidro de qualquer papel de parede
        edge.setColor(Ui.light ? 0x1F000000 : 0x47000000);
        c.drawRoundRect(r, rad, rad, edge);
        // Brilho em camadas por dentro da borda escura: forte do lado da luz, reflexo fraco do outro lado
        float in = e + w / 2f;
        r.set(b.left + in, b.top + in, b.right - in, b.bottom - in);
        float ri = Math.max(0f, rad - in + e / 2f);
        float cx = b.exactCenterX(), cy = b.exactCenterY();
        float dx = -tiltX * b.width() / 2f, dy = -tiltY * b.height() / 2f - b.height() / 2f;
        int hi = Ui.light ? 0xF2FFFFFF : 0xC7FFFFFF, lo = Ui.light ? 0x29FFFFFF : 0x0FFFFFFF,
            back = Ui.light ? 0x59FFFFFF : 0x2EFFFFFF;
        rim.setShader(new LinearGradient(cx + dx, cy + dy, cx - dx, cy - dy + b.height(), new int[]{hi, lo, lo, back},
            new float[]{0f, 0.4f, 0.75f, 1f}, Shader.TileMode.CLAMP));
        c.drawRoundRect(r, ri, ri, rim);
    }

    @Override public void setAlpha(int a) { fp.setAlpha(Math.round(((fill >>> 24) & 0xFF) * a / 255f)); invalidateSelf(); }

    @Override public void setColorFilter(ColorFilter cf) { fp.setColorFilter(cf); }

    @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }

    @Override public void getOutline(android.graphics.Outline o) {
        o.setRoundRect(getBounds(), Math.min(radius, Math.min(getBounds().width(), getBounds().height()) / 2f));
    }
}

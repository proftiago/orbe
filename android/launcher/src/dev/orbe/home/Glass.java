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

/** Vidro do iOS 26 (Liquid Glass): fundo translúcido e uma borda clara que brilha mais
 *  no lado para onde o celular está inclinado (como a luz batendo no vidro). */
final class Glass extends Drawable {
    /** Inclinação atual (-1 a 1), atualizada pelo sensor no Home. */
    static float tiltX = -0.4f, tiltY = -0.7f;
    private static final ArrayList<WeakReference<Glass>> all = new ArrayList<>();

    private final int fill;
    private final float radius;
    private final Paint fp = new Paint(Paint.ANTI_ALIAS_FLAG), rim = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF r = new RectF();

    Glass(int fill, float radius) {
        this.fill = fill;
        this.radius = radius;
        fp.setColor(fill);
        rim.setStyle(Paint.Style.STROKE);
        rim.setStrokeWidth(Math.max(1.5f, Ui.dp(1.1f)));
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
        float inset = rim.getStrokeWidth() / 2f;
        r.set(b.left + inset, b.top + inset, b.right - inset, b.bottom - inset);
        float rad = Math.min(radius, Math.min(b.width(), b.height()) / 2f);
        c.drawRoundRect(r, rad, rad, fp);
        // Brilho: forte do lado da "luz" (contra a inclinação), some do outro lado
        float cx = b.exactCenterX(), cy = b.exactCenterY();
        float dx = -tiltX * b.width() / 2f, dy = -tiltY * b.height() / 2f - b.height() / 2f;
        int hi = Ui.light ? 0xE6FFFFFF : 0xB3FFFFFF, lo = Ui.light ? 0x33FFFFFF : 0x14FFFFFF;
        rim.setShader(new LinearGradient(cx + dx, cy + dy, cx - dx, cy - dy + b.height(), new int[]{hi, lo, hi & 0x40FFFFFF},
            new float[]{0f, 0.55f, 1f}, Shader.TileMode.CLAMP));
        c.drawRoundRect(r, rad, rad, rim);
    }

    @Override public void setAlpha(int a) { fp.setAlpha(Math.round(((fill >>> 24) & 0xFF) * a / 255f)); invalidateSelf(); }

    @Override public void setColorFilter(ColorFilter cf) { fp.setColorFilter(cf); }

    @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }

    @Override public void getOutline(android.graphics.Outline o) {
        o.setRoundRect(getBounds(), Math.min(radius, Math.min(getBounds().width(), getBounds().height()) / 2f));
    }
}

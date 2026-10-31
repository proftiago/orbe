package dev.orbe.energia;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.BlurMaskFilter;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.SweepGradient;
import android.graphics.Typeface;
import android.view.View;
import android.view.animation.DecelerateInterpolator;

// Anel de progresso com brilho: a carga (grande) ou a saúde (pequeno).
// Anima do zero até o valor ao aparecer.
class Anel extends View {
    float valor, mostrado;          // 0–100
    String centro = "", legenda = "";
    int[] cores = {0xFF8F6BFF, 0xFFFF7AC6, 0xFF8F6BFF};
    float espessura;
    final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

    Anel(Context c, float espessuraDp) {
        super(c);
        espessura = espessuraDp * getResources().getDisplayMetrics().density;
        setLayerType(LAYER_TYPE_SOFTWARE, null);   // para o brilho (BlurMaskFilter)
    }

    void definir(float v, String centro, String legenda, int[] cores) {
        this.valor = v;
        this.centro = centro;
        this.legenda = legenda;
        if (cores != null) this.cores = cores;
        ValueAnimator a = ValueAnimator.ofFloat(0, v);
        a.setDuration(1100);
        a.setInterpolator(new DecelerateInterpolator(2.2f));
        a.addUpdateListener(x -> { mostrado = (float) x.getAnimatedValue(); invalidate(); });
        a.start();
    }

    @Override
    protected void onDraw(Canvas c) {
        float w = getWidth(), h = getHeight(), d = getResources().getDisplayMetrics().density;
        float r = Math.min(w, h) / 2f - espessura;
        float cx = w / 2f, cy = h / 2f;
        RectF o = new RectF(cx - r, cy - r, cx + r, cy + r);
        p.setStyle(Paint.Style.STROKE);
        p.setStrokeCap(Paint.Cap.ROUND);
        p.setStrokeWidth(espessura);
        p.setShader(null);
        p.setMaskFilter(null);
        p.setColor(0x1FFFFFFF);
        c.drawArc(o, 0, 360, false, p);
        float ang = 360f * mostrado / 100f;
        if (ang > 0.5f) {
            SweepGradient g = new SweepGradient(cx, cy, cores, null);
            Matrix m = new Matrix();
            m.setRotate(-90, cx, cy);
            g.setLocalMatrix(m);
            p.setShader(g);
            p.setColor(Color.WHITE);
            // brilho
            p.setMaskFilter(new BlurMaskFilter(espessura * 0.9f, BlurMaskFilter.Blur.NORMAL));
            p.setAlpha(150);
            c.drawArc(o, -90, ang, false, p);
            p.setMaskFilter(null);
            p.setAlpha(255);
            c.drawArc(o, -90, ang, false, p);
            p.setShader(null);
        }
        // texto no meio
        p.setStyle(Paint.Style.FILL);
        p.setColor(Color.WHITE);
        p.setTextAlign(Paint.Align.CENTER);
        p.setTypeface(Typeface.create("sans-serif-light", Typeface.NORMAL));
        float tam = r * (centro.length() > 4 ? 0.42f : 0.62f);
        p.setTextSize(tam);
        c.drawText(centro, cx, cy + tam * 0.33f - (legenda.isEmpty() ? 0 : tam * 0.12f), p);
        if (!legenda.isEmpty()) {
            p.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
            p.setTextSize(Math.max(10 * d, r * 0.13f));
            p.setLetterSpacing(0.12f);
            p.setColor(0xB3FFFFFF);
            c.drawText(legenda.toUpperCase(), cx, cy + tam * 0.33f + r * 0.26f, p);
            p.setLetterSpacing(0);
        }
    }
}

package dev.orbe.health;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.view.View;
import android.view.animation.DecelerateInterpolator;

// Anel de nota (0–100): trilho cinza, arco colorido com ponta redonda e o
// número no meio. Anima do zero ao aparecer. Sem valor, mostra "—".
class Anel extends View {
    float valor = -1, mostrado;
    int cor;
    String sufixo = "%";
    final float espessura;
    final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
    final RectF o = new RectF();

    Anel(Context c, int cor, float espessuraDp) {
        super(c);
        this.cor = cor;
        espessura = espessuraDp * getResources().getDisplayMetrics().density;
    }

    void definir(float v) {
        valor = v;
        if (v < 0) { mostrado = 0; invalidate(); return; }
        ValueAnimator a = ValueAnimator.ofFloat(0, v);
        a.setDuration(1000);
        a.setInterpolator(new DecelerateInterpolator(2.2f));
        a.addUpdateListener(x -> { mostrado = (float) x.getAnimatedValue(); invalidate(); });
        a.start();
    }

    @Override
    protected void onDraw(Canvas c) {
        float w = getWidth(), h = getHeight();
        float r = Math.min(w, h) / 2f - espessura / 2f - 1;
        float cx = w / 2f, cy = h / 2f;
        o.set(cx - r, cy - r, cx + r, cy + r);
        p.setStyle(Paint.Style.STROKE);
        p.setStrokeCap(Paint.Cap.ROUND);
        p.setStrokeWidth(espessura);
        p.setColor(Tema.trilho);
        c.drawArc(o, 0, 360, false, p);
        if (mostrado > 0.3f) {
            p.setColor(cor);
            c.drawArc(o, -90, 360f * Math.min(100, mostrado) / 100f, false, p);
        }
        p.setStyle(Paint.Style.FILL);
        p.setColor(Tema.texto);
        p.setTextAlign(Paint.Align.CENTER);
        p.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        String t = valor < 0 ? "—" : String.valueOf(Math.round(mostrado));
        float tam = r * 0.62f;
        p.setTextSize(tam);
        float larg = p.measureText(t);
        float base = cy + tam * 0.35f;
        c.drawText(t, cx - (valor < 0 ? 0 : tam * 0.14f), base, p);
        if (valor >= 0) {
            p.setTextSize(tam * 0.42f);
            p.setColor(Tema.texto2);
            p.setTextAlign(Paint.Align.LEFT);
            c.drawText(sufixo, cx - tam * 0.14f + larg / 2f + 2, base, p);
        }
    }
}

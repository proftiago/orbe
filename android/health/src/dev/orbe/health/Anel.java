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
    int cor, cor2;          // cor2 != 0: arco em degradê (cor → cor2), como no Bevel
    boolean prato;          // disco suave dentro do anel
    String sufixo = "%";
    float escala = 100;     // valor que completa o círculo (21 no esforço)
    int casas = 0;
    String legenda;         // texto dentro do anel, abaixo do número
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
        if (prato) {
            float rp = r - espessura * 0.9f;
            p.setStyle(Paint.Style.FILL);
            p.setShader(new android.graphics.RadialGradient(cx, cy - rp * 0.2f, rp * 1.2f,
                Tema.escuro ? 0xFF2C2C31 : 0xFFFFFFFF, Tema.escuro ? 0xFF1E1E22 : 0xFFF0F1F4, android.graphics.Shader.TileMode.CLAMP));
            c.drawCircle(cx, cy, rp, p);
            p.setShader(null);
        }
        p.setStyle(Paint.Style.STROKE);
        p.setStrokeCap(Paint.Cap.BUTT);
        p.setStrokeWidth(espessura);
        p.setColor(Tema.trilho);
        c.drawArc(o, 0, 360, false, p);
        if (mostrado > 0.3f) {
            float var = 360f * Math.min(escala, mostrado) / escala;
            if (cor2 != 0) {
                p.setColor(0xFF000000);
                android.graphics.SweepGradient g = new android.graphics.SweepGradient(cx, cy, new int[]{cor, cor2, cor2}, new float[]{0, Math.max(0.05f, var / 360f), 1});
                android.graphics.Matrix m = new android.graphics.Matrix();
                m.setRotate(-90, cx, cy);
                g.setLocalMatrix(m);
                p.setShader(g);
            } else p.setColor(cor);
            c.drawArc(o, -90, var, false, p);
            p.setShader(null);
        }
        p.setStyle(Paint.Style.FILL);
        p.setColor(Tema.texto);
        p.setTextAlign(Paint.Align.CENTER);
        p.setTypeface(Tema.fNumero);
        String t = valor < 0 ? "—" : casas > 0 ? Tela.dec(mostrado) : String.valueOf(Math.round(mostrado));
        float tam = r * 0.62f;
        p.setTextSize(tam);
        float larg = p.measureText(t);
        float base = cy + tam * (legenda != null ? 0.12f : 0.34f);
        c.drawText(t, cx - (valor < 0 || sufixo.isEmpty() ? 0 : tam * 0.14f), base, p);
        if (valor >= 0) {
            p.setTextSize(tam * 0.42f);
            p.setColor(Tema.texto2);
            p.setTextAlign(Paint.Align.LEFT);
            c.drawText(sufixo, cx - tam * 0.14f + larg / 2f + 2, base, p);
        }
        if (legenda != null) {
            p.setTextAlign(Paint.Align.CENTER);
            p.setTypeface(Tema.fSemi);
            p.setColor(Tema.texto);
            p.setTextSize(tam * 0.2f);
            p.setLetterSpacing(0.1f);
            c.drawText(legenda, cx, base + tam * 0.48f, p);
            p.setLetterSpacing(0);
        }
    }
}

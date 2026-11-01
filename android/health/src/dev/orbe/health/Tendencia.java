package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.view.View;

// Linha de uma métrica ao longo de semanas: um ponto por dia com dado, a
// linha liga os dias que existem, área suave embaixo e a média tracejada.
class Tendencia extends View {
    double[] v = new double[0];      // NaN = dia sem dado
    String inicio = "", fim = "";
    int cor;
    String unidade = "";
    final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
    final Path linha = new Path(), area = new Path();

    Tendencia(Context c, int cor) {
        super(c);
        this.cor = cor;
    }

    void definir(double[] valores, String inicio, String fim, String unidade) {
        v = valores; this.inicio = inicio; this.fim = fim; this.unidade = unidade;
        invalidate();
    }

    @Override
    protected void onDraw(Canvas c) {
        float d = getResources().getDisplayMetrics().density;
        float w = getWidth(), h = getHeight(), topo = 14 * d, base = h - 18 * d, esq = 2 * d, dir = w - 36 * d;
        double min = Double.MAX_VALUE, max = -Double.MAX_VALUE, soma = 0;
        int n = 0;
        for (double x : v) if (!Double.isNaN(x)) { min = Math.min(min, x); max = Math.max(max, x); soma += x; n++; }
        p.setTypeface(Typeface.create("sans-serif", Typeface.NORMAL));
        p.setTextSize(10 * d);
        p.setColor(Tema.texto3);
        p.setTextAlign(Paint.Align.LEFT);
        c.drawText(inicio, esq, h - 3 * d, p);
        p.setTextAlign(Paint.Align.RIGHT);
        c.drawText(fim, dir, h - 3 * d, p);
        if (n == 0) {
            p.setTextAlign(Paint.Align.CENTER);
            p.setTextSize(13 * d);
            c.drawText("sem dados neste período", w / 2, h / 2, p);
            return;
        }
        double folga = Math.max((max - min) * 0.15, Math.abs(max) * 0.02 + 0.5);
        min -= folga; max += folga;
        int N = v.length;
        // média tracejada
        double media = soma / n;
        float ym = y(media, min, max, topo, base);
        p.setColor(Tema.texto3);
        p.setStyle(Paint.Style.STROKE);
        p.setStrokeWidth(d);
        p.setPathEffect(new DashPathEffect(new float[]{4 * d, 4 * d}, 0));
        c.drawLine(esq, ym, dir, ym, p);
        p.setPathEffect(null);
        p.setStyle(Paint.Style.FILL);
        p.setTextAlign(Paint.Align.LEFT);
        p.setTextSize(10 * d);
        c.drawText(Health.num(media), dir + 4 * d, ym + 3 * d, p);
        // linha e área
        linha.reset();
        area.reset();
        boolean primeiro = true;
        float px = 0, x0 = 0;
        for (int i = 0; i < N; i++) {
            if (Double.isNaN(v[i])) continue;
            float x = N == 1 ? (esq + dir) / 2 : esq + (dir - esq) * i / (N - 1f);
            float yy = y(v[i], min, max, topo, base);
            if (primeiro) { linha.moveTo(x, yy); area.moveTo(x, base); area.lineTo(x, yy); x0 = x; primeiro = false; }
            else { linha.lineTo(x, yy); area.lineTo(x, yy); }
            px = x;
        }
        area.lineTo(px, base);
        area.close();
        p.setShader(new LinearGradient(0, topo, 0, base, Tema.comAlfa(cor, 0x40), Tema.comAlfa(cor, 0), Shader.TileMode.CLAMP));
        c.drawPath(area, p);
        p.setShader(null);
        p.setStyle(Paint.Style.STROKE);
        p.setStrokeWidth(2.2f * d);
        p.setStrokeJoin(Paint.Join.ROUND);
        p.setStrokeCap(Paint.Cap.ROUND);
        p.setColor(cor);
        c.drawPath(linha, p);
        p.setStyle(Paint.Style.FILL);
        for (int i = 0; i < N; i++) {
            if (Double.isNaN(v[i])) continue;
            float x = N == 1 ? (esq + dir) / 2 : esq + (dir - esq) * i / (N - 1f);
            float yy = y(v[i], min, max, topo, base);
            boolean ultimo = true;
            for (int j = i + 1; j < N; j++) if (!Double.isNaN(v[j])) { ultimo = false; break; }
            p.setColor(Tema.cartao);
            c.drawCircle(x, yy, (ultimo ? 5 : 3) * d, p);
            p.setColor(cor);
            c.drawCircle(x, yy, (ultimo ? 3.6f : 2f) * d, p);
        }
    }

    static float y(double v, double min, double max, float topo, float base) {
        return (float) (base - (base - topo) * (v - min) / Math.max(1e-9, max - min));
    }
}

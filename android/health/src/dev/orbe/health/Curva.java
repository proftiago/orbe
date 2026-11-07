package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.view.View;

// Linha ao longo do dia (blocos de 15 min, 00h–24h) com área preenchida
// embaixo; buracos sem dado interrompem a linha. Marcas de 6 em 6 horas.
class Curva extends View {
    double[] v = new double[0];
    double min = 0, max = 100;
    int cor;
    int agora = -1;           // bloco de agora (marca com um ponto)
    // Faixas destacadas, como os treinos: {bloco inicial, bloco final} e o nome de cada uma
    final java.util.List<int[]> marcas = new java.util.ArrayList<>();
    final java.util.List<String> nomesMarcas = new java.util.ArrayList<>();
    final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
    final Path linha = new Path(), area = new Path();

    Curva(Context c, int cor) {
        super(c);
        this.cor = cor;
    }

    void definir(double[] valores, double min, double max, int agora) {
        v = valores; this.min = min; this.max = max; this.agora = agora;
        invalidate();
    }

    @Override
    protected void onDraw(Canvas c) {
        float d = getResources().getDisplayMetrics().density;
        float w = getWidth(), h = getHeight(), base = h - 16 * d, topo = 6 * d;
        int n = v.length;
        // grade
        p.setStyle(Paint.Style.FILL);
        p.setTextAlign(Paint.Align.CENTER);
        p.setTypeface(Tema.fNormal);
        p.setTextSize(10 * d);
        for (int hr = 0; hr <= 24; hr += 6) {
            float x = w * hr / 24f;
            p.setColor(Tema.linha);
            c.drawRect(x - 0.5f * d, topo, x + 0.5f * d, base, p);
            p.setColor(Tema.texto3);
            String t = hr == 24 ? "" : String.format(java.util.Locale.ROOT, "%02dh", hr);
            c.drawText(t, Math.max(10 * d, Math.min(w - 10 * d, x)), h - 2 * d, p);
        }
        if (n == 0) return;
        float fimRotulo = -1;
        for (int i = 0; i < marcas.size(); i++) {
            float x1 = w * marcas.get(i)[0] / n, x2 = w * (marcas.get(i)[1] + 1) / n;
            p.setColor(Tema.comAlfa(Tema.texto, 0x1C));
            c.drawRect(x1, topo, x2, base, p);
            p.setColor(Tema.texto);
            p.setTextSize(10 * d);
            p.setTextAlign(Paint.Align.LEFT);
            String nome = nomesMarcas.get(i);
            float largura = p.measureText(nome), xt = Math.max(0, Math.min(x1, w - largura));
            // rótulos de treinos muito próximos não se sobrepõem
            if (xt >= fimRotulo) { c.drawText(nome, xt, topo + 9 * d, p); fimRotulo = xt + largura + 4 * d; }
        }
        p.setShader(new LinearGradient(0, topo, 0, base, Tema.comAlfa(cor, 0x55), Tema.comAlfa(cor, 0), Shader.TileMode.CLAMP));
        boolean aberto = false;
        float px = 0, py = 0, ix = 0;
        linha.reset();
        area.reset();
        for (int i = 0; i <= n; i++) {
            boolean tem = i < n && !Double.isNaN(v[i]);
            if (tem) {
                float x = w * (i + 0.5f) / n;
                float y = (float) (base - (base - topo) * Math.max(0, Math.min(1, (v[i] - min) / (max - min))));
                if (!aberto) { linha.moveTo(x, y); area.moveTo(x, base); area.lineTo(x, y); ix = x; aberto = true; }
                else { linha.lineTo(x, y); area.lineTo(x, y); }
                px = x; py = y;
            } else if (aberto) {
                area.lineTo(px, base);
                area.close();
                aberto = false;
            }
        }
        c.drawPath(area, p);
        p.setShader(null);
        p.setStyle(Paint.Style.STROKE);
        p.setStrokeWidth(2.2f * d);
        p.setStrokeJoin(Paint.Join.ROUND);
        p.setStrokeCap(Paint.Cap.ROUND);
        p.setColor(cor);
        c.drawPath(linha, p);
        if (agora >= 0 && agora < n && !Double.isNaN(v[agora])) {
            float x = w * (agora + 0.5f) / n;
            float y = (float) (base - (base - topo) * Math.max(0, Math.min(1, (v[agora] - min) / (max - min))));
            p.setStyle(Paint.Style.FILL);
            p.setColor(Tema.cartao);
            c.drawCircle(x, y, 5 * d, p);
            p.setColor(cor);
            c.drawCircle(x, y, 3.5f * d, p);
        }
    }
}

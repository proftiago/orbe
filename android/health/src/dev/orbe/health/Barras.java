package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.view.View;

// Gráfico de barras dos últimos dias (uma nota por dia). Dia sem dado = barra
// fantasma; a de hoje fica na cor cheia e as anteriores um pouco apagadas.
class Barras extends View {
    double[] valores = new double[0];      // NaN = sem dado
    String[] rotulos = new String[0];
    double max = 100;
    int cor;
    java.util.function.DoubleToIntFunction corValor;   // cor de cada barra pelo próprio valor
    String unidade = "";
    int destaque = -1;      // barra na cor cheia (-1 = a última)
    double linha = Double.NaN;   // linha de referência, como uma meta
    final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
    final RectF r = new RectF();

    Barras(Context c, int cor) {
        super(c);
        this.cor = cor;
    }

    void definir(double[] v, String[] rot, double max) {
        valores = v; rotulos = rot; this.max = max;
        invalidate();
    }

    @Override
    protected void onDraw(Canvas c) {
        int n = valores.length;
        if (n == 0) return;
        float d = getResources().getDisplayMetrics().density;
        float w = getWidth(), h = getHeight(), base = h - 18 * d, topo = 16 * d;
        float passo = w / n, larg = Math.min(passo * 0.62f, 26 * d);
        p.setTextAlign(Paint.Align.CENTER);
        p.setTypeface(Tema.fMedio);
        int cadaRotulo = n > 10 ? (int) Math.ceil(n / 7.0) : 1;
        for (int i = 0; i < n; i++) {
            float cx = passo * i + passo / 2f;
            double v = valores[i];
            boolean ultimo = i == (destaque >= 0 ? destaque : n - 1);
            if (Double.isNaN(v)) {
                p.setColor(Tema.trilho);
                r.set(cx - larg / 2, base - 4 * d, cx + larg / 2, base);
            } else {
                float alt = (float) Math.max(4 * d, (base - topo) * Math.min(1, v / max));
                int corB = corValor != null ? corValor.applyAsInt(v) : cor;
                p.setColor(ultimo ? corB : Tema.comAlfa(corB, 0x8C));
                r.set(cx - larg / 2, base - alt, cx + larg / 2, base);
                if (n <= 10) {
                    p.setTextSize(10 * d);
                    p.setColor(ultimo ? Tema.texto : Tema.texto3);
                    c.drawText((max <= 21 ? Tela.dec(v) : String.valueOf(Math.round(v))) + unidade, cx, base - alt - 4 * d, p);
                    p.setColor(ultimo ? corB : Tema.comAlfa(corB, 0x8C));
                }
            }
            c.drawRoundRect(r, Math.min(6 * d, larg / 2), Math.min(6 * d, larg / 2), p);
            if (i % cadaRotulo == 0 || i == n - 1) {
                p.setTextSize(10 * d);
                p.setColor(ultimo ? Tema.texto : Tema.texto3);
                float meio = p.measureText(rotulos[i]) / 2;     // nas pontas, o rótulo não sai do gráfico
                c.drawText(rotulos[i], Math.max(meio, Math.min(w - meio, cx)), h - 3 * d, p);
            }
        }
        if (!Double.isNaN(linha)) {
            float y = (float) (base - (base - topo) * Math.min(1, linha / max));
            p.setColor(Tema.texto2);
            c.drawRect(0, y - 0.5f * d, w, y + 0.5f * d, p);
        }
    }
}

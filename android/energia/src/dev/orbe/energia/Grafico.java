package dev.orbe.energia;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Shader;
import android.view.View;

import java.util.List;

// Gráfico das últimas 24 h: área = % de bateria, linha = temperatura.
// Faixas claras = carregando.
class Grafico extends View {
    List<Analise.Ponto> pontos;
    final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

    Grafico(Context c) { super(c); }

    // O histórico tem dezenas de milhares de pontos: fica um por ~2 px
    // (formas grandes demais a GPU não desenha).
    void mostrar(List<Analise.Ponto> l) {
        pontos = new java.util.ArrayList<>();
        long passo = 24 * 3600_000L / 500;
        long ultimo = 0;
        for (int i = 0; i < l.size(); i++) {
            Analise.Ponto a = l.get(i);
            boolean mudouTomada = !pontos.isEmpty() && pontos.get(pontos.size() - 1).tomada != a.tomada;
            if (pontos.isEmpty() || a.t - ultimo >= passo || mudouTomada || i == l.size() - 1) {
                pontos.add(a);
                ultimo = a.t;
            }
        }
        invalidate();
    }

    @Override
    protected void onDraw(Canvas c) {
        if (pontos == null || pontos.size() < 2) return;
        float w = getWidth(), h = getHeight(), d = getResources().getDisplayMetrics().density;
        long fim = System.currentTimeMillis(), ini = fim - 24 * 3600_000L;
        float base = h - 18 * d;
        // linhas de 25, 50 e 75%
        p.setStyle(Paint.Style.FILL);
        p.setColor(0x14FFFFFF);
        for (int k = 1; k <= 3; k++) c.drawRect(0, base * k / 4f, w, base * k / 4f + d * 0.6f, p);
        // carregando
        p.setStyle(Paint.Style.FILL);
        p.setColor(0x1AB58CFF);
        for (int i = 0; i + 1 < pontos.size(); i++) {
            Analise.Ponto a = pontos.get(i);
            if (!a.tomada || pontos.get(i + 1).t < ini) continue;
            c.drawRect(x(Math.max(a.t, ini), ini, fim, w), 0, x(pontos.get(i + 1).t, ini, fim, w), base, p);
        }
        // % de bateria
        Path area = new Path(), linha = new Path();
        boolean comecou = false;
        float ultX = 0;
        for (Analise.Ponto a : pontos) {
            if (a.t < ini) continue;
            float px = x(a.t, ini, fim, w), py = base - base * a.nivel / 100f;
            if (!comecou) { area.moveTo(px, base); area.lineTo(px, py); comecou = true; }
            else area.lineTo(px, py);
            ultX = px;
        }
        if (!comecou) return;
        area.lineTo(ultX, base);
        area.close();
        // área em fatias (uma por ponto): mais simples e confiável que um Path enorme
        p.setStyle(Paint.Style.FILL);
        p.setColor(0xFFFFFFFF);   // a transparência da faixa anterior multiplicaria o degradê
        p.setShader(new LinearGradient(0, 0, 0, base, 0xB38F6BFF, 0x268F6BFF, Shader.TileMode.CLAMP));
        Analise.Ponto ant = null;
        for (Analise.Ponto a : pontos) {
            if (a.t < ini) continue;
            if (ant != null) {
                float x0 = x(ant.t, ini, fim, w), x1 = x(a.t, ini, fim, w);
                c.drawRect(x0, base - base * ant.nivel / 100f, Math.max(x1, x0 + 1), base, p);
            }
            ant = a;
        }
        p.setShader(null);
        // contorno da % de bateria
        Path topo = new Path();
        boolean t1 = false;
        for (Analise.Ponto a : pontos) {
            if (a.t < ini) continue;
            float px = x(a.t, ini, fim, w), py = base - base * a.nivel / 100f;
            if (!t1) { topo.moveTo(px, py); t1 = true; } else topo.lineTo(px, py);
        }
        p.setStyle(Paint.Style.STROKE);
        p.setStrokeWidth(1.6f * d);
        p.setColor(0xFFD9CCFF);
        c.drawPath(topo, p);
        p.setStyle(Paint.Style.FILL);
        // temperatura (25–55 °C)
        comecou = false;
        for (Analise.Ponto a : pontos) {
            if (a.t < ini || a.temp == 0) continue;
            float px = x(a.t, ini, fim, w), py = base - base * Math.max(0, Math.min(1, (a.temp - 250) / 300f));
            if (!comecou) { linha.moveTo(px, py); comecou = true; } else linha.lineTo(px, py);
        }
        p.setStyle(Paint.Style.STROKE);
        p.setStrokeWidth(2.2f * d);
        p.setColor(0xFFFF9F6B);
        c.drawPath(linha, p);
        // horas
        p.setStyle(Paint.Style.FILL);
        p.setColor(0x73FFFFFF);
        p.setTextSize(10 * d);
        for (int hrs = 24; hrs >= 0; hrs -= 6) {
            float px = x(fim - hrs * 3600_000L, ini, fim, w);
            String s = hrs == 0 ? "agora" : "-" + hrs + "h";
            c.drawText(s, Math.min(w - p.measureText(s), Math.max(0, px - p.measureText(s) / 2)), h - 3 * d, p);
        }
    }

    static float x(long t, long ini, long fim, float w) {
        return w * (t - ini) / (float) (fim - ini);
    }
}

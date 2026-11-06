package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.health.connect.datatypes.SleepSessionRecord;
import android.view.View;

import java.time.Duration;
import java.time.Instant;
import java.util.List;

// As fases da noite em degraus: acordado em cima, depois REM, leve e profundo.
class Hipnograma extends View {
    List<Dia.Fase> fases;
    Instant ini, fim;
    final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
    final RectF r = new RectF();

    Hipnograma(Context c) { super(c); }

    void definir(List<Dia.Fase> f, Instant i, Instant e) {
        fases = f; ini = i; fim = e;
        invalidate();
    }

    static int nivel(int tipo) {
        switch (tipo) {
            case SleepSessionRecord.StageType.STAGE_TYPE_SLEEPING_REM: return 1;
            case SleepSessionRecord.StageType.STAGE_TYPE_SLEEPING_LIGHT:
            case SleepSessionRecord.StageType.STAGE_TYPE_SLEEPING: return 2;
            case SleepSessionRecord.StageType.STAGE_TYPE_SLEEPING_DEEP: return 3;
            default: return 0;
        }
    }

    static int cor(int nivel) {
        return nivel == 0 ? Tema.ACORDADO : nivel == 1 ? Tema.REM : nivel == 2 ? Tema.LEVE : Tema.PROFUNDO;
    }

    @Override
    protected void onDraw(Canvas c) {
        if (fases == null || fases.isEmpty() || ini == null) return;
        float w = getWidth(), h = getHeight(), d = getResources().getDisplayMetrics().density;
        float faixa = h / 4f, alt = faixa * 0.62f;
        // linhas-guia
        p.setColor(Tema.linha);
        for (int i = 0; i < 4; i++) c.drawRect(0, faixa * i + faixa / 2f - 0.5f * d, w, faixa * i + faixa / 2f + 0.5f * d, p);
        double total = Math.max(1, Duration.between(ini, fim).getSeconds());
        for (Dia.Fase f : fases) {
            int n = nivel(f.tipo);
            float x0 = (float) (Duration.between(ini, f.ini).getSeconds() / total * w);
            float x1 = (float) (Duration.between(ini, f.fim).getSeconds() / total * w);
            if (x1 - x0 < 1.5f * d) x1 = x0 + 1.5f * d;
            float cy = faixa * n + faixa / 2f;
            r.set(x0, cy - alt / 2f, x1, cy + alt / 2f);
            p.setColor(cor(n));
            c.drawRoundRect(r, 3 * d, 3 * d, p);
        }
    }
}

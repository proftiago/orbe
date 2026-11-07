package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

// Monitor de estresse: nota de 0 a 3 (a partir do estresse de 0 a 100 do dia), a curva do dia,
// o tempo em cada faixa e a respiração guiada.
class Monitor {
    static final int BAIXO = 0xFF16DF97, MEDIO = 0xFFFFC233, ALTO = 0xFFFF7A45;
    final Health h;
    final int d;

    Monitor(Health h) { this.h = h; d = h.d; }

    // Arredonda como o número exibido, para nunca aparecer "1.0 · Baixo"
    static double exibido(double v) { return Math.round(v * 10) / 10.0; }
    static String nivel(double v) { return I18n.t(exibido(v) < 1 ? "Baixo" : exibido(v) < 2 ? "Médio" : "Alto"); }
    static int corNivel(double v) { return exibido(v) < 1 ? BAIXO : exibido(v) < 2 ? MEDIO : ALTO; }

    void abrir() {
        Dia dia = h.diaTela();
        Tela t = new Tela(h, I18n.t("Monitor de estresse"));
        LinearLayout c = t.c;
        double agora = dia.ehHoje ? dia.estresseAgora() : dia.estresse < 0 ? Double.NaN : dia.estresse * 3 / 100.0;
        Mostrador m = new Mostrador(h, agora);
        LinearLayout.LayoutParams mp = new LinearLayout.LayoutParams(-1, 190 * d);
        mp.topMargin = 12 * d;
        c.addView(m, mp);

        LinearLayout k = h.cartao();
        k.addView(Tela.nomeForte(h, dia.ehHoje ? "Hoje" : h.nomeDia(dia.alvo)));
        Curva cv = new Curva(h, MEDIO);
        double[] tres = new double[dia.estresseBloco == null ? 0 : dia.estresseBloco.length];
        for (int i = 0; i < tres.length; i++) tres[i] = dia.estresseBloco[i] * 3 / 100;
        cv.definir(tres, 0, 3, dia.ehHoje ? dia.bloco(java.time.Instant.now()) : -1);
        // os treinos ficam marcados na curva: batimento alto ali é exercício, não estresse
        if (tres.length > 0) for (Dia.Treino tr : dia.treinos) {
            java.time.Instant ti = java.time.Instant.ofEpochMilli(tr.id);
            int a = Math.max(0, dia.bloco(ti)), b = Math.min(tres.length - 1, dia.bloco(ti.plus(java.time.Duration.ofMinutes(tr.minutos))));
            if (a <= b) { cv.marcas.add(new int[]{a, b}); cv.nomesMarcas.add(tr.nome); }
        }
        LinearLayout.LayoutParams cp = new LinearLayout.LayoutParams(-1, 150 * d);
        cp.topMargin = 10 * d;
        k.addView(cv, cp);
        c.addView(k, h.margem(8));

        int[] min = new int[3];
        int seq = 0, maior = 0, blocoMaior = -1;
        for (int i = 0; i < tres.length; i++) {
            if (Double.isNaN(tres[i])) { seq = 0; continue; }
            min[tres[i] < 1 ? 0 : tres[i] < 2 ? 1 : 2] += 15;
            if (tres[i] >= 2) { seq += 15; if (seq > maior) { maior = seq; blocoMaior = i; } } else seq = 0;
        }
        c.addView(Tela.explicacao(h, resumo(min, maior, blocoMaior), "Perguntar ao Coach", () -> new Chat(h, null).abrir(I18n.t("O que pode estar causando o meu estresse hoje, e o que eu faço?"))), h.margem(12));

        LinearLayout f = h.cartao();
        f.addView(Tela.nomeForte(h, "Tempo em cada faixa"));
        f.addView(faixa(I18n.t("Baixo"), min[0], BAIXO), h.margem(4));
        f.addView(h.separador());
        f.addView(faixa(I18n.t("Médio"), min[1], MEDIO));
        f.addView(h.separador());
        f.addView(faixa(I18n.t("Alto"), min[2], ALTO));
        c.addView(f, h.margem(12));

        LinearLayout r = h.cartao();
        TextView rt = h.texto(I18n.t("Respiração guiada"), 16, Tema.texto);
        rt.setTypeface(Tema.fSemi);
        r.addView(rt);
        r.addView(h.texto(I18n.t("Escolha pelo que você precisa agora."), 13, Tema.texto3));
        LinearLayout bs = new LinearLayout(h);
        TextView calma = botaoSec(I18n.t("Acalmar")), desperta = botaoSec(I18n.t("Despertar"));
        calma.setOnClickListener(v -> new Respirar(h, true).abrir());
        desperta.setOnClickListener(v -> new Respirar(h, false).abrir());
        bs.addView(calma, new LinearLayout.LayoutParams(0, -2, 1));
        LinearLayout.LayoutParams dp = new LinearLayout.LayoutParams(0, -2, 1);
        dp.leftMargin = 8 * d;
        bs.addView(desperta, dp);
        r.addView(bs, h.margem(12));
        c.addView(r, h.margem(12));
        TextView nota = h.texto(I18n.t("A nota compara o batimento com o seu repouso nos momentos parados. É uma estimativa, não um exame."), 12, Tema.texto3);
        nota.setPadding(4 * d, 14 * d, 4 * d, 0);
        c.addView(nota);
    }

    String resumo(int[] min, int maior, int bloco) {
        if (min[0] + min[1] + min[2] == 0) return I18n.t("Ainda não há batimentos em repouso suficientes hoje.");
        int top = min[0] >= min[1] && min[0] >= min[2] ? 0 : min[1] >= min[2] ? 1 : 2;
        String s = I18n.t(top == 0 ? "Você passou a maior parte do tempo com estresse baixo." : top == 1 ? "Você passou a maior parte do tempo com estresse médio." : "Você passou a maior parte do tempo com estresse alto.");
        if (maior > 0) {
            int ini = (bloco + 1) * 15 - maior;
            s += " " + I18n.t("O maior período de estresse alto começou às ") + String.format(java.util.Locale.ROOT, "%02d:%02d", ini / 60, ini % 60) + I18n.t(" e durou ") + Health.horas(maior) + ".";
        }
        return s;
    }

    View faixa(String nome, int min, int cor) {
        LinearLayout l = new LinearLayout(h);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(0, 11 * d, 0, 11 * d);
        View b = new View(h);
        b.setBackground(h.fundoCor(cor, 4));
        l.addView(b, new LinearLayout.LayoutParams(8 * d, 8 * d));
        TextView t = h.texto(nome, 14, Tema.texto);
        t.setPadding(10 * d, 0, 0, 0);
        l.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView v = h.texto(Health.horas(min), 14, Tema.texto);
        v.setTypeface(Tema.fNumeroM);
        l.addView(v);
        return l;
    }

    TextView botaoSec(String s) {
        TextView t = h.texto(s, 14, Tema.texto);
        t.setTypeface(Tema.fMedio);
        t.setGravity(Gravity.CENTER);
        t.setPadding(0, 12 * d, 0, 12 * d);
        t.setBackground(h.fundoCor(Tema.trilho, 12));
        return t;
    }

    // Arco de 0 a 3 com o valor atual no meio
    static final class Mostrador extends View {
        final double v;
        final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        final RectF o = new RectF();

        Mostrador(Context c, double v) { super(c); this.v = v; }

        @Override protected void onDraw(Canvas g) {
            float dp = getResources().getDisplayMetrics().density, w = getWidth(), hh = getHeight();
            float r = Math.min(w / 2 - 24 * dp, hh * 0.72f), cx = w / 2, cy = hh * 0.78f;
            o.set(cx - r, cy - r, cx + r, cy + r);
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeCap(Paint.Cap.BUTT);
            p.setStrokeWidth(7 * dp);
            int[] cores = {BAIXO, MEDIO, ALTO};
            for (int i = 0; i < 3; i++) { p.setColor(cores[i]); g.drawArc(o, 180 + i * 60 + 1, 58, false, p); }
            if (!Double.isNaN(v)) {
                double a = Math.toRadians(180 + Math.min(3, Math.max(0, v)) * 60);
                p.setStyle(Paint.Style.FILL);
                p.setColor(0xFFFFFFFF);
                g.drawCircle(cx + r * (float) Math.cos(a), cy + r * (float) Math.sin(a), 7 * dp, p);
            }
            p.setStyle(Paint.Style.FILL);
            p.setTextAlign(Paint.Align.CENTER);
            p.setColor(Tema.texto);
            p.setTypeface(Tema.fNumero);
            p.setTextSize(58 * dp);
            g.drawText(Double.isNaN(v) ? "—" : Tela.dec(v), cx, cy - 26 * dp, p);
            if (!Double.isNaN(v)) {
                p.setColor(corNivel(v));
                p.setTypeface(Tema.fSemi);
                p.setTextSize(13 * dp);
                p.setLetterSpacing(0.1f);
                g.drawText(nivel(v).toUpperCase(I18n.local), cx, cy - 4 * dp, p);
                p.setLetterSpacing(0);
            }
        }
    }

    // Respiração guiada: círculo que cresce ao inspirar e diminui ao expirar, com vibração na troca
    static final class Respirar {
        final Health h;
        final boolean calma;
        final int[] fases;       // segundos de inspirar, segurar, expirar
        View tela;
        Runnable anterior;
        boolean aberto;
        long fimEm;

        Respirar(Health h, boolean calma) {
            this.h = h;
            this.calma = calma;
            fases = calma ? new int[]{4, 0, 6} : new int[]{4, 1, 2};
        }

        void abrir() {
            int d = h.d;
            FrameLayout f = new FrameLayout(h);
            f.setBackground(Fundo.drawable(h));
            f.setClickable(true);
            View bola = new View(h);
            bola.setBackground(h.fundoCor(Tema.comAlfa(calma ? BAIXO : Tema.AZUL, 0x66), 110));
            FrameLayout.LayoutParams bp = new FrameLayout.LayoutParams(220 * d, 220 * d, Gravity.CENTER);
            f.addView(bola, bp);
            TextView acao = h.texto("", 22, Tema.texto);
            acao.setTypeface(Tema.fSemi);
            acao.setGravity(Gravity.CENTER);
            f.addView(acao, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));
            TextView tempo = h.texto("", 14, Tema.texto2);
            FrameLayout.LayoutParams tp = new FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
            tp.bottomMargin = h.baixoInset + 44 * d;
            f.addView(tempo, tp);
            LinearLayout cima = new LinearLayout(h);
            cima.setPadding(18 * d, h.topoInset + 8 * d, 18 * d, 0);
            cima.setOrientation(LinearLayout.VERTICAL);
            cima.addView(Tela.topo(h, I18n.t(calma ? "Acalmar" : "Despertar"), this::fechar), new LinearLayout.LayoutParams(-1, -2));
            f.addView(cima, new FrameLayout.LayoutParams(-1, -2));
            h.raiz.addView(f, new FrameLayout.LayoutParams(-1, -1));
            h.faixa.bringToFront();
            tela = f;
            anterior = h.telaAberta;
            h.telaAberta = this::fechar;
            h.getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            aberto = true;
            fimEm = System.currentTimeMillis() + (calma ? 5 : 2) * 60_000L;
            ciclo(bola, acao, tempo, 0);
        }

        void ciclo(View bola, TextView acao, TextView tempo, int fase) {
            if (!aberto) return;
            long resta = fimEm - System.currentTimeMillis();
            if (resta <= 0 && fase == 0) { fechar(); return; }
            tempo.setText(String.format(java.util.Locale.ROOT, "%d:%02d", Math.max(0, resta) / 60000, Math.max(0, resta) / 1000 % 60));
            int seg = fases[fase];
            if (seg == 0) { ciclo(bola, acao, tempo, (fase + 1) % 3); return; }
            acao.setText(I18n.t(fase == 0 ? "Inspire" : fase == 1 ? "Segure" : "Expire"));
            try {
                Vibrator vb = h.getSystemService(Vibrator.class);
                if (vb != null) vb.vibrate(VibrationEffect.createOneShot(30, VibrationEffect.DEFAULT_AMPLITUDE));
            } catch (Exception ignored) {
            }
            float alvo = fase == 2 ? 0.55f : 1f;
            bola.animate().scaleX(alvo).scaleY(alvo).setDuration(seg * 1000L).setInterpolator(new android.view.animation.LinearInterpolator())
                .withEndAction(() -> ciclo(bola, acao, tempo, (fase + 1) % 3)).start();
        }

        void fechar() {
            aberto = false;
            h.telaAberta = anterior;
            h.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            h.raiz.removeView(tela);
        }
    }
}

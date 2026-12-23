package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONObject;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Random;
import java.util.TreeMap;

// Idade do corpo: a idade real ajustada, em anos, pelos hábitos e sinais das últimas 4 semanas.
// É uma estimativa do próprio app, sem validação científica: cada fator soma ou tira no máximo
// um pouco, para mostrar direção, nunca um diagnóstico. Sem VO2 máx, que o relógio não entrega.
class Idade {
    static final int MINIMO_DIAS = 14;

    static final class Fator {
        final String nome, valor;
        final double anos;
        Fator(String nome, String valor, double anos) { this.nome = nome; this.valor = valor; this.anos = anos; }
    }

    static final class Resultado {
        int dias;
        double idadeReal, idade, ritmo;
        final List<Fator> fatores = new ArrayList<>();
        boolean pronto() { return dias >= MINIMO_DIAS; }
    }

    static double limite(double v, double a, double b) { return Math.max(a, Math.min(b, v)); }

    static Resultado calcular(Context c, TreeMap<LocalDate, JSONObject> hist, int idadeReal, int sessoesForca4Sem) {
        Resultado r = new Resultado();
        r.idadeReal = idadeReal;
        if (hist == null) return r;
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        double soma = somar(r, hist, hoje.minusDays(28), hoje, idadeReal, sessoesForca4Sem, true);
        r.idade = idadeReal + soma;
        // Ritmo: a última semana contra a referência (1,0x); abaixo de 1 é melhor
        Resultado sem = new Resultado();
        double semana = somar(sem, hist, hoje.minusDays(7), hoje, idadeReal, sessoesForca4Sem / 4, false);
        r.ritmo = limite(1 + semana / 8, 0.5, 2.0);
        return r;
    }

    private static double somar(Resultado r, TreeMap<LocalDate, JSONObject> hist, LocalDate de, LocalDate ate, int idade, int forca, boolean guardar) {
        double rep = 0, hrv = 0, dorm = 0, passos = 0, z2 = 0;
        int nRep = 0, nHrv = 0, nDorm = 0, nDias = 0;
        for (var e : hist.subMap(de, false, ate, false).entrySet()) {
            JSONObject o = e.getValue();
            nDias++;
            if (o.optDouble("rep", 0) > 0) { rep += o.optDouble("rep"); nRep++; }
            if (o.optDouble("hrv", 0) > 0) { hrv += o.optDouble("hrv"); nHrv++; }
            if (o.optDouble("dorm", 0) > 0) { dorm += o.optDouble("dorm"); nDorm++; }
            passos += o.optDouble("passos", 0);
            z2 += o.optDouble("z2", 0) + o.optDouble("z3", 0);
        }
        if (guardar) r.dias = nDias;
        if (nDias == 0) return 0;
        double total = 0;
        // Coeficientes do Pulsr (github.com/0xCodez/pulsr, MIT); a força é do Orbe
        if (nRep > 0) {
            double v = rep / nRep, a = limite((v - 62) * 0.15, -3, 4);
            total += a;
            if (guardar) r.fatores.add(new Fator(I18n.t("Batimentos em repouso"), Math.round(v) + " bpm", a));
        }
        if (nHrv > 0) {
            double v = hrv / nHrv, ref = Math.max(55 - 0.6 * (idade - 20), 20), a = limite(-(v - ref) * 0.06, -3, 3);
            total += a;
            if (guardar) r.fatores.add(new Fator(I18n.t("Variabilidade (HRV)"), Math.round(v) + " ms", a));
        }
        if (nDorm > 0) {
            double h = dorm / nDorm / 60, a = h < 7 ? (7 - h) * 1.2 : -0.5;
            total += a;
            if (guardar) r.fatores.add(new Fator(I18n.t("Horas de sono"), Tela.dec(h) + " h", a));
        }
        double cons = regularidade(hist, de, ate);
        if (!Double.isNaN(cons)) {
            double a = (0.8 - cons) * 4;
            total += a;
            if (guardar) r.fatores.add(new Fator(I18n.t("Regularidade do sono"), Math.round(cons * 100) + "%", a));
        }
        double p = passos / nDias, ap = limite(-(p - 7000) / 1000 * 0.25, -1.5, 2);
        total += ap;
        if (guardar) r.fatores.add(new Fator(I18n.t("Passos por dia"), String.valueOf(Math.round(p)), ap));
        double sem = z2 / nDias * 7, ac = limite(-(sem - 150) / 60 * 0.4, -2, 2);
        total += ac;
        if (guardar) r.fatores.add(new Fator(I18n.t("Cardio por semana"), Math.round(sem) + " min", ac));
        double forcaSem = guardar ? forca / 4.0 : forca, af = forcaSem >= 2 ? -1 : forcaSem >= 1 ? -0.5 : 0.5;
        total += af;
        if (guardar) r.fatores.add(new Fator(I18n.t("Treinos de força por semana"), Tela.dec(forcaSem), af));
        return limite(total, -12, 12);
    }

    // Regularidade do Pulsr: 1 = deitou e acordou na mesma hora das 4 noites anteriores (média do período, NaN sem dado)
    static double regularidade(TreeMap<LocalDate, JSONObject> hist, LocalDate de, LocalDate ate) {
        List<double[]> noites = new ArrayList<>();
        List<LocalDate> datas = new ArrayList<>();
        for (var e : hist.headMap(ate, false).entrySet()) {
            String dt = e.getValue().optString("deitou", ""), ac = e.getValue().optString("acordou", "");
            if (dt.length() < 5 || ac.length() < 5) continue;
            double m = minutos(dt);
            if (m < 12 * 60) m += 24 * 60;
            noites.add(new double[]{m, minutos(ac)});
            datas.add(e.getKey());
        }
        double soma = 0;
        int n = 0;
        for (int i = 0; i < noites.size(); i++) {
            if (!datas.get(i).isAfter(de) || i == 0) continue;
            double desvD = 0, desvA = 0;
            int k = 0;
            for (int j = Math.max(0, i - 4); j < i; j++) { desvD += Math.abs(noites.get(j)[0] - noites.get(i)[0]); desvA += Math.abs(noites.get(j)[1] - noites.get(i)[1]); k++; }
            soma += limite(1 - (desvD / k + desvA / k) / 2 / 120, 0, 1);
            n++;
        }
        return n == 0 ? Double.NaN : soma / n;
    }

    static double minutos(String hhmm) { return Integer.parseInt(hhmm.substring(0, 2)) * 60 + Integer.parseInt(hhmm.substring(3, 5)); }

    static Resultado doApp(Health h) {
        int sessoes = 0;
        try { sessoes = (h.fonte != null ? Forca.sessoes(h, h.fonte, 28) : Musculacao.paraForca(h, 28)).size(); } catch (Exception ignored) { }
        return calcular(h, h.historico, h.dia == null ? 40 : h.dia.idade, sessoes);
    }

    static void abrir(Health h) {
        int d = h.d;
        Resultado r = doApp(h);
        Tela t = new Tela(h, I18n.t("Idade do corpo"));
        LinearLayout c = t.c;
        Esfera e = new Esfera(h, r);
        LinearLayout.LayoutParams ep = new LinearLayout.LayoutParams(280 * d, 280 * d);
        ep.gravity = Gravity.CENTER_HORIZONTAL;
        ep.topMargin = 14 * d;
        c.addView(e, ep);
        if (!r.pronto()) {
            c.addView(Tela.explicacao(h, I18n.t("Preciso de pelo menos ") + MINIMO_DIAS + I18n.t(" dias de dados para estimar. Agora são ") + r.dias + ".", null, null), h.margem(14));
        } else {
            LinearLayout k = h.cartao();
            LinearLayout cab = new LinearLayout(h);
            cab.addView(Tela.nomeForte(h, "Ritmo de envelhecimento"), new LinearLayout.LayoutParams(0, -2, 1));
            TextView v = h.texto(Tela.dec(r.ritmo) + "x", 16, r.ritmo <= 1 ? Tela.BOM : Tela.RUIM);
            v.setTypeface(Tema.fSemi);
            cab.addView(v);
            k.addView(cab);
            k.addView(h.texto(I18n.t("Pela última semana. Abaixo de 1,0x é melhor."), 12, Tema.texto3));
            c.addView(k, h.margem(12));
            LinearLayout f = h.cartao();
            f.setPadding(16 * d, 12 * d, 16 * d, 4 * d);
            f.addView(Tela.nomeForte(h, "O que mais pesa"));
            List<Fator> l = new ArrayList<>(r.fatores);
            l.sort((a, b) -> Double.compare(Math.abs(b.anos), Math.abs(a.anos)));
            for (Fator x : l) {
                LinearLayout lin = new LinearLayout(h);
                lin.setGravity(Gravity.CENTER_VERTICAL);
                lin.setPadding(0, 10 * d, 0, 10 * d);
                LinearLayout tx = new LinearLayout(h);
                tx.setOrientation(LinearLayout.VERTICAL);
                tx.addView(h.texto(x.nome, 14, Tema.texto));
                tx.addView(h.texto(x.valor, 12, Tema.texto3));
                lin.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
                TextView an = h.texto(String.format(java.util.Locale.ROOT, "%+.1f", x.anos) + I18n.t(" anos"), 14, x.anos <= 0 ? Tela.BOM : Tela.RUIM);
                an.setTypeface(Tema.fSemi);
                lin.addView(an);
                f.addView(lin);
            }
            c.addView(f, h.margem(12));
        }
        TextView nota = h.texto(I18n.t("Estimativa do próprio app, sem validação científica e sem VO₂ máx. Serve para ver a direção dos seus hábitos, não como avaliação de saúde."), 12, Tema.texto3);
        nota.setLineSpacing(0, 1.2f);
        nota.setPadding(4 * d, 14 * d, 4 * d, 0);
        c.addView(nota);
    }

    // Esfera de pontos verdes, mais densa na borda, com o número no meio
    static final class Esfera extends View {
        final Resultado r;
        final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        final float[] xs = new float[900], ys = new float[900], tam = new float[900];

        Esfera(Context c, Resultado r) {
            super(c);
            this.r = r;
            Random a = new Random(7);
            for (int i = 0; i < xs.length; i++) {
                double ang = a.nextDouble() * 2 * Math.PI, raio = Math.pow(a.nextDouble(), 0.35);
                xs[i] = (float) (Math.cos(ang) * raio);
                ys[i] = (float) (Math.sin(ang) * raio);
                tam[i] = 0.6f + a.nextFloat() * 1.6f;
            }
        }

        @Override protected void onDraw(Canvas g) {
            float dp = getResources().getDisplayMetrics().density, cx = getWidth() / 2f, cy = getHeight() / 2f, raio = Math.min(cx, cy) - 4 * dp;
            int cor = !r.pronto() ? 0xFF6F8A82 : r.idade <= r.idadeReal ? 0xFF22D39A : 0xFFFFB347;
            p.setStyle(Paint.Style.FILL);
            for (int i = 0; i < xs.length; i++) {
                float dist = (float) Math.hypot(xs[i], ys[i]);
                p.setColor(Tema.comAlfa(cor, (int) (40 + 180 * dist)));
                g.drawCircle(cx + xs[i] * raio, cy + ys[i] * raio, tam[i] * dp, p);
            }
            p.setTextAlign(Paint.Align.CENTER);
            p.setColor(Tema.texto);
            p.setTypeface(Tema.fNumero);
            p.setTextSize(52 * dp);
            g.drawText(r.pronto() ? Tela.dec(r.idade) : "—", cx, cy + 4 * dp, p);
            p.setTypeface(Tema.fSemi);
            p.setTextSize(12 * dp);
            p.setLetterSpacing(0.12f);
            p.setColor(Tema.texto2);
            g.drawText(I18n.t("IDADE DO CORPO"), cx, cy + 26 * dp, p);
            p.setLetterSpacing(0);
            if (r.pronto()) {
                double dif = r.idadeReal - r.idade;
                p.setColor(cor);
                p.setTextSize(13 * dp);
                g.drawText(Tela.dec(Math.abs(dif)) + I18n.t(dif >= 0 ? " anos mais jovem" : " anos mais velho"), cx, cy + 46 * dp, p);
            } else {
                p.setColor(Tema.texto3);
                p.setTextSize(13 * dp);
                g.drawText(r.dias + " / " + MINIMO_DIAS + I18n.t(" dias"), cx, cy + 46 * dp, p);
            }
        }
    }
}

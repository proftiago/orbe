package dev.orbe.health;

import android.view.Gravity;
import android.view.View;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONObject;

import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.Locale;
import java.util.TreeMap;

// Tendências de longo prazo (30 ou 90 dias) das métricas guardadas no
// histórico: cada uma com o valor atual, a média do período, a variação das
// últimas 2 semanas contra as 2 anteriores e a linha dos dias.
class Tendencias {
    // chave no histórico, nome, unidade, cor, maior é melhor? (null = neutro), divisor (minutos → horas)
    static final Object[][] METRICAS = {
        {"rec", I18n.t("Recuperação"), "%", Tema.RECUPERACAO, true, 1.0},
        {"hrv", I18n.t("Variabilidade (HRV)"), "ms", Tema.RECUPERACAO, true, 1.0},
        {"pele", I18n.t("Temperatura da pele"), "°C", Tema.AZUL, null, 1.0},
        {"kcal", I18n.t("Calorias gastas"), "kcal", Tema.ESFORCO, null, 1.0},
        {"rep", I18n.t("Frequência de repouso"), "bpm", Tema.VERMELHO, false, 1.0},
        {"dorm", I18n.t("Tempo dormindo"), "h", Tema.SONO, true, 60.0},
        {"sono", I18n.t("Nota do sono"), "%", Tema.SONO, true, 1.0},
        {"resp", I18n.t("Respiração"), "rpm", Tema.AZUL, false, 1.0},
        {"est", I18n.t("Estresse"), "%", Tema.VERMELHO, false, 1.0},
        {"passos", I18n.t("Passos"), "", Tema.ESFORCO, true, 1.0},
        {"carga", I18n.t("Carga cardio"), "pts", Tema.ESFORCO, null, 1.0},
        {"peso", I18n.t("Peso"), "kg", Tema.ENERGIA, null, 1.0},
    };

    final Health h;
    final int d;
    ScrollView rol;
    LinearLayout lista;
    int dias = 30;

    Tendencias(Health h) { this.h = h; d = h.d; }

    void abrir() {
        rol = new ScrollView(h);
        rol.setVerticalScrollBarEnabled(false);
        rol.setClipToPadding(false);
        rol.setBackground(Fundo.drawable(h));
        rol.setPadding(18 * d, h.topoInset + 8 * d, 18 * d, h.baixoInset + 28 * d);
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        rol.addView(c);
        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        android.widget.ImageView voltar = h.botaoIcone(R.drawable.ic_voltar);
        voltar.setContentDescription(I18n.t("Voltar"));
        voltar.setOnClickListener(v -> fechar());
        topo.addView(voltar, new LinearLayout.LayoutParams(44 * d, 44 * d));
        TextView t = h.tituloCartao(I18n.t("Tendências"));
        t.setTypeface(Tema.fSemi);
        t.setPadding(14 * d, 0, 0, 0);
        topo.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView c30 = chip(I18n.t("30 dias")), c90 = chip(I18n.t("90 dias"));
        topo.addView(c30);
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-2, -2);
        p.leftMargin = 6 * d;
        topo.addView(c90, p);
        c.addView(topo);
        TextView intro = h.texto(I18n.t("Como cada número vem mudando. A variação compara as últimas 2 semanas com as 2 anteriores."), 13, Tema.texto3);
        intro.setPadding(4 * d, 14 * d, 4 * d, 0);
        c.addView(intro);
        lista = new LinearLayout(h);
        lista.setOrientation(LinearLayout.VERTICAL);
        c.addView(lista);
        Runnable mostrar30 = () -> { dias = 30; pintar(c30, true); pintar(c90, false); preencher(); };
        Runnable mostrar90 = () -> { dias = 90; pintar(c30, false); pintar(c90, true); preencher(); };
        c30.setOnClickListener(v -> mostrar30.run());
        c90.setOnClickListener(v -> mostrar90.run());
        mostrar30.run();

        h.raiz.addView(rol, new FrameLayout.LayoutParams(-1, -1));
        h.faixa.bringToFront();
        rol.setTranslationX(h.raiz.getWidth());
        rol.animate().translationX(0).setDuration(280).setInterpolator(new DecelerateInterpolator(2f)).start();
        h.telaAberta = this::fechar;
    }

    void fechar() {
        h.telaAberta = null;
        View r = rol;
        r.animate().translationX(h.raiz.getWidth()).setDuration(220).withEndAction(() -> h.raiz.removeView(r)).start();
    }

    TextView chip(String s) {
        TextView t = h.texto(s, 12, Tema.texto2);
        t.setTypeface(h.medio);
        t.setPadding(12 * d, 6 * d, 12 * d, 6 * d);
        return t;
    }

    void pintar(TextView t, boolean sel) {
        t.setTextColor(sel ? Tema.textoBotao : Tema.texto2);
        t.setBackground(h.fundoCor(sel ? Tema.botao : Tema.trilho, 14));
    }

    void preencher() {
        lista.removeAllViews();
        TreeMap<LocalDate, JSONObject> hist = h.historico;
        LocalDate hoje = LocalDate.now(Dia.FUSO), ini = hoje.minusDays(dias - 1);
        DateTimeFormatter fmt = DateTimeFormatter.ofPattern("dd/MM");
        for (Object[] m : METRICAS) {
            String chave = (String) m[0];
            double div = (Double) m[5];
            double[] v = new double[dias];
            int n = 0;
            for (int i = 0; i < dias; i++) {
                JSONObject o = hist == null ? null : hist.get(ini.plusDays(i));
                double x = o == null || !o.has(chave) ? Double.NaN : o.optDouble(chave);
                if (!Double.isNaN(x) && x < 0 && !chave.equals("pele")) x = Double.NaN;   // -1 = sem dado; a pele pode ser negativa
                if (!Double.isNaN(x) && chave.equals("passos") && x == 0) x = Double.NaN;
                v[i] = Double.isNaN(x) ? x : x / div;
                if (!Double.isNaN(v[i])) n++;
            }
            lista.addView(cartao(m, v, n, ini.format(fmt), hoje.format(fmt)), h.margem(12));
        }
    }

    View cartao(Object[] m, double[] v, int n, String ini, String fim) {
        String nome = (String) m[1], unid = (String) m[2];
        int cor = (Integer) m[3];
        Boolean maiorMelhor = (Boolean) m[4];
        LinearLayout k = h.cartao();
        LinearLayout cab = new LinearLayout(h);
        cab.setGravity(Gravity.BOTTOM);
        LinearLayout tt = new LinearLayout(h);
        tt.setOrientation(LinearLayout.VERTICAL);
        tt.addView(h.texto(nome, 14, Tema.texto2));
        double ultimo = Double.NaN;
        for (int i = v.length - 1; i >= 0; i--) if (!Double.isNaN(v[i])) { ultimo = v[i]; break; }
        TextView val = h.texto(Double.isNaN(ultimo) ? "—" : formatar(ultimo, unid), 26, Tema.texto);
        val.setTypeface(h.medio);
        tt.addView(val);
        cab.addView(tt, new LinearLayout.LayoutParams(0, -2, 1));
        // variação: média das últimas 14 noites contra as 14 anteriores
        double a = media(v, v.length - 14, v.length), b = media(v, v.length - 28, v.length - 14);
        if (!Double.isNaN(a) && !Double.isNaN(b) && b != 0 && !unid.equals("°C")) {
            double pct = (a - b) / Math.abs(b) * 100;
            boolean bom = maiorMelhor == null || (maiorMelhor ? pct >= 0 : pct <= 0);
            int c = Math.abs(pct) < 2 || maiorMelhor == null ? Tema.texto2 : bom ? Tema.RECUPERACAO : Tema.VERMELHO;
            TextView var = h.texto((Math.abs(pct) < 2 ? I18n.t("estável") : String.format(Locale.ROOT, "%s %.0f%%", pct > 0 ? "▲" : "▼", Math.abs(pct))), 13, c);
            var.setTypeface(h.medio);
            var.setPadding(10 * d, 4 * d, 10 * d, 4 * d);
            var.setBackground(h.fundoCor(Tema.comAlfa(c, 0x22), 12));
            cab.addView(var);
        } else {
            cab.addView(h.texto(n + (n == 1 ? I18n.t(" dia") : I18n.t(" dias")) + I18n.t(" com dado"), 12, Tema.texto3));
        }
        k.addView(cab);
        Tendencia g = new Tendencia(h, cor);
        g.definir(v, ini, fim, unid);
        LinearLayout.LayoutParams gp = new LinearLayout.LayoutParams(-1, 120 * d);
        gp.topMargin = 10 * d;
        k.addView(g, gp);
        return k;
    }

    static double media(double[] v, int de, int ate) {
        double s = 0;
        int n = 0;
        for (int i = Math.max(0, de); i < Math.min(v.length, ate); i++) if (!Double.isNaN(v[i])) { s += v[i]; n++; }
        return n >= 3 ? s / n : Double.NaN;
    }

    static String formatar(double x, String unid) {
        if (unid.equals("h")) return Health.horas(Math.round(x * 60));
        if (unid.isEmpty()) return String.format(Dados.BR, "%,d", Math.round(x));
        return Health.num(x) + (unid.equals("%") ? "%" : " " + unid);
    }
}

package dev.orbe.health;

import android.content.Context;
import android.content.SharedPreferences;
import android.view.Gravity;
import android.view.View;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;

// Resumo do período (semana ou mês), como o "Fitness Recap" do Bevel: treinos,
// tempo, distância, zonas, cargas, sono e recuperação, comparados com o período
// anterior, os recordes conquistados e uma leitura da IA quando a pessoa pede.
class Resumo {
    final Health h;
    final int d;
    boolean mes;
    int desloc;          // 0 = período atual, -1 = anterior…
    ScrollView rol;
    LinearLayout corpo;

    Resumo(Health h) { this.h = h; d = h.d; }

    // [início, fim] do período
    LocalDate[] periodo(boolean mes, int desloc) {
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        if (mes) {
            LocalDate a = hoje.withDayOfMonth(1).plusMonths(desloc);
            return new LocalDate[]{a, a.plusMonths(1).minusDays(1)};
        }
        LocalDate seg = hoje.minusDays(hoje.getDayOfWeek().getValue() - 1).plusWeeks(desloc);
        return new LocalDate[]{seg, seg.plusDays(6)};
    }

    // Números do período: {treinos, minutos, km, zona2+, passos/dia, carga cardio, carga musc, sono min médio, nota sono, recuperação, FC repouso, VFC, séries, volume, esforço máx}
    static final String[] NOMES = {I18n.t("Treinos"), I18n.t("Tempo ativo"), I18n.t("Distância"), I18n.t("Minutos em zona 2+"), I18n.t("Passos por dia"), I18n.t("Carga cardio"), I18n.t("Carga muscular"),
        I18n.t("Sono por noite"), I18n.t("Nota do sono"), I18n.t("Recuperação"), I18n.t("FC de repouso"), I18n.t("VFC"), I18n.t("Séries de força"), I18n.t("Volume de força")};
    // true = maior é melhor (FC de repouso: menor é melhor); null = neutro
    static final Boolean[] MELHOR = {true, true, true, true, true, null, null, true, true, true, false, true, true, true};

    double[] numeros(LocalDate a, LocalDate b) {
        double[] r = new double[NOMES.length];
        java.util.Arrays.fill(r, Double.NaN);
        Map<LocalDate, List<Object[]>> tr = Fitness.treinosPorDia(h);
        double treinos = 0, min = 0, km = 0;
        double[] soma = new double[NOMES.length];
        int[] n = new int[NOMES.length];
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        for (LocalDate x = a; !x.isAfter(b) && !x.isAfter(hoje); x = x.plusDays(1)) {
            List<Object[]> l = tr.get(x);
            if (l != null) for (Object[] t : l) { treinos++; min += (Long) t[1]; km += (Double) t[2] / 1000; }
            JSONObject o = h.historico == null ? null : h.historico.get(x);
            if (o == null) continue;
            acum(soma, n, 3, o.optDouble("z2", 0) + o.optDouble("z3", 0) + o.optDouble("z4", 0) + o.optDouble("z5", 0));
            if (o.optLong("passos") > 0) acum(soma, n, 4, o.optLong("passos"));
            if (o.has("carga")) acum(soma, n, 5, o.optDouble("carga"));
            if (o.has("musc")) acum(soma, n, 6, o.optDouble("musc"));
            if (o.has("dorm")) acum(soma, n, 7, o.optDouble("dorm"));
            if (o.optInt("sono", -1) >= 0) acum(soma, n, 8, o.optInt("sono"));
            if (o.optInt("rec", -1) >= 0) acum(soma, n, 9, o.optInt("rec"));
            if (o.has("rep")) acum(soma, n, 10, o.optDouble("rep"));
            if (o.has("hrv")) acum(soma, n, 11, o.optDouble("hrv"));
        }
        r[0] = treinos; r[1] = min; r[2] = km;
        r[3] = n[3] > 0 ? soma[3] : Double.NaN;
        for (int i : new int[]{4, 7, 8, 9, 10, 11}) r[i] = n[i] > 0 ? soma[i] / n[i] : Double.NaN;
        r[5] = n[5] > 0 ? soma[5] : Double.NaN;
        r[6] = n[6] > 0 ? soma[6] : Double.NaN;
        // força registrada
        double series = 0, vol = 0;
        JSONArray s = Musculacao.sessoes(h);
        for (int i = 0; i < s.length(); i++) {
            JSONObject se = s.optJSONObject(i);
            LocalDate x = Dia.dia(java.time.Instant.ofEpochMilli(se.optLong("id")));
            if (x.isBefore(a) || x.isAfter(b)) continue;
            JSONArray ex = se.optJSONArray("exercicios");
            if (ex != null) for (int j = 0; j < ex.length(); j++) {
                JSONArray ss = ex.optJSONObject(j).optJSONArray("series");
                if (ss == null) continue;
                series += ss.length();
                for (int q = 0; q < ss.length(); q++) vol += ss.optJSONObject(q).optDouble("kg", 0) * ss.optJSONObject(q).optInt("reps", 0);
            }
        }
        r[12] = series; r[13] = vol;
        return r;
    }

    static void acum(double[] s, int[] n, int i, double v) { s[i] += v; n[i]++; }

    static String fmt(int i, double v) {
        if (Double.isNaN(v)) return "—";
        switch (i) {
            case 1: case 7: return Health.horas(Math.round(v));
            case 2: return String.format(Dados.BR, "%.1f km", v);
            case 3: return Math.round(v) + I18n.t(" min");
            case 4: return String.format(Dados.BR, "%,d", Math.round(v));
            case 5: case 6: return Math.round(v) + I18n.t(" pts");
            case 8: case 9: return Math.round(v) + "%";
            case 10: return Math.round(v) + I18n.t(" bpm");
            case 11: return Health.num(v) + I18n.t(" ms");
            case 13: return String.format(Dados.BR, "%,d kg", Math.round(v));
            default: return String.valueOf(Math.round(v));
        }
    }

    String nomePeriodo(LocalDate[] p) {
        String[] meses = {I18n.t("janeiro"), I18n.t("fevereiro"), I18n.t("março"), I18n.t("abril"), I18n.t("maio"), I18n.t("junho"), I18n.t("julho"), I18n.t("agosto"), I18n.t("setembro"), I18n.t("outubro"), I18n.t("novembro"), I18n.t("dezembro")};
        if (mes) return (desloc == 0 ? I18n.t("Este mês · ") : "") + Fitness.cap(meses[p[0].getMonthValue() - 1]) + " " + p[0].getYear();
        return (desloc == 0 ? I18n.t("Esta semana") : desloc == -1 ? I18n.t("Semana passada") : I18n.t("Semana")) + " · " + p[0].getDayOfMonth() + "/" + p[0].getMonthValue() + I18n.t(" a ") + p[1].getDayOfMonth() + "/" + p[1].getMonthValue();
    }

    // ================= cartão da aba Fitness =================

    View cartao() {
        LinearLayout k = h.cartao();
        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = h.texto(I18n.t("Resumo da semana"), 17, Tema.texto);
        t.setTypeface(Tema.fSemi);
        topo.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        topo.addView(h.texto("›", 20, Tema.texto3));
        k.addView(topo);
        LocalDate[] p = periodo(false, 0);
        double[] v = numeros(p[0], p[1]);
        LinearLayout lin = new LinearLayout(h);
        int[] mostrar = {0, 1, 3};
        for (int i : mostrar) {
            LinearLayout col = new LinearLayout(h);
            col.setOrientation(LinearLayout.VERTICAL);
            col.addView(h.texto(i == 3 ? I18n.t("Zona 2+") : NOMES[i], 12, Tema.texto3));
            TextView x = h.texto(fmt(i, v[i]), 18, Tema.texto);
            x.setTypeface(Tema.fSemi);
            col.addView(x);
            lin.addView(col, new LinearLayout.LayoutParams(0, -2, 1));
        }
        k.addView(lin, h.margem(10));
        k.setOnClickListener(x -> { if (h.telaAberta == null) abrir(); });
        return k;
    }

    // ================= tela =================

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
        TextView t = h.texto(I18n.t("Resumo"), 17, Tema.texto);
        t.setTypeface(Tema.fSemi);
        t.setPadding(14 * d, 0, 0, 0);
        topo.addView(t);
        c.addView(topo);
        corpo = new LinearLayout(h);
        corpo.setOrientation(LinearLayout.VERTICAL);
        c.addView(corpo);
        preencher();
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

    TextView chip(String s, boolean sel) {
        TextView t = h.texto(s, 13, sel ? Tema.textoBotao : Tema.texto2);
        t.setTypeface(h.medio);
        t.setGravity(Gravity.CENTER);
        t.setPadding(0, 8 * d, 0, 8 * d);
        t.setBackground(h.fundoCor(sel ? Tema.botao : Tema.trilho, 14));
        return t;
    }

    void preencher() {
        corpo.removeAllViews();
        LinearLayout chips = new LinearLayout(h);
        chips.setPadding(0, 14 * d, 0, 0);
        TextView cs = chip(I18n.t("Semana"), !mes), cm = chip(I18n.t("Mês"), mes);
        cs.setOnClickListener(v -> { mes = false; desloc = 0; preencher(); });
        cm.setOnClickListener(v -> { mes = true; desloc = 0; preencher(); });
        chips.addView(cs, new LinearLayout.LayoutParams(0, -2, 1));
        LinearLayout.LayoutParams mp = new LinearLayout.LayoutParams(0, -2, 1);
        mp.leftMargin = 6 * d;
        chips.addView(cm, mp);
        corpo.addView(chips);

        LocalDate[] p = periodo(mes, desloc), pa = periodo(mes, desloc - 1);
        LinearLayout nav = new LinearLayout(h);
        nav.setGravity(Gravity.CENTER_VERTICAL);
        nav.setPadding(0, 10 * d, 0, 0);
        TextView ant = h.texto("‹", 22, Tema.texto), prox = h.texto("›", 22, desloc < 0 ? Tema.texto : Tema.trilho);
        ant.setGravity(Gravity.CENTER);
        prox.setGravity(Gravity.CENTER);
        ant.setOnClickListener(v -> { desloc--; preencher(); });
        prox.setOnClickListener(v -> { if (desloc < 0) { desloc++; preencher(); } });
        nav.addView(ant, new LinearLayout.LayoutParams(40 * d, 40 * d));
        TextView np = h.texto(nomePeriodo(p), 15, Tema.texto);
        np.setTypeface(Tema.fSemi);
        np.setGravity(Gravity.CENTER);
        nav.addView(np, new LinearLayout.LayoutParams(0, -2, 1));
        nav.addView(prox, new LinearLayout.LayoutParams(40 * d, 40 * d));
        corpo.addView(nav);

        double[] v = numeros(p[0], p[1]), va = numeros(pa[0], pa[1]);
        // destaque: treinos, tempo e distância
        LinearLayout k = h.cartao();
        LinearLayout lin = new LinearLayout(h);
        for (int i = 0; i < 3; i++) {
            LinearLayout col = new LinearLayout(h);
            col.setOrientation(LinearLayout.VERTICAL);
            col.setGravity(Gravity.CENTER_HORIZONTAL);
            TextView x = h.texto(fmt(i, v[i]), 22, Tema.texto);
            x.setTypeface(Tema.fSemi);
            col.addView(x);
            col.addView(h.texto(NOMES[i], 12, Tema.texto3));
            col.addView(delta(i, v[i], va[i]));
            lin.addView(col, new LinearLayout.LayoutParams(0, -2, 1));
        }
        k.addView(lin);
        corpo.addView(k, h.margem(12));

        // tabela do resto
        LinearLayout tab = h.cartao();
        TextView tt = h.texto(I18n.t("Comparado com o período anterior"), 13, Tema.texto3);
        tab.addView(tt);
        for (int i = 3; i < NOMES.length; i++) {
            if (Double.isNaN(v[i]) && Double.isNaN(va[i])) continue;
            if ((i == 12 || i == 13) && v[i] == 0 && va[i] == 0) continue;
            LinearLayout l = new LinearLayout(h);
            l.setGravity(Gravity.CENTER_VERTICAL);
            l.setPadding(0, 9 * d, 0, 9 * d);
            l.addView(h.texto(NOMES[i], 14, Tema.texto2), new LinearLayout.LayoutParams(0, -2, 1));
            TextView val = h.texto(fmt(i, v[i]), 14, Tema.texto);
            val.setTypeface(h.medio);
            l.addView(val);
            View dl = delta(i, v[i], va[i]);
            LinearLayout.LayoutParams dp = new LinearLayout.LayoutParams(64 * d, -2);
            ((TextView) dl).setGravity(Gravity.END);
            l.addView(dl, dp);
            tab.addView(l);
            tab.addView(h.separador());
        }
        corpo.addView(tab, h.margem(12));

        // recordes do período
        List<Object[]> rec = new ArrayList<>();
        for (Object[] r : Recordes.atuais(h)) {
            LocalDate x = Dia.dia(java.time.Instant.ofEpochMilli(((Recordes.Marca) r[1]).quando));
            if (!x.isBefore(p[0]) && !x.isAfter(p[1])) rec.add(r);
        }
        if (!rec.isEmpty()) {
            LinearLayout rk = h.cartao();
            TextView rt = h.texto(rec.size() == 1 ? I18n.t("1 recorde no período") : rec.size() + I18n.t(" recordes no período"), 15, Tema.texto);
            rt.setTypeface(Tema.fSemi);
            rk.addView(rt);
            for (Object[] r : rec) rk.addView(Recordes.linha(h, r, false), h.margem(10));
            corpo.addView(rk, h.margem(12));
        }

        // leitura da IA
        StringBuilder dados = new StringBuilder(I18n.t("Período: ") + nomePeriodo(p) + " (" + p[0] + I18n.t(" a ") + p[1] + "). ");
        for (int i = 0; i < NOMES.length; i++) dados.append(NOMES[i]).append(": ").append(fmt(i, v[i])).append(I18n.t(" (anterior ")).append(fmt(i, va[i])).append("); ");
        dados.append(I18n.t("Recordes no período: ")).append(rec.size()).append('.');
        corpo.addView(cartaoIA(p[0] + "|" + mes, dados.toString()), h.margem(12));
    }

    // Seta com a variação contra o período anterior; verde se melhorou, vermelho se piorou
    View delta(int i, double v, double a) {
        TextView t = h.texto("", 12, Tema.texto3);
        if (Double.isNaN(v) || Double.isNaN(a) || a == 0) { t.setText(Double.isNaN(v) ? "" : I18n.t("novo")); return t; }
        double pc = 100 * (v - a) / Math.abs(a);
        if (Math.abs(pc) < 1) { t.setText("="); return t; }
        t.setText((pc > 0 ? "▲ " : "▼ ") + Math.round(Math.abs(pc)) + "%");
        Boolean m = MELHOR[i];
        if (m != null) t.setTextColor(Tema.tinta((pc > 0) == m ? Tema.RECUPERACAO : Tema.VERMELHO));
        return t;
    }

    View cartaoIA(String chave, String dados) {
        LinearLayout k = h.cartao();
        TextView t = h.texto(I18n.t("Orbe Intelligence"), 13, Tema.texto3);
        t.setTypeface(h.medio);
        k.addView(t);
        SharedPreferences pr = h.getSharedPreferences("insights", Context.MODE_PRIVATE);
        String salvo = pr.getString("resumo|" + chave + "|" + LocalDate.now(Dia.FUSO), null);
        TextView c = h.texto(salvo != null ? salvo : I18n.t("Peça uma leitura do período: o que foi bem, o que caiu e o foco para o próximo."), 14, salvo != null ? Tema.texto : Tema.texto2);
        c.setLineSpacing(0, 1.15f);
        c.setPadding(0, 6 * d, 0, 0);
        k.addView(c);
        if (salvo == null) {
            TextView b = h.texto(I18n.t("Analisar com a IA"), 13, Tema.textoBotao);
            b.setTypeface(h.medio);
            b.setPadding(16 * d, 9 * d, 16 * d, 9 * d);
            b.setBackground(h.fundoCor(Tema.botao, 16));
            LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-2, -2);
            bp.topMargin = 10 * d;
            k.addView(b, bp);
            b.setOnClickListener(v -> {
                if (h.ia == null || h.ia.chave() == null) { c.setText(I18n.t("A IA está desligada ou sem chave (veja em Ajustes).")); return; }
                b.setEnabled(false);
                b.setText(I18n.t("Analisando…"));
                new Thread(() -> {
                    String r;
                    try {
                        JSONArray msgs = new JSONArray().put(IA.msg("user", dados + "\n\nEm 3 frases curtas (no máximo 70 palavras): o que foi bem neste período, "
                            + I18n.t("o que caiu em relação ao anterior e um foco prático para o próximo. Cite números. Não invente nada. Sem títulos, listas ou markdown.")));
                        r = Health.limparMarkdown(IA.texto(h.ia.chamar(h.ia.conversa(), h.ia.sistema(), msgs, 500, null)));
                        if (!r.isEmpty()) pr.edit().putString("resumo|" + chave + "|" + LocalDate.now(Dia.FUSO), r).apply();
                    } catch (Exception e) {
                        r = null;
                    }
                    final String fr = r;
                    h.principal.post(() -> {
                        if (fr == null || fr.isEmpty()) { c.setText(I18n.t("Não consegui falar com a IA agora.")); b.setEnabled(true); b.setText(I18n.t("Tentar de novo")); }
                        else { c.setText(fr); c.setTextColor(Tema.texto); b.setVisibility(View.GONE); }
                    });
                }).start();
            });
        }
        return k;
    }
}

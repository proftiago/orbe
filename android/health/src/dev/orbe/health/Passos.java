package dev.orbe.health;

import android.content.Context;
import android.content.SharedPreferences;
import android.health.connect.datatypes.StepsRecord;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONObject;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.TreeMap;

// Os passos do dia: o cartão da tela inicial e a tela com as horas, a média e os últimos 30 dias.
// A meta é a que a pessoa escolheu; sem escolha, fica um pouco acima da média dos últimos 7 dias.
class Passos {
    static final int PADRAO_SEM_DADOS = 8000;
    final Health h;
    final Dia dia;
    final int d;
    LinearLayout corpo;

    Passos(Health h, Dia dia) { this.h = h; this.dia = dia; d = h.d; }

    static SharedPreferences prefs(Context c) { return c.getSharedPreferences("passos", Context.MODE_PRIVATE); }
    static boolean metaEscolhida(Context c) { return prefs(c).contains("meta"); }

    // Média dos 7 dias antes de hoje (0 se não houver dados)
    static long media7(TreeMap<LocalDate, JSONObject> hist) {
        if (hist == null) return 0;
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        double soma = 0;
        int n = 0;
        for (LocalDate x = hoje.minusDays(7); x.isBefore(hoje); x = x.plusDays(1)) {
            JSONObject o = hist.get(x);
            if (o != null && o.optLong("passos") > 0) { soma += o.optLong("passos"); n++; }
        }
        return n == 0 ? 0 : Math.round(soma / n);
    }

    static int meta(Context c, TreeMap<LocalDate, JSONObject> hist) {
        int m = prefs(c).getInt("meta", 0);
        if (m > 0) return m;
        long media = media7(hist);
        return media == 0 ? PADRAO_SEM_DADOS : (int) (Math.round(media * 1.08 / 100) * 100);
    }

    static String num(long v) { return String.format(I18n.local, "%,d", v); }

    // Hora do último registro de passos do dia (null se não houver)
    static String ultimoRegistro(Dia dia) {
        Instant u = null;
        for (StepsRecord r : dia.f.passos.getOrDefault(dia.alvo, List.of()))
            if (u == null || r.getEndTime().isAfter(u)) u = r.getEndTime();
        return u == null ? null : Dia.hora(u);
    }

    // Reparte cada registro pelas horas que ele cobre, em proporção ao tempo
    static double[] porHora(Dia dia) {
        double[] v = new double[24];
        for (StepsRecord r : dia.f.passos.getOrDefault(dia.alvo, List.of())) {
            Instant ini = r.getStartTime(), fim = r.getEndTime();
            long total = Duration.between(ini, fim).getSeconds();
            if (total <= 0) { v[ini.atZone(Dia.FUSO).getHour()] += r.getCount(); continue; }
            double restante = r.getCount();
            for (int hr = 0; hr < 24; hr++) {
                Instant a = dia.alvo.atTime(hr, 0).atZone(Dia.FUSO).toInstant(), b = a.plus(Duration.ofHours(1));
                Instant de = ini.isAfter(a) ? ini : a, ate = fim.isBefore(b) ? fim : b;
                long seg = Duration.between(de, ate).getSeconds();
                if (seg <= 0) continue;
                double parte = r.getCount() * (double) seg / total;
                v[hr] += parte;
                restante -= parte;
            }
            if (restante > 0.5) v[23] += restante;     // registro que passou da meia-noite
        }
        return v;
    }

    String situacao(long passos, int meta) {
        if (passos >= meta) return I18n.t("Meta batida");
        return dia.ehHoje ? I18n.t("Faltam ") + num(meta - passos) + I18n.t(" passos") : I18n.t("Faltaram ") + num(meta - passos) + I18n.t(" passos");
    }

    // ---- cartão da tela inicial ----

    View cartao() {
        int meta = meta(h, h.historico);
        LinearLayout k = h.cartao();
        k.addView(Tela.nomeForte(h, I18n.t("Passos") + " ›"));
        LinearLayout l = new LinearLayout(h);
        l.setGravity(Gravity.BOTTOM);
        l.setPadding(0, 4 * d, 0, 0);
        TextView v = h.texto(num(dia.passos), 38, Tema.texto);
        v.setTypeface(Tema.fNumero);
        l.addView(v, new LinearLayout.LayoutParams(0, -2, 1));
        TextView m = h.texto("/ " + num(meta), 16, Tema.texto2);
        m.setTypeface(Tema.fNumeroM);
        m.setPadding(0, 0, 0, 7 * d);
        l.addView(m);
        k.addView(l);
        boolean bateu = dia.passos >= meta;
        LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-1, 8 * d);
        bp.topMargin = 6 * d;
        k.addView(h.barraProgresso(bateu ? Tela.BOM : Tema.ESFORCO, dia.passos / (double) Math.max(1, meta)), bp);
        String ultimo = ultimoRegistro(dia);
        TextView s = h.texto(situacao(dia.passos, meta) + (dia.ehHoje && ultimo != null ? " · " + I18n.t("Atualizado às ") + ultimo : ""), 13, bateu ? Tela.BOM : Tema.texto3);
        s.setPadding(0, 8 * d, 0, 0);
        k.addView(s);
        k.setOnClickListener(x -> { if (h.telaAberta == null) abrir(); });
        return k;
    }

    // ---- a tela ----

    void abrir() {
        Tela t = new Tela(h, I18n.t("Passos"));
        t.aoFechar = h::mostrarHoje;      // a meta pode ter mudado
        corpo = new LinearLayout(h);
        corpo.setOrientation(LinearLayout.VERTICAL);
        t.c.addView(corpo);
        preencher();
    }

    void preencher() {
        corpo.removeAllViews();
        TreeMap<LocalDate, JSONObject> hist = h.historico;
        int meta = meta(h, hist);
        boolean bateu = dia.passos >= meta;

        // o número do dia
        LinearLayout k = h.cartao();
        k.setGravity(Gravity.CENTER_HORIZONTAL);
        k.addView(Tela.nomeForte(h, dia.ehHoje ? "Hoje" : h.nomeDia(dia.alvo)));
        TextView v = h.texto(num(dia.passos), 58, Tema.texto);
        v.setTypeface(Tema.fNumero);
        k.addView(v);
        LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-1, 10 * d);
        bp.topMargin = 8 * d;
        k.addView(h.barraProgresso(bateu ? Tela.BOM : Tema.ESFORCO, dia.passos / (double) Math.max(1, meta)), bp);
        TextView s = h.texto(situacao(dia.passos, meta), 15, bateu ? Tela.BOM : Tema.texto2);
        s.setPadding(0, 10 * d, 0, 0);
        k.addView(s);
        String ultimo = ultimoRegistro(dia);
        if (dia.ehHoje && ultimo != null) {
            TextView u = h.texto(I18n.t("Atualizado às ") + ultimo, 12, Tema.texto3);
            u.setPadding(0, 2 * d, 0, 0);
            k.addView(u);
        }
        corpo.addView(k, h.margem(14));

        // a meta
        LinearLayout mk = h.cartao();
        mk.setPadding(16 * d, 4 * d, 14 * d, 4 * d);
        View linhaMeta = Tela.indicador(h, metaEscolhida(h) ? "Meta de passos" : "Meta automática", num(meta) + "  ›", 0, true);
        linhaMeta.setOnClickListener(x -> {
            Regua r = new Regua(h, 2000, 25000, 100, meta, Passos::num);
            Regua.dialogo(h, I18n.t("Meta de passos"), null, new Regua[]{r},
                () -> { prefs(h).edit().putInt("meta", r.valor).apply(); preencher(); },
                I18n.t("Automática"), () -> { prefs(h).edit().remove("meta").apply(); preencher(); });
        });
        mk.addView(linhaMeta);
        corpo.addView(mk, h.margem(10));

        // hora a hora
        LinearLayout hk = h.cartao();
        hk.addView(h.tituloCartao(I18n.t("Por hora")));
        double[] horas = porHora(dia);
        int agora = dia.ehHoje ? java.time.LocalTime.now(Dia.FUSO).getHour() : -1;
        double maior = 1;
        int melhor = -1;
        String[] rot = new String[24];
        for (int i = 0; i < 24; i++) {
            rot[i] = String.format(java.util.Locale.ROOT, "%02dh", i);
            if (horas[i] > maior) { maior = horas[i]; melhor = i; }
            if (agora >= 0 && i > agora) horas[i] = Double.NaN;      // horas que ainda não chegaram
        }
        Barras b = new Barras(h, Tema.ESFORCO);
        b.destaque = agora;
        b.definir(horas, rot, maior);
        hk.addView(b, new LinearLayout.LayoutParams(-1, 150 * d));
        if (melhor >= 0) {
            TextView mh = h.texto(I18n.t("Hora mais ativa: ") + rot[melhor] + " · " + num(Math.round(maior)) + I18n.t(" passos"), 13, Tema.texto2);
            mh.setPadding(0, 6 * d, 0, 0);
            hk.addView(mh);
        }
        corpo.addView(hk, h.margem(10));

        // comparação
        long media = media7(hist);
        long recorde = 0;
        int batidos = 0, comDado = 0;
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        if (hist != null) for (LocalDate x = hoje.minusDays(29); !x.isAfter(hoje); x = x.plusDays(1)) {
            JSONObject o = hist.get(x);
            long p = x.equals(hoje) && dia.ehHoje ? dia.passos : o == null ? 0 : o.optLong("passos");
            if (p > recorde) recorde = p;
            if (!x.isBefore(hoje.minusDays(6)) && p > 0) { comDado++; if (p >= meta) batidos++; }
        }
        LinearLayout c = h.cartao();
        c.setPadding(16 * d, 4 * d, 14 * d, 4 * d);
        c.addView(Tela.indicador(h, "Média de 7 dias", media == 0 ? "—" : num(media), 0, true));
        c.addView(h.separador());
        c.addView(Tela.indicador(h, "Melhor dia em 30 dias", recorde == 0 ? "—" : num(recorde), 0, true));
        c.addView(h.separador());
        c.addView(Tela.indicador(h, "Meta batida em 7 dias", batidos + " / " + comDado, 0, true));
        corpo.addView(c, h.margem(10));

        // últimos 30 dias
        LinearLayout dk = h.cartao();
        dk.addView(h.tituloCartao(I18n.t("Últimos 30 dias")));
        double[] dias = new double[30];
        String[] rd = new String[30];
        double max = meta;
        for (int i = 0; i < 30; i++) {
            LocalDate x = hoje.minusDays(29 - i);
            JSONObject o = hist == null ? null : hist.get(x);
            long p = x.equals(hoje) && dia.ehHoje ? dia.passos : o == null ? 0 : o.optLong("passos");
            dias[i] = p > 0 ? p : Double.NaN;
            rd[i] = x.format(DateTimeFormatter.ofPattern(I18n.ingles ? "M/d" : "d/M"));
            if (p > max) max = p;
        }
        Barras bd = new Barras(h, Tema.ESFORCO);
        bd.linha = meta;
        bd.corValor = x -> x >= meta ? Tela.BOM : Tema.ESFORCO;
        bd.definir(dias, rd, max);
        dk.addView(bd, new LinearLayout.LayoutParams(-1, 150 * d));
        TextView nota = h.texto(I18n.t("A linha marca a sua meta de hoje. Barras verdes bateram essa meta."), 12, Tema.texto3);
        nota.setPadding(0, 6 * d, 0, 0);
        dk.addView(nota);
        corpo.addView(dk, h.margem(10));

        TextView fonte = h.texto(I18n.t("Os passos vêm do Fitbit pelo app Health e podem chegar com alguns minutos de atraso."), 12, Tema.texto3);
        fonte.setLineSpacing(0, 1.2f);
        fonte.setPadding(4 * d, 12 * d, 4 * d, 0);
        corpo.addView(fonte);
    }
}

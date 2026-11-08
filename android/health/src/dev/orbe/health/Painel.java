package dev.orbe.health;

import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONObject;

import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import java.util.TreeMap;

// Meu painel: cartões na tela inicial com os números que a pessoa escolhe, cada um comparado
// com a sua própria média dos últimos 30 dias. Tocar abre o gráfico; "Editar" escolhe e reordena.
class Painel {
    static final String PADRAO = "hrv;rep;dorm;divida";
    static final int MIN_DIAS = 3, TOL_PCT = 3;
    // {id, nome, melhor: 1 mais é melhor, -1 menos é melhor, 0 neutro}
    static final Object[][] CATALOGO = {
        {"hrv", "VFC", 1},
        {"rep", "FC em repouso", -1},
        {"dorm", "Horas de sono", 1},
        {"divida", "Dívida de sono", -1},
        {"passos", "Passos", 1},
        {"kcal", "Calorias gastas", 0},
        {"carga", "Carga de treino", 0},
        {"est", "Estresse", -1},
        {"resp", "Respiração", -1},
        {"pele", "Temperatura da pele", 0},
        {"peso", "Peso", 0},
    };

    final Health h;
    final Dia dia;
    final int d;
    final TreeMap<LocalDate, JSONObject> hist;

    Painel(Health h, Dia dia) {
        this.h = h;
        this.dia = dia;
        d = h.d;
        hist = h.historico == null ? new TreeMap<>() : h.historico;
    }

    static android.content.SharedPreferences prefs(Context c) { return c.getSharedPreferences("painel", Context.MODE_PRIVATE); }

    static List<String> ativos(Context c) {
        String s = prefs(c).getString("itens", PADRAO);
        return s.isEmpty() ? new ArrayList<>() : new ArrayList<>(Arrays.asList(s.split(";")));
    }

    static void salvar(Context c, List<String> l) { prefs(c).edit().putString("itens", String.join(";", l)).apply(); }

    static Object[] item(String id) {
        for (Object[] x : CATALOGO) if (x[0].equals(id)) return x;
        return null;
    }

    // Soma ao longo do dia: comparar o dia de hoje pela metade com um dia inteiro engana
    static boolean acumula(String id) { return id.equals("passos") || id.equals("kcal") || id.equals("carga"); }

    // ---- os números ----

    // O valor do histórico de um dia, na unidade mostrada (NaN = sem dado)
    double doHistorico(String id, JSONObject o) {
        if (o == null || !o.has(id)) return Double.NaN;
        double v = o.optDouble(id);
        switch (id) {
            case "est": return v < 0 ? Double.NaN : v * 3 / 100;
            case "dorm": case "passos": case "kcal": case "carga": return v > 0 ? v : Double.NaN;
            default: return v;
        }
    }

    double divida(LocalDate fim) {
        long meta = Ajustes.sonoMetaMin(h);
        double soma = 0;
        for (LocalDate x = fim.minusDays(6); !x.isAfter(fim); x = x.plusDays(1)) {
            double m = x.equals(dia.alvo) && dia.temSono ? dia.minDormindo : doHistorico("dorm", hist.get(x));
            if (!Double.isNaN(m)) soma += Math.max(0, meta - m);
        }
        return soma;
    }

    double valor(String id) {
        switch (id) {
            case "hrv": return dia.hrv.hoje;
            case "rep": return dia.repouso.hoje;
            case "resp": return dia.respiracao.hoje;
            case "pele": return dia.pele.hoje;
            case "dorm": return dia.temSono ? dia.minDormindo : Double.NaN;
            case "divida": return divida(dia.alvo);
            case "passos": return dia.passos > 0 ? dia.passos : Double.NaN;
            case "kcal": return dia.kcalGasto;
            case "carga": return dia.carga > 0 ? dia.carga : Double.NaN;
            case "est": return dia.estresse < 0 ? Double.NaN : dia.estresse * 3 / 100.0;
            case "peso": return dia.peso;
            default: return Double.NaN;
        }
    }

    // Mediana dos 30 dias antes do dia mostrado (NaN se houver poucos dias)
    double base(String id) {
        List<Double> l = new ArrayList<>();
        for (LocalDate x = dia.alvo.minusDays(30); x.isBefore(dia.alvo); x = x.plusDays(1)) {
            double v = id.equals("divida") ? Double.NaN : doHistorico(id, hist.get(x));
            if (!Double.isNaN(v)) l.add(v);
        }
        return l.size() < MIN_DIAS ? Double.NaN : Dia.mediana(l);
    }

    static String formatar(String id, double v) {
        if (Double.isNaN(v)) return "—";
        switch (id) {
            case "hrv": return Math.round(v) + " ms";
            case "rep": return Math.round(v) + " bpm";
            case "resp": return String.format(I18n.local, "%.1f rpm", v);
            case "pele": return String.format(I18n.local, "%+.1f °C", v);
            case "dorm": case "divida": return Health.horas(Math.round(v));
            case "passos": return Passos.num(Math.round(v));
            case "kcal": return Passos.num(Math.round(v)) + " kcal";
            case "carga": return Math.round(v) + " pts";
            case "est": return Tela.dec(v);
            case "peso": return String.format(I18n.local, "%.1f kg", v);
            default: return String.valueOf(v);
        }
    }

    // ---- na tela inicial ----

    void montar(LinearLayout c) {
        LinearLayout cab = new LinearLayout(h);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        cab.setPadding(4 * d, 0, 0, 0);
        TextView t = h.texto(I18n.t("Meu painel"), 18, Tema.texto);
        t.setTypeface(Tema.fSemi);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView ed = h.texto(I18n.t("Editar"), 13, Tema.texto2);
        ed.setTypeface(Tema.fMedio);
        ed.setPadding(14 * d, 7 * d, 14 * d, 7 * d);
        ed.setBackground(h.fundoCor(Tema.trilho, 14));
        ed.setOnClickListener(v -> { if (h.telaAberta == null) editar(); });
        cab.addView(ed);
        c.addView(cab, h.margem(22));

        List<String> l = ativos(h);
        l.removeIf(id -> item(id) == null);
        if (l.isEmpty()) {
            TextView v = h.texto(I18n.t("Toque em Editar para escolher os números que quer acompanhar aqui."), 13, Tema.texto3);
            v.setPadding(4 * d, 8 * d, 4 * d, 0);
            c.addView(v);
            return;
        }
        for (int i = 0; i < l.size(); i += 2) {
            LinearLayout fila = new LinearLayout(h);
            fila.addView(cartao(l.get(i)), new LinearLayout.LayoutParams(0, -1, 1));
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -1, 1);
            p.leftMargin = 10 * d;
            if (i + 1 < l.size()) fila.addView(cartao(l.get(i + 1)), p);
            else fila.addView(new View(h), p);
            c.addView(fila, h.margem(i == 0 ? 10 : 10));
        }
    }

    View cartao(String id) {
        Object[] x = item(id);
        LinearLayout k = h.cartao();
        k.setPadding(12 * d, 12 * d, 12 * d, 12 * d);
        k.addView(Tela.nomeForte(h, (String) x[1]));
        double v = valor(id), b = base(id);
        TextView n = h.texto(formatar(id, v), 24, Tema.texto);
        n.setTypeface(Tema.fNumeroM);
        n.setSingleLine(true);
        n.setPadding(0, 6 * d, 0, 0);
        k.addView(n);
        String sub;
        int cor = Tema.texto3;
        if (id.equals("divida")) sub = I18n.t("últimos 7 dias");
        else if (Double.isNaN(b)) sub = I18n.t("sem média ainda");
        else if (acumula(id) && dia.ehHoje) sub = I18n.t("média ") + formatar(id, b);
        else if (Double.isNaN(v)) sub = I18n.t("média ") + formatar(id, b);
        else if (id.equals("pele") || id.equals("peso")) sub = I18n.t("média ") + formatar(id, b);
        else {
            long pct = b == 0 ? 0 : Math.round((v - b) / Math.abs(b) * 100);
            int melhor = (Integer) x[2];
            if (Math.abs(pct) < TOL_PCT) sub = I18n.t("na sua média");
            else {
                sub = (pct > 0 ? "▲ " : "▼ ") + Math.abs(pct) + I18n.t("% da média");
                if (melhor != 0) cor = (pct > 0) == (melhor > 0) ? Tela.BOM : Tela.RUIM;
            }
        }
        TextView s = h.texto(sub, 12, cor);
        s.setPadding(0, 2 * d, 0, 0);
        k.addView(s);
        k.setOnClickListener(a -> { if (h.telaAberta == null) detalhe(id); });
        return k;
    }

    // ---- o gráfico de um número ----

    void detalhe(String id) {
        Object[] x = item(id);
        Tela t = new Tela(h, I18n.t((String) x[1]));
        LinearLayout k = h.cartao();
        k.setGravity(Gravity.CENTER_HORIZONTAL);
        k.addView(Tela.nomeForte(h, dia.ehHoje ? "Hoje" : h.nomeDia(dia.alvo)));
        TextView v = h.texto(formatar(id, valor(id)), 48, Tema.texto);
        v.setTypeface(Tema.fNumero);
        k.addView(v);
        t.c.addView(k, h.margem(14));

        // 30 dias até o dia mostrado; dívida: o sono que faltou em cada dia
        double[] s = new double[30];
        String[] rot = new String[30];
        long meta = Ajustes.sonoMetaMin(h);
        List<Double> tem = new ArrayList<>();
        for (int i = 0; i < 30; i++) {
            LocalDate q = dia.alvo.minusDays(29 - i);
            double a;
            if (q.equals(dia.alvo)) a = id.equals("divida") ? (dia.temSono ? Math.max(0, meta - dia.minDormindo) : Double.NaN) : valor(id);
            else if (id.equals("divida")) { double m = doHistorico("dorm", hist.get(q)); a = Double.isNaN(m) ? Double.NaN : Math.max(0, meta - m); }
            else a = doHistorico(id, hist.get(q));
            s[i] = a;
            rot[i] = q.format(DateTimeFormatter.ofPattern(I18n.ingles ? "M/d" : "d/M"));
            if (!Double.isNaN(a)) tem.add(a);
        }
        LinearLayout gk = h.cartao();
        gk.addView(h.tituloCartao(I18n.t(id.equals("divida") ? "Sono que faltou por dia" : "Últimos 30 dias")));
        if (tem.isEmpty()) {
            gk.addView(h.texto(I18n.t("Ainda não há dados deste número."), 14, Tema.texto3), h.margem(8));
            t.c.addView(gk, h.margem(10));
            return;
        }
        // temperatura pode ser negativa: as barras mostram a distância até o menor valor
        double menor = java.util.Collections.min(tem), maior = java.util.Collections.max(tem), des = menor < 0 ? menor : 0;
        double[] barras = new double[30];
        for (int i = 0; i < 30; i++) barras[i] = s[i] - des;
        Barras b = new Barras(h, Tema.ESFORCO);
        double med = Dia.mediana(new ArrayList<>(tem));
        b.linha = med - des;
        b.definir(barras, rot, Math.max(1e-6, maior - des));
        gk.addView(b, new LinearLayout.LayoutParams(-1, 160 * d));
        TextView nota = h.texto(I18n.t("A linha marca a mediana destes dias."), 12, Tema.texto3);
        nota.setPadding(0, 6 * d, 0, 0);
        gk.addView(nota);
        t.c.addView(gk, h.margem(10));

        String idv = id.equals("divida") ? "dorm" : id;
        LinearLayout e = h.cartao();
        e.setPadding(16 * d, 4 * d, 14 * d, 4 * d);
        e.addView(Tela.indicador(h, "Mediana", formatar(idv, med), 0, true));
        e.addView(h.separador());
        e.addView(Tela.indicador(h, "Menor", formatar(idv, menor), 0, true));
        e.addView(h.separador());
        e.addView(Tela.indicador(h, "Maior", formatar(idv, maior), 0, true));
        e.addView(h.separador());
        e.addView(Tela.indicador(h, "Dias com dado", String.valueOf(tem.size()), 0, true));
        t.c.addView(e, h.margem(10));
    }

    // ---- escolher e reordenar ----

    void editar() {
        Tela t = new Tela(h, I18n.t("Editar painel"));
        t.aoFechar = h::mostrarHoje;
        LinearLayout lista = new LinearLayout(h);
        lista.setOrientation(LinearLayout.VERTICAL);
        t.c.addView(lista);
        preencherEdicao(lista);
    }

    void preencherEdicao(LinearLayout c) {
        c.removeAllViews();
        List<String> l = ativos(h);
        l.removeIf(id -> item(id) == null);
        TextView sub = h.texto(I18n.t("Toque em um número para ligar ou desligar. As setas mudam a ordem."), 13, Tema.texto2);
        sub.setPadding(2 * d, 12 * d, 2 * d, 0);
        c.addView(sub);
        LinearLayout k = h.cartao();
        k.setPadding(14 * d, 2 * d, 8 * d, 2 * d);
        List<String> ordem = new ArrayList<>(l);
        for (Object[] x : CATALOGO) if (!ordem.contains(x[0])) ordem.add((String) x[0]);
        for (String id : ordem) {
            if (k.getChildCount() > 0) k.addView(h.separador());
            boolean ligado = l.contains(id);
            int pos = l.indexOf(id);
            LinearLayout fila = new LinearLayout(h);
            fila.setGravity(Gravity.CENTER_VERTICAL);
            fila.setMinimumHeight(52 * d);
            TextView marca = h.texto(ligado ? "✓" : "", 16, Tela.BOM);
            marca.setGravity(Gravity.CENTER);
            fila.addView(marca, new LinearLayout.LayoutParams(24 * d, -2));
            TextView nome = h.texto(I18n.t((String) item(id)[1]), 15, ligado ? Tema.texto : Tema.texto3);
            fila.addView(nome, new LinearLayout.LayoutParams(0, -2, 1));
            if (ligado) {
                fila.addView(seta("▲", pos > 0, () -> { java.util.Collections.swap(l, pos, pos - 1); salvar(h, l); preencherEdicao(c); }), new LinearLayout.LayoutParams(44 * d, 44 * d));
                fila.addView(seta("▼", pos < l.size() - 1, () -> { java.util.Collections.swap(l, pos, pos + 1); salvar(h, l); preencherEdicao(c); }), new LinearLayout.LayoutParams(44 * d, 44 * d));
            }
            fila.setOnClickListener(v -> {
                if (ligado) l.remove(id); else l.add(id);
                salvar(h, l);
                preencherEdicao(c);
            });
            k.addView(fila);
        }
        c.addView(k, h.margem(12));
    }

    TextView seta(String s, boolean ativa, Runnable ao) {
        TextView t = h.texto(s, 13, ativa ? Tema.texto2 : Tema.trilho);
        t.setGravity(Gravity.CENTER);
        if (ativa) t.setOnClickListener(v -> ao.run());
        return t;
    }
}

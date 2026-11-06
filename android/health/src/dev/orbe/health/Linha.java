package dev.orbe.health;

import android.content.Context;
import android.content.SharedPreferences;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.TreeMap;

// Diário no estilo da linha do tempo do Bevel: anéis fixáveis no topo
// (nutrientes e notas, mostrando quanto falta ou quanto já foi) e o dia hora a
// hora, com sono, treinos e refeições. Cada hora tem um + para registrar ali;
// refeições podem ser selecionadas para copiar (agora / amanhã), mudar o
// horário ou apagar; dias futuros servem para planejar refeições.
class Linha {
    // {id, nome, cor}
    static final Object[][] ANEIS = {
        {"nutricao", I18n.t("Nutrição"), Tema.ENERGIA},
        {"kcal", I18n.t("Calorias"), 0xFF9B8CFF},
        {"proteina_g", I18n.t("Proteína"), 0xFFE5739B},
        {"carbo_g", I18n.t("Carbo"), Tema.AZUL},
        {"gordura_g", I18n.t("Gordura"), Tema.ESFORCO},
        {"fibra_g", I18n.t("Fibras"), 0xFF8BC34A},
        {"acucar_g", I18n.t("Açúcar"), 0xFFE57BC8},
        {"sodio_mg", I18n.t("Sódio"), Tema.VERMELHO},
        {"esforco", I18n.t("Esforço"), Tema.ESFORCO},
        {"recuperacao", I18n.t("Recuperação"), Tema.RECUPERACAO},
        {"sono", I18n.t("Sono"), Tema.SONO},
    };
    static final String PADRAO = "nutricao;kcal;proteina_g;carbo_g;gordura_g;esforco;recuperacao;sono";

    final Health h;
    final int d;
    LocalDate dia = LocalDate.now(Dia.FUSO);
    final Set<Integer> selecionadas = new HashSet<>();
    Runnable refazer;

    Linha(Health h) { this.h = h; d = h.d; }

    static SharedPreferences prefs(Context c) { return c.getSharedPreferences("diario", Context.MODE_PRIVATE); }

    static List<String> fixados(Context c) {
        List<String> l = new ArrayList<>();
        for (String s : prefs(c).getString("aneis", PADRAO).split(";")) if (indice(s) >= 0) l.add(s);
        return l;
    }

    static int indice(String id) {
        for (int i = 0; i < ANEIS.length; i++) if (ANEIS[i][0].equals(id)) return i;
        return -1;
    }

    static boolean mostrarRestante(Context c) { return prefs(c).getBoolean("restante", true); }

    // ================= anéis =================

    View aneis() {
        HorizontalScrollView hs = new HorizontalScrollView(h);
        hs.setHorizontalScrollBarEnabled(false);
        hs.setClipToPadding(false);
        LinearLayout row = new LinearLayout(h);
        row.setPadding(2 * d, 0, 2 * d, 0);
        hs.addView(row);
        JSONArray refs = Diario.ler(h, "refeicoes.json").get(dia);
        double[] tot = Diario.totais(refs);
        double[] meta = Comida.metas(h, h.dia != null ? h.dia.peso : Double.NaN);
        boolean rest = mostrarRestante(h);
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        JSONObject hist = h.historico == null ? null : h.historico.get(dia);
        for (String id : fixados(h)) {
            Object[] a = ANEIS[indice(id)];
            int cor = (Integer) a[2];
            float pct = -1;
            String sub, suf = "%";
            int k = -1;
            for (int i = 0; i < Comida.CHAVES.length; i++) if (Comida.CHAVES[i].equals(id)) k = i;
            if (k >= 0) {
                double fr = tot[k] / Math.max(1, meta[k]);
                boolean limite = k >= 5;
                if (limite && fr > 1) cor = Tema.VERMELHO;
                pct = (float) (rest ? Math.max(0, 100 - 100 * fr) : 100 * fr);
                double falta = Math.max(0, meta[k] - tot[k]);
                String u = Comida.UNIDADES[k].trim().isEmpty() ? I18n.t(" kcal") : Comida.UNIDADES[k];
                sub = rest ? (limite ? I18n.t("pode ") : I18n.t("faltam ")) + Math.round(falta) + u : Math.round(tot[k]) + u;
            } else if (id.equals("nutricao")) {
                int n = Comida.nota(tot, meta, Diario.kcalUltra(refs));
                pct = n;
                suf = "";
                sub = n < 0 ? I18n.t("sem refeições") : n >= 80 ? I18n.t("ótima") : n >= 60 ? "boa" : n >= 40 ? "regular" : "fraca";
            } else {
                int v = -1;
                if (dia.equals(hoje) && h.dia != null) v = id.equals("esforco") ? h.dia.esforco : id.equals("recuperacao") ? h.dia.recuperacao : h.dia.sono;
                else if (hist != null) v = hist.optInt(id.equals("esforco") ? "esf" : id.equals("recuperacao") ? "rec" : "sono", -1);
                pct = v;
                sub = v < 0 ? I18n.t("sem dados") : id.equals("sono") && dia.equals(hoje) && h.dia != null && h.dia.temSono ? Health.horas(h.dia.minDormindo) : "";
            }
            LinearLayout.LayoutParams ip = new LinearLayout.LayoutParams(104 * d, -2);
            ip.rightMargin = 8 * d;
            row.addView(itemAnel(cor, pct, suf, (String) a[1], sub), ip);
        }
        // + no fim: editar os anéis fixados
        LinearLayout mais = new LinearLayout(h);
        mais.setOrientation(LinearLayout.VERTICAL);
        mais.setGravity(Gravity.CENTER_HORIZONTAL);
        TextView b = h.texto("+", 24, Tema.texto2);
        b.setGravity(Gravity.CENTER);
        android.graphics.drawable.GradientDrawable g = h.fundoCor(0, 31);
        g.setStroke(Math.max(1, d), Tema.trilho);
        b.setBackground(g);
        mais.addView(b, new LinearLayout.LayoutParams(62 * d, 62 * d));
        TextView l = h.texto(I18n.t("Editar"), 12, Tema.texto3);
        l.setPadding(0, 6 * d, 0, 0);
        mais.addView(l);
        mais.setOnClickListener(v -> editarAneis());
        row.addView(mais, new LinearLayout.LayoutParams(84 * d, -2));
        return hs;
    }

    // Bloco de número: valor, nome em maiúsculas, detalhe e uma barra fina de progresso
    View itemAnel(int cor, float pct, String suf, String nome, String sub) {
        boolean esf = nome.equals(I18n.t("Esforço"));
        LinearLayout it = h.cartao();
        it.setPadding(10 * d, 10 * d, 8 * d, 10 * d);
        TextView v = h.texto(pct < 0 ? "—" : esf ? Dia.e21(Math.round(pct)) : Math.round(pct) + suf, 22, Tema.texto);
        v.setTypeface(Tema.fNumero);
        it.addView(v);
        TextView n = h.texto(nome.toUpperCase(I18n.local), 10, Tema.texto2);
        n.setTypeface(Tema.fSemi);
        n.setLetterSpacing(0.05f);
        n.setSingleLine(true);
        n.setEllipsize(android.text.TextUtils.TruncateAt.END);
        it.addView(n);
        TextView x = h.texto(sub == null ? "" : sub, 10, Tema.texto3);
        x.setSingleLine(true);
        x.setEllipsize(android.text.TextUtils.TruncateAt.END);
        it.addView(x);
        FrameLayout tr = new FrameLayout(h);
        tr.setBackground(h.fundoCor(Tema.trilho, 2));
        View b = new View(h);
        b.setBackground(h.fundoCor(cor, 2));
        tr.addView(b, new FrameLayout.LayoutParams(0, -1));
        float fr = pct < 0 ? 0 : Math.min(1, pct / 100f);
        tr.post(() -> { b.getLayoutParams().width = Math.round(tr.getWidth() * fr); b.requestLayout(); });
        LinearLayout.LayoutParams tp = new LinearLayout.LayoutParams(-1, 3 * d);
        tp.topMargin = 8 * d;
        it.addView(tr, tp);
        return it;
    }

    void editarAneis() {
        List<String> atuais = fixados(h);
        String[] nomes = new String[ANEIS.length];
        boolean[] marc = new boolean[ANEIS.length];
        for (int i = 0; i < ANEIS.length; i++) { nomes[i] = (String) ANEIS[i][1]; marc[i] = atuais.contains((String) ANEIS[i][0]); }
        boolean rest = mostrarRestante(h);
        new android.app.AlertDialog.Builder(h).setTitle(I18n.t("Anéis fixados"))
            .setMultiChoiceItems(nomes, marc, (dl, i, s) -> marc[i] = s)
            .setPositiveButton(I18n.t("Salvar"), (x, y) -> {
                List<String> l = new ArrayList<>();
                for (String a : atuais) if (marc[indice(a)]) l.add(a);
                for (int i = 0; i < ANEIS.length; i++) if (marc[i] && !l.contains((String) ANEIS[i][0])) l.add((String) ANEIS[i][0]);
                prefs(h).edit().putString("aneis", String.join(";", l)).apply();
                refazer.run();
            })
            .setNeutralButton(rest ? I18n.t("Mostrar consumido") : I18n.t("Mostrar o que falta"), (x, y) -> {
                prefs(h).edit().putBoolean("restante", !rest).apply();
                refazer.run();
            })
            .setNegativeButton(I18n.t("Cancelar"), null).show();
    }

    // ================= linha do tempo =================

    View cartao() {
        LinearLayout k = h.cartao();
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        // navegação de dias (até 7 dias à frente, para planejar)
        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        TextView ant = seta("‹"), prox = seta("›");
        ant.setOnClickListener(v -> { if (dia.isAfter(hoje.minusDays(60))) { dia = dia.minusDays(1); selecionadas.clear(); refazer.run(); } });
        prox.setOnClickListener(v -> { if (dia.isBefore(hoje.plusDays(7))) { dia = dia.plusDays(1); selecionadas.clear(); refazer.run(); } });
        ant.setContentDescription(I18n.t("Dia anterior"));
        prox.setContentDescription(I18n.t("Próximo dia"));
        topo.addView(ant, new LinearLayout.LayoutParams(36 * d, 36 * d));
        String[] dn = {I18n.t("segunda"), I18n.t("terça"), I18n.t("quarta"), I18n.t("quinta"), I18n.t("sexta"), I18n.t("sábado"), I18n.t("domingo")};
        TextView t = h.texto(dia.equals(hoje) ? I18n.t("Hoje") : dia.equals(hoje.minusDays(1)) ? I18n.t("Ontem") : dia.equals(hoje.plusDays(1)) ? I18n.t("Amanhã")
            : Fitness.cap(dn[dia.getDayOfWeek().getValue() - 1]) + ", " + dia.getDayOfMonth() + "/" + dia.getMonthValue(), 17, Tema.texto);
        t.setTypeface(Tema.fSemi);
        t.setGravity(Gravity.CENTER);
        topo.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        topo.addView(prox, new LinearLayout.LayoutParams(36 * d, 36 * d));
        k.addView(topo);
        if (dia.isAfter(hoje)) {
            TextView pl = h.texto(I18n.t("Planejando: o que você registrar aqui fica como planejado e não conta nos totais até você marcar que comeu."), 12, Tema.texto3);
            pl.setGravity(Gravity.CENTER);
            pl.setPadding(8 * d, 2 * d, 8 * d, 0);
            k.addView(pl);
        }

        JSONArray refs = Diario.ler(h, "refeicoes.json").get(dia);
        if (refs == null) refs = new JSONArray();
        final int nRefs = refs.length();
        selecionadas.removeIf(i -> i >= nRefs);
        if (!selecionadas.isEmpty()) k.addView(barraSelecao(refs), h.margem(10));

        // eventos: {minuto do dia (-1 = noite anterior), View}
        TreeMap<Integer, List<View>> porHora = new TreeMap<>();
        Dia dd = h.dia != null && h.dia.alvo.equals(dia) ? h.dia : (h.fonte != null && !dia.isAfter(hoje)) ? new Dia(h, h.fonte, dia).calcular() : null;
        if (dd != null) {
            if (dd.temSono) {
                LocalDate dDeitou = Dia.dia(dd.deitou);
                int hd = dDeitou.equals(dia) ? hora(dd.deitou) : -1;
                adicionar(porHora, hd, evento(Tema.SONO, I18n.t("Deitou · ") + Dia.hora(dd.deitou), I18n.t("noite de ") + Health.horas(dd.minDormindo) + I18n.t(" dormindo · nota ") + dd.sono + "%", false));
                adicionar(porHora, hora(dd.levantou), evento(Tema.SONO, I18n.t("Acordou · ") + Dia.hora(dd.levantou), I18n.t("recuperação ") + (dd.recuperacao < 0 ? "—" : dd.recuperacao + "%"), false));
            }
            for (Dia.Treino tr : dd.treinos) {
                int p = Diario.percebido(h, tr.id);
                View ev = evento(tr.forca ? Tema.AZUL : Tema.ESFORCO, tr.nome + " · " + Health.horas(tr.minutos),
                    tr.hora + I18n.t(" · esforço ") + Dia.e21(tr.esforco) + (tr.fcMedia > 0 ? I18n.t(" · média ") + tr.fcMedia + I18n.t(" bpm") : "") + (p > 0 ? I18n.t(" · sentiu ") + Diario.PERCEBIDO[p - 1].toLowerCase(Locale.ROOT) : ""), false);
                final long idT = tr.id;
                ev.setOnClickListener(v -> { if (h.telaAberta == null) new Atividade(h).abrir(idT); });
                adicionar(porHora, hora(Instant.ofEpochMilli(tr.id)), ev);
            }
        }
        JSONArray doPlano = Plano.doDia(h, dia);
        for (int i = 0; i < doPlano.length(); i++) {
            JSONObject x = doPlano.optJSONObject(i);
            View ev = evento(Tema.texto3, x.optString("nome"), "treino do plano · " + x.optInt("duracao_min") + " min", true);
            ev.setOnClickListener(v -> Plano.mostrarTreino(h, x));
            adicionar(porHora, dia.isAfter(hoje) || dia.equals(hoje) ? 7 * 60 : 6 * 60, ev);
        }
        // refeições, agrupadas por hora (com o total da hora quando há mais de uma)
        TreeMap<Integer, List<Integer>> refeicoesHora = new TreeMap<>();
        for (int i = 0; i < refs.length(); i++) {
            JSONObject r = refs.optJSONObject(i);
            if (r == null) continue;
            int m = minuto(r.optString("hora", "12:00"));
            refeicoesHora.computeIfAbsent(m / 60, x -> new ArrayList<>()).add(i);
        }
        final JSONArray fr = refs;
        for (java.util.Map.Entry<Integer, List<Integer>> e : refeicoesHora.entrySet()) {
            List<Integer> idx = e.getValue();
            idx.sort((a, b) -> Integer.compare(minuto(fr.optJSONObject(a).optString("hora")), minuto(fr.optJSONObject(b).optString("hora"))));
            int hr = e.getKey() * 60 + 59;     // depois dos outros eventos da hora
            if (idx.size() > 1) {
                double[] t2 = new double[4];
                for (int i : idx) for (int q = 0; q < 4; q++) t2[q] += fr.optJSONObject(i).optDouble(Comida.CHAVES[q], 0);
                TextView tot = h.texto(String.format(Locale.ROOT, "%.0f kcal · P %.0f · C %.0f · G %.0f", t2[0], t2[1], t2[2], t2[3]), 11, Tema.texto3);
                tot.setGravity(Gravity.END);
                tot.setPadding(0, 2 * d, 0, 2 * d);
                adicionar(porHora, hr, tot);
            }
            for (int i : idx) adicionar(porHora, hr, linhaRefeicao(fr, i));
        }

        // horas: das 6h (ou antes, se houver evento) até as 23h
        int primeira = 0;
        int agora = dia.equals(hoje) ? LocalTime.now(Dia.FUSO).getHour() : -2;
        if (porHora.containsKey(-1)) {
            k.addView(rotuloHora(I18n.t("Noite anterior"), -1, false), h.margem(10));
            for (View v : porHora.get(-1)) k.addView(v, h.margem(6));
        }
        for (int hh = primeira; hh <= 23; hh++) {
            // madrugada: só as horas que têm algo
            if (hh < 6 && porHora.subMap(hh * 60, true, hh * 60 + 59, true).isEmpty()) continue;
            k.addView(rotuloHora(String.format(Locale.ROOT, "%02d:00", hh), hh, hh == agora), h.margem(hh == primeira ? 10 : 2));
            for (java.util.Map.Entry<Integer, List<View>> e : porHora.subMap(hh * 60, true, hh * 60 + 59, true).entrySet())
                for (View v : e.getValue()) k.addView(v, h.margem(6));
        }

        // hábitos e humor (não têm horário)
        // o que foi marcado no diário, em lista
        JSONArray marc = Diario.ler(h, "diario.json").get(dia);
        List<String> feitos = new ArrayList<>();
        for (String[] x : Diario.todos(h)) if (Diario.marcado(marc, x[0])) feitos.add(x[2]);
        int hu = Diario.humor(marc);
        if (hu > 0 || !feitos.isEmpty()) {
            k.addView(h.separador(), h.margem(10));
            TextView tit = Tela.nomeForte(h, "No diário");
            tit.setPadding(0, 12 * d, 0, 4 * d);
            k.addView(tit);
            if (hu > 0) k.addView(Tela.indicador(h, "Humor", Diario.HUMORES[hu - 1], 0, true));
            for (String nome : feitos) {
                k.addView(h.separador());
                LinearLayout l = new LinearLayout(h);
                l.setGravity(Gravity.CENTER_VERTICAL);
                l.setPadding(0, 10 * d, 0, 10 * d);
                TextView ok = h.texto("✓", 14, Tela.BOM);
                l.addView(ok, new LinearLayout.LayoutParams(24 * d, -2));
                l.addView(h.texto(nome, 15, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
                k.addView(l);
            }
        }
        TextView dica = h.texto(I18n.t("Toque no + de uma hora para registrar ali · toque numa refeição para ver a tabela · segure para selecionar várias"), 11, Tema.texto3);
        dica.setPadding(0, 12 * d, 0, 0);
        k.addView(dica);
        return k;
    }

    static int Diario_len(JSONArray a) { return a == null ? 0 : a.length(); }

    static void adicionar(TreeMap<Integer, List<View>> m, int minuto, View v) {
        m.computeIfAbsent(minuto < 0 ? -1 : minuto, x -> new ArrayList<>()).add(v);
    }

    static int hora(Instant t) {
        LocalTime lt = t.atZone(Dia.FUSO).toLocalTime();
        return lt.getHour() * 60 + lt.getMinute();
    }

    static int minuto(String hhmm) {
        try { LocalTime t = LocalTime.parse(hhmm); return t.getHour() * 60 + t.getMinute(); } catch (Exception e) { return 12 * 60; }
    }

    TextView seta(String s) {
        TextView t = h.texto(s, 22, Tema.texto);
        t.setGravity(Gravity.CENTER);
        return t;
    }

    View rotuloHora(String s, int hh, boolean agora) {
        LinearLayout l = new LinearLayout(h);
        l.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = h.texto(s, 11, agora ? Tema.tinta(Tema.ESFORCO) : Tema.texto3);
        if (agora) t.setTypeface(Tema.fSemi);
        l.addView(t, new LinearLayout.LayoutParams(hh < 0 ? -2 : 44 * d, -2));
        if (hh >= 0) {
            TextView mais = h.texto("+", 15, Tema.texto3);
            mais.setGravity(Gravity.CENTER);
            mais.setContentDescription(I18n.t("Registrar às ") + s);
            mais.setOnClickListener(v -> registrarNaHora(hh));
            l.addView(mais, new LinearLayout.LayoutParams(28 * d, 28 * d));
        }
        View fio = new View(h);
        fio.setBackgroundColor(agora ? Tema.comAlfa(Tema.ESFORCO, 0x88) : Tema.linha);
        LinearLayout.LayoutParams fp = new LinearLayout.LayoutParams(0, Math.max(1, agora ? d : d / 2), 1);
        fp.leftMargin = 6 * d;
        l.addView(fio, fp);
        return l;
    }

    View evento(int cor, String titulo, String det, boolean vazado) {
        LinearLayout lin = new LinearLayout(h);
        lin.setGravity(Gravity.CENTER_VERTICAL);
        lin.setPadding(12 * d, 10 * d, 12 * d, 10 * d);
        lin.setBackground(h.fundoCor(Tema.comAlfa(cor, vazado ? 0x10 : 0x1C), 14));
        View p = new View(h);
        android.graphics.drawable.GradientDrawable g = new android.graphics.drawable.GradientDrawable();
        g.setShape(android.graphics.drawable.GradientDrawable.OVAL);
        if (vazado) g.setStroke(Math.max(1, (int) (1.5f * d)), cor); else g.setColor(cor);
        p.setBackground(g);
        lin.addView(p, new LinearLayout.LayoutParams(8 * d, 8 * d));
        LinearLayout tx = new LinearLayout(h);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(10 * d, 0, 0, 0);
        TextView n = h.texto(titulo, 14, Tema.texto);
        n.setTypeface(h.medio);
        tx.addView(n);
        tx.addView(h.texto(det, 12, Tema.texto3));
        lin.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        FrameLayout f = new FrameLayout(h);
        f.setPadding(44 * d, 0, 0, 0);
        f.addView(lin);
        return f;
    }

    View linhaRefeicao(JSONArray refs, int i) {
        JSONObject r = refs.optJSONObject(i);
        boolean plan = r.optBoolean("planejado");
        boolean sel = selecionadas.contains(i);
        LinearLayout lin = new LinearLayout(h);
        lin.setGravity(Gravity.CENTER_VERTICAL);
        lin.setPadding(10 * d, 9 * d, 12 * d, 9 * d);
        android.graphics.drawable.GradientDrawable fundo = h.fundoCor(sel ? Tema.comAlfa(Tema.AZUL, 0x26) : Tema.trilho, 14);
        if (sel) fundo.setStroke(Math.max(1, (int) (1.5f * d)), Tema.AZUL);
        lin.setBackground(fundo);
        if (!selecionadas.isEmpty()) {
            TextView ck = h.texto(sel ? "✓" : "", 13, Tema.textoBotao);
            ck.setGravity(Gravity.CENTER);
            android.graphics.drawable.GradientDrawable g = h.fundoCor(sel ? Tema.AZUL : 0, 11);
            if (!sel) g.setStroke(Math.max(1, (int) (1.5f * d)), Tema.texto3);
            ck.setBackground(g);
            LinearLayout.LayoutParams cp = new LinearLayout.LayoutParams(22 * d, 22 * d);
            cp.rightMargin = 8 * d;
            lin.addView(ck, cp);
        }
        TextView em = h.texto(emoji(r.optString("prato")), 22, Tema.texto);
        em.setGravity(Gravity.CENTER);
        lin.addView(em, new LinearLayout.LayoutParams(34 * d, 34 * d));
        LinearLayout tx = new LinearLayout(h);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(8 * d, 0, 0, 0);
        TextView n = h.texto(r.optString("prato"), 14, Tema.texto);
        n.setTypeface(h.medio);
        n.setSingleLine(true);
        n.setEllipsize(android.text.TextUtils.TruncateAt.END);
        tx.addView(n);
        tx.addView(h.texto(String.format(Locale.ROOT, "%s · %.0f kcal · P %.0f · C %.0f · G %.0f%s", r.optString("hora"), r.optDouble("kcal", 0),
            r.optDouble("proteina_g", 0), r.optDouble("carbo_g", 0), r.optDouble("gordura_g", 0), plan ? " · planejado" : ""), 11, Tema.texto3));
        lin.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        if (plan && !dia.isAfter(LocalDate.now(Dia.FUSO))) {
            TextView comi = h.texto(I18n.t("Comi"), 12, Tema.textoBotao);
            comi.setTypeface(h.medio);
            comi.setPadding(10 * d, 5 * d, 10 * d, 5 * d);
            comi.setBackground(h.fundoCor(Tema.botao, 12));
            comi.setOnClickListener(v -> { alterar(new int[]{i}, x -> x.remove("planejado")); });
            lin.addView(comi);
        }
        lin.setAlpha(plan ? 0.6f : 1f);
        lin.setOnClickListener(v -> {
            if (!selecionadas.isEmpty()) { if (!selecionadas.remove(i)) selecionadas.add(i); refazer.run(); }
            else detalhe(refs, i);
        });
        lin.setOnLongClickListener(v -> {
            v.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS);
            if (!selecionadas.remove(i)) selecionadas.add(i);
            refazer.run();
            return true;
        });
        FrameLayout f = new FrameLayout(h);
        f.setPadding(44 * d, 0, 0, 0);
        f.addView(lin);
        return f;
    }

    View barraSelecao(JSONArray refs) {
        LinearLayout b = new LinearLayout(h);
        b.setOrientation(LinearLayout.VERTICAL);
        b.setPadding(12 * d, 10 * d, 12 * d, 10 * d);
        b.setBackground(h.fundoCor(Tema.comAlfa(Tema.AZUL, 0x1A), 14));
        LinearLayout l1 = new LinearLayout(h);
        l1.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = h.texto(selecionadas.size() + (selecionadas.size() == 1 ? I18n.t(" selecionada") : I18n.t(" selecionadas")), 13, Tema.texto);
        t.setTypeface(h.medio);
        l1.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView x = h.texto(I18n.t("Cancelar"), 12, Tema.texto2);
        x.setOnClickListener(v -> { selecionadas.clear(); refazer.run(); });
        l1.addView(x);
        b.addView(l1);
        LinearLayout l2 = new LinearLayout(h);
        l2.setPadding(0, 8 * d, 0, 0);
        int[] idx = selecionadas.stream().mapToInt(Integer::intValue).sorted().toArray();
        l2.addView(acao(I18n.t("Agora"), v -> copiar(refs, idx, LocalDate.now(Dia.FUSO), Dia.hora(Instant.now()))));
        l2.addView(acao(I18n.t("Amanhã"), v -> copiar(refs, idx, dia.plusDays(1), null)));
        l2.addView(acao(I18n.t("Horário"), v -> mudarHorario(idx)));
        l2.addView(acao(I18n.t("Apagar"), v -> apagar(idx)));
        b.addView(l2);
        return b;
    }

    TextView acao(String s, View.OnClickListener ok) {
        TextView t = h.texto(s, 12, Tema.texto);
        t.setTypeface(h.medio);
        t.setGravity(Gravity.CENTER);
        t.setPadding(4 * d, 7 * d, 4 * d, 7 * d);
        t.setBackground(h.fundoCor(Tema.cartao, 12));
        t.setOnClickListener(ok);
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
        p.rightMargin = 6 * d;
        t.setLayoutParams(p);
        return t;
    }

    // ---- ações ----

    interface Mudanca { void aplicar(JSONObject r) throws Exception; }

    void alterar(int[] idx, Mudanca m) {
        TreeMap<LocalDate, JSONArray> mapa = Diario.ler(h, "refeicoes.json");
        JSONArray a = mapa.get(dia);
        if (a == null) return;
        try { for (int i : idx) if (i < a.length()) m.aplicar(a.getJSONObject(i)); } catch (Exception ignored) { }
        mapa.put(dia, a);
        Diario.salvar(h, "refeicoes.json", mapa);
        selecionadas.clear();
        refazer.run();
    }

    void copiar(JSONArray refs, int[] idx, LocalDate para, String hora) {
        TreeMap<LocalDate, JSONArray> mapa = Diario.ler(h, "refeicoes.json");
        JSONArray destino = mapa.getOrDefault(para, new JSONArray());
        boolean futuro = para.isAfter(LocalDate.now(Dia.FUSO));
        try {
            for (int i : idx) {
                JSONObject c = new JSONObject(refs.getJSONObject(i).toString());
                if (hora != null) c.put("hora", hora);
                if (futuro) c.put("planejado", true); else c.remove("planejado");
                c.remove("foto");
                destino.put(c);
            }
        } catch (Exception ignored) {
        }
        mapa.put(para, destino);
        Diario.salvar(h, "refeicoes.json", mapa);
        Toast.makeText(h, idx.length == 1 ? I18n.t("Refeição copiada") + (futuro ? I18n.t(" como planejada") : "") : idx.length + I18n.t(" refeições copiadas") + (futuro ? I18n.t(" como planejadas") : ""), Toast.LENGTH_SHORT).show();
        selecionadas.clear();
        refazer.run();
    }

    void mudarHorario(int[] idx) {
        JSONArray a = Diario.ler(h, "refeicoes.json").get(dia);
        int m = a != null && idx.length > 0 && idx[0] < a.length() ? minuto(a.optJSONObject(idx[0]).optString("hora")) : 12 * 60;
        new android.app.TimePickerDialog(h, (tp, hh, mm) -> {
            String nova = String.format(Locale.ROOT, "%02d:%02d", hh, mm);
            alterar(idx, r -> r.put("hora", nova));
        }, m / 60, m % 60, true).show();
    }

    void apagar(int[] idx) {
        new android.app.AlertDialog.Builder(h).setTitle(idx.length == 1 ? I18n.t("Apagar a refeição?") : I18n.t("Apagar ") + idx.length + I18n.t(" refeições?"))
            .setPositiveButton(I18n.t("Apagar"), (x, y) -> {
                TreeMap<LocalDate, JSONArray> mapa = Diario.ler(h, "refeicoes.json");
                JSONArray a = mapa.get(dia);
                if (a != null) {
                    JSONArray novo = new JSONArray();
                    Set<Integer> s = new HashSet<>();
                    for (int i : idx) s.add(i);
                    for (int i = 0; i < a.length(); i++) if (!s.contains(i)) novo.put(a.opt(i));
                    mapa.put(dia, novo);
                    Diario.salvar(h, "refeicoes.json", mapa);
                }
                selecionadas.clear();
                refazer.run();
            }).setNegativeButton(I18n.t("Cancelar"), null).show();
    }

    // + de uma hora: escolhe como registrar; a refeição cai naquele dia e horário
    void registrarNaHora(int hh) {
        String[] op = {I18n.t("📷  Foto"), I18n.t("🖼  Galeria"), I18n.t("✏️  Escrever"), I18n.t("🔎  Buscar alimento"), I18n.t("▥  Código de barras"), I18n.t("★  Favoritos")};
        String rot = String.format(Locale.ROOT, "%02d:00", hh);
        new android.app.AlertDialog.Builder(h).setTitle(I18n.t("Registrar às ") + rot).setItems(op, (dl, i) -> {
            Diario.definirAlvo(dia, rot);
            switch (i) {
                case 0: h.tirarFoto(); break;
                case 1: h.escolherFoto(); break;
                case 2: h.comida.porTexto(); break;
                case 3: h.comida.busca(); break;
                case 4: h.lerCodigo(); break;
                default: h.comida.favoritos();
            }
        }).show();
    }

    // ---- tabela nutricional ----

    void detalhe(JSONArray refs, int i) {
        JSONObject r = refs.optJSONObject(i);
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(24 * d, 12 * d, 24 * d, 4 * d);
        TextView sub = h.texto(r.optString("hora") + (r.optBoolean("planejado") ? " · planejado" : "") + ("baixa".equals(r.optString("confianca")) ? " · estimativa incerta" : ""), 12, Tema.texto3);
        c.addView(sub);
        JSONArray it = r.optJSONArray("itens");
        if (it != null && it.length() > 0) {
            StringBuilder b = new StringBuilder();
            for (int j = 0; j < it.length(); j++) {
                JSONObject x = it.optJSONObject(j);
                b.append("• ").append(x.optString("nome")).append(" (").append(x.optString("porcao")).append(") · ").append(Math.round(x.optDouble("kcal"))).append(" kcal\n");
            }
            TextView li = h.texto(b.toString().trim(), 13, Tema.texto2);
            li.setLineSpacing(0, 1.2f);
            c.addView(li, h.margem(8));
        }
        // tabela no formato de rótulo
        LinearLayout tab = new LinearLayout(h);
        tab.setOrientation(LinearLayout.VERTICAL);
        tab.setPadding(14 * d, 10 * d, 14 * d, 10 * d);
        tab.setBackground(h.fundoCor(Tema.trilho, 12));
        linhaTabela(tab, "Calorias", Math.round(r.optDouble("kcal", 0)) + " kcal", true);
        String[][] linhas = {{I18n.t("Gordura"), "gordura_g", I18n.t(" g")}, {I18n.t("Carboidratos"), "carbo_g", I18n.t(" g")}, {I18n.t("  Fibras"), "fibra_g", I18n.t(" g")}, {I18n.t("  Açúcares"), "acucar_g", I18n.t(" g")},
            {I18n.t("Proteína"), "proteina_g", I18n.t(" g")}, {I18n.t("Sódio"), "sodio_mg", I18n.t(" mg")}};
        for (String[] l : linhas) linhaTabela(tab, l[0], Health.num(r.optDouble(l[1], 0)) + l[2], !l[0].startsWith(" "));
        if (r.optBoolean("ultraprocessado")) linhaTabela(tab, "Ultraprocessado", "sim", false);
        c.addView(tab, h.margem(12));
        double[] meta = Comida.metas(h, h.dia != null ? h.dia.peso : Double.NaN);
        TextView pc = h.texto(String.format(Locale.ROOT, "%.0f%% das calorias e %.0f%% da proteína do dia", 100 * r.optDouble("kcal", 0) / Math.max(1, meta[0]),
            100 * r.optDouble("proteina_g", 0) / Math.max(1, meta[1])), 12, Tema.texto3);
        c.addView(pc, h.margem(8));
        android.widget.ScrollView sv = new android.widget.ScrollView(h);
        sv.addView(c);
        new android.app.AlertDialog.Builder(h).setTitle(emoji(r.optString("prato")) + "  " + r.optString("prato")).setView(sv)
            .setPositiveButton(I18n.t("Fechar"), null)
            .setNeutralButton(I18n.t("Mais…"), (x, y) -> {
                String[] op = {I18n.t("★ Favoritar"), I18n.t("Repetir agora"), I18n.t("Copiar para amanhã"), I18n.t("Mudar horário"), I18n.t("Apagar")};
                new android.app.AlertDialog.Builder(h).setTitle(r.optString("prato")).setItems(op, (dl, w) -> {
                    try {
                        if (w == 0) { Comida.favoritar(h, r); Toast.makeText(h, I18n.t("Nos favoritos"), Toast.LENGTH_SHORT).show(); }
                        else if (w == 1) copiar(refs, new int[]{i}, LocalDate.now(Dia.FUSO), Dia.hora(Instant.now()));
                        else if (w == 2) copiar(refs, new int[]{i}, dia.plusDays(1), null);
                        else if (w == 3) mudarHorario(new int[]{i});
                        else apagar(new int[]{i});
                    } catch (Exception ignored) {
                    }
                }).show();
            }).show();
    }

    void linhaTabela(LinearLayout tab, String nome, String valor, boolean forte) {
        LinearLayout l = new LinearLayout(h);
        l.setPadding(0, 5 * d, 0, 5 * d);
        TextView n = h.texto(nome, 14, forte ? Tema.texto : Tema.texto2);
        if (forte) n.setTypeface(h.medio);
        l.addView(n, new LinearLayout.LayoutParams(0, -2, 1));
        TextView v = h.texto(valor, 14, Tema.texto);
        if (forte) v.setTypeface(h.medio);
        l.addView(v);
        tab.addView(l);
        View f = new View(h);
        f.setBackgroundColor(Tema.linha);
        tab.addView(f, new LinearLayout.LayoutParams(-1, Math.max(1, d / 2)));
    }

    // Emoji pelo nome do prato (comida brasileira comum); padrão 🍽
    static String emoji(String prato) {
        String p = Exercicios.semAcento(prato.toLowerCase(Locale.ROOT));
        String[][] m = {
            {"cafe", "☕"}, {I18n.t("cha "), "🍵"}, {"banana", "🍌"}, {"maca", "🍎"}, {"laranja", "🍊"}, {"uva", "🍇"}, {"morango", "🍓"}, {"melancia", "🍉"},
            {"abacaxi", "🍍"}, {"manga", "🥭"}, {"mamao", "🍈"}, {"abacate", "🥑"}, {"acai", "🫐"}, {"pao", "🍞"}, {"tapioca", "🫓"}, {"cuscuz", "🌽"},
            {"ovo", "🥚"}, {"omelete", "🍳"}, {"queijo", "🧀"}, {"iogurte", "🥛"}, {"leite", "🥛"}, {"whey", "🥤"}, {"vitamina", "🥤"}, {"suco", "🧃"},
            {"refrigerante", "🥤"}, {"coca", "🥤"}, {"cerveja", "🍺"}, {"vinho", "🍷"}, {"agua", "💧"}, {"pizza", "🍕"}, {"hamburguer", "🍔"},
            {"sanduiche", "🥪"}, {"misto", "🥪"}, {"cachorro", "🌭"}, {I18n.t("batata frita"), "🍟"}, {"sushi", "🍣"}, {"macarrao", "🍝"}, {"lasanha", "🍝"},
            {"arroz", "🍚"}, {"feijoada", "🍲"}, {"feijao", "🍲"}, {"sopa", "🍲"}, {"salada", "🥗"}, {"frango", "🍗"}, {"carne", "🥩"}, {"bife", "🥩"},
            {"picanha", "🥩"}, {"porco", "🥓"}, {"bacon", "🥓"}, {"peixe", "🐟"}, {"camarao", "🍤"}, {"batata", "🥔"}, {"milho", "🌽"}, {"bolo", "🍰"},
            {"chocolate", "🍫"}, {"brigadeiro", "🍫"}, {"sorvete", "🍦"}, {"biscoito", "🍪"}, {"bolacha", "🍪"}, {"pipoca", "🍿"}, {"granola", "🥣"},
            {"aveia", "🥣"}, {"cereal", "🥣"}, {"castanha", "🥜"}, {"amendoim", "🥜"}, {"pastel", "🥟"}, {"coxinha", "🍗"}, {"barra", "🍫"},
        };
        // vale o alimento que aparece primeiro no nome ("pão com ovos e café" → pão)
        int melhor = Integer.MAX_VALUE;
        String e = "🍽";
        for (String[] x : m) {
            int i = p.indexOf(x[0]);
            if (i >= 0 && i < melhor) { melhor = i; e = x[1]; }
        }
        return e;
    }
}

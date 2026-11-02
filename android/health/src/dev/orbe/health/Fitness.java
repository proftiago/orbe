package dev.orbe.health;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.Instant;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.TreeMap;

// Aba Fitness: calendário de treinos (passado e agendado), medidores das
// cargas cardio e muscular com a faixa ideal, e gráficos fixados que a pessoa
// escolhe. Tocar num gráfico abre o detalhe (FitGrafico).
class Fitness {
    // {id, nome, unidade, "soma" ou "media", cor}
    static final Object[][] CATALOGO = {
        {"duracao", I18n.t("Tempo ativo"), "min", "soma", Tema.ESFORCO},
        {"dist", I18n.t("Distância"), "km", "soma", Tema.ESFORCO},
        {"zona2", I18n.t("Minutos zona 2+"), "min", "soma", 0xFF5BC8A0},
        {"foco", I18n.t("Foco cardio"), "%", "foco", 0xFF5BC8A0},
        {"passos", I18n.t("Passos"), "", "media", Tema.ESFORCO},
        {"carga", I18n.t("Carga cardio"), "pts", "soma", Tema.ESFORCO},
        {"musc", I18n.t("Carga muscular"), "pts", "soma", Tema.AZUL},
        {"series", I18n.t("Séries de força"), "", "soma", Tema.AZUL},
        {"volume", I18n.t("Volume de força"), "kg", "soma", Tema.AZUL},
        {"rep", I18n.t("FC de repouso"), "bpm", "media", Tema.VERMELHO},
        {"hrv", "VFC", "ms", "media", Tema.RECUPERACAO},
        {"rec", I18n.t("Recuperação"), "%", "media", Tema.RECUPERACAO},
        {"peso", I18n.t("Peso"), "kg", "media", Tema.ENERGIA},
    };
    static final String PADRAO = "duracao;zona2;foco;series;volume;rep";
    static final String[][] METRICAS_EX = {{"1rm", I18n.t("1RM estimado"), "kg"}, {"max", I18n.t("Carga máxima"), "kg"}, {"vol", I18n.t("Volume"), "kg"}, {"reps", I18n.t("Repetições"), ""}};

    final Health h;
    final int d;
    LocalDate semana;            // segunda-feira da semana mostrada
    LocalDate escolhido;         // dia tocado no calendário
    boolean mes;                 // calendário em modo mês
    LinearLayout caixaCal;

    Fitness(Health h) {
        this.h = h;
        d = h.d;
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        semana = hoje.minusDays(hoje.getDayOfWeek().getValue() - 1);
        escolhido = hoje;
    }

    LinearLayout raizFit;

    void montar(LinearLayout c) {
        raizFit = c;
        c.addView(Plano.cartao(h, h::recarregarFitness), h.margem(16));
        c.addView(cartaoCalendario(), h.margem(12));
        c.addView(cartaoCargas(), h.margem(12));
        c.addView(new Resumo(h).cartao(), h.margem(12));
        c.addView(Recordes.cartao(h), h.margem(12));
        c.addView(new Corpo(h).cartao(), h.margem(12));
        c.addView(cartaoFixados(), h.margem(12));
    }

    // ================= dados =================

    // Treinos por dia: {nome, minutos, distância m, força?, início ms}
    static Map<LocalDate, List<Object[]>> treinosPorDia(Context c) {
        Map<LocalDate, List<Object[]>> m = new HashMap<>();
        List<long[]> janelas = new ArrayList<>();
        for (Object[] t : Cardio.treinos(c)) {
            long ini = (Long) t[0];
            JSONObject o = (JSONObject) t[1];
            LocalDate dd = Dia.dia(Instant.ofEpochMilli(ini));
            m.computeIfAbsent(dd, k -> new ArrayList<>()).add(new Object[]{o.optString("nome", "Treino"), o.optLong("min"), o.optDouble("dist", 0), o.optBoolean("forca"), ini});
            janelas.add(new long[]{ini, ini + o.optLong("min") * 60000});
        }
        // musculação registrada no app (se o relógio não gravou o mesmo treino)
        JSONArray s = Musculacao.sessoes(c);
        for (int i = 0; i < s.length(); i++) {
            JSONObject se = s.optJSONObject(i);
            long ini = se.optLong("id"), fim = se.optLong("fim", ini);
            boolean repetido = false;
            for (long[] j : janelas) if (ini < j[1] && fim > j[0]) { repetido = true; break; }
            if (repetido) continue;
            LocalDate dd = Dia.dia(Instant.ofEpochMilli(ini));
            m.computeIfAbsent(dd, k -> new ArrayList<>()).add(new Object[]{se.optString("nome", "Musculação"), Math.max(1, (fim - ini) / 60000), 0.0, true, ini});
        }
        for (List<Object[]> l : m.values()) l.sort((a, b) -> Long.compare((Long) a[4], (Long) b[4]));
        return m;
    }

    // Uma série diária (NaN = sem dado) de n dias a partir de ini
    static double[] serie(Health h, String id, LocalDate ini, int n) {
        double[] v = new double[n];
        Arrays.fill(v, Double.NaN);
        TreeMap<LocalDate, JSONObject> hist = h.historico;
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        if (id.startsWith("ex:")) {
            String[] p = id.split(":", 3);
            int col = p[1].equals("1rm") ? 1 : p[1].equals("max") ? 2 : p[1].equals("vol") ? 3 : 4;
            List<double[]> l = Musculacao.progresso(h).get(p[2]);
            if (l != null) for (double[] x : l) {
                int i = (int) java.time.temporal.ChronoUnit.DAYS.between(ini, Dia.dia(Instant.ofEpochMilli((long) x[0])));
                if (i < 0 || i >= n) continue;
                double atual = Double.isNaN(v[i]) ? 0 : v[i];
                v[i] = col <= 2 ? Math.max(atual, x[col]) : atual + x[col];
            }
            return v;
        }
        if (id.equals("duracao") || id.equals("dist")) {
            Map<LocalDate, List<Object[]>> m = treinosPorDia(h);
            for (int i = 0; i < n; i++) {
                LocalDate dd = ini.plusDays(i);
                if (dd.isAfter(hoje)) break;
                List<Object[]> l = m.get(dd);
                boolean temDia = hist != null && hist.containsKey(dd);
                if (l == null) { if (temDia) v[i] = 0; continue; }
                double s = 0;
                for (Object[] t : l) s += id.equals("duracao") ? (Long) t[1] : (Double) t[2] / 1000.0;
                v[i] = s;
            }
            return v;
        }
        if (id.equals("series") || id.equals("volume")) {
            JSONArray s = Musculacao.sessoes(h);
            for (int i = 0; i < n; i++) if (hist != null && hist.containsKey(ini.plusDays(i))) v[i] = 0;
            for (int k = 0; k < s.length(); k++) {
                JSONObject se = s.optJSONObject(k);
                int i = (int) java.time.temporal.ChronoUnit.DAYS.between(ini, Dia.dia(Instant.ofEpochMilli(se.optLong("id"))));
                if (i < 0 || i >= n) continue;
                double tot = 0;
                JSONArray ex = se.optJSONArray("exercicios");
                if (ex != null) for (int j = 0; j < ex.length(); j++) {
                    JSONArray ss = ex.optJSONObject(j).optJSONArray("series");
                    if (ss == null) continue;
                    if (id.equals("series")) tot += ss.length();
                    else for (int q = 0; q < ss.length(); q++) tot += ss.optJSONObject(q).optDouble("kg", 0) * ss.optJSONObject(q).optInt("reps", 0);
                }
                v[i] = (Double.isNaN(v[i]) ? 0 : v[i]) + tot;
            }
            return v;
        }
        if (hist == null) return v;
        for (int i = 0; i < n; i++) {
            JSONObject o = hist.get(ini.plusDays(i));
            if (o == null) continue;
            if (id.equals("zona2")) v[i] = o.optDouble("z2", 0) + o.optDouble("z3", 0) + o.optDouble("z4", 0) + o.optDouble("z5", 0);
            else if (id.equals("rec")) { int r = o.optInt("rec", -1); if (r >= 0) v[i] = r; }
            else if (id.equals("passos")) { long p = o.optLong("passos", 0); if (p > 0) v[i] = p; }
            else if (o.has(id)) v[i] = o.optDouble(id);
        }
        return v;
    }

    // Minutos por zona (1..5) somados no período
    static double[] zonas(Health h, LocalDate ini, int n) {
        double[] z = new double[6];
        if (h.historico == null) return z;
        for (int i = 0; i < n; i++) {
            JSONObject o = h.historico.get(ini.plusDays(i));
            if (o != null) for (int k = 1; k < 6; k++) z[k] += o.optDouble("z" + k, 0);
        }
        return z;
    }

    static Object[] info(String id) {
        if (id.startsWith("ex:")) {
            String[] p = id.split(":", 3);
            for (String[] m : METRICAS_EX) if (m[0].equals(p[1]))
                return new Object[]{id, p[2] + " · " + m[1], m[2], m[0].equals("vol") || m[0].equals("reps") ? "soma" : "max", Tema.AZUL};
        }
        for (Object[] o : CATALOGO) if (o[0].equals(id)) return o;
        return null;
    }

    static List<String> fixados(Context c) {
        String s = c.getSharedPreferences("fitness", Context.MODE_PRIVATE).getString("fixados", PADRAO);
        List<String> l = new ArrayList<>();
        for (String x : s.split(";")) if (!x.isEmpty() && info(x) != null) l.add(x);
        return l;
    }

    static void salvarFixados(Context c, List<String> l) {
        c.getSharedPreferences("fitness", Context.MODE_PRIVATE).edit().putString("fixados", String.join(";", l)).apply();
    }

    // Resumo de uma série: soma, média dos dias com dado ou máximo
    static double resumir(double[] v, String tipo) {
        double s = 0, mx = Double.NaN;
        int n = 0;
        for (double x : v) if (!Double.isNaN(x)) { s += x; n++; mx = Double.isNaN(mx) ? x : Math.max(mx, x); }
        if (n == 0) return Double.NaN;
        return tipo.equals("soma") ? s : tipo.equals("max") ? mx : s / n;
    }

    static String valorTexto(double v, String unidade) {
        if (Double.isNaN(v)) return "—";
        String n = unidade.equals("km") ? String.format(Dados.BR, "%.1f", v)
            : v >= 10000 ? String.format(Dados.BR, "%,d", Math.round(v)) : Health.num(v);
        if (unidade.equals("min") && v >= 60) return Health.horas(Math.round(v));
        return unidade.isEmpty() ? n : n + " " + unidade;
    }

    // ---- agenda de treinos (planejados) ----

    static JSONObject agenda(Context c) {
        try {
            File f = new File(c.getFilesDir(), "agenda_treinos.json");
            if (f.exists()) return new JSONObject(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONObject();
    }

    static void salvarAgenda(Context c, JSONObject o) {
        try { Files.write(new File(c.getFilesDir(), "agenda_treinos.json").toPath(), o.toString().getBytes(StandardCharsets.UTF_8)); } catch (Exception ignored) { }
    }

    static JSONArray planejados(Context c, LocalDate dd) {
        JSONArray a = agenda(c).optJSONArray(dd.toString());
        return a == null ? new JSONArray() : a;
    }

    // ================= calendário =================

    View cartaoCalendario() {
        caixaCal = h.cartao();
        pintarCalendario();
        return caixaCal;
    }

    void pintarCalendario() {
        LinearLayout k = caixaCal;
        k.removeAllViews();
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        Map<LocalDate, List<Object[]>> treinos = treinosPorDia(h);
        JSONObject ag = agenda(h);
        planoMapa = new HashMap<>();
        JSONObject pl = Plano.ler(h);
        JSONArray sems = pl == null ? null : pl.optJSONArray("semanas");
        if (sems != null) for (int i = 0; i < sems.length(); i++) {
            JSONArray ts = sems.optJSONObject(i).optJSONArray("treinos");
            if (ts != null) for (int j = 0; j < ts.length(); j++) {
                JSONObject x = ts.optJSONObject(j);
                planoMapa.computeIfAbsent(x.optString("data"), kk -> new JSONArray()).put(x);
            }
        }
        String[] meses = {I18n.t("janeiro"), I18n.t("fevereiro"), I18n.t("março"), I18n.t("abril"), I18n.t("maio"), I18n.t("junho"), I18n.t("julho"), I18n.t("agosto"), I18n.t("setembro"), I18n.t("outubro"), I18n.t("novembro"), I18n.t("dezembro")};

        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        LocalDate ref = mes ? escolhido.withDayOfMonth(1) : semana;
        TextView tit = h.texto(mes ? cap(meses[ref.getMonthValue() - 1]) + " " + ref.getYear()
            : (semana.equals(hoje.minusDays(hoje.getDayOfWeek().getValue() - 1)) ? I18n.t("Esta semana") : I18n.t("Semana de ") + semana.getDayOfMonth() + "/" + semana.getMonthValue()), 17, Tema.texto);
        tit.setTypeface(h.medio);
        topo.addView(tit, new LinearLayout.LayoutParams(0, -2, 1));
        TextView ant = seta("‹"), prox = seta("›");
        ant.setContentDescription(mes ? I18n.t("Mês anterior") : I18n.t("Semana anterior"));
        prox.setContentDescription(mes ? I18n.t("Próximo mês") : I18n.t("Próxima semana"));
        ant.setOnClickListener(v -> { if (mes) escolhido = escolhido.withDayOfMonth(1).minusMonths(1); else semana = semana.minusWeeks(1); pintarCalendario(); });
        prox.setOnClickListener(v -> { if (mes) escolhido = escolhido.withDayOfMonth(1).plusMonths(1); else semana = semana.plusWeeks(1); pintarCalendario(); });
        topo.addView(ant, new LinearLayout.LayoutParams(36 * d, 36 * d));
        topo.addView(prox, new LinearLayout.LayoutParams(36 * d, 36 * d));
        TextView modo = h.texto(mes ? I18n.t("Semana") : I18n.t("Mês"), 12, Tema.texto2);
        modo.setTypeface(h.medio);
        modo.setPadding(12 * d, 6 * d, 12 * d, 6 * d);
        modo.setBackground(h.fundoCor(Tema.trilho, 14));
        modo.setOnClickListener(v -> {
            mes = !mes;
            if (!mes) semana = escolhido.minusDays(escolhido.getDayOfWeek().getValue() - 1);
            pintarCalendario();
        });
        LinearLayout.LayoutParams mp = new LinearLayout.LayoutParams(-2, -2);
        mp.leftMargin = 6 * d;
        topo.addView(modo, mp);
        k.addView(topo);

        String[] letras = new String[7];
        for (int li = 0; li < 7; li++) letras[li] = java.time.DayOfWeek.of(li + 1).getDisplayName(java.time.format.TextStyle.NARROW, I18n.local).toUpperCase(I18n.local);
        LinearLayout head = new LinearLayout(h);
        head.setPadding(0, 10 * d, 0, 2 * d);
        for (String s : letras) {
            TextView t = h.texto(s, 11, Tema.texto3);
            t.setGravity(Gravity.CENTER);
            head.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        }
        // a grade (letras + dias) desliza com o dedo: para a esquerda vai para a próxima semana (ou mês)
        Deslize grade = new Deslize(h, dir -> {
            entrada = dir;
            if (mes) escolhido = escolhido.withDayOfMonth(1).plusMonths(dir);
            else semana = semana.plusWeeks(dir);
            pintarCalendario();
        });
        grade.addView(head);
        k.addView(grade);

        LocalDate inicio;
        int semanas;
        if (mes) {
            LocalDate p1 = escolhido.withDayOfMonth(1);
            inicio = p1.minusDays(p1.getDayOfWeek().getValue() - 1);
            LocalDate ult = p1.plusMonths(1).minusDays(1);
            semanas = (int) (java.time.temporal.ChronoUnit.DAYS.between(inicio, ult) / 7) + 1;
        } else {
            inicio = semana;
            semanas = 1;
        }
        for (int s = 0; s < semanas; s++) {
            LinearLayout row = new LinearLayout(h);
            for (int col = 0; col < 7; col++) {
                LocalDate dd = inicio.plusDays(s * 7L + col);
                boolean foraDoMes = mes && dd.getMonthValue() != escolhido.getMonthValue();
                row.addView(celula(dd, hoje, treinos.get(dd), ag.optJSONArray(dd.toString()), foraDoMes), new LinearLayout.LayoutParams(0, (mes ? 46 : 58) * d, 1));
            }
            grade.addView(row);
        }
        if (entrada != 0) {          // a nova semana entra pelo lado oposto ao do arrasto
            int dir = entrada;
            entrada = 0;
            grade.post(() -> {
                grade.setTranslationX(dir * grade.getWidth() * 0.6f);
                grade.setAlpha(0f);
                grade.animate().translationX(0).alpha(1f).setDuration(220).setInterpolator(new android.view.animation.DecelerateInterpolator(2f)).start();
            });
        }
        LinearLayout leg = new LinearLayout(h);
        leg.setGravity(Gravity.CENTER_VERTICAL);
        leg.setPadding(0, 8 * d, 0, 0);
        h.itemLegenda(leg, Tema.ESFORCO, "cardio");
        h.itemLegenda(leg, Tema.AZUL, I18n.t("força"));
        h.itemLegenda(leg, Tema.texto3, I18n.t("agendado"));
        k.addView(leg);
        k.addView(h.separador(), h.margem(12));
        k.addView(listaDoDia(escolhido, hoje, treinos.get(escolhido)), h.margem(10));
    }

    Map<String, JSONArray> planoMapa = new HashMap<>();
    int entrada;       // direção da última troca por arrasto (para animar a entrada)

    interface Troca { void ir(int dir); }

    // Contêiner que segura o arrasto lateral (sem brigar com a troca de abas nem com a rolagem):
    // pega o gesto no toque, devolve se o dedo for na vertical, e troca de semana ao soltar.
    static class Deslize extends LinearLayout {
        final Troca troca;
        float x0, y0;
        boolean arrastando, vertical;
        final int folga;
        android.view.VelocityTracker vt;

        Deslize(Context c, Troca t) {
            super(c);
            setOrientation(VERTICAL);
            troca = t;
            folga = android.view.ViewConfiguration.get(c).getScaledTouchSlop();
        }

        @Override
        public boolean onInterceptTouchEvent(android.view.MotionEvent e) {
            switch (e.getActionMasked()) {
                case android.view.MotionEvent.ACTION_DOWN:
                    x0 = e.getRawX(); y0 = e.getRawY();
                    arrastando = vertical = false;
                    if (vt != null) vt.recycle();
                    vt = android.view.VelocityTracker.obtain();
                    vt.addMovement(e);
                    getParent().requestDisallowInterceptTouchEvent(true);   // a troca de abas não pega este gesto
                    return false;
                case android.view.MotionEvent.ACTION_MOVE:
                    if (vt != null) vt.addMovement(e);
                    float dx = e.getRawX() - x0, dy = e.getRawY() - y0;
                    if (!vertical && Math.abs(dx) > folga && Math.abs(dx) > Math.abs(dy)) {
                        arrastando = true;
                        x0 = e.getRawX();
                        return true;
                    }
                    if (Math.abs(dy) > folga && Math.abs(dy) > Math.abs(dx)) {
                        vertical = true;
                        getParent().requestDisallowInterceptTouchEvent(false);   // deixa a página rolar
                    }
                    return false;
            }
            return false;
        }

        @Override
        public boolean onTouchEvent(android.view.MotionEvent e) {
            if (vt != null) vt.addMovement(e);
            switch (e.getActionMasked()) {
                case android.view.MotionEvent.ACTION_DOWN:
                    return true;
                case android.view.MotionEvent.ACTION_MOVE:
                    if (!arrastando) return true;
                    float dx = e.getRawX() - x0;
                    setTranslationX(dx);
                    setAlpha(1 - Math.min(0.6f, Math.abs(dx) / getWidth()));
                    return true;
                case android.view.MotionEvent.ACTION_UP:
                case android.view.MotionEvent.ACTION_CANCEL:
                    if (!arrastando) return true;
                    arrastando = false;
                    float fdx = e.getRawX() - x0;
                    float vel = 0;
                    if (vt != null) { vt.computeCurrentVelocity(1000); vel = vt.getXVelocity(); }
                    float w = getWidth();
                    boolean troca1 = e.getActionMasked() == android.view.MotionEvent.ACTION_UP
                        && (Math.abs(fdx) > w * 0.22f || (Math.abs(vel) > 900 && Math.abs(fdx) > folga * 2));
                    if (troca1) {
                        int dir = (fdx + vel * 0.05f) < 0 ? 1 : -1;     // para a esquerda = próxima
                        performHapticFeedback(android.view.HapticFeedbackConstants.CLOCK_TICK);
                        animate().translationX(-dir * w * 0.6f).alpha(0f).setDuration(140)
                            .withEndAction(() -> troca.ir(dir)).start();
                    } else {
                        animate().translationX(0).alpha(1f).setDuration(180).start();
                    }
                    return true;
            }
            return true;
        }
    }

    TextView seta(String s) {
        TextView t = h.texto(s, 22, Tema.texto);
        t.setGravity(Gravity.CENTER);
        return t;
    }

    View celula(LocalDate dd, LocalDate hoje, List<Object[]> feitos, JSONArray plan, boolean apagada) {
        LinearLayout cel = new LinearLayout(h);
        cel.setOrientation(LinearLayout.VERTICAL);
        cel.setGravity(Gravity.CENTER_HORIZONTAL);
        cel.setPadding(0, 4 * d, 0, 4 * d);
        boolean sel = dd.equals(escolhido);
        TextView num = h.texto(String.valueOf(dd.getDayOfMonth()), 14, apagada ? Tema.texto3 : dd.isAfter(hoje) ? Tema.texto2 : Tema.texto);
        num.setGravity(Gravity.CENTER);
        num.setTypeface(dd.equals(hoje) || sel ? h.negrito : h.leve);
        if (sel) {
            num.setTextColor(Tema.textoBotao);
            num.setBackground(h.fundoCor(Tema.botao, 14));
        } else if (dd.equals(hoje)) {
            android.graphics.drawable.GradientDrawable g = h.fundoCor(0, 14);
            g.setStroke(Math.max(1, d), Tema.texto);
            num.setBackground(g);
        }
        cel.addView(num, new LinearLayout.LayoutParams(28 * d, 28 * d));
        LinearLayout pontos = new LinearLayout(h);
        pontos.setGravity(Gravity.CENTER);
        boolean cardio = false, forca = false;
        if (feitos != null) for (Object[] t : feitos) { if ((Boolean) t[3]) forca = true; else cardio = true; }
        if (cardio) pontos.addView(ponto(Tema.ESFORCO, false));
        if (forca) pontos.addView(ponto(Tema.AZUL, false));
        boolean temPlano = planoMapa.containsKey(dd.toString());
        if (((plan != null && plan.length() > 0) || temPlano) && !dd.isBefore(hoje)) pontos.addView(ponto(Tema.texto3, true));
        LinearLayout.LayoutParams pp = new LinearLayout.LayoutParams(-2, 8 * d);
        pp.topMargin = 4 * d;
        cel.addView(pontos, pp);
        cel.setContentDescription(dd + (cardio ? I18n.t(", cardio") : "") + (forca ? I18n.t(", força") : "") + (plan != null && plan.length() > 0 ? I18n.t(", agendado") : ""));
        cel.setOnClickListener(v -> {
            v.performHapticFeedback(android.view.HapticFeedbackConstants.CLOCK_TICK);
            escolhido = dd;
            if (!mes) semana = dd.minusDays(dd.getDayOfWeek().getValue() - 1);
            pintarCalendario();
        });
        return cel;
    }

    View ponto(int cor, boolean vazado) {
        View p = new View(h);
        android.graphics.drawable.GradientDrawable g = new android.graphics.drawable.GradientDrawable();
        g.setShape(android.graphics.drawable.GradientDrawable.OVAL);
        if (vazado) g.setStroke(Math.max(1, (int) (1.5f * d)), cor);
        else g.setColor(cor);
        p.setBackground(g);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(7 * d, 7 * d);
        lp.leftMargin = d;
        lp.rightMargin = d;
        p.setLayoutParams(lp);
        return p;
    }

    View listaDoDia(LocalDate dd, LocalDate hoje, List<Object[]> feitos) {
        LinearLayout l = new LinearLayout(h);
        l.setOrientation(LinearLayout.VERTICAL);
        String[] nomesDia = {I18n.t("Segunda"), I18n.t("Terça"), I18n.t("Quarta"), I18n.t("Quinta"), I18n.t("Sexta"), I18n.t("Sábado"), I18n.t("Domingo")};
        String titulo = dd.equals(hoje) ? I18n.t("Hoje") : dd.equals(hoje.minusDays(1)) ? I18n.t("Ontem") : dd.equals(hoje.plusDays(1)) ? I18n.t("Amanhã")
            : nomesDia[dd.getDayOfWeek().getValue() - 1] + ", " + dd.getDayOfMonth() + "/" + dd.getMonthValue();
        l.addView(h.rotulo(titulo.toUpperCase(I18n.local)));
        if (feitos != null) for (Object[] t : feitos) {
            String det = Health.horas((Long) t[1]) + ((Double) t[2] >= 100 ? " · " + Cardio.km((Double) t[2]) : "");
            View it = linhaItem((Boolean) t[3] ? Tema.AZUL : Tema.ESFORCO, (String) t[0], det + "  ›", false);
            final long idT = (Long) t[4];
            it.setOnClickListener(v -> { if (h.telaAberta == null) new Atividade(h).abrir(idT); });
            l.addView(it, h.margem(8));
        }
        JSONArray plan = planejados(h, dd);
        for (int i = 0; i < plan.length(); i++) {
            JSONObject p = plan.optJSONObject(i);
            boolean ehForca = "forca".equals(p.optString("tipo"));
            View it = linhaItem(Tema.texto3, p.optString("nome"), dd.isBefore(hoje) ? "estava agendado" : (ehForca ? "força" : "cardio") + " · agendado", true);
            final int idx = i;
            it.setOnClickListener(v -> abrirPlanejado(ehForca));
            it.setOnLongClickListener(v -> { removerPlanejado(dd, idx); return true; });
            l.addView(it, h.margem(8));
        }
        JSONArray doPlano = planoMapa.containsKey(dd.toString()) ? planoMapa.get(dd.toString()) : new JSONArray();
        for (int i = 0; i < doPlano.length(); i++) {
            JSONObject x = doPlano.optJSONObject(i);
            boolean ehForca = "forca".equals(x.optString("tipo"));
            Boolean ok = Plano.feito(treinosPorDia(h), x);
            String det = "plano · " + (ehForca ? "força" : "cardio") + " · " + x.optInt("duracao_min") + " min" + (ok == null ? "" : ok ? " · feito ✓" : " · não feito");
            View it = linhaItem(ok != null && ok ? Tema.RECUPERACAO : Tema.texto3, x.optString("nome"), det, ok == null || !ok);
            it.setOnClickListener(v -> Plano.mostrarTreino(h, x));
            l.addView(it, h.margem(8));
        }
        boolean vazio = (feitos == null || feitos.isEmpty()) && plan.length() == 0 && doPlano.length() == 0;
        if (vazio) {
            TextView t = h.texto(dd.isAfter(hoje) ? I18n.t("Nada agendado.") : dd.equals(hoje) ? I18n.t("Nenhum treino ainda hoje.") : I18n.t("Dia de descanso."), 13, Tema.texto3);
            t.setPadding(0, 6 * d, 0, 0);
            l.addView(t);
        }
        if (!dd.isBefore(hoje)) {
            LinearLayout bts = new LinearLayout(h);
            bts.setPadding(0, 10 * d, 0, 0);
            TextView ag = h.texto(I18n.t("+ Agendar treino"), 13, Tema.texto);
            ag.setTypeface(h.medio);
            ag.setPadding(14 * d, 8 * d, 14 * d, 8 * d);
            ag.setBackground(h.fundoCor(Tema.trilho, 16));
            ag.setOnClickListener(v -> agendar(dd));
            bts.addView(ag);
            l.addView(bts);
            if (plan.length() > 0) {
                TextView dica = h.texto(I18n.t("Toque num treino agendado para começar · segure para remover"), 11, Tema.texto3);
                dica.setPadding(0, 6 * d, 0, 0);
                l.addView(dica);
            }
        }
        return l;
    }

    View linhaItem(int cor, String nome, String det, boolean vazado) {
        LinearLayout lin = new LinearLayout(h);
        lin.setGravity(Gravity.CENTER_VERTICAL);
        lin.setPadding(12 * d, 10 * d, 12 * d, 10 * d);
        lin.setBackground(h.fundoCor(Tema.comAlfa(cor, vazado ? 0x14 : 0x1F), 14));
        View p = ponto(cor, vazado);
        lin.addView(p);
        LinearLayout tx = new LinearLayout(h);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(10 * d, 0, 0, 0);
        TextView n = h.texto(nome, 14, Tema.texto);
        n.setTypeface(h.medio);
        tx.addView(n);
        tx.addView(h.texto(det, 12, Tema.texto3));
        lin.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        return lin;
    }

    void agendar(LocalDate dd) {
        List<String> nomes = new ArrayList<>();
        List<String> tipos = new ArrayList<>();
        JSONArray rot = Musculacao.rotinas(h);
        for (int i = 0; i < rot.length(); i++) { nomes.add("Força · " + rot.optJSONObject(i).optString("nome")); tipos.add("forca"); }
        for (String[] r : Cardio.ROTINAS) { nomes.add(I18n.t("Cardio · ") + r[0]); tipos.add("cardio"); }
        nomes.add(I18n.t("Outro (escrever)…"));
        tipos.add("outro");
        new android.app.AlertDialog.Builder(h).setTitle(I18n.t("Agendar para ") + dd.getDayOfMonth() + "/" + dd.getMonthValue())
            .setItems(nomes.toArray(new String[0]), (dl, i) -> {
                if (tipos.get(i).equals("outro")) {
                    android.widget.EditText e = new android.widget.EditText(h);
                    e.setHint(I18n.t("Ex.: Corrida leve 5 km"));
                    e.setSingleLine(true);
                    FrameLayout f = new FrameLayout(h);
                    f.setPadding(22 * d, 8 * d, 22 * d, 0);
                    f.addView(e);
                    new android.app.AlertDialog.Builder(h).setTitle(I18n.t("Treino")).setView(f)
                        .setPositiveButton(I18n.t("Agendar"), (x, y) -> {
                            String n = e.getText().toString().trim();
                            if (!n.isEmpty()) adicionarPlanejado(dd, n, n.toLowerCase(Locale.ROOT).matches(".*(muscula|força|forca|treino a|treino b|academia|perna|peito|costas).*") ? "forca" : "cardio");
                        }).setNegativeButton(I18n.t("Cancelar"), null).show();
                } else {
                    String n = nomes.get(i);
                    adicionarPlanejado(dd, n.substring(n.indexOf("· ") + 2), tipos.get(i));
                }
            }).show();
    }

    void adicionarPlanejado(LocalDate dd, String nome, String tipo) {
        JSONObject ag = agenda(h);
        try {
            JSONArray a = ag.optJSONArray(dd.toString());
            if (a == null) a = new JSONArray();
            a.put(new JSONObject().put("nome", nome).put("tipo", tipo));
            ag.put(dd.toString(), a);
            // limpa o que ficou velho (mais de 60 dias)
            List<String> velhos = new ArrayList<>();
            for (java.util.Iterator<String> it = ag.keys(); it.hasNext(); ) {
                String k = it.next();
                if (LocalDate.parse(k).isBefore(LocalDate.now(Dia.FUSO).minusDays(60))) velhos.add(k);
            }
            for (String k : velhos) ag.remove(k);
        } catch (Exception ignored) {
        }
        salvarAgenda(h, ag);
        pintarCalendario();
    }

    void removerPlanejado(LocalDate dd, int idx) {
        JSONObject ag = agenda(h);
        JSONArray a = ag.optJSONArray(dd.toString());
        if (a == null || idx >= a.length()) return;
        String nome = a.optJSONObject(idx).optString("nome");
        new android.app.AlertDialog.Builder(h).setTitle(I18n.t("Remover “") + nome + "”?")
            .setPositiveButton(I18n.t("Remover"), (x, y) -> {
                a.remove(idx);
                try { if (a.length() == 0) ag.remove(dd.toString()); else ag.put(dd.toString(), a); } catch (Exception ignored) { }
                salvarAgenda(h, ag);
                pintarCalendario();
            }).setNegativeButton(I18n.t("Cancelar"), null).show();
    }

    void abrirPlanejado(boolean forca) {
        if (h.telaAberta != null) return;
        if (forca) new Musculacao(h).abrir();
        else new Cardio(h).abrir();
    }

    static String cap(String s) { return s.isEmpty() ? s : Character.toUpperCase(s.charAt(0)) + s.substring(1); }

    // ================= cargas =================

    View cartaoCargas() {
        LinearLayout k = h.cartao();
        TextView t = h.texto(I18n.t("Carga de treino"), 17, Tema.texto);
        t.setTypeface(h.medio);
        k.addView(t);
        k.addView(h.texto(I18n.t("Últimos 7 dias · a faixa clara é o ideal para você"), 12, Tema.texto3));
        LinearLayout lin = new LinearLayout(h);
        lin.addView(medidor("carga", I18n.t("Cardio"), Tema.ESFORCO), new LinearLayout.LayoutParams(0, -2, 1));
        View sep = new View(h);
        sep.setBackgroundColor(Tema.linha);
        LinearLayout.LayoutParams sp = new LinearLayout.LayoutParams(Math.max(1, d / 2), -1);
        sp.leftMargin = 8 * d;
        sp.rightMargin = 8 * d;
        lin.addView(sep, sp);
        lin.addView(medidor("musc", I18n.t("Muscular"), Tema.AZUL), new LinearLayout.LayoutParams(0, -2, 1));
        k.addView(lin, h.margem(12));
        return k;
    }

    View medidor(String chave, String nome, int cor) {
        Forca.Carga c = Forca.carga(h.historico, chave);
        LinearLayout l = new LinearLayout(h);
        l.setOrientation(LinearLayout.VERTICAL);
        l.setGravity(Gravity.CENTER_HORIZONTAL);
        TextView n = h.texto(nome + "  ›", 14, Tema.texto2);
        n.setTypeface(h.medio);
        l.addView(n, new LinearLayout.LayoutParams(-2, -2));
        Medidor m = new Medidor(h, cor);
        boolean calibrando = c.estado.equals("Calibrando");
        m.definir(c.semana, calibrando ? Double.NaN : c.mediaSemanal * 0.8, calibrando ? Double.NaN : c.mediaSemanal * 1.3);
        LinearLayout.LayoutParams mp = new LinearLayout.LayoutParams(-1, 92 * d);
        mp.topMargin = 6 * d;
        l.addView(m, mp);
        int ce = corEstado(c.estado);
        TextView e = h.texto(c.estado, 12, Tema.tinta(ce));
        e.setTypeface(h.medio);
        e.setPadding(10 * d, 3 * d, 10 * d, 3 * d);
        e.setBackground(h.fundoCor(Tema.comAlfa(ce, 0x26), 12));
        l.addView(e, new LinearLayout.LayoutParams(-2, -2));
        TextView f = h.texto(calibrando ? c.dias + I18n.t(" de 14 dias") : I18n.t("ideal ") + Math.round(c.mediaSemanal * 0.8) + "–" + Math.round(c.mediaSemanal * 1.3), 11, Tema.texto3);
        f.setPadding(0, 4 * d, 0, 0);
        l.addView(f, new LinearLayout.LayoutParams(-2, -2));
        l.setContentDescription(nome + ": " + Math.round(c.semana) + I18n.t(" pontos, ") + c.estado);
        l.setOnClickListener(v -> { if (h.telaAberta == null) new FitGrafico(h, chave).abrir(); });
        return l;
    }

    static int corEstado(String estado) {
        switch (estado) {
            case "Na medida": return Tema.RECUPERACAO;
            case "Calibrando": return Tema.texto3;
            case "Destreinando": return Tema.AZUL;
            case "Subindo rápido": return Tema.ENERGIA;
            default: return Tema.VERMELHO;
        }
    }

    // Arco de 180°: trilho, faixa ideal mais clara e o valor da semana
    static class Medidor extends View {
        double valor, lo = Double.NaN, hi = Double.NaN;
        final int cor;
        final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        final RectF r = new RectF();

        Medidor(Context c, int cor) { super(c); this.cor = cor; }

        void definir(double v, double lo, double hi) { valor = v; this.lo = lo; this.hi = hi; invalidate(); }

        @Override
        protected void onDraw(Canvas c) {
            float d = getResources().getDisplayMetrics().density;
            float w = getWidth(), hh = getHeight(), esp = 9 * d;
            float raio = Math.min(w / 2 - esp, hh - esp - 4 * d);
            float cx = w / 2, cy = hh - 4 * d;
            r.set(cx - raio, cy - raio, cx + raio, cy + raio);
            double max = Math.max(10, Math.max(valor, Double.isNaN(hi) ? valor : hi) * 1.3);
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeCap(Paint.Cap.ROUND);
            p.setStrokeWidth(esp);
            p.setColor(Tema.trilho);
            c.drawArc(r, 180, 180, false, p);
            if (!Double.isNaN(lo)) {
                p.setStrokeCap(Paint.Cap.BUTT);
                p.setColor(Tema.comAlfa(cor, 0x40));
                c.drawArc(r, (float) (180 + 180 * lo / max), (float) (180 * (hi - lo) / max), false, p);
                p.setStrokeCap(Paint.Cap.ROUND);
            }
            float fim = (float) (180 * Math.min(1, valor / max));
            p.setColor(cor);
            if (fim > 0.5f) c.drawArc(r, 180, fim, false, p);
            // marcador no valor
            double ang = Math.toRadians(180 + fim);
            float mx = (float) (cx + raio * Math.cos(ang)), my = (float) (cy + raio * Math.sin(ang));
            p.setStyle(Paint.Style.FILL);
            p.setColor(Tema.cartao);
            c.drawCircle(mx, my, esp * 0.75f, p);
            p.setColor(cor);
            c.drawCircle(mx, my, esp * 0.45f, p);
            p.setTextAlign(Paint.Align.CENTER);
            p.setTypeface(Tema.fForte);
            p.setTextSize(24 * d);
            p.setColor(Tema.texto);
            c.drawText(String.valueOf(Math.round(valor)), cx, cy - 10 * d, p);
            p.setTypeface(Tema.fNormal);
            p.setTextSize(10 * d);
            p.setColor(Tema.texto3);
            c.drawText(I18n.t("pontos"), cx, cy + 1 * d, p);
        }
    }

    // ================= gráficos fixados =================

    LinearLayout caixaFix;

    View cartaoFixados() {
        caixaFix = new LinearLayout(h);
        caixaFix.setOrientation(LinearLayout.VERTICAL);
        pintarFixados();
        return caixaFix;
    }

    void pintarFixados() {
        caixaFix.removeAllViews();
        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        topo.setPadding(4 * d, 8 * d, 0, 0);
        TextView t = h.texto(I18n.t("Gráficos fixados"), 17, Tema.texto);
        t.setTypeface(h.medio);
        topo.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView ed = h.texto(I18n.t("Editar"), 13, Tema.texto);
        ed.setTypeface(h.medio);
        ed.setPadding(14 * d, 7 * d, 14 * d, 7 * d);
        ed.setBackground(h.fundoCor(Tema.trilho, 14));
        ed.setOnClickListener(v -> editarFixados());
        topo.addView(ed);
        caixaFix.addView(topo);
        List<String> ids = fixados(h);
        LinearLayout row = null;
        for (int i = 0; i < ids.size(); i++) {
            if (i % 2 == 0) {
                row = new LinearLayout(h);
                caixaFix.addView(row, h.margem(10));
            }
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, -2, 1);
            if (i % 2 == 1) lp.leftMargin = 10 * d;
            row.addView(mini(ids.get(i)), lp);
        }
        if (ids.size() % 2 == 1 && row != null) {
            View vazio = adicionar();
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, -1, 1);
            lp.leftMargin = 10 * d;
            row.addView(vazio, lp);
        } else {
            caixaFix.addView(adicionar(), h.margem(10));
        }
    }

    View adicionar() {
        LinearLayout a = h.cartao();
        a.setGravity(Gravity.CENTER);
        TextView t = h.texto(I18n.t("+  Adicionar gráfico"), 14, Tema.texto2);
        t.setTypeface(h.medio);
        t.setGravity(Gravity.CENTER);
        t.setPadding(0, 10 * d, 0, 10 * d);
        a.addView(t);
        a.setOnClickListener(v -> editarFixados());
        return a;
    }

    View mini(String id) {
        Object[] inf = info(id);
        LinearLayout k = h.cartao();
        k.setPadding(14 * d, 12 * d, 14 * d, 12 * d);
        TextView n = h.texto((String) inf[1], 12, Tema.texto2);
        n.setTypeface(h.medio);
        n.setSingleLine(true);
        n.setEllipsize(android.text.TextUtils.TruncateAt.END);
        k.addView(n);
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        String tipo = (String) inf[3];
        int cor = (Integer) inf[4];
        if (tipo.equals("foco")) {
            double[] z = zonas(h, hoje.minusDays(29), 30);
            double tot = z[1] + z[2] + z[3] + z[4] + z[5];
            double baixo = z[1] + z[2], alto = z[3], ana = z[4] + z[5];
            TextView v = h.texto(tot <= 0 ? "—" : Math.round(100 * baixo / tot) + "%", 22, Tema.texto);
            v.setTypeface(h.negrito);
            k.addView(v, h.margem(4));
            k.addView(h.texto(tot <= 0 ? I18n.t("sem treinos em 30 dias") : I18n.t("aeróbico leve · 30 dias"), 11, Tema.texto3));
            Foco f = new Foco(h);
            f.definir(baixo, alto, ana);
            LinearLayout.LayoutParams fp = new LinearLayout.LayoutParams(-1, 34 * d);
            fp.topMargin = 8 * d;
            k.addView(f, fp);
        } else {
            double[] s = serie(h, id, hoje.minusDays(29), 30);
            double[] s7 = Arrays.copyOfRange(s, 23, 30);
            double val = resumir(s7, tipo);
            TextView v = h.texto(valorTexto(val, (String) inf[2]), 22, Tema.texto);
            v.setTypeface(h.negrito);
            v.setSingleLine(true);
            k.addView(v, h.margem(4));
            k.addView(h.texto(tipo.equals("soma") ? I18n.t("últimos 7 dias") : tipo.equals("max") ? I18n.t("melhor em 7 dias") : I18n.t("média de 7 dias"), 11, Tema.texto3));
            Mini m = new Mini(h, cor, tipo.equals("soma"));
            m.definir(s);
            LinearLayout.LayoutParams mp = new LinearLayout.LayoutParams(-1, 34 * d);
            mp.topMargin = 8 * d;
            k.addView(m, mp);
        }
        k.setContentDescription((String) inf[1]);
        k.setOnClickListener(v -> { if (h.telaAberta == null) new FitGrafico(h, id).abrir(); });
        return k;
    }

    void editarFixados() {
        List<String> atuais = fixados(h);
        String[] nomes = new String[CATALOGO.length + 1];
        boolean[] marc = new boolean[CATALOGO.length + 1];
        for (int i = 0; i < CATALOGO.length; i++) { nomes[i] = (String) CATALOGO[i][1]; marc[i] = atuais.contains((String) CATALOGO[i][0]); }
        nomes[CATALOGO.length] = I18n.t("Exercício de força…");
        new android.app.AlertDialog.Builder(h).setTitle(I18n.t("Gráficos fixados"))
            .setMultiChoiceItems(nomes, marc, (dl, i, sel) -> {
                if (i == CATALOGO.length) {
                    ((android.app.AlertDialog) dl).getListView().setItemChecked(i, false);
                    marc[i] = false;
                    dl.dismiss();
                    escolherExercicio();
                }
            })
            .setPositiveButton(I18n.t("Salvar"), (dl, x) -> {
                List<String> novos = new ArrayList<>();
                for (String a : atuais) {      // mantém a ordem dos que continuam
                    int i = indice(a);
                    if (i < 0 || marc[i]) novos.add(a);
                }
                for (int i = 0; i < CATALOGO.length; i++) if (marc[i] && !novos.contains((String) CATALOGO[i][0])) novos.add((String) CATALOGO[i][0]);
                salvarFixados(h, novos);
                pintarFixados();
            }).setNegativeButton(I18n.t("Cancelar"), null).show();
    }

    static int indice(String id) {
        for (int i = 0; i < CATALOGO.length; i++) if (CATALOGO[i][0].equals(id)) return i;
        return -1;
    }

    void escolherExercicio() {
        Map<String, List<double[]>> pr = Musculacao.progresso(h);
        if (pr.isEmpty()) {
            new android.app.AlertDialog.Builder(h).setTitle(I18n.t("Nenhum exercício ainda"))
                .setMessage(I18n.t("Registre um treino em Força (com séries) e o exercício aparece aqui.")).setPositiveButton("OK", null).show();
            return;
        }
        List<String> ex = new ArrayList<>(pr.keySet());
        ex.sort(String::compareToIgnoreCase);
        new android.app.AlertDialog.Builder(h).setTitle(I18n.t("Exercício")).setItems(ex.toArray(new String[0]), (dl, i) -> {
            String nome = ex.get(i);
            String[] ms = new String[METRICAS_EX.length];
            for (int j = 0; j < ms.length; j++) ms[j] = METRICAS_EX[j][1];
            new android.app.AlertDialog.Builder(h).setTitle(nome).setItems(ms, (dl2, j) -> {
                List<String> l = fixados(h);
                String id = "ex:" + METRICAS_EX[j][0] + ":" + nome;
                if (!l.contains(id)) l.add(id);
                salvarFixados(h, l);
                pintarFixados();
            }).show();
        }).show();
    }

    // Mini gráfico de 30 dias, sem eixos (barras para somas, linha para médias)
    static class Mini extends View {
        double[] v = new double[0];
        final int cor;
        final boolean barras;
        final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        final android.graphics.Path linha = new android.graphics.Path();

        Mini(Context c, int cor, boolean barras) { super(c); this.cor = cor; this.barras = barras; }

        void definir(double[] v) { this.v = v; invalidate(); }

        @Override
        protected void onDraw(Canvas c) {
            float d = getResources().getDisplayMetrics().density, w = getWidth(), hh = getHeight();
            double min = Double.MAX_VALUE, max = -Double.MAX_VALUE;
            int n = 0;
            for (double x : v) if (!Double.isNaN(x)) { min = Math.min(min, x); max = Math.max(max, x); n++; }
            if (n == 0) {
                p.setColor(Tema.trilho);
                c.drawRect(0, hh - 2 * d, w, hh, p);
                return;
            }
            if (barras) {
                float passo = w / v.length, larg = Math.max(2 * d, passo * 0.6f);
                for (int i = 0; i < v.length; i++) {
                    double x = v[i];
                    float alt = Double.isNaN(x) || max <= 0 ? 2 * d : (float) Math.max(2 * d, hh * x / max);
                    p.setColor(Double.isNaN(x) || x <= 0 ? Tema.trilho : i >= v.length - 7 ? cor : Tema.comAlfa(cor, 0x80));
                    c.drawRoundRect(passo * i + (passo - larg) / 2, hh - alt, passo * i + (passo + larg) / 2, hh, d, d, p);
                }
                return;
            }
            double folga = Math.max((max - min) * 0.2, 0.5);
            min -= folga; max += folga;
            linha.reset();
            boolean prim = true;
            float ux = 0, uy = 0;
            for (int i = 0; i < v.length; i++) {
                if (Double.isNaN(v[i])) continue;
                float x = v.length == 1 ? w / 2 : 3 * d + (w - 6 * d) * i / (v.length - 1f);
                float y = (float) (hh - 3 * d - (hh - 6 * d) * (v[i] - min) / (max - min));
                if (prim) { linha.moveTo(x, y); prim = false; } else linha.lineTo(x, y);
                ux = x; uy = y;
            }
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeWidth(2 * d);
            p.setStrokeJoin(Paint.Join.ROUND);
            p.setStrokeCap(Paint.Cap.ROUND);
            p.setColor(cor);
            c.drawPath(linha, p);
            p.setStyle(Paint.Style.FILL);
            c.drawCircle(ux, uy, 3 * d, p);
        }
    }

    // Barra única dividida: aeróbico leve (Z1–2), aeróbico alto (Z3), anaeróbico (Z4–5)
    static class Foco extends View {
        double a, b, c3;
        final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        boolean legenda;

        Foco(Context c) { super(c); }

        void definir(double baixo, double alto, double ana) { a = baixo; b = alto; c3 = ana; invalidate(); }

        @Override
        protected void onDraw(Canvas c) {
            float d = getResources().getDisplayMetrics().density, w = getWidth();
            float alt = 10 * d, y = legenda ? 4 * d : getHeight() / 2f - alt / 2;
            double tot = a + b + c3;
            p.setColor(Tema.trilho);
            c.drawRoundRect(0, y, w, y + alt, alt / 2, alt / 2, p);
            if (tot <= 0) return;
            int[] cores = {0xFF5BC8A0, 0xFFF5C344, 0xFFFF5A5F};
            double[] vs = {a, b, c3};
            float x = 0;
            c.save();
            android.graphics.Path clip = new android.graphics.Path();
            clip.addRoundRect(0, y, w, y + alt, alt / 2, alt / 2, android.graphics.Path.Direction.CW);
            c.clipPath(clip);
            for (int i = 0; i < 3; i++) {
                float lw = (float) (w * vs[i] / tot);
                p.setColor(cores[i]);
                c.drawRect(x, y, x + lw, y + alt, p);
                x += lw;
            }
            c.restore();
            if (legenda) {
                String[] nomes = {I18n.t("Leve"), I18n.t("Alto"), I18n.t("Anaeróbico")};
                p.setTextSize(11 * d);
                float lx = 0;
                for (int i = 0; i < 3; i++) {
                    p.setColor(cores[i]);
                    c.drawCircle(lx + 4 * d, y + alt + 14 * d, 4 * d, p);
                    p.setColor(Tema.texto2);
                    String s = nomes[i] + " " + Math.round(100 * vs[i] / tot) + "%";
                    c.drawText(s, lx + 12 * d, y + alt + 18 * d, p);
                    lx += p.measureText(s) + 26 * d;
                }
            }
        }
    }
}

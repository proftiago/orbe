package dev.orbe.health;

import android.content.Context;
import android.health.connect.datatypes.ExerciseSessionRecord;
import android.health.connect.datatypes.ExerciseSessionType;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.TreeMap;

// Carga cardio (batimentos), carga muscular (treinos de força) e o frescor de
// cada grupo muscular. Treinos de força vêm do app Health (musculação,
// calistenia, HIIT, pilates) ou são registrados à mão; em cada um você marca
// os grupos trabalhados e a intensidade. Guardado em files/forca.json.
class Forca {
    static final String[] GRUPOS = {"Peito", "Costas", "Ombros", "Braços", "Pernas", "Glúteos", "Core"};
    static final String[] INTENSIDADES = {"Leve", "Moderada", "Pesada"};

    static final class Sessao {
        String id;              // início em epoch ms (Health) ou I18n.t("m…") (manual)
        Instant inicio;
        long minutos;
        int intensidade = 2;    // 1 leve, 2 moderada, 3 pesada
        final List<String> grupos = new ArrayList<>();
        boolean manual, marcada, registrada;   // registrada = treino com séries da tela Força
        String nome;

        double pontos() { return minutos * intensidade; }
    }

    static boolean ehForca(ExerciseSessionRecord e) {
        int t = e.getExerciseType();
        if (t == ExerciseSessionType.EXERCISE_SESSION_TYPE_STRENGTH_TRAINING || t == ExerciseSessionType.EXERCISE_SESSION_TYPE_WEIGHTLIFTING
            || t == ExerciseSessionType.EXERCISE_SESSION_TYPE_CALISTHENICS || t == ExerciseSessionType.EXERCISE_SESSION_TYPE_HIGH_INTENSITY_INTERVAL_TRAINING
            || t == ExerciseSessionType.EXERCISE_SESSION_TYPE_PILATES) return true;
        String n = e.getTitle() == null ? "" : e.getTitle().toString().toLowerCase(Locale.ROOT);
        return n.contains("weight") || n.contains("strength") || n.contains("muscula") || n.contains("hiit") || n.contains("crossfit");
    }

    // ---- guardar ----

    static JSONObject ler(Context c) {
        try {
            File f = new File(c.getFilesDir(), "forca.json");
            if (f.exists()) return new JSONObject(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONObject();
    }

    static void salvar(Context c, JSONObject o) {
        try {
            Files.write(new File(c.getFilesDir(), "forca.json").toPath(), o.toString().getBytes(StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
    }

    static void guardar(Context c, Sessao s) {
        JSONObject o = ler(c);
        try {
            JSONObject x = new JSONObject();
            x.put("inicio", s.inicio.toEpochMilli()).put("min", s.minutos).put("int", s.intensidade)
                .put("grupos", new JSONArray(s.grupos)).put("manual", s.manual).put("nome", s.nome);
            o.put(s.id, x);
        } catch (Exception ignored) {
        }
        salvar(c, o);
    }

    static void apagar(Context c, String id) {
        JSONObject o = ler(c);
        o.remove(id);
        salvar(c, o);
    }

    // Todas as sessões de força dos últimos 'dias': as do Health (com o que você marcou) + as manuais
    static List<Sessao> sessoes(Context c, Dia.Fonte f, int dias) {
        JSONObject o = ler(c);
        List<Sessao> l = new ArrayList<>();
        LocalDate desde = LocalDate.now(Dia.FUSO).minusDays(dias);
        for (java.util.Map.Entry<LocalDate, List<ExerciseSessionRecord>> e : f.exercicios.entrySet()) {
            if (e.getKey().isBefore(desde)) continue;
            for (ExerciseSessionRecord r : e.getValue()) {
                if (!ehForca(r)) continue;
                Sessao s = new Sessao();
                s.id = String.valueOf(r.getStartTime().toEpochMilli());
                s.inicio = r.getStartTime();
                s.minutos = Math.max(1, Duration.between(r.getStartTime(), r.getEndTime()).toMinutes());
                s.nome = Dia.traduzir(r.getTitle() != null && r.getTitle().length() > 0 ? r.getTitle().toString() : I18n.t("Treino de força"));
                JSONObject x = o.optJSONObject(s.id);
                if (x != null) preencher(s, x);
                l.add(s);
            }
        }
        for (java.util.Iterator<String> it = o.keys(); it.hasNext(); ) {
            String k = it.next();
            JSONObject x = o.optJSONObject(k);
            if (x == null || !x.optBoolean("manual")) continue;
            Sessao s = new Sessao();
            s.id = k;
            s.inicio = Instant.ofEpochMilli(x.optLong("inicio"));
            if (Dia.dia(s.inicio).isBefore(desde)) continue;
            s.minutos = x.optLong("min");
            s.manual = true;
            s.nome = x.optString("nome", "Musculação");
            preencher(s, x);
            l.add(s);
        }
        l.addAll(Musculacao.paraForca(c, dias));
        l.sort((a, b) -> b.inicio.compareTo(a.inicio));
        return l;
    }

    static void preencher(Sessao s, JSONObject x) {
        s.intensidade = x.optInt("int", 2);
        JSONArray g = x.optJSONArray("grupos");
        if (g != null) for (int i = 0; i < g.length(); i++) s.grupos.add(g.optString(i));
        s.marcada = true;
    }

    // Pontos de carga muscular de um dia (para o histórico)
    static double pontosDoDia(List<Sessao> l, LocalDate d) {
        double p = 0;
        for (Sessao s : l) if (Dia.dia(s.inicio).equals(d)) p += s.pontos();
        return p;
    }

    // Frescor 0–100 de cada grupo: cada treino cansa o grupo e o cansaço some em 48 h (72 h se pesado)
    static double[] frescor(List<Sessao> l) {
        double[] fadiga = new double[GRUPOS.length];
        Instant agora = Instant.now();
        for (Sessao s : l) {
            double horas = Duration.between(s.inicio, agora).toMinutes() / 60.0;
            double recup = s.intensidade >= 3 ? 72 : 48;
            if (horas >= recup) continue;
            double resto = 1 - horas / recup;
            List<String> gs = s.grupos.isEmpty() ? java.util.Arrays.asList(GRUPOS) : s.grupos;
            double peso = s.grupos.isEmpty() ? 0.5 : 1;          // sem marcar: corpo todo, mais leve em cada grupo
            for (String g : gs) {
                int i = java.util.Arrays.asList(GRUPOS).indexOf(g);
                if (i >= 0) fadiga[i] += 0.5 * s.pontos() * peso * resto;
            }
        }
        double[] fr = new double[GRUPOS.length];
        for (int i = 0; i < fr.length; i++) fr[i] = Dia.clamp(100 - fadiga[i], 0, 100);
        return fr;
    }

    // Carga da semana contra a média das 4 semanas: está aumentando, mantendo ou destreinando?
    static final class Carga {
        double semana, mediaSemanal;
        int dias;
        String estado, explica;
    }

    static Carga carga(TreeMap<LocalDate, JSONObject> hist, String chave) {
        Carga c = new Carga();
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        double s7 = 0, s28 = 0;
        for (int i = 0; i < 28; i++) {
            JSONObject o = hist == null ? null : hist.get(hoje.minusDays(i));
            if (o == null || !o.has(chave)) continue;
            double v = o.optDouble(chave, 0);
            if (i < 7) s7 += v;
            s28 += v;
            c.dias++;
        }
        c.semana = s7;
        c.mediaSemanal = s28 / Math.max(1, Math.min(4, c.dias / 7.0));
        if (c.dias < 14) {
            c.estado = "Calibrando";
            c.explica = I18n.t("Preciso de 2 semanas de dados para comparar (tenho ") + c.dias + I18n.t(" dias).");
            return c;
        }
        double r = c.mediaSemanal <= 0 ? 0 : s7 / c.mediaSemanal;
        if (r < 0.8) { c.estado = "Destreinando"; c.explica = "Esta semana está abaixo do seu normal."; }
        else if (r <= 1.3) { c.estado = "Na medida"; c.explica = "Carga parecida com as últimas semanas: bom para evoluir sem exagero."; }
        else if (r <= 1.5) { c.estado = "Subindo rápido"; c.explica = "Bem acima do seu normal. Cuide do sono e da recuperação."; }
        else { c.estado = "Risco de exagero"; c.explica = "Muito acima do normal: maior risco de lesão. Considere um dia leve."; }
        return c;
    }

    // ---- telas ----

    // Cartão das duas cargas (cardio e muscular)
    static View cartaoCargas(Health h, TreeMap<LocalDate, JSONObject> hist) {
        int d = h.d;
        LinearLayout k = h.cartao();
        TextView t = h.texto(I18n.t("Carga de treino"), 17, Tema.texto);
        t.setTypeface(h.medio);
        k.addView(t);
        k.addView(h.texto(I18n.t("Últimos 7 dias contra a média das últimas 4 semanas"), 12, Tema.texto3));
        Carga cc = carga(hist, "carga"), cm = carga(hist, "musc");
        k.addView(linhaCarga(h, I18n.t("Cardio"), cc, Tema.ESFORCO), h.margem(14));
        k.addView(linhaCarga(h, I18n.t("Muscular"), cm, Tema.AZUL), h.margem(14));
        // barras dos últimos 28 dias (cardio)
        double[] v = new double[28];
        String[] rot = new String[28];
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        double max = 1;
        for (int i = 0; i < 28; i++) {
            LocalDate dd = hoje.minusDays(27 - i);
            JSONObject o = hist == null ? null : hist.get(dd);
            v[i] = o == null || !o.has("carga") ? Double.NaN : o.optDouble("carga") + o.optDouble("musc", 0);
            if (!Double.isNaN(v[i])) max = Math.max(max, v[i]);
            rot[i] = String.valueOf(dd.getDayOfMonth());
        }
        Barras b = new Barras(h, Tema.ESFORCO);
        b.definir(v, rot, max * 1.1);
        LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-1, 110 * d);
        bp.topMargin = 12 * d;
        k.addView(b, bp);
        k.addView(h.texto(I18n.t("Carga diária (cardio + muscular), últimos 28 dias"), 11, Tema.texto3));
        return k;
    }

    static View linhaCarga(Health h, String nome, Carga c, int cor) {
        LinearLayout l = new LinearLayout(h);
        l.setOrientation(LinearLayout.VERTICAL);
        LinearLayout lin = new LinearLayout(h);
        lin.setGravity(Gravity.CENTER_VERTICAL);
        lin.addView(h.texto(nome, 15, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
        int corEstado = c.estado.equals("Na medida") ? Tema.RECUPERACAO : c.estado.equals("Calibrando") ? Tema.texto3
            : c.estado.equals("Destreinando") ? Tema.AZUL : c.estado.equals("Subindo rápido") ? Tema.ENERGIA : Tema.VERMELHO;
        TextView e = h.texto(c.estado, 13, Tema.tinta(corEstado));
        e.setTypeface(h.medio);
        e.setPadding(10 * h.d, 4 * h.d, 10 * h.d, 4 * h.d);
        e.setBackground(h.fundoCor(Tema.comAlfa(corEstado, 0x26), 12));
        lin.addView(e);
        l.addView(lin);
        l.addView(h.texto(String.format(Locale.ROOT, "%.0f pontos na semana · média %.0f · %s", c.semana, c.mediaSemanal, c.explica), 12, Tema.texto3));
        return l;
    }

    // Cartão dos músculos: frescor de cada grupo + treinos de força para marcar
    static View cartaoMusculos(Health h, Dia.Fonte f, Runnable refazer) {
        int d = h.d;
        List<Sessao> l = sessoes(h, f, 14);
        LinearLayout k = h.cartao();
        TextView t = h.texto(I18n.t("Músculos"), 17, Tema.texto);
        t.setTypeface(h.medio);
        k.addView(t);
        k.addView(h.texto(I18n.t("Frescor de cada grupo: 100% = recuperado. Cada treino cansa o grupo por 48 h (72 h se pesado)."), 12, Tema.texto3));
        double[] fr = frescor(l);
        for (int i = 0; i < GRUPOS.length; i++) {
            LinearLayout lin = new LinearLayout(h);
            lin.setGravity(Gravity.CENTER_VERTICAL);
            TextView n = h.texto(GRUPOS[i], 14, Tema.texto);
            lin.addView(n, new LinearLayout.LayoutParams(78 * d, -2));
            FrameLayout trilho = new FrameLayout(h);
            trilho.setBackground(h.fundoCor(Tema.trilho, 4));
            View b = new View(h);
            int cor = fr[i] >= 80 ? Tema.RECUPERACAO : fr[i] >= 50 ? Tema.ENERGIA : Tema.VERMELHO;
            b.setBackground(h.fundoCor(cor, 4));
            trilho.addView(b, new FrameLayout.LayoutParams(0, -1));
            double fi = fr[i];
            trilho.post(() -> { b.getLayoutParams().width = (int) Math.round(trilho.getWidth() * fi / 100); b.requestLayout(); });
            lin.addView(trilho, new LinearLayout.LayoutParams(0, 8 * d, 1));
            TextView v = h.texto(Math.round(fr[i]) + "%", 13, Tema.texto2);
            v.setGravity(Gravity.END);
            lin.addView(v, new LinearLayout.LayoutParams(46 * d, -2));
            k.addView(lin, h.margem(i == 0 ? 14 : 10));
        }
        k.addView(h.separador(), h.margem(14));
        TextView st = h.texto(I18n.t("Treinos de força (14 dias)"), 13, Tema.texto3);
        st.setPadding(0, 10 * d, 0, 0);
        k.addView(st);
        if (l.isEmpty()) k.addView(h.texto(I18n.t("Nenhum ainda. Registre abaixo quando fizer musculação."), 13, Tema.texto2), h.margem(6));
        for (Sessao s : l) {
            LinearLayout lin = new LinearLayout(h);
            lin.setGravity(Gravity.CENTER_VERTICAL);
            lin.setPadding(0, 10 * d, 0, 0);
            LinearLayout e = new LinearLayout(h);
            e.setOrientation(LinearLayout.VERTICAL);
            TextView n = h.texto(s.nome + " · " + Health.horas(s.minutos), 14, Tema.texto);
            n.setTypeface(h.medio);
            e.addView(n);
            String sub = Dia.dia(s.inicio).format(java.time.format.DateTimeFormatter.ofPattern("dd/MM")) + " às " + Dia.hora(s.inicio)
                + " · " + INTENSIDADES[s.intensidade - 1].toLowerCase(Locale.ROOT)
                + (s.grupos.isEmpty() ? (s.marcada ? I18n.t(" · corpo todo") : I18n.t(" · toque para marcar os músculos")) : " · " + String.join(", ", s.grupos));
            e.addView(h.texto(sub, 12, s.marcada || s.manual ? Tema.texto3 : Tema.ENERGIA));
            lin.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
            lin.setOnClickListener(v -> {
                if (s.registrada) Toast.makeText(h, I18n.t("Treino registrado com séries: veja na tela Força"), Toast.LENGTH_SHORT).show();
                else editar(h, s, refazer);
            });
            k.addView(lin);
        }
        TextView series = h.botao(I18n.t("Treinar com séries (Força)"));
        series.setOnClickListener(v -> { if (h.detalheAberto != null) h.detalheAberto.fechar(); new Musculacao(h).abrir(); });
        k.addView(series, h.margem(14));
        TextView novo = h.texto(I18n.t("+  Só anotar (sem séries)"), 14, Tema.texto);
        novo.setTypeface(h.medio);
        novo.setGravity(Gravity.CENTER);
        novo.setPadding(0, 12 * d, 0, 12 * d);
        novo.setBackground(h.fundoCor(Tema.trilho, 18));
        novo.setOnClickListener(v -> {
            Sessao s = new Sessao();
            s.id = "m" + System.currentTimeMillis();
            s.inicio = Instant.now().minus(Duration.ofMinutes(45));
            s.minutos = 45;
            s.manual = true;
            s.nome = I18n.t("Musculação");
            editar(h, s, refazer);
        });
        k.addView(novo, h.margem(8));
        return k;
    }

    // Folha para marcar grupos, intensidade (e duração, se manual)
    static void editar(Health h, Sessao s, Runnable refazer) {
        int d = h.d;
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(22 * d, 8 * d, 22 * d, 0);
        List<String> grupos = new ArrayList<>(s.grupos);
        int[] intensidade = {s.intensidade};
        long[] minutos = {s.minutos};
        c.addView(h.texto(I18n.t("Grupos trabalhados"), 13, Tema.texto3));
        LinearLayout linha = null;
        List<TextView> chips = new ArrayList<>();
        for (int i = 0; i < GRUPOS.length; i++) {
            if (i % 3 == 0) { linha = new LinearLayout(h); c.addView(linha, h.margem(8)); }
            String g = GRUPOS[i];
            TextView ch = h.texto(g, 13, 0);
            ch.setGravity(Gravity.CENTER);
            ch.setPadding(0, 9 * d, 0, 9 * d);
            chips.add(ch);
            Runnable pintar = () -> {
                boolean on = grupos.contains(g);
                ch.setTextColor(on ? Tema.textoBotao : Tema.texto);
                ch.setBackground(h.fundoCor(on ? Tema.botao : Tema.trilho, 12));
            };
            pintar.run();
            ch.setOnClickListener(v -> { if (!grupos.remove(g)) grupos.add(g); pintar.run(); });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
            if (i % 3 != 0) p.leftMargin = 6 * d;
            linha.addView(ch, p);
        }
        TextView ti = h.texto(I18n.t("Intensidade"), 13, Tema.texto3);
        ti.setPadding(0, 16 * d, 0, 0);
        c.addView(ti);
        LinearLayout li = new LinearLayout(h);
        TextView[] bi = new TextView[3];
        for (int i = 0; i < 3; i++) {
            final int n = i + 1;
            bi[i] = h.texto(INTENSIDADES[i], 13, 0);
            bi[i].setGravity(Gravity.CENTER);
            bi[i].setPadding(0, 9 * d, 0, 9 * d);
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
            if (i > 0) p.leftMargin = 6 * d;
            li.addView(bi[i], p);
            bi[i].setOnClickListener(v -> {
                intensidade[0] = n;
                for (int j = 0; j < 3; j++) { bi[j].setTextColor(j == n - 1 ? Tema.textoBotao : Tema.texto); bi[j].setBackground(h.fundoCor(j == n - 1 ? Tema.botao : Tema.trilho, 12)); }
            });
        }
        bi[intensidade[0] - 1].callOnClick();
        c.addView(li, h.margem(8));
        TextView dur = null;
        if (s.manual) {
            dur = h.texto("", 13, Tema.texto3);
            dur.setPadding(0, 16 * d, 0, 0);
            c.addView(dur);
            LinearLayout ld = new LinearLayout(h);
            TextView finalDur = dur;
            Runnable mostrar = () -> finalDur.setText(I18n.t("Duração: ") + Health.horas(minutos[0]));
            mostrar.run();
            for (int m : new int[]{-15, -5, 5, 15}) {
                TextView b = h.texto((m > 0 ? "+" : "") + m + I18n.t(" min"), 13, Tema.texto);
                b.setGravity(Gravity.CENTER);
                b.setPadding(0, 9 * d, 0, 9 * d);
                b.setBackground(h.fundoCor(Tema.trilho, 12));
                b.setOnClickListener(v -> { minutos[0] = Math.max(5, Math.min(240, minutos[0] + m)); mostrar.run(); });
                LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
                if (m != -15) p.leftMargin = 6 * d;
                ld.addView(b, p);
            }
            c.addView(ld, h.margem(8));
        }
        android.app.AlertDialog.Builder b = new android.app.AlertDialog.Builder(h)
            .setTitle(s.nome).setView(c)
            .setPositiveButton(I18n.t("Salvar"), (dl, w) -> {
                s.grupos.clear();
                s.grupos.addAll(grupos);
                s.intensidade = intensidade[0];
                if (s.manual) {
                    s.minutos = minutos[0];
                    if (!ler(h).has(s.id)) s.inicio = Instant.now().minus(Duration.ofMinutes(s.minutos));   // novo: terminou agora
                }
                guardar(h, s);
                refazer.run();
            })
            .setNegativeButton(I18n.t("Cancelar"), null);
        if (s.manual && ler(h).has(s.id)) b.setNeutralButton("Apagar", (dl, w) -> { apagar(h, s.id); refazer.run(); });
        b.show();
    }
}

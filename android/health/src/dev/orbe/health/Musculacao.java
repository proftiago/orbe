package dev.orbe.health;

import android.app.AlertDialog;
import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.view.animation.DecelerateInterpolator;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.Instant;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

// Musculação (no estilo do Strength Builder): treino com séries de carga e
// repetições, descanso cronometrado, rotinas que repetem a carga da última vez,
// progresso por exercício (1RM estimado, recordes), séries por grupo, calendário
// e calculadora de anilhas. Tudo em files/musculacao.json:
// {"sessoes":[{id, fim, nome, exercicios:[{nome, series:[{kg, reps}]}]}], "rotinas":[{nome, exercicios:[{nome, series, reps}]}]}
class Musculacao {
    static final int DESCANSO_PADRAO = 90;

    // ---- dados ----

    static JSONObject ler(Context c) {
        try {
            File f = new File(c.getFilesDir(), "musculacao.json");
            if (f.exists()) return new JSONObject(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONObject();
    }

    static void salvar(Context c, JSONObject o) {
        try { Files.write(new File(c.getFilesDir(), "musculacao.json").toPath(), o.toString().getBytes(StandardCharsets.UTF_8)); } catch (Exception ignored) { }
    }

    static JSONArray sessoes(Context c) {
        JSONArray a = ler(c).optJSONArray("sessoes");
        return a == null ? new JSONArray() : a;
    }

    // Rotinas prontas (só aparecem enquanto você não cria as suas)
    static JSONArray padroes() {
        String[][] r = {
            {"Corpo inteiro A · halteres", "Agachamento goblet;Supino no chão com halteres;Remada unilateral com halter;Desenvolvimento com halteres;Prancha"},
            {"Corpo inteiro B · halteres", "Stiff com halteres;Avanço (passada);Flexão de braço;Remada curvada com halteres;Rosca martelo;Tríceps francês"},
            {"Superiores · academia", "Supino reto com barra;Puxada frontal;Desenvolvimento com halteres;Remada baixa na polia;Rosca direta com barra;Tríceps na polia (corda)"},
            {"Inferiores · academia", "Agachamento livre;Leg press;Mesa flexora;Cadeira extensora;Elevação de quadril com barra;Panturrilha em pé"},
            {"Peso corporal · 30 min", "Agachamento livre sem peso;Flexão de braço;Remada invertida;Avanço sem peso;Ponte de glúteo;Prancha;Mountain climber"},
        };
        JSONArray a = new JSONArray();
        try {
            for (String[] x : r) {
                JSONArray ex = new JSONArray();
                for (String n : x[1].split(";")) ex.put(new JSONObject().put("nome", n).put("series", 3).put("reps", Exercicios.semCarga(n) || n.equals("Prancha") ? "12" : "8-12"));
                a.put(new JSONObject().put("nome", x[0]).put("exercicios", ex).put("pronta", true));
            }
        } catch (Exception ignored) {
        }
        return a;
    }

    // As 4 rotinas FST-7 (A–D), sem dia fixo: você escolhe qual fazer. Entram uma vez (marca fst7_4).
    static final String[][] FST7_4 = {
        {"FST-7 A · Peito e Tríceps", "Supino inclinado com halteres:3:8-12;Crucifixo reto na máquina:3:8-12;Supino reto sentado na máquina:3:8-12;Crucifixo declinado no crossover:7:8-12;Tríceps coice com corda na polia:3:8-12;Tríceps na paralela (máquina):3:8-12;Tríceps na polia (corda):7:8-12"},
        {"FST-7 B · Costas e Trapézio", "Puxada supinada fechada:3:8-12;Remada curvada pronada com barra:3:8-12;Levantamento terra:3:8-12;Remada baixa com triângulo:7:8-12;Encolhimento com halteres:7:8-12"},
        {"FST-7 C · Pernas e Abdômen", "Cadeira extensora:3:8-12;Mesa flexora:3:8-12;Agachamento no smith:3:8-12;Agachamento hack:3:8-12;Leg press 45°:7:8-12;Abdominal elevação de pernas na paralela:3:8-12;Abdominal ajoelhado no crossover:7:8-12"},
        {"FST-7 D · Ombro e Bíceps", "Desenvolvimento sentado no smith:3:8-12;Elevação frontal com rotação:3:8-12;Elevação lateral:3:8-12;Elevação lateral sentado:7:8-12;Rosca direta com halteres:3:8-12;Rosca Scott unilateral:3:8-12;Rosca direta com barra W:7:8-12"},
    };

    static void semearFst7(Context c) {
        JSONObject o = ler(c);
        if (o.optBoolean("fst7_4")) return;
        try {
            JSONArray atuais = o.optJSONArray("rotinas");
            JSONArray novas = new JSONArray();
            if (atuais != null) for (int i = 0; i < atuais.length(); i++) novas.put(atuais.get(i));
            for (String[] r : FST7_4) {
                JSONArray ex = new JSONArray();
                for (String item : r[1].split(";")) {
                    String[] x = item.split(":");
                    int series = Integer.parseInt(x[1]);
                    ex.put(new JSONObject().put("nome", x[0]).put("series", series).put("reps", x[2])
                        .put("descanso", series >= 7 ? Programas.DESCANSO_FST7 : DESCANSO_PADRAO));
                }
                novas.put(new JSONObject().put("nome", r[0]).put("exercicios", ex));
            }
            o.put("rotinas", novas);
            o.put("fst7_4", true);
            salvar(c, o);
        } catch (Exception ignored) {
        }
    }

    static JSONArray rotinas(Context c) {
        JSONArray a = ler(c).optJSONArray("rotinas");
        return a == null || a.length() == 0 ? padroes() : a;
    }

    static void salvarRotinas(Context c, JSONArray rot) {
        JSONObject o = ler(c);
        try { o.put("rotinas", rot); } catch (Exception ignored) { }
        salvar(c, o);
    }

    // Séries da última vez que fez o exercício (para preencher a rotina)
    static JSONArray ultimo(Context c, String exercicio) {
        JSONArray s = sessoes(c);
        for (int i = s.length() - 1; i >= 0; i--) {
            JSONArray ex = s.optJSONObject(i).optJSONArray("exercicios");
            if (ex != null) for (int j = 0; j < ex.length(); j++)
                if (exercicio.equals(ex.optJSONObject(j).optString("nome"))) return ex.optJSONObject(j).optJSONArray("series");
        }
        return null;
    }

    // 1RM estimado (Epley); só faz sentido até ~12 repetições
    static double e1rm(double kg, int reps) {
        if (kg <= 0 || reps <= 0) return 0;
        return reps == 1 ? kg : kg * (1 + Math.min(reps, 12) / 30.0);
    }

    // Maior 1RM estimado do exercício nos treinos registrados (0 sem histórico)
    static double melhor1rm(Context c, String exercicio) {
        double m = 0;
        List<double[]> l = progresso(c).get(exercicio);
        if (l != null) for (double[] x : l) m = Math.max(m, x[1]);
        return m;
    }

    // Por exercício: lista de {data, melhor 1RM, carga máx, volume}
    static Map<String, List<double[]>> progresso(Context c) {
        Map<String, List<double[]>> m = new HashMap<>();
        JSONArray s = sessoes(c);
        for (int i = 0; i < s.length(); i++) {
            JSONObject se = s.optJSONObject(i);
            JSONArray ex = se.optJSONArray("exercicios");
            if (ex == null) continue;
            for (int j = 0; j < ex.length(); j++) {
                JSONObject e = ex.optJSONObject(j);
                JSONArray ss = e.optJSONArray("series");
                double best = 0, max = 0, vol = 0, reps = 0;
                if (ss != null) for (int k = 0; k < ss.length(); k++) {
                    double kg = ss.optJSONObject(k).optDouble("kg", 0);
                    int r = ss.optJSONObject(k).optInt("reps", 0);
                    best = Math.max(best, e1rm(kg, r));
                    max = Math.max(max, kg);
                    vol += kg * r;
                    reps += r;
                }
                m.computeIfAbsent(e.optString("nome"), k -> new ArrayList<>()).add(new double[]{se.optLong("id"), best, max, vol, reps});
            }
        }
        return m;
    }

    // Séries por grupo muscular nas últimas 4 semanas (índice 3 = esta semana)
    static Map<String, int[]> seriesPorGrupo(Context c) {
        Map<String, int[]> m = new HashMap<>();
        for (String g : Forca.GRUPOS) m.put(g, new int[4]);
        LocalDate hoje = LocalDate.now(Dia.FUSO), seg = hoje.minusDays(hoje.getDayOfWeek().getValue() - 1);
        JSONArray s = sessoes(c);
        for (int i = 0; i < s.length(); i++) {
            JSONObject se = s.optJSONObject(i);
            LocalDate d = Dia.dia(Instant.ofEpochMilli(se.optLong("id")));
            long semanas = java.time.temporal.ChronoUnit.WEEKS.between(d.minusDays(d.getDayOfWeek().getValue() - 1), seg);
            if (semanas < 0 || semanas > 3) continue;
            JSONArray ex = se.optJSONArray("exercicios");
            if (ex != null) for (int j = 0; j < ex.length(); j++) {
                JSONObject e = ex.optJSONObject(j);
                int[] v = m.get(Exercicios.grupoDe(e.optString("nome")));
                if (v != null) v[3 - (int) semanas] += e.optJSONArray("series") == null ? 0 : e.optJSONArray("series").length();
            }
        }
        return m;
    }

    // Para o frescor muscular e a carga: cada treino registrado vira uma sessão de força
    static List<Forca.Sessao> paraForca(Context c, int dias) {
        List<Forca.Sessao> l = new ArrayList<>();
        LocalDate desde = LocalDate.now(Dia.FUSO).minusDays(dias);
        JSONArray s = sessoes(c);
        for (int i = 0; i < s.length(); i++) {
            JSONObject se = s.optJSONObject(i);
            Instant ini = Instant.ofEpochMilli(se.optLong("id"));
            if (Dia.dia(ini).isBefore(desde)) continue;
            Forca.Sessao f = new Forca.Sessao();
            f.id = "w" + se.optLong("id");
            f.inicio = ini;
            f.minutos = Math.max(5, (se.optLong("fim") - se.optLong("id")) / 60000);
            f.nome = se.optString("nome", "Musculação");
            f.marcada = true;
            f.registrada = true;
            Set<String> grupos = new LinkedHashSet<>();
            int series = 0;
            JSONArray ex = se.optJSONArray("exercicios");
            if (ex != null) for (int j = 0; j < ex.length(); j++) {
                grupos.add(Exercicios.grupoDe(ex.optJSONObject(j).optString("nome")));
                series += ex.optJSONObject(j).optJSONArray("series") == null ? 0 : ex.optJSONObject(j).optJSONArray("series").length();
            }
            f.grupos.addAll(grupos);
            f.intensidade = series >= 18 ? 3 : series >= 8 ? 2 : 1;
            l.add(f);
        }
        return l;
    }

    // Resumo para a IA: treinos dos últimos 7 dias
    static JSONArray paraIA(Context c) {
        JSONArray r = new JSONArray();
        LocalDate desde = LocalDate.now(Dia.FUSO).minusDays(7);
        JSONArray s = sessoes(c);
        try {
            for (int i = 0; i < s.length(); i++) {
                JSONObject se = s.optJSONObject(i);
                Instant ini = Instant.ofEpochMilli(se.optLong("id"));
                if (Dia.dia(ini).isBefore(desde)) continue;
                JSONArray ex = new JSONArray();
                JSONArray e = se.optJSONArray("exercicios");
                if (e != null) for (int j = 0; j < e.length(); j++) {
                    JSONArray ss = e.optJSONObject(j).optJSONArray("series");
                    StringBuilder b = new StringBuilder();
                    if (ss != null) for (int k = 0; k < ss.length(); k++)
                        b.append(k > 0 ? ", " : "").append(Health.num(ss.optJSONObject(k).optDouble("kg"))).append("×").append(ss.optJSONObject(k).optInt("reps"));
                    ex.put(e.optJSONObject(j).optString("nome") + ": " + b);
                }
                r.put(new JSONObject().put("dia", Dia.dia(ini).toString()).put("nome", se.optString("nome")).put("exercicios", ex));
            }
        } catch (Exception ignored) {
        }
        return r;
    }

    // ---- tela principal ----

    final Health h;
    final int d;
    ScrollView rol;
    LinearLayout corpo;
    LocalDate mes = LocalDate.now(Dia.FUSO).withDayOfMonth(1);

    Musculacao(Health h) { this.h = h; d = h.d; }

    void abrir() {
        rol = new ScrollView(h);
        rol.setVerticalScrollBarEnabled(false);
        rol.setClipToPadding(false);
        rol.setBackground(Fundo.drawable(h));
        rol.setPadding(18 * d, h.topoInset + 8 * d, 18 * d, h.baixoInset + 28 * d);
        corpo = new LinearLayout(h);
        corpo.setOrientation(LinearLayout.VERTICAL);
        rol.addView(corpo);
        montar();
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

    void montar() {
        LinearLayout c = corpo;
        c.removeAllViews();
        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        android.widget.ImageView voltar = h.botaoIcone(R.drawable.ic_voltar);
        voltar.setOnClickListener(v -> fechar());
        topo.addView(voltar, new LinearLayout.LayoutParams(44 * d, 44 * d));
        TextView t = h.tituloTopo(I18n.t("Força"));
        t.setPadding(14 * d, 0, 0, 0);
        topo.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView anilhas = h.texto(I18n.t("Anilhas"), 12, Tema.texto2);
        anilhas.setTypeface(h.medio);
        anilhas.setPadding(12 * d, 7 * d, 12 * d, 7 * d);
        anilhas.setBackground(h.fundoCor(Tema.trilho, 14));
        anilhas.setOnClickListener(v -> calculadoraAnilhas(0));
        topo.addView(anilhas);
        c.addView(topo);

        TextView livre = h.botao(I18n.t("Começar treino livre"));
        livre.setOnClickListener(v -> new Sessao(null).abrir());
        c.addView(livre, h.margem(16));
        c.addView(Programas.cartaoForca(h), h.margem(12));
        c.addView(cartaoRotinas(), h.margem(12));
        c.addView(RelatorioTreino.cartao(h), h.margem(12));
        c.addView(cartaoCalendario(), h.margem(12));
        c.addView(cartaoGrupos(), h.margem(12));
        c.addView(cartaoExercicios(), h.margem(12));
    }

    View cartaoRotinas() {
        LinearLayout k = h.cartao();
        LinearLayout cab = new LinearLayout(h);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = h.tituloCartao(I18n.t("Rotinas"));
        t.setTypeface(h.medio);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView nova = h.texto(I18n.t("+ Nova"), 12, Tema.texto2);
        nova.setTypeface(h.medio);
        nova.setPadding(12 * d, 6 * d, 12 * d, 6 * d);
        nova.setBackground(h.fundoCor(Tema.trilho, 14));
        nova.setOnClickListener(v -> editarRotina(-1));
        cab.addView(nova);
        k.addView(cab);
        k.addView(h.texto(I18n.t("Ao começar, cada exercício já vem com a carga e as repetições da última vez. Segure para editar."), 12, Tema.texto3));
        JSONArray r = rotinas(h);
        for (int i = 0; i < r.length(); i++) {
            JSONObject ro = r.optJSONObject(i);
            final int idx = i;
            LinearLayout l = new LinearLayout(h);
            l.setGravity(Gravity.CENTER_VERTICAL);
            l.setPadding(0, 12 * d, 0, 0);
            LinearLayout e = new LinearLayout(h);
            e.setOrientation(LinearLayout.VERTICAL);
            TextView n = h.texto(ro.optString("nome"), 15, Tema.texto);
            n.setTypeface(h.medio);
            e.addView(n);
            JSONArray ex = ro.optJSONArray("exercicios");
            StringBuilder b = new StringBuilder();
            if (ex != null) for (int j = 0; j < ex.length(); j++) b.append(j > 0 ? " · " : "").append(ex.optJSONObject(j).optString("nome"));
            TextView sub = h.texto(b.toString(), 12, Tema.texto3);
            sub.setMaxLines(2);
            sub.setEllipsize(android.text.TextUtils.TruncateAt.END);
            e.addView(sub);
            l.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
            TextView ir = h.texto(I18n.t("Começar"), 13, Tema.textoBotao);
            ir.setTypeface(h.medio);
            ir.setPadding(14 * d, 8 * d, 14 * d, 8 * d);
            ir.setBackground(h.fundoCor(Tema.botao, 16));
            ir.setOnClickListener(v -> new Sessao(ro).abrir());
            LinearLayout.LayoutParams ip = new LinearLayout.LayoutParams(-2, -2);
            ip.leftMargin = 10 * d;
            l.addView(ir, ip);
            l.setOnLongClickListener(v -> { editarRotina(idx); return true; });
            k.addView(l);
        }
        return k;
    }

    // Criar ou editar rotina: nome + exercícios (do catálogo) com séries e repetições
    void editarRotina(int idx) {
        JSONArray todas = rotinas(h);
        boolean prontas = ler(h).optJSONArray("rotinas") == null || ler(h).optJSONArray("rotinas").length() == 0;
        JSONObject ro;
        try { ro = idx >= 0 ? new JSONObject(todas.optJSONObject(idx).toString()) : new JSONObject().put("nome", "").put("exercicios", new JSONArray()); }
        catch (Exception e) { return; }
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(22 * d, 8 * d, 22 * d, 0);
        EditText nome = new EditText(h);
        nome.setHint(I18n.t("Nome da rotina"));
        nome.setText(ro.optString("nome"));
        c.addView(nome);
        LinearLayout lista = new LinearLayout(h);
        lista.setOrientation(LinearLayout.VERTICAL);
        c.addView(lista);
        Runnable[] pintar = new Runnable[1];
        pintar[0] = () -> {
            lista.removeAllViews();
            JSONArray ex = ro.optJSONArray("exercicios");
            for (int i = 0; i < ex.length(); i++) {
                JSONObject e = ex.optJSONObject(i);
                final int j = i;
                LinearLayout l = new LinearLayout(h);
                l.setGravity(Gravity.CENTER_VERTICAL);
                l.setPadding(0, 8 * d, 0, 0);
                l.addView(h.texto(e.optString("nome") + " · " + e.optInt("series", 3) + "×" + e.optString("reps", "8-12"), 14, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
                TextView menos = h.texto("−", 18, Tema.texto2);
                menos.setPadding(10 * d, 0, 6 * d, 0);
                menos.setOnClickListener(v -> { try { e.put("series", Math.max(1, e.optInt("series", 3) - 1)); } catch (Exception ignored) { } pintar[0].run(); });
                l.addView(menos);
                TextView mais = h.texto("+", 18, Tema.texto2);
                mais.setPadding(6 * d, 0, 10 * d, 0);
                mais.setOnClickListener(v -> { try { e.put("series", Math.min(10, e.optInt("series", 3) + 1)); } catch (Exception ignored) { } pintar[0].run(); });
                l.addView(mais);
                TextView x = h.texto("✕", 14, Tema.VERMELHO);
                x.setPadding(6 * d, 0, 0, 0);
                x.setOnClickListener(v -> { ex.remove(j); pintar[0].run(); });
                l.addView(x);
                lista.addView(l);
            }
        };
        pintar[0].run();
        TextView add = h.texto(I18n.t("+ Adicionar exercício"), 14, Tema.SONO);
        add.setTypeface(h.medio);
        add.setPadding(0, 14 * d, 0, 4 * d);
        add.setOnClickListener(v -> escolherExercicio(n -> {
            try { ro.getJSONArray("exercicios").put(new JSONObject().put("nome", n).put("series", 3).put("reps", Exercicios.semCarga(n) ? "12" : "8-12")); } catch (Exception ignored) { }
            pintar[0].run();
        }));
        c.addView(add);
        ScrollView sc = new ScrollView(h);
        sc.addView(c);
        AlertDialog.Builder b = new AlertDialog.Builder(h).setTitle(idx >= 0 ? I18n.t("Editar rotina") : I18n.t("Nova rotina")).setView(sc)
            .setPositiveButton(I18n.t("Salvar"), (dl, w) -> {
                try {
                    ro.put("nome", nome.getText().toString().trim().isEmpty() ? "Minha rotina" : nome.getText().toString().trim());
                    ro.remove("pronta");
                    // ao mexer numa rotina pronta, todas as prontas viram suas (para não sumirem)
                    JSONArray novas = prontas ? padroes() : rotinas(h);
                    for (int i = 0; i < novas.length(); i++) novas.optJSONObject(i).remove("pronta");
                    if (idx >= 0) novas.put(idx, ro); else novas.put(ro);
                    salvarRotinas(h, novas);
                } catch (Exception ignored) {
                }
                montar();
            })
            .setNegativeButton(I18n.t("Cancelar"), null);
        if (idx >= 0) b.setNeutralButton(I18n.t("Apagar"), (dl, w) -> {
            JSONArray novas = prontas ? padroes() : rotinas(h);
            novas.remove(idx);
            for (int i = 0; i < novas.length(); i++) novas.optJSONObject(i).remove("pronta");
            salvarRotinas(h, novas);
            montar();
        });
        b.show();
    }

    interface Escolha { void nome(String n); }

    // Busca no catálogo com filtro por grupo
    void escolherExercicio(Escolha e) {
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(22 * d, 8 * d, 22 * d, 0);
        EditText busca = new EditText(h);
        busca.setHint(I18n.t("Buscar exercício"));
        busca.setSingleLine(true);
        c.addView(busca);
        String[] grupo = {null};
        HorizontalScrollView hs = new HorizontalScrollView(h);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout chips = new LinearLayout(h);
        hs.addView(chips);
        c.addView(hs, h.margem(6));
        LinearLayout lista = new LinearLayout(h);
        lista.setOrientation(LinearLayout.VERTICAL);
        ScrollView sc = new ScrollView(h);
        sc.addView(lista);
        c.addView(sc, new LinearLayout.LayoutParams(-1, 340 * d));
        AlertDialog dl = new AlertDialog.Builder(h).setTitle(I18n.t("Exercício")).setView(c).setNegativeButton(I18n.t("Fechar"), null).create();
        Runnable[] filtrar = new Runnable[1];
        List<TextView> cs = new ArrayList<>();
        String[] gs = new String[Forca.GRUPOS.length + 1];
        gs[0] = "Todos";
        System.arraycopy(Forca.GRUPOS, 0, gs, 1, Forca.GRUPOS.length);
        for (String g : gs) {
            TextView ch = h.texto(g, 12, Tema.texto);
            ch.setTag(g);             // valor interno (o texto pode estar traduzido)
            ch.setPadding(12 * d, 6 * d, 12 * d, 6 * d);
            cs.add(ch);
            ch.setOnClickListener(v -> { grupo[0] = g.equals("Todos") ? null : g; filtrar[0].run(); });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-2, -2);
            p.rightMargin = 6 * d;
            chips.addView(ch, p);
        }
        filtrar[0] = () -> {
            for (TextView ch : cs) {
                boolean sel = (grupo[0] == null && "Todos".equals(ch.getTag())) || String.valueOf(ch.getTag()).equals(grupo[0]);
                ch.setTextColor(sel ? Tema.textoBotao : Tema.texto);
                ch.setBackground(h.fundoCor(sel ? Tema.botao : Tema.trilho, 12));
            }
            lista.removeAllViews();
            for (String x : Exercicios.buscar(busca.getText().toString(), grupo[0])) {
                LinearLayout l = new LinearLayout(h);
                l.setOrientation(LinearLayout.VERTICAL);
                l.setPadding(4 * d, 10 * d, 4 * d, 10 * d);
                l.addView(h.texto(Exercicios.nome(x), 14, Tema.texto));
                l.addView(h.texto(Exercicios.grupo(x) + " · " + Exercicios.equipamento(x), 12, Tema.texto3));
                l.setOnClickListener(v -> { dl.dismiss(); e.nome(Exercicios.nome(x)); });
                lista.addView(l);
            }
        };
        busca.addTextChangedListener(new android.text.TextWatcher() {
            public void beforeTextChanged(CharSequence s, int a, int b, int c2) { }
            public void onTextChanged(CharSequence s, int a, int b, int c2) { filtrar[0].run(); }
            public void afterTextChanged(android.text.Editable s) { }
        });
        filtrar[0].run();
        dl.show();
    }

    // Calendário do mês: azul = força, laranja = cardio
    View cartaoCalendario() {
        LinearLayout k = h.cartao();
        LinearLayout cab = new LinearLayout(h);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView ant = h.texto("‹", 22, Tema.texto2);
        ant.setPadding(4 * d, 0, 12 * d, 0);
        ant.setOnClickListener(v -> { mes = mes.minusMonths(1); montar(); });
        cab.addView(ant);
        String[] meses = {I18n.t("Janeiro"), I18n.t("Fevereiro"), I18n.t("Março"), I18n.t("Abril"), I18n.t("Maio"), I18n.t("Junho"), I18n.t("Julho"), I18n.t("Agosto"), I18n.t("Setembro"), I18n.t("Outubro"), I18n.t("Novembro"), I18n.t("Dezembro")};
        TextView t = h.texto(meses[mes.getMonthValue() - 1] + " " + mes.getYear(), 16, Tema.texto);
        t.setTypeface(h.medio);
        t.setGravity(Gravity.CENTER);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView prox = h.texto("›", 22, Tema.texto2);
        prox.setPadding(12 * d, 0, 4 * d, 0);
        prox.setOnClickListener(v -> { mes = mes.plusMonths(1); montar(); });
        cab.addView(prox);
        k.addView(cab);
        // dias com treino
        Map<LocalDate, int[]> marcas = new HashMap<>();   // {força, cardio}
        JSONArray s = sessoes(h);
        for (int i = 0; i < s.length(); i++) marcas.computeIfAbsent(Dia.dia(Instant.ofEpochMilli(s.optJSONObject(i).optLong("id"))), x -> new int[2])[0]++;
        for (Object[] x : Cardio.treinos(h)) {
            JSONObject o = (JSONObject) x[1];
            marcas.computeIfAbsent(Dia.dia(Instant.ofEpochMilli((Long) x[0])), y -> new int[2])[o.optBoolean("forca") ? 0 : 1]++;
        }
        LinearLayout sem = new LinearLayout(h);
        for (String n : new String[]{"S", "T", "Q", "Q", "S", "S", "D"}) {
            TextView x = h.texto(n, 11, Tema.texto3);
            x.setGravity(Gravity.CENTER);
            sem.addView(x, new LinearLayout.LayoutParams(0, -2, 1));
        }
        k.addView(sem, h.margem(10));
        LocalDate dia = mes.minusDays(mes.getDayOfWeek().getValue() - 1), hoje = LocalDate.now(Dia.FUSO);
        int treinosMes = 0;
        for (int sl = 0; sl < 6; sl++) {
            if (sl > 0 && dia.getMonthValue() != mes.getMonthValue()) break;
            LinearLayout lin = new LinearLayout(h);
            for (int i = 0; i < 7; i++, dia = dia.plusDays(1)) {
                LinearLayout cel = new LinearLayout(h);
                cel.setOrientation(LinearLayout.VERTICAL);
                cel.setGravity(Gravity.CENTER_HORIZONTAL);
                cel.setPadding(0, 6 * d, 0, 6 * d);
                boolean doMes = dia.getMonthValue() == mes.getMonthValue();
                TextView n = h.texto(String.valueOf(dia.getDayOfMonth()), 13, doMes ? Tema.texto : Tema.comAlfa(Tema.texto3, 0x40));
                n.setGravity(Gravity.CENTER);
                if (dia.equals(hoje)) { n.setTypeface(h.negrito); n.setBackground(h.fundoCor(Tema.trilho, 12)); }
                cel.addView(n, new LinearLayout.LayoutParams(28 * d, 24 * d));
                LinearLayout pontos = new LinearLayout(h);
                int[] mk = doMes ? marcas.get(dia) : null;
                if (mk != null) {
                    treinosMes += mk[0] + mk[1];
                    if (mk[0] > 0) pontos.addView(ponto(Tema.AZUL));
                    if (mk[1] > 0) pontos.addView(ponto(Tema.ESFORCO));
                }
                cel.addView(pontos, new LinearLayout.LayoutParams(-2, 8 * d));
                lin.addView(cel, new LinearLayout.LayoutParams(0, -2, 1));
            }
            k.addView(lin);
        }
        android.text.SpannableString leg = new android.text.SpannableString(I18n.t("● força   ● cardio · ") + treinosMes + (treinosMes == 1 ? I18n.t(" treino") : I18n.t(" treinos")) + I18n.t(" no mês"));
        leg.setSpan(new android.text.style.ForegroundColorSpan(Tema.AZUL), 0, 1, 0);
        leg.setSpan(new android.text.style.ForegroundColorSpan(Tema.ESFORCO), 10, 11, 0);
        TextView lt = h.texto("", 12, Tema.texto3);
        lt.setText(leg);
        k.addView(lt, h.margem(6));
        return k;
    }

    View ponto(int cor) {
        View p = new View(h);
        p.setBackground(h.fundoCor(cor, 3));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(6 * d, 6 * d);
        lp.leftMargin = d;
        lp.rightMargin = d;
        p.setLayoutParams(lp);
        return p;
    }

    // Séries por grupo: últimas 4 semanas (o recomendado para hipertrofia é ~10–20 séries por grupo/semana)
    View cartaoGrupos() {
        LinearLayout k = h.cartao();
        TextView t = h.tituloCartao(I18n.t("Séries por grupo"));
        t.setTypeface(h.medio);
        k.addView(t);
        k.addView(h.texto(I18n.t("Esta semana e as 3 anteriores. Para ganhar músculo: ~10 a 20 séries por grupo na semana."), 12, Tema.texto3));
        Map<String, int[]> m = seriesPorGrupo(h);
        for (String g : Forca.GRUPOS) {
            int[] v = m.get(g);
            LinearLayout lin = new LinearLayout(h);
            lin.setGravity(Gravity.CENTER_VERTICAL);
            lin.addView(h.texto(g, 14, Tema.texto), new LinearLayout.LayoutParams(78 * d, -2));
            for (int i = 0; i < 4; i++) {
                TextView x = h.texto(v[i] == 0 ? "·" : String.valueOf(v[i]), 13, i == 3 ? Tema.texto : Tema.texto3);
                x.setGravity(Gravity.CENTER);
                if (i == 3) {
                    x.setTypeface(h.medio);
                    int cor = v[3] >= 10 ? Tema.RECUPERACAO : v[3] > 0 ? Tema.ENERGIA : Tema.trilho;
                    x.setBackground(h.fundoCor(Tema.comAlfa(cor, 0x33), 8));
                }
                x.setPadding(0, 5 * d, 0, 5 * d);
                LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
                p.leftMargin = 4 * d;
                lin.addView(x, p);
            }
            k.addView(lin, h.margem(8));
        }
        return k;
    }

    // Exercícios já feitos: melhor 1RM estimado; tocar abre o progresso
    View cartaoExercicios() {
        LinearLayout k = h.cartao();
        TextView t = h.tituloCartao(I18n.t("Progresso por exercício"));
        t.setTypeface(h.medio);
        k.addView(t);
        Map<String, List<double[]>> p = progresso(h);
        if (p.isEmpty()) {
            k.addView(h.texto(I18n.t("Os recordes aparecem depois do primeiro treino registrado aqui."), 13, Tema.texto3), h.margem(6));
            return k;
        }
        List<String> nomes = new ArrayList<>(p.keySet());
        nomes.sort((a, b) -> Long.compare((long) ultimoDe(p.get(b)), (long) ultimoDe(p.get(a))));
        for (String n : nomes) {
            List<double[]> l = p.get(n);
            double best = 0, max = 0;
            for (double[] x : l) { best = Math.max(best, x[1]); max = Math.max(max, x[2]); }
            LinearLayout lin = new LinearLayout(h);
            lin.setGravity(Gravity.CENTER_VERTICAL);
            lin.setPadding(0, 10 * d, 0, 0);
            LinearLayout e = new LinearLayout(h);
            e.setOrientation(LinearLayout.VERTICAL);
            TextView nm = h.texto(n, 14, Tema.texto);
            nm.setTypeface(h.medio);
            e.addView(nm);
            e.addView(h.texto(l.size() + (l.size() == 1 ? I18n.t(" treino") : I18n.t(" treinos")) + (max > 0 ? I18n.t(" · máx ") + Health.num(max) + I18n.t(" kg") : ""), 12, Tema.texto3));
            lin.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
            TextView v = h.texto(best > 0 ? I18n.t("1RM ") + Math.round(best) + I18n.t(" kg") : "", 13, Tema.texto2);
            lin.addView(v);
            lin.setOnClickListener(x -> detalheExercicio(n, l));
            k.addView(lin);
        }
        return k;
    }

    static double ultimoDe(List<double[]> l) { return l.isEmpty() ? 0 : l.get(l.size() - 1)[0]; }

    void detalheExercicio(String nome, List<double[]> l) {
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(22 * d, 8 * d, 22 * d, 8 * d);
        double best = 0, max = 0, vol = 0, reps = 0;
        for (double[] x : l) { best = Math.max(best, x[1]); max = Math.max(max, x[2]); vol = Math.max(vol, x[3]); reps = Math.max(reps, x[4]); }
        LinearLayout r1 = new LinearLayout(h), r2 = new LinearLayout(h);
        r1.addView(h.numero(I18n.t("1RM estimado"), best > 0 ? Math.round(best) + I18n.t(" kg") : "—"), new LinearLayout.LayoutParams(0, -2, 1));
        r1.addView(h.numero(I18n.t("Maior carga"), max > 0 ? Health.num(max) + I18n.t(" kg") : "—"), new LinearLayout.LayoutParams(0, -2, 1));
        r2.addView(h.numero(I18n.t("Maior volume"), vol > 0 ? Math.round(vol) + I18n.t(" kg") : "—"), new LinearLayout.LayoutParams(0, -2, 1));
        r2.addView(h.numero(I18n.t("Mais repetições"), Math.round(reps) + ""), new LinearLayout.LayoutParams(0, -2, 1));
        c.addView(r1);
        c.addView(r2, h.margem(10));
        double[] v = new double[l.size()];
        boolean temCarga = best > 0;
        for (int i = 0; i < l.size(); i++) v[i] = temCarga ? l.get(i)[1] : l.get(i)[4];
        Tendencia g = new Tendencia(h, Tema.AZUL);
        DateTimeFormatter f = DateTimeFormatter.ofPattern("dd/MM");
        g.definir(v, Dia.dia(Instant.ofEpochMilli((long) l.get(0)[0])).format(f), Dia.dia(Instant.ofEpochMilli((long) l.get(l.size() - 1)[0])).format(f), temCarga ? "kg" : "reps");
        c.addView(h.texto(temCarga ? I18n.t("1RM estimado por treino") : I18n.t("Repetições por treino"), 12, Tema.texto3), h.margem(14));
        c.addView(g, new LinearLayout.LayoutParams(-1, 140 * d));
        new AlertDialog.Builder(h).setTitle(nome).setView(c).setPositiveButton(I18n.t("Fechar"), null).show();
    }

    // ---- calculadora de anilhas ----

    void calculadoraAnilhas(double sugestao) {
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(22 * d, 8 * d, 22 * d, 0);
        EditText alvo = new EditText(h);
        alvo.setHint(I18n.t("Peso total (kg)"));
        alvo.setInputType(InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL);
        if (sugestao > 0) alvo.setText(Health.num(sugestao));
        c.addView(alvo);
        double[] barras = {20, 15, 10, 0};
        String[] nomes = {I18n.t("Barra 20 kg"), I18n.t("Barra 15 kg"), I18n.t("Barra 10 kg"), I18n.t("Máquina (um lado)")};
        int[] barra = {0};
        LinearLayout ops = new LinearLayout(h);
        List<TextView> bs = new ArrayList<>();
        for (int i = 0; i < 4; i++) {
            final int n = i;
            TextView b = h.texto(nomes[i], 11, Tema.texto);
            b.setGravity(Gravity.CENTER);
            b.setPadding(0, 8 * d, 0, 8 * d);
            bs.add(b);
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
            if (i > 0) p.leftMargin = 4 * d;
            ops.addView(b, p);
            b.setOnClickListener(v -> { barra[0] = n; for (int j = 0; j < 4; j++) { bs.get(j).setTextColor(j == n ? Tema.textoBotao : Tema.texto); bs.get(j).setBackground(h.fundoCor(j == n ? Tema.botao : Tema.trilho, 10)); } });
        }
        c.addView(ops, h.margem(8));
        bs.get(0).callOnClick();
        TextView res = h.texto("", 16, Tema.texto);
        res.setTypeface(h.medio);
        res.setLineSpacing(0, 1.3f);
        res.setPadding(0, 14 * d, 0, 0);
        c.addView(res);
        Runnable calc = () -> {
            double total;
            try { total = Double.parseDouble(alvo.getText().toString().replace(',', '.')); } catch (Exception e) { res.setText(""); return; }
            boolean maquina = barra[0] == 3;
            double lado = maquina ? total : (total - barras[barra[0]]) / 2;
            if (lado < 0) { res.setText(I18n.t("Menos que a barra")); return; }
            double[] anilhas = {25, 20, 15, 10, 5, 2.5, 1.25};
            StringBuilder b = new StringBuilder();
            double resto = lado;
            for (double a : anilhas) {
                int n = (int) Math.floor(resto / a + 1e-6);
                if (n > 0) { b.append(n).append(I18n.t(" × ")).append(Health.num(a)).append(I18n.t(" kg\n")); resto -= n * a; }
            }
            res.setText((maquina ? I18n.t("No pino:\n") : I18n.t("Em cada lado:\n")) + (b.length() == 0 ? I18n.t("só a barra\n") : b)
                + (resto > 0.01 ? I18n.t("(sobram ") + Health.num(resto) + I18n.t(" kg que não fecham com as anilhas comuns)") : ""));
        };
        alvo.addTextChangedListener(new android.text.TextWatcher() {
            public void beforeTextChanged(CharSequence s, int a, int b, int c2) { }
            public void onTextChanged(CharSequence s, int a, int b, int c2) { calc.run(); }
            public void afterTextChanged(android.text.Editable s) { }
        });
        for (int i = 0; i < 4; i++) { final int n = i; TextView b = bs.get(i); b.setOnClickListener(v -> { barra[0] = n; for (int j = 0; j < 4; j++) { bs.get(j).setTextColor(j == n ? Tema.textoBotao : Tema.texto); bs.get(j).setBackground(h.fundoCor(j == n ? Tema.botao : Tema.trilho, 10)); } calc.run(); }); }
        calc.run();
        new AlertDialog.Builder(h).setTitle(I18n.t("Calculadora de anilhas")).setView(c).setPositiveButton(I18n.t("Fechar"), null).show();
    }

    // ---- sessão de treino (tela cheia) ----

    class Sessao {
        final String nome;
        final long inicio = System.currentTimeMillis();
        final List<Exercicio> exercicios = new ArrayList<>();
        FrameLayout tela;
        LinearLayout lista, barraDescanso;
        TextView tempo, tDescanso;
        android.widget.ProgressBar progDescanso;
        final Handler tique = new Handler(Looper.getMainLooper());
        int descanso, descansoTotal = DESCANSO_PADRAO;
        String cardio = "";
        Exercicio ultimoMarcado;
        Runnable telaAnterior;       // para voltar à tela que abriu o treino (programa, por exemplo)      // o −15/+15 do descanso mexe no descanso deste exercício

        class Exercicio {
            String nome;
            final List<double[]> series = new ArrayList<>();   // {kg, reps, feito 0/1}
            String alvoReps = "8-12";
            int descanso = DESCANSO_PADRAO;
            boolean concluido;      // "Concluir exercício": fecha o cartão numa linha
        }

        Sessao(JSONObject rotina) {
            nome = rotina == null ? "Treino livre" : rotina.optString("nome");
            if (rotina != null) {
                JSONArray ex = rotina.optJSONArray("exercicios");
                if (ex != null) for (int i = 0; i < ex.length(); i++) {
                    JSONObject e = ex.optJSONObject(i);
                    adicionar(e.optString("nome"), e.optInt("series", 3), e.optString("reps", "8-12"));
                    exercicios.get(exercicios.size() - 1).descanso = e.optInt("descanso", DESCANSO_PADRAO);
                }
                cardio = rotina.optString("cardio", "");
            }
        }

        // Já vem com a carga e repetições da última vez
        void adicionar(String n, int series, String reps) {
            Exercicio e = new Exercicio();
            e.nome = n;
            e.alvoReps = reps;
            JSONArray ult = ultimo(h, n);
            int padraoReps = 10;
            try { padraoReps = Integer.parseInt(reps.split("-")[reps.split("-").length - 1].trim()); } catch (Exception ignored) { }
            for (int i = 0; i < series; i++) {
                JSONObject u = ult != null && ult.length() > 0 ? ult.optJSONObject(Math.min(i, ult.length() - 1)) : null;
                e.series.add(new double[]{u == null ? 0 : u.optDouble("kg", 0), u == null ? padraoReps : u.optInt("reps", padraoReps), 0});
            }
            exercicios.add(e);
        }

        void abrir() {
            tela = new FrameLayout(h);
            tela.setBackground(Fundo.drawable(h));
            tela.setClickable(true);
            ScrollView sc = new ScrollView(h);
            sc.setClipToPadding(false);
            LinearLayout c = new LinearLayout(h);
            c.setOrientation(LinearLayout.VERTICAL);
            sc.addView(c);
            sc.setPadding(18 * d, h.topoInset + 10 * d, 18 * d, h.baixoInset + 140 * d);
            tela.addView(sc, new FrameLayout.LayoutParams(-1, -1));
            LinearLayout topo = new LinearLayout(h);
            topo.setGravity(Gravity.CENTER_VERTICAL);
            LinearLayout tt = new LinearLayout(h);
            tt.setOrientation(LinearLayout.VERTICAL);
            tt.addView(h.rotulo(I18n.t("TREINO DE FORÇA")));
            TextView t = h.texto(nome, 22, Tema.texto);
            t.setTypeface(h.negrito);
            tt.addView(t);
            topo.addView(tt, new LinearLayout.LayoutParams(0, -2, 1));
            tempo = h.texto("0:00", 18, Tema.texto2);
            tempo.setTypeface(h.medio);
            topo.addView(tempo);
            c.addView(topo);
            lista = new LinearLayout(h);
            lista.setOrientation(LinearLayout.VERTICAL);
            c.addView(lista);
            pintar();
            TextView add = h.texto(I18n.t("+  Adicionar exercício"), 15, Tema.texto);
            add.setTypeface(h.medio);
            add.setGravity(Gravity.CENTER);
            add.setPadding(0, 14 * d, 0, 14 * d);
            add.setBackground(h.fundoCor(Tema.trilho, 18));
            add.setOnClickListener(v -> escolherExercicio(n -> { adicionar(n, 3, Exercicios.semCarga(n) ? "12" : "8-12"); pintar(); }));
            c.addView(add, h.margem(12));

            // rodapé: descanso + concluir
            Vidro rod = new Vidro(h, 0, sc);      // rodapé de vidro: o treino passa desfocado por baixo
            rod.setPadding(18 * d, 10 * d, 18 * d, h.baixoInset + 12 * d);
            // descanso: cartão grande no centro da tela, com o tempo enorme e os ajustes embaixo
            barraDescanso = new LinearLayout(h);
            barraDescanso.setOrientation(LinearLayout.VERTICAL);
            barraDescanso.setGravity(Gravity.CENTER_HORIZONTAL);
            barraDescanso.setPadding(20 * d, 18 * d, 20 * d, 18 * d);
            barraDescanso.setBackground(h.fundoCor(0xF2202A31, 28));
            barraDescanso.setElevation(16 * d);
            barraDescanso.setClickable(true);
            barraDescanso.setVisibility(View.GONE);
            TextView rotDesc = h.rotulo(I18n.t("DESCANSO"));
            rotDesc.setGravity(Gravity.CENTER);
            barraDescanso.addView(rotDesc);
            tDescanso = h.texto("", 64, Tema.texto);
            tDescanso.setTypeface(Tema.fFino);
            tDescanso.setGravity(Gravity.CENTER);
            barraDescanso.addView(tDescanso);
            progDescanso = new android.widget.ProgressBar(h, null, android.R.attr.progressBarStyleHorizontal);
            progDescanso.setProgressTintList(android.content.res.ColorStateList.valueOf(Tema.AZUL));
            progDescanso.setProgressBackgroundTintList(android.content.res.ColorStateList.valueOf(Tema.trilho));
            barraDescanso.addView(progDescanso, new LinearLayout.LayoutParams(-1, 6 * d));
            LinearLayout ajustes = new LinearLayout(h);
            ajustes.setGravity(Gravity.CENTER);
            for (String[] b : new String[][]{{"−15", "-15"}, {"+15", "15"}, {I18n.t("Pular"), "0"}}) {
                TextView x = h.texto(b[0], 16, Tema.texto);
                x.setTypeface(Tema.fMedio);
                x.setGravity(Gravity.CENTER);
                x.setPadding(0, 11 * d, 0, 11 * d);
                x.setBackground(h.fundoCor(Tema.trilho, 16));
                int dv = Integer.parseInt(b[1]);
                x.setOnClickListener(v -> {
                    if (dv == 0) descanso = 0;
                    else {
                        descanso = Math.max(0, descanso + dv);
                        descansoTotal = Math.max(15, descansoTotal + dv);
                        if (ultimoMarcado != null) ultimoMarcado.descanso = descansoTotal;
                    }
                    mostrarDescanso();
                });
                LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
                p.leftMargin = 4 * d;
                p.rightMargin = 4 * d;
                ajustes.addView(x, p);
            }
            barraDescanso.addView(ajustes, h.margem(14));
            LinearLayout bts = new LinearLayout(h);
            TextView sair = h.texto(I18n.t("Cancelar"), 15, Tema.texto);
            sair.setTypeface(h.medio);
            sair.setGravity(Gravity.CENTER);
            sair.setPadding(0, 13 * d, 0, 13 * d);
            sair.setBackground(h.fundoCor(Tema.trilho, 18));
            sair.setOnClickListener(v -> cancelar());
            bts.addView(sair, new LinearLayout.LayoutParams(0, -2, 1));
            TextView fim = h.botao(I18n.t("Concluir treino"));
            fim.setOnClickListener(v -> concluir());
            LinearLayout.LayoutParams fp = new LinearLayout.LayoutParams(0, -2, 1.6f);
            fp.leftMargin = 10 * d;
            bts.addView(fim, fp);
            rod.addView(bts, h.margem(10));
            tela.addView(rod, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));
            FrameLayout.LayoutParams dp2 = new FrameLayout.LayoutParams(-1, -2, Gravity.CENTER);
            dp2.leftMargin = dp2.rightMargin = 28 * d;
            tela.addView(barraDescanso, dp2);
            sc.setOnScrollChangeListener((v, x, y, ox, oy) -> rod.invalidate());
            // teclado aberto: o rodapé sobe junto
            tela.setOnApplyWindowInsetsListener((v, ins) -> {
                int ime = ins.getInsets(WindowInsets.Type.ime()).bottom;
                rod.setPadding(18 * d, 10 * d, 18 * d, Math.max(ime, h.baixoInset) + 12 * d);
                sc.setPadding(18 * d, h.topoInset + 10 * d, 18 * d, Math.max(ime, h.baixoInset) + 140 * d);
                return ins;
            });
            h.raiz.addView(tela, new FrameLayout.LayoutParams(-1, -1));
            h.faixa.bringToFront();
            h.getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            telaAnterior = h.telaAberta;
            h.telaAberta = this::cancelar;
            tique.post(this::passo);
        }

        void passo() {
            if (tela == null) return;
            long s = (System.currentTimeMillis() - inicio) / 1000;
            tempo.setText(s >= 3600 ? String.format(Locale.ROOT, "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) : String.format(Locale.ROOT, "%d:%02d", s / 60, s % 60));
            if (descanso > 0) {
                descanso--;
                if (descanso == 0) { vibrar(new long[]{0, 300, 150, 300}); bip(); }
                else if (descanso <= 3) vibrar(new long[]{0, 50});
                mostrarDescanso();
            }
            tique.postDelayed(this::passo, 1000);
        }

        void mostrarDescanso() {
            barraDescanso.setVisibility(descanso > 0 ? View.VISIBLE : View.GONE);
            tDescanso.setText(String.format(Locale.ROOT, "%d:%02d", descanso / 60, descanso % 60));
            progDescanso.setMax(Math.max(1, descansoTotal));
            progDescanso.setProgress(Math.max(0, descansoTotal - descanso));
        }

        // Bip no fim do descanso pelo volume de ALARME (toca mesmo com o celular no silencioso de mídia)
        void bip() {
            try {
                android.media.ToneGenerator tg = new android.media.ToneGenerator(android.media.AudioManager.STREAM_ALARM, 90);
                tg.startTone(android.media.ToneGenerator.TONE_PROP_BEEP2, 700);
                tique.postDelayed(tg::release, 1200);
            } catch (Exception ignored) {
            }
        }

        void vibrar(long[] p) {
            Vibrator v = h.getSystemService(Vibrator.class);
            if (v != null) v.vibrate(VibrationEffect.createWaveform(p, -1));
        }

        void pintar() {
            lista.removeAllViews();
            for (Exercicio e : exercicios) lista.addView(cartao(e), h.margem(12));
            if (!cardio.isEmpty()) {
                LinearLayout k = h.cartao();
                k.addView(Tela.nomeForte(h, "Cardio no fim"));
                TextView t = h.texto(cardio, 15, Tema.texto);
                t.setPadding(0, 6 * d, 0, 0);
                k.addView(t);
                lista.addView(k, h.margem(12));
            }
        }

        View cartao(Exercicio e) {
            LinearLayout k = h.cartao();
            if (e.concluido) {
                int feitas = 0;
                double vol = 0;
                for (double[] x : e.series) if (x[2] == 1) { feitas++; vol += x[0] * x[1]; }
                LinearLayout l = new LinearLayout(h);
                l.setGravity(Gravity.CENTER_VERTICAL);
                TextView ok = h.texto("✓", 15, Tema.textoBotao);
                ok.setGravity(Gravity.CENTER);
                ok.setBackground(h.fundoCor(Tema.RECUPERACAO, 13));
                l.addView(ok, new LinearLayout.LayoutParams(26 * d, 26 * d));
                LinearLayout tx = new LinearLayout(h);
                tx.setOrientation(LinearLayout.VERTICAL);
                tx.setPadding(12 * d, 0, 0, 0);
                TextView n = h.texto(e.nome, 15, Tema.texto);
                n.setTypeface(h.medio);
                tx.addView(n);
                tx.addView(h.texto(feitas + I18n.t(" séries") + (vol > 0 ? " · " + Math.round(vol) + " kg" : ""), 12, Tema.texto3));
                l.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
                TextView reabrir = h.texto(I18n.t("Reabrir"), 12, Tema.texto2);
                reabrir.setPadding(12 * d, 6 * d, 12 * d, 6 * d);
                reabrir.setBackground(h.fundoCor(Tema.trilho, 14));
                reabrir.setOnClickListener(v -> { e.concluido = false; pintar(); });
                l.addView(reabrir);
                k.addView(l);
                return k;
            }
            LinearLayout cab = new LinearLayout(h);
            cab.setGravity(Gravity.CENTER_VERTICAL);
            LinearLayout tt = new LinearLayout(h);
            tt.setOrientation(LinearLayout.VERTICAL);
            TextView n = h.texto(e.nome, 16, Tema.texto);
            n.setTypeface(h.medio);
            tt.addView(n);
            JSONArray ult = ultimo(h, e.nome);
            StringBuilder ub = new StringBuilder(Exercicios.grupoDe(e.nome) + I18n.t(" · alvo ") + e.alvoReps + I18n.t(" reps"));
            if (e.descanso != DESCANSO_PADRAO) ub.append(I18n.t(" · descanso ")).append(e.descanso).append(" s");
            if (ult != null && ult.length() > 0) {
                ub.append(I18n.t(" · última vez: "));
                for (int i = 0; i < ult.length(); i++) ub.append(i > 0 ? ", " : "").append(Health.num(ult.optJSONObject(i).optDouble("kg"))).append("×").append(ult.optJSONObject(i).optInt("reps"));
            }
            tt.addView(h.texto(ub.toString(), 12, Tema.texto3));
            double rm = melhor1rm(h, e.nome);
            if (rm > 0 && !Exercicios.semCarga(e.nome)) {
                TextView r1 = h.texto(I18n.t("1RM estimado: ") + Math.round(rm) + I18n.t(" kg"), 12, Tela.AZUL_LINK);
                r1.setPadding(0, 2 * d, 0, 0);
                tt.addView(r1);
            }
            cab.addView(tt, new LinearLayout.LayoutParams(0, -2, 1));
            TextView menu = h.texto("⋯", 20, Tema.texto2);
            menu.setPadding(10 * d, 0, 4 * d, 0);
            menu.setOnClickListener(v -> new AlertDialog.Builder(h).setTitle(e.nome)
                .setItems(new String[]{I18n.t("Calculadora de anilhas"), I18n.t("Remover exercício")}, (dl, w) -> {
                    if (w == 0) calculadoraAnilhas(e.series.isEmpty() ? 0 : e.series.get(0)[0]);
                    else { exercicios.remove(e); pintar(); }
                }).show());
            cab.addView(menu);
            k.addView(cab);
            LinearLayout cabecalho = new LinearLayout(h);
            for (String s : new String[]{I18n.t("Série"), "kg", I18n.t("Reps"), ""}) {
                TextView x = h.texto(s, 11, Tema.texto3);
                x.setGravity(Gravity.CENTER);
                cabecalho.addView(x, new LinearLayout.LayoutParams(0, -2, s.isEmpty() ? 0.8f : 1));
            }
            k.addView(cabecalho, h.margem(10));
            for (int i = 0; i < e.series.size(); i++) k.addView(linhaSerie(e, i));
            LinearLayout acoes = new LinearLayout(h);
            acoes.setGravity(Gravity.CENTER_VERTICAL);
            acoes.setPadding(0, 10 * d, 0, 0);
            TextView mais = h.texto(I18n.t("+ Série"), 13, Tema.SONO);
            mais.setTypeface(h.medio);
            mais.setPadding(0, 6 * d, 16 * d, 6 * d);
            mais.setOnClickListener(v -> {
                double[] u = e.series.isEmpty() ? new double[]{0, 10, 0} : e.series.get(e.series.size() - 1);
                e.series.add(new double[]{u[0], u[1], 0});
                pintar();
            });
            acoes.addView(mais);
            TextView menos = h.texto(I18n.t("− Série"), 13, Tema.SONO);
            menos.setTypeface(h.medio);
            menos.setPadding(0, 6 * d, 16 * d, 6 * d);
            menos.setOnClickListener(v -> {
                // tira a última série que ainda não foi feita (as feitas ficam)
                for (int i = e.series.size() - 1; i >= 0; i--) if (e.series.get(i)[2] == 0) { e.series.remove(i); break; }
                pintar();
            });
            acoes.addView(menos);
            acoes.addView(new View(h), new LinearLayout.LayoutParams(0, 1, 1));
            TextView fim = h.texto(I18n.t("Concluir exercício"), 13, Tema.textoBotao);
            fim.setTypeface(h.medio);
            fim.setPadding(12 * d, 7 * d, 12 * d, 7 * d);
            fim.setBackground(h.fundoCor(Tema.botao, 14));
            fim.setOnClickListener(v -> {
                // as séries não marcadas saem; as marcadas ficam e o cartão fecha numa linha
                e.series.removeIf(x -> x[2] == 0);
                e.concluido = true;
                v.performHapticFeedback(android.view.HapticFeedbackConstants.CONFIRM);
                pintar();
            });
            acoes.addView(fim);
            k.addView(acoes);
            return k;
        }

        View linhaSerie(Exercicio e, int i) {
            double[] s = e.series.get(i);
            LinearLayout l = new LinearLayout(h);
            l.setGravity(Gravity.CENTER_VERTICAL);
            l.setPadding(0, 4 * d, 0, 4 * d);
            if (s[2] == 1) l.setBackground(h.fundoCor(Tema.comAlfa(Tema.RECUPERACAO, 0x22), 10));
            TextView num = h.texto(String.valueOf(i + 1), 15, Tema.texto2);
            num.setGravity(Gravity.CENTER);
            // número da série e, embaixo, a intensidade contra o 1RM estimado
            LinearLayout colNum = new LinearLayout(h);
            colNum.setOrientation(LinearLayout.VERTICAL);
            colNum.setGravity(Gravity.CENTER);
            colNum.addView(num, new LinearLayout.LayoutParams(-1, -2));
            TextView inten = h.texto("", 10, Tema.texto3);
            inten.setGravity(Gravity.CENTER);
            colNum.addView(inten, new LinearLayout.LayoutParams(-1, -2));
            l.addView(colNum, new LinearLayout.LayoutParams(0, -2, 1));
            double histRm = melhor1rm(h, e.nome);
            Runnable pintaInt = () -> {
                double base = Math.max(histRm, e1rm(s[0], (int) s[1]));
                boolean mostra = s[0] > 0 && base > 0 && !Exercicios.semCarga(e.nome);
                inten.setText(mostra ? Math.round(100 * s[0] / base) + "% 1RM" : "");
                inten.setVisibility(mostra ? View.VISIBLE : View.GONE);
            };
            pintaInt.run();
            EditText kg = campo(s[0] > 0 ? Health.num(s[0]) : "", true);
            kg.setHint(Exercicios.semCarga(e.nome) ? "—" : "0");
            kg.addTextChangedListener(observador(v -> { s[0] = v; pintaInt.run(); }));
            l.addView(kg, new LinearLayout.LayoutParams(0, -2, 1));
            EditText reps = campo(String.valueOf((int) s[1]), false);
            reps.addTextChangedListener(observador(v -> { s[1] = v; pintaInt.run(); }));
            l.addView(reps, new LinearLayout.LayoutParams(0, -2, 1));
            TextView ok = h.texto("✓", 16, s[2] == 1 ? Tema.textoBotao : Tema.texto3);
            ok.setGravity(Gravity.CENTER);
            ok.setTypeface(h.negrito);
            ok.setBackground(h.fundoCor(s[2] == 1 ? Tema.RECUPERACAO : Tema.trilho, 10));
            ok.setOnClickListener(v -> {
                s[2] = s[2] == 1 ? 0 : 1;
                if (s[2] == 1) {
                    v.performHapticFeedback(android.view.HapticFeedbackConstants.CONFIRM);
                    // o peso desta série vai para as próximas que ainda estão sem peso
                    if (s[0] > 0) for (int j = i + 1; j < e.series.size(); j++) { double[] x = e.series.get(j); if (x[2] == 0 && x[0] <= 0) x[0] = s[0]; }
                    ultimoMarcado = e;
                    descansoTotal = e.descanso;
                    descanso = descansoTotal;
                    mostrarDescanso();
                }
                pintar();
            });
            LinearLayout.LayoutParams op = new LinearLayout.LayoutParams(0, 36 * d, 0.8f);
            op.leftMargin = 6 * d;
            l.addView(ok, op);
            return l;
        }

        EditText campo(String valor, boolean decimal) {
            EditText t = new EditText(h);
            t.setText(valor);
            t.setGravity(Gravity.CENTER);
            t.setTextSize(16);
            t.setTextColor(Tema.texto);
            t.setHintTextColor(Tema.texto3);
            t.setSelectAllOnFocus(true);
            t.setInputType(decimal ? InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL : InputType.TYPE_CLASS_NUMBER);
            t.setBackground(h.fundoCor(Tema.trilho, 10));
            t.setPadding(0, 6 * d, 0, 6 * d);
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
            p.leftMargin = 6 * d;
            t.setLayoutParams(p);
            return t;
        }

        interface Valor { void v(double x); }

        android.text.TextWatcher observador(Valor f) {
            return new android.text.TextWatcher() {
                public void beforeTextChanged(CharSequence s, int a, int b, int c) { }
                public void onTextChanged(CharSequence s, int a, int b, int c) { }
                public void afterTextChanged(android.text.Editable s) {
                    try { f.v(Double.parseDouble(s.toString().replace(',', '.'))); } catch (Exception e) { f.v(0); }
                }
            };
        }

        void cancelar() {
            boolean algo = false;
            for (Exercicio e : exercicios) for (double[] s : e.series) if (s[2] == 1) algo = true;
            if (!algo) { fecharTela(); return; }
            new AlertDialog.Builder(h).setMessage(I18n.t("Descartar este treino? As séries marcadas não serão salvas."))
                .setPositiveButton(I18n.t("Descartar"), (dl, w) -> fecharTela()).setNegativeButton(I18n.t("Continuar treinando"), null).show();
        }

        void fecharTela() {
            tique.removeCallbacksAndMessages(null);
            h.getWindow().clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            if (tela != null) h.raiz.removeView(tela);
            tela = null;
            h.telaAberta = rol != null && rol.getParent() != null ? Musculacao.this::fechar : telaAnterior;
        }

        // Salva só as séries marcadas com ✓
        void concluir() {
            JSONArray ex = new JSONArray();
            int series = 0;
            JSONObject salva = null;
            try {
                for (Exercicio e : exercicios) {
                    JSONArray ss = new JSONArray();
                    for (double[] s : e.series) if (s[2] == 1) { ss.put(new JSONObject().put("kg", s[0]).put("reps", (int) s[1])); series++; }
                    if (ss.length() > 0) ex.put(new JSONObject().put("nome", e.nome).put("series", ss));
                }
                if (series == 0) {
                    Toast.makeText(h, I18n.t("Marque com ✓ as séries que fez antes de concluir"), Toast.LENGTH_LONG).show();
                    return;
                }
                JSONObject o = ler(h);
                JSONArray s = o.optJSONArray("sessoes");
                if (s == null) s = new JSONArray();
                salva = new JSONObject().put("id", inicio).put("fim", System.currentTimeMillis()).put("nome", nome).put("exercicios", ex);
                s.put(salva);
                o.put("sessoes", s);
                salvar(h, o);
                h.rede.execute(() -> Recordes.verificarNovos(h));
            } catch (Exception ignored) {
            }
            int fs = series;
            boolean livre = nome.equals("Treino livre");
            fecharTela();
            Toast.makeText(h, I18n.t("Treino salvo: ") + fs + I18n.t(" séries"), Toast.LENGTH_SHORT).show();
            if (rol != null && rol.getParent() != null) montar();
            if (salva != null) RelatorioTreino.abrir(h, salva);
            if (livre) {
                // oferece guardar como rotina
                EditText nm = new EditText(h);
                nm.setHint(I18n.t("Nome da rotina"));
                LinearLayout c = new LinearLayout(h);
                c.setPadding(22 * d, 8 * d, 22 * d, 0);
                c.addView(nm, new LinearLayout.LayoutParams(-1, -2));
                new AlertDialog.Builder(h).setTitle(I18n.t("Salvar como rotina?")).setView(c)
                    .setPositiveButton(I18n.t("Salvar"), (dl, w) -> {
                        try {
                            JSONArray exr = new JSONArray();
                            for (int i = 0; i < ex.length(); i++) exr.put(new JSONObject().put("nome", ex.optJSONObject(i).optString("nome"))
                                .put("series", ex.optJSONObject(i).optJSONArray("series").length()).put("reps", "8-12"));
                            boolean prontas = ler(h).optJSONArray("rotinas") == null || ler(h).optJSONArray("rotinas").length() == 0;
                            JSONArray novas = prontas ? padroes() : rotinas(h);
                            for (int i = 0; i < novas.length(); i++) novas.optJSONObject(i).remove("pronta");
                            novas.put(new JSONObject().put("nome", nm.getText().toString().trim().isEmpty() ? "Meu treino" : nm.getText().toString().trim()).put("exercicios", exr));
                            salvarRotinas(h, novas);
                        } catch (Exception ignored) {
                        }
                        if (rol != null && rol.getParent() != null) montar();
                    })
                    .setNegativeButton(I18n.t("Agora não"), null).show();
            }
            if (rol != null && rol.getParent() != null) montar();
            h.carregar(false);
        }
    }
}

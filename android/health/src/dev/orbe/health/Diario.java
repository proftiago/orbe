package dev.orbe.health;

import android.content.Context;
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
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;
import java.util.Locale;
import java.util.TreeMap;

// Diário: perguntas de sim ou não sobre os hábitos do dia (telas em Journal.java)
// e as refeições. Com 5 respostas "sim" e 5 "não" em 90 dias, compara a recuperação
// do dia SEGUINTE com e sem cada hábito.
class Diario {
    // {id, emoji, nome, pergunta, categoria}
    static final String[][] HABITOS = {
        {"cafe_tarde", "☕", I18n.t("Café após 14h"), I18n.t("Tomou café depois das 14h?"), I18n.t("Alimentação")},
        {"cafeina", "🥤", I18n.t("Cafeína"), I18n.t("Consumiu cafeína?"), I18n.t("Alimentação")},
        {"alcool", "🍷", I18n.t("Álcool"), I18n.t("Bebeu álcool?"), I18n.t("Alimentação")},
        {"agua", "💧", I18n.t("Bebeu 2 L de água"), I18n.t("Bebeu pelo menos 2 L de água?"), I18n.t("Alimentação")},
        {"janta_tarde", "🍝", I18n.t("Jantou tarde"), I18n.t("Jantou perto da hora de dormir?"), I18n.t("Alimentação")},
        {"acucar", "🍰", I18n.t("Muito açúcar"), I18n.t("Comeu muito açúcar?"), I18n.t("Alimentação")},
        {"ultraprocessados", "🍟", I18n.t("Ultraprocessados"), I18n.t("Comeu ultraprocessados?"), I18n.t("Alimentação")},
        {"carne", "🥩", I18n.t("Comeu carne"), I18n.t("Comeu carne?"), I18n.t("Alimentação")},
        {"jejum", "⏳", I18n.t("Jejum"), I18n.t("Fez jejum?"), I18n.t("Alimentação")},
        {"suplemento", "💊", I18n.t("Suplemento"), I18n.t("Tomou suplemento?"), I18n.t("Alimentação")},
        {"creatina", "🧪", I18n.t("Creatina"), I18n.t("Tomou creatina?"), I18n.t("Alimentação")},
        {"tela", "📱", I18n.t("Celular na cama"), I18n.t("Usou o celular na cama?"), I18n.t("Sono")},
        {"leitura", "📖", I18n.t("Leitura à noite"), I18n.t("Leu antes de dormir?"), I18n.t("Sono")},
        {"cochilo", "😴", I18n.t("Cochilo"), I18n.t("Tirou um cochilo?"), I18n.t("Sono")},
        {"cama", "🛏️", I18n.t("Cama dividida"), I18n.t("Dividiu a cama?"), I18n.t("Sono")},
        {"pet", "🐶", I18n.t("Pet no quarto"), I18n.t("Dormiu com o pet no quarto?"), I18n.t("Sono")},
        {"banho", "🚿", I18n.t("Banho quente"), I18n.t("Tomou banho quente à noite?"), I18n.t("Sono")},
        {"horario_fixo", "⏰", I18n.t("Horário de sempre"), I18n.t("Dormiu no horário de sempre?"), I18n.t("Sono")},
        {"quarto_escuro", "🌑", I18n.t("Quarto escuro"), I18n.t("Dormiu em um quarto bem escuro?"), I18n.t("Sono")},
        {"melatonina", "🌙", I18n.t("Melatonina"), I18n.t("Tomou melatonina?"), I18n.t("Sono")},
        {"doente", "🤒", I18n.t("Doente"), I18n.t("Ficou doente?"), I18n.t("Saúde")},
        {"dor", "🩹", I18n.t("Dor no corpo"), I18n.t("Sentiu dor no corpo?"), I18n.t("Saúde")},
        {"remedio", "💉", I18n.t("Remédio"), I18n.t("Tomou algum remédio?"), I18n.t("Saúde")},
        {"alongamento", "🤸", I18n.t("Alongamento"), I18n.t("Fez alongamento?"), I18n.t("Saúde")},
        {"banho_frio", "🧊", I18n.t("Banho frio"), I18n.t("Tomou banho frio?"), I18n.t("Saúde")},
        {"massagem", "💆", I18n.t("Massagem"), I18n.t("Fez massagem?"), I18n.t("Saúde")},
        {"treino", "🏋️", I18n.t("Treinou"), I18n.t("Treinou hoje?"), I18n.t("Atividade")},
        {"caminhada", "🚶", I18n.t("Caminhada"), I18n.t("Fez uma caminhada?"), I18n.t("Atividade")},
        {"sol", "☀️", I18n.t("Sol de manhã"), I18n.t("Pegou sol de manhã?"), I18n.t("Atividade")},
        {"ar_livre", "🌳", I18n.t("Ar livre"), I18n.t("Passou tempo ao ar livre?"), I18n.t("Atividade")},
        {"estresse", "😣", I18n.t("Dia estressante"), I18n.t("O dia foi estressante?"), I18n.t("Mente e rotina")},
        {"aulas", "🎓", I18n.t("Muitas aulas"), I18n.t("Deu muitas aulas?"), I18n.t("Mente e rotina")},
        {"trabalho_tarde", "💼", I18n.t("Trabalhou até tarde"), I18n.t("Trabalhou até tarde?"), I18n.t("Mente e rotina")},
        {"meditacao", "🧘", I18n.t("Meditação"), I18n.t("Meditou?"), I18n.t("Mente e rotina")},
        {"respiracao", "🌬️", I18n.t("Respiração"), I18n.t("Fez exercício de respiração?"), I18n.t("Mente e rotina")},
        {"amigos", "🫂", I18n.t("Amigos ou família"), I18n.t("Passou tempo com amigos ou família?"), I18n.t("Mente e rotina")},
        {"viagem", "✈️", I18n.t("Viagem"), I18n.t("Viajou?"), I18n.t("Mente e rotina")},
        {"videogame", "🎮", I18n.t("Videogame"), I18n.t("Jogou videogame?"), I18n.t("Mente e rotina")},
    };
    static final String PADRAO_ATIVOS = "cafe_tarde;alcool;agua;janta_tarde;tela;treino;estresse;aulas;cochilo;sol";
    // Só para os efeitos: o humor do dia vira "bom" (4–5) ou "ruim" (1–2)
    static final String[][] DERIVADOS = {
        {"humor_bom", "🙂", I18n.t("Humor bom")},
        {"humor_ruim", "🙁", I18n.t("Humor ruim")},
    };
    static final String[] ROSTOS = {"😫", "🙁", "😐", "🙂", "😄"};
    static final String[] HUMORES = {I18n.t("Péssimo"), I18n.t("Ruim"), I18n.t("Normal"), I18n.t("Bom"), I18n.t("Ótimo")};
    static final int MINIMO = 5;   // respostas "sim" e "não" para mostrar o efeito
    static final int JANELA_DIAS = 90;

    // ---- guardar ----

    static TreeMap<LocalDate, JSONArray> ler(Context c, String arquivo) {
        TreeMap<LocalDate, JSONArray> m = new TreeMap<>();
        try {
            File f = new File(c.getFilesDir(), arquivo);
            if (!f.exists()) return m;
            JSONObject o = new JSONObject(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
            for (Iterator<String> it = o.keys(); it.hasNext(); ) {
                String k = it.next();
                m.put(LocalDate.parse(k), o.getJSONArray(k));
            }
        } catch (Exception ignored) {
        }
        return m;
    }

    static void salvar(Context c, String arquivo, TreeMap<LocalDate, JSONArray> m) {
        try {
            JSONObject o = new JSONObject();
            for (java.util.Map.Entry<LocalDate, JSONArray> e : m.entrySet()) if (e.getValue().length() > 0) o.put(e.getKey().toString(), e.getValue());
            Files.write(new File(c.getFilesDir(), arquivo).toPath(), o.toString().getBytes(StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
    }

    // Humor do dia (1–5) ou 0 se não marcado; guardado como "humor:N" na lista do dia
    static int humor(JSONArray a) {
        if (a != null) for (int i = 0; i < a.length(); i++) if (a.optString(i).startsWith("humor:")) return Integer.parseInt(a.optString(i).substring(6));
        return 0;
    }

    static void definirHumor(Context c, LocalDate d, int n) {
        TreeMap<LocalDate, JSONArray> m = ler(c, "diario.json");
        JSONArray a = m.getOrDefault(d, new JSONArray()), novo = new JSONArray();
        int atual = humor(a);
        for (int i = 0; i < a.length(); i++) if (!a.optString(i).startsWith("humor:")) novo.put(a.optString(i));
        if (atual != n) novo.put("humor:" + n);      // tocar no mesmo rosto desmarca
        m.put(d, novo);
        salvar(c, "diario.json", m);
    }

    static boolean marcado(JSONArray a, String id) {
        if (a == null) return false;
        if (id.equals("humor_bom")) return humor(a) >= 4;
        if (id.equals("humor_ruim")) { int h = humor(a); return h > 0 && h <= 2; }
        for (int i = 0; i < a.length(); i++) if (id.equals(a.optString(i))) return true;
        return false;
    }

    // Resposta explícita: 1 sim, -1 não, 0 sem resposta ("nao:<id>" na lista do dia)
    static int resposta(JSONArray a, String id) {
        if (a == null) return 0;
        for (int i = 0; i < a.length(); i++) {
            String x = a.optString(i);
            if (id.equals(x)) return 1;
            if (x.equals("nao:" + id)) return -1;
        }
        return 0;
    }

    // Tocar na resposta que já está marcada limpa a resposta
    static void responder(Context c, LocalDate d, String id, int valor) {
        TreeMap<LocalDate, JSONArray> m = ler(c, "diario.json");
        JSONArray a = m.getOrDefault(d, new JSONArray()), novo = new JSONArray();
        int atual = resposta(a, id);
        for (int i = 0; i < a.length(); i++) {
            String x = a.optString(i);
            if (!id.equals(x) && !x.equals("nao:" + id) && !x.startsWith("det:" + id + ":")) novo.put(x);
        }
        if (atual != valor) novo.put(valor > 0 ? id : "nao:" + id);
        m.put(d, novo);
        salvar(c, "diario.json", m);
    }

    static void definirResposta(Context c, LocalDate d, String id, int valor) {
        if (resposta(ler(c, "diario.json").get(d), id) != valor) responder(c, d, id, valor);
    }

    // ---- quanto e até que horas ----

    // {id, pergunta da quantidade (null = só o horário), unidade, pergunta do horário}
    static final String[][] DETALHES = {
        {"cafe_tarde", "Quantos copos?", "copos", "Último café"},
        {"cafeina", "Quantas porções?", "porções", "Última porção"},
        {"alcool", "Quantas doses?", "doses", "Última dose"},
        {"videogame", "Por quantas horas?", "h", "Parou de jogar"},
        {"janta_tarde", null, null, "Hora da refeição"},
    };

    static String nomeDe(Context c, String id) {
        for (String[] x : todos(c)) if (x[0].equals(id)) return x[2];
        return id;
    }

    static String[] detalheDe(String id) {
        for (String[] x : DETALHES) if (x[0].equals(id)) return x;
        return null;
    }

    // Guardado como "det:<id>:<quantidade>|<HH:mm>" na lista do dia (quantidade vazia = só horário)
    static String lerDetalhe(JSONArray a, String id) {
        if (a != null) for (int i = 0; i < a.length(); i++)
            if (a.optString(i).startsWith("det:" + id + ":")) return a.optString(i).substring(5 + id.length());
        return null;
    }

    static void salvarDetalhe(Context c, LocalDate d, String id, String valor) {
        TreeMap<LocalDate, JSONArray> m = ler(c, "diario.json");
        JSONArray a = m.getOrDefault(d, new JSONArray()), novo = new JSONArray();
        for (int i = 0; i < a.length(); i++) if (!a.optString(i).startsWith("det:" + id + ":")) novo.put(a.optString(i));
        novo.put("det:" + id + ":" + valor);
        m.put(d, novo);
        salvar(c, "diario.json", m);
    }

    static String textoDetalhe(String id, String valor) {
        String[] x = detalheDe(id), p = valor.split("\\|", -1);
        if (x == null || p.length < 2) return "";
        String q = p[0].isEmpty() ? "" : p[0] + " " + I18n.t(x[2]) + " · ";
        return q + I18n.t(x[3]) + ": " + p[1];
    }

    // ---- quais hábitos o diário pergunta ----

    static android.content.SharedPreferences prefs(Context c) { return c.getSharedPreferences("diario", Context.MODE_PRIVATE); }

    static List<String[]> meus(Context c) {
        List<String[]> l = new ArrayList<>();
        try {
            File f = new File(c.getFilesDir(), "journal_meus.json");
            if (!f.exists()) return l;
            JSONArray a = new JSONArray(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
            for (int i = 0; i < a.length(); i++) {
                JSONObject o = a.getJSONObject(i);
                String n = o.getString("nome");
                l.add(new String[]{o.getString("id"), "✦", n, n + "?", I18n.t("Meus hábitos")});
            }
        } catch (Exception ignored) {
        }
        return l;
    }

    static void criarMeu(Context c, String nome) {
        try {
            File f = new File(c.getFilesDir(), "journal_meus.json");
            JSONArray a = f.exists() ? new JSONArray(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8)) : new JSONArray();
            String id = "meu_" + System.currentTimeMillis();
            a.put(new JSONObject().put("id", id).put("nome", nome));
            Files.write(f.toPath(), a.toString().getBytes(StandardCharsets.UTF_8));
            definirAtivo(c, id, true);
        } catch (Exception ignored) {
        }
    }

    static void apagarMeu(Context c, String id) {
        try {
            File f = new File(c.getFilesDir(), "journal_meus.json");
            JSONArray a = new JSONArray(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8)), novo = new JSONArray();
            for (int i = 0; i < a.length(); i++) if (!id.equals(a.getJSONObject(i).getString("id"))) novo.put(a.getJSONObject(i));
            Files.write(f.toPath(), novo.toString().getBytes(StandardCharsets.UTF_8));
            definirAtivo(c, id, false);
        } catch (Exception ignored) {
        }
    }

    static List<String[]> todos(Context c) {
        List<String[]> l = new ArrayList<>(java.util.Arrays.asList(HABITOS));
        l.addAll(meus(c));
        return l;
    }

    static java.util.Set<String> ativos(Context c) {
        return new java.util.LinkedHashSet<>(java.util.Arrays.asList(prefs(c).getString("journal_ativos", PADRAO_ATIVOS).split(";")));
    }

    static void definirAtivo(Context c, String id, boolean ligado) {
        java.util.Set<String> s = ativos(c);
        if (ligado) s.add(id); else s.remove(id);
        prefs(c).edit().putString("journal_ativos", String.join(";", s)).apply();
    }

    static List<String[]> perguntas(Context c) {
        java.util.Set<String> a = ativos(c);
        List<String[]> l = new ArrayList<>();
        for (String[] x : todos(c)) if (a.contains(x[0])) l.add(x);
        return l;
    }

    // Dia e horário escolhidos no + de uma hora da linha do tempo (valem por 15 min ou até a próxima refeição)
    static LocalDate alvoDia;
    static String alvoHora;
    static long alvoQuando;

    static void definirAlvo(LocalDate d, String hora) { alvoDia = d; alvoHora = hora; alvoQuando = System.currentTimeMillis(); }

    static void limparAlvo() { alvoDia = null; alvoHora = null; }

    static void adicionarRefeicao(Context c, JSONObject r) {
        TreeMap<LocalDate, JSONArray> m = ler(c, "refeicoes.json");
        LocalDate hoje = LocalDate.now(Dia.FUSO), dd = hoje;
        if (alvoDia != null && System.currentTimeMillis() - alvoQuando < 15 * 60000) {
            dd = alvoDia;
            try {
                if (alvoHora != null) r.put("hora", alvoHora);
                if (dd.isAfter(hoje)) r.put("planejado", true);
            } catch (Exception ignored) {
            }
        }
        limparAlvo();
        JSONArray a = m.getOrDefault(dd, new JSONArray());
        a.put(r);
        m.put(dd, a);
        salvar(c, "refeicoes.json", m);
    }

    static void apagarRefeicao(Context c, LocalDate d, int i) {
        TreeMap<LocalDate, JSONArray> m = ler(c, "refeicoes.json");
        JSONArray a = m.get(d);
        if (a == null) return;
        a.remove(i);
        m.put(d, a);
        salvar(c, "refeicoes.json", m);
    }

    // Totais do dia, na ordem de Comida.CHAVES (kcal, proteína, carbo, gordura, fibra, sódio, açúcar)
    static double[] totais(JSONArray refeicoes) {
        double[] t = new double[Comida.CHAVES.length];
        if (refeicoes == null) return t;
        for (int i = 0; i < refeicoes.length(); i++) {
            JSONObject r = refeicoes.optJSONObject(i);
            if (r == null || r.optBoolean("planejado")) continue;     // planejada não conta até comer
            for (int k = 0; k < t.length; k++) t[k] += r.optDouble(Comida.CHAVES[k], 0);
        }
        return t;
    }

    // Acrescenta diário e alimentação de hoje ao que a IA recebe
    static void complementar(Context c, JSONObject resumo) {
        try {
            LocalDate hoje = LocalDate.now(Dia.FUSO);
            JSONArray h = ler(c, "diario.json").get(hoje);
            JSONArray nomes = new JSONArray();
            for (String[] x : todos(c)) if (marcado(h, x[0])) nomes.put(x[2]);
            resumo.put("diario_hoje", nomes);
            JSONObject det = new JSONObject();
            for (String[] x : DETALHES) { String v = lerDetalhe(h, x[0]); if (v != null) det.put(x[0], textoDetalhe(x[0], v)); }
            if (det.length() > 0) resumo.put("diario_detalhes", det);
            int hu = humor(h);
            if (hu > 0) resumo.put("humor_hoje", HUMORES[hu - 1]);
            JSONArray pe = new JSONArray();
            JSONObject perc = ler(c);
            for (java.util.Iterator<String> it = perc.keys(); it.hasNext(); ) {
                String k = it.next();
                java.time.Instant t = java.time.Instant.ofEpochMilli(Long.parseLong(k));
                if (Dia.dia(t).equals(hoje)) pe.put(new JSONObject().put("treino_inicio", Dia.hora(t)).put("sentiu", PERCEBIDO[perc.optInt(k) - 1]));
            }
            resumo.put("esforco_percebido_treinos", pe);
            resumo.put("musculacao_7_dias", Musculacao.paraIA(c));
            JSONObject programa = Programas.paraIA(c);
            if (programa != null) resumo.put("programa_de_musculacao", programa);
            JSONObject plano = Plano.paraIA(c);
            if (plano != null) resumo.put("plano_de_treino", plano);
            JSONArray r = ler(c, "refeicoes.json").get(hoje);
            double[] t = totais(r);
            JSONObject a = new JSONObject();
            a.put("refeicoes", r == null ? 0 : r.length());
            for (int k = 0; k < t.length; k++) a.put(Comida.CHAVES[k], Math.round(t[k]));
            double[] meta = Comida.metas(c, resumo.optDouble("peso_kg", Double.NaN));
            JSONObject m = new JSONObject();
            for (int k = 0; k < meta.length; k++) m.put(Comida.CHAVES[k], Math.round(meta[k]));
            a.put("metas", m);
            a.put("nota_alimentacao", Comida.nota(t, meta, kcalUltra(r)));
            resumo.put("alimentacao_hoje", a);
            JSONArray efeitos = new JSONArray();
            for (Efeito e : efeitos(c, Health.historicoSalvo(c))) {
                if (!e.pronto) continue;
                efeitos.put(new JSONObject().put("habito", e.nome).put("recuperacao_dia_seguinte", Math.round(e.rec)).put("sono", Math.round(e.sono)));
            }
            resumo.put("efeito_dos_habitos", efeitos);
        } catch (Exception ignored) {
        }
    }

    // ---- esforço percebido dos treinos (files/percebido.json: início em ms → 1–5) ----

    static final String[] PERCEBIDO = {I18n.t("Muito leve"), I18n.t("Leve"), I18n.t("Moderado"), I18n.t("Pesado"), I18n.t("Exaustivo")};

    static JSONObject ler(Context c) {
        try {
            File f = new File(c.getFilesDir(), "percebido.json");
            if (f.exists()) return new JSONObject(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONObject();
    }

    static void percebido(Context c, long inicio, int n) {
        JSONObject o = ler(c);
        try { o.put(String.valueOf(inicio), n); } catch (Exception ignored) { }
        try { Files.write(new File(c.getFilesDir(), "percebido.json").toPath(), o.toString().getBytes(StandardCharsets.UTF_8)); } catch (Exception ignored) { }
    }

    static int percebido(Context c, long inicio) { return ler(c).optInt(String.valueOf(inicio), 0); }

    // ---- efeitos ----

    static final class Efeito {
        String id, emoji, nome;
        int com, sem;
        double rec, sono;      // diferença média (com − sem) no dia seguinte, em pontos
        double recCom, recSem; // recuperação média nos dias seguintes
        double impacto;        // diferença em % da recuperação dos dias sem o hábito
        boolean pronto;
    }

    // Compara a recuperação do dia seguinte, só com respostas explícitas dos últimos 90 dias.
    // É associação, não causa: outras coisas podem ter acontecido nos mesmos dias.
    static List<Efeito> efeitos(Context c, TreeMap<LocalDate, JSONObject> hist) {
        TreeMap<LocalDate, JSONArray> diario = ler(c, "diario.json");
        List<Efeito> l = new ArrayList<>();
        if (diario.isEmpty() || hist == null) return l;
        LocalDate limite = LocalDate.now(Dia.FUSO).minusDays(JANELA_DIAS);
        List<String[]> lista = new ArrayList<>(todos(c));
        lista.addAll(java.util.Arrays.asList(DERIVADOS));
        for (String[] h : lista) {
            Efeito e = new Efeito();
            e.id = h[0]; e.emoji = h[1]; e.nome = h[2];
            double sRecCom = 0, sRecSem = 0, sSonoCom = 0, sSonoSem = 0;
            int nSonoCom = 0, nSonoSem = 0;
            boolean respondido = false;
            for (java.util.Map.Entry<LocalDate, JSONArray> d : diario.entrySet()) {
                if (d.getKey().isBefore(limite)) continue;
                int r = respostaDe(d.getValue(), h[0]);
                if (r == 0) continue;
                respondido = true;
                JSONObject seg = hist.get(d.getKey().plusDays(1));
                if (seg == null) continue;
                int rec = seg.optInt("rec", -1), sono = seg.optInt("sono", -1);
                if (rec < 0) continue;
                if (r > 0) { sRecCom += rec; e.com++; if (sono >= 0) { sSonoCom += sono; nSonoCom++; } }
                else { sRecSem += rec; e.sem++; if (sono >= 0) { sSonoSem += sono; nSonoSem++; } }
            }
            if (!respondido) continue;
            e.pronto = e.com >= MINIMO && e.sem >= MINIMO;
            if (e.pronto) {
                e.recCom = sRecCom / e.com;
                e.recSem = sRecSem / e.sem;
                e.rec = e.recCom - e.recSem;
                e.impacto = e.recSem > 0 ? e.rec / e.recSem * 100 : 0;
                if (nSonoCom > 0 && nSonoSem > 0) e.sono = sSonoCom / nSonoCom - sSonoSem / nSonoSem;
            }
            l.add(e);
        }
        l.sort((a, b) -> a.pronto != b.pronto ? (a.pronto ? -1 : 1) : Double.compare(b.impacto, a.impacto));
        return l;
    }

    // O humor do dia responde pelos hábitos derivados
    static int respostaDe(JSONArray a, String id) {
        int hu = humor(a);
        if (id.equals("humor_bom")) return hu == 0 ? 0 : hu >= 4 ? 1 : -1;
        if (id.equals("humor_ruim")) return hu == 0 ? 0 : hu <= 2 ? 1 : -1;
        return resposta(a, id);
    }

    // ---- a página ----

    final Health h;
    final int d;
    LocalDate dia = LocalDate.now(Dia.FUSO);
    Linha linha;
    String analisando;          // texto enquanto a IA lê a foto

    Diario(Health h) { this.h = h; d = h.d; }

    Journal journal;
    int modo = 0;              // 0 hábitos, 1 o dia (linha do tempo e alimentação)

    void mostrarDia() {
        modo = 1;
        mostrar(h.paginas[3]);
    }

    void mostrar(LinearLayout c) {
        if (analisando != null) modo = 1;
        c.removeAllViews();
        c.addView(h.tituloPagina(I18n.t("Diário"), Fitness.cap(Health.dataHoje().toLowerCase(Dados.BR))));
        LinearLayout seg = new LinearLayout(h);
        seg.setPadding(3 * d, 3 * d, 3 * d, 3 * d);
        seg.setBackground(h.fundoCor(Tema.trilho, 14));
        String[] nomes = {I18n.t("Hábitos"), I18n.t("Dia")};
        for (int i = 0; i < 2; i++) {
            final int n = i;
            TextView t = h.texto(nomes[i], 13, modo == i ? Tema.textoBotao : Tema.texto2);
            t.setTypeface(h.medio);
            t.setGravity(Gravity.CENTER);
            t.setPadding(0, 8 * d, 0, 8 * d);
            if (modo == i) t.setBackground(h.fundoCor(Tema.botao, 12));
            t.setOnClickListener(v -> { modo = n; mostrar(c); });
            seg.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        }
        c.addView(seg, h.margem(12));
        if (modo == 0) {
            new Journal(h, this).pagina(c);
            return;
        }
        if (this.linha == null) this.linha = new Linha(h);
        this.linha.refazer = () -> mostrar(c);
        c.addView(this.linha.aneis(), h.margem(14));
        c.addView(this.linha.cartao(), h.margem(12));
        c.addView(cartaoComida(c), h.margem(12));
    }

    // O dia em ordem: sono, treinos, refeições (hábitos e humor no fim, porque não têm horário)
    View cartaoLinhaDoTempo() {
        LinearLayout k = h.cartao();
        TextView t = h.tituloCartao(I18n.t("Linha do tempo"));
        t.setTypeface(h.medio);
        k.addView(t);
        Dia dd = h.dia != null && h.dia.alvo.equals(dia) ? h.dia : h.fonte != null ? new Dia(h, h.fonte, dia).calcular() : null;
        java.util.List<Object[]> itens = new ArrayList<>();      // {instante, cor, título, detalhe}
        if (dd != null) {
            if (dd.temSono) {
                itens.add(new Object[]{dd.deitou, Tema.SONO, I18n.t("Deitou"), I18n.t("noite de ") + Health.horas(dd.minDormindo) + I18n.t(" dormindo · nota ") + dd.sono + "%"});
                itens.add(new Object[]{dd.levantou, Tema.SONO, I18n.t("Acordou"), I18n.t("recuperação ") + (dd.recuperacao < 0 ? "—" : dd.recuperacao + "%")});
            }
            for (Dia.Treino tr : dd.treinos) {
                int p = percebido(h, tr.id);
                itens.add(new Object[]{java.time.Instant.ofEpochMilli(tr.id), Tema.ESFORCO, tr.nome + " · " + Health.horas(tr.minutos),
                    I18n.t("esforço ") + Dia.e21(tr.esforco) + (tr.fcMedia > 0 ? I18n.t(" · média ") + tr.fcMedia + I18n.t(" bpm") : "") + (p > 0 ? I18n.t(" · sentiu ") + PERCEBIDO[p - 1].toLowerCase(Locale.ROOT) : "")});
            }
        }
        JSONArray refs = ler(h, "refeicoes.json").get(dia);
        if (refs != null) for (int i = 0; i < refs.length(); i++) {
            JSONObject r = refs.optJSONObject(i);
            if (r == null) continue;
            try {
                java.time.LocalTime hr = java.time.LocalTime.parse(r.optString("hora", "12:00"));
                itens.add(new Object[]{dia.atTime(hr).atZone(Dia.FUSO).toInstant(), Tema.ENERGIA, r.optString("prato"), Math.round(r.optDouble("kcal")) + " kcal"});
            } catch (Exception ignored) {
            }
        }
        itens.sort((a, b) -> ((java.time.Instant) a[0]).compareTo((java.time.Instant) b[0]));
        if (itens.isEmpty()) k.addView(h.texto(I18n.t("Nada registrado neste dia ainda."), 13, Tema.texto3), h.margem(8));
        for (int i = 0; i < itens.size(); i++) {
            Object[] it = itens.get(i);
            LinearLayout lin = new LinearLayout(h);
            TextView hora = h.texto(Dia.hora((java.time.Instant) it[0]), 13, Tema.texto3);
            hora.setPadding(0, 2 * d, 0, 0);
            lin.addView(hora, new LinearLayout.LayoutParams(48 * d, -2));
            // trilho vertical com a bolinha da cor do tipo
            LinearLayout trilho = new LinearLayout(h);
            trilho.setOrientation(LinearLayout.VERTICAL);
            trilho.setGravity(Gravity.CENTER_HORIZONTAL);
            View bola = new View(h);
            bola.setBackground(h.fundoCor((Integer) it[1], 6));
            LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(10 * d, 10 * d);
            bp.topMargin = 5 * d;
            trilho.addView(bola, bp);
            if (i < itens.size() - 1) {
                View fio = new View(h);
                fio.setBackgroundColor(Tema.linha);
                trilho.addView(fio, new LinearLayout.LayoutParams(Math.max(1, d), 34 * d));
            }
            lin.addView(trilho, new LinearLayout.LayoutParams(24 * d, -1));
            LinearLayout e = new LinearLayout(h);
            e.setOrientation(LinearLayout.VERTICAL);
            e.setPadding(8 * d, 0, 0, 10 * d);
            TextView n = h.texto((String) it[2], 14, Tema.texto);
            n.setTypeface(h.medio);
            e.addView(n);
            e.addView(h.texto((String) it[3], 12, Tema.texto3));
            lin.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
            k.addView(lin, h.margem(i == 0 ? 12 : 0));
        }
        JSONArray marc = ler(h, "diario.json").get(dia);
        StringBuilder hab = new StringBuilder();
        for (String[] x : todos(h)) if (marcado(marc, x[0])) hab.append(hab.length() > 0 ? "  " : "").append(x[1]).append(' ').append(x[2]);
        int hu = humor(marc);
        if (hu > 0 || hab.length() > 0) {
            k.addView(h.separador(), h.margem(6));
            TextView x = h.texto((hu > 0 ? ROSTOS[hu - 1] + I18n.t(" Humor ") + HUMORES[hu - 1].toLowerCase(Locale.ROOT) + (hab.length() > 0 ? "\n" : "") : "") + hab, 13, Tema.texto2);
            x.setLineSpacing(0, 1.3f);
            x.setPadding(0, 10 * d, 0, 0);
            k.addView(x);
        }
        return k;
    }

    View cartaoComida(LinearLayout pagina) {
        LinearLayout k = h.cartao();
        LinearLayout cab = new LinearLayout(h);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = h.tituloCartao(I18n.t("Alimentação de hoje"));
        t.setTypeface(h.medio);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView metasBt = h.texto(Comida.metasDefinidas(h) ? I18n.t("Metas") : I18n.t("Definir metas"), 12, Tema.texto2);
        metasBt.setTypeface(h.medio);
        metasBt.setPadding(12 * d, 6 * d, 12 * d, 6 * d);
        metasBt.setBackground(h.fundoCor(Tema.trilho, 14));
        metasBt.setOnClickListener(v -> h.comida.editarMetas());
        cab.addView(metasBt);
        k.addView(cab);

        LocalDate hoje = LocalDate.now(Dia.FUSO);
        JSONArray r = ler(h, "refeicoes.json").get(hoje);
        double[] tot = totais(r);
        double[] meta = Comida.metas(h, h.dia != null ? h.dia.peso : Double.NaN);
        int nota = Comida.nota(tot, meta, kcalUltra(r));
        // calorias e macros na mesma grade do cartão da tela inicial
        LinearLayout topo = new LinearLayout(h);
        topo.addView(h.colunaCaloria("Consumidas", Math.round(tot[0])), new LinearLayout.LayoutParams(0, -2, 1));
        topo.addView(h.colunaCaloria("Meta", Math.round(meta[0])), new LinearLayout.LayoutParams(0, -2, 1));
        topo.addView(h.colunaCaloria("Gastas", h.dia == null || Double.isNaN(h.dia.kcalGasto) ? -1 : Math.round(h.dia.kcalGasto)), new LinearLayout.LayoutParams(0, -2, 1));
        k.addView(topo, h.margem(14));
        LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-1, 6 * d);
        bp.topMargin = 12 * d;
        k.addView(h.barraProgresso(Tema.ENERGIA, tot[0] / Math.max(1, meta[0])), bp);
        int[] cores = {Tema.ENERGIA, 0xFFE5739B, Tema.AZUL, Tema.ESFORCO, 0xFF8BC34A, Tema.VERMELHO, 0xFFE57BC8};
        for (int i = 1; i < Comida.CHAVES.length; i++) {
            boolean passou = i >= 5 && tot[i] > meta[i];      // sódio e açúcar são limites
            k.addView(h.linhaMacro(Comida.NOMES[i], passou ? Tema.VERMELHO : cores[i], tot[i], meta[i], Comida.UNIDADES[i], passou), h.margem(i == 1 ? 16 : 10));
        }
        if (nota >= 0) {
            LinearLayout nl = new LinearLayout(h);
            nl.setGravity(Gravity.CENTER_VERTICAL);
            nl.addView(Tela.nomeForte(h, "Nota da alimentação"), new LinearLayout.LayoutParams(0, -2, 1));
            TextView nv = h.texto(String.valueOf(nota), 16, Tema.ENERGIA);
            nv.setTypeface(Tema.fNumeroM);
            nl.addView(nv);
            k.addView(h.separador(), h.margem(12));
            k.addView(nl, h.margem(10));
        }
        if (analisando != null) {
            TextView a = h.texto(analisando, 13, Tema.SONO);
            a.setPadding(0, 12 * d, 0, 0);
            k.addView(a);
        }
        TextView foto = h.botao(I18n.t("Foto da refeição"));
        foto.setOnClickListener(v -> { limparAlvo(); h.tirarFoto(); });
        k.addView(foto, h.margem(14));
        int[] icones = {R.drawable.ic_escrever, R.drawable.ic_codigo, R.drawable.ic_buscar, R.drawable.ic_favorito, R.drawable.ic_galeria};
        String[] nomes = {I18n.t("Escrever"), I18n.t("Código"), I18n.t("Buscar"), I18n.t("Favoritos"), I18n.t("Galeria")};
        LinearLayout bts = new LinearLayout(h);
        for (int i = 0; i < icones.length; i++) {
            final int n = i;
            LinearLayout b = new LinearLayout(h);
            b.setOrientation(LinearLayout.VERTICAL);
            b.setGravity(Gravity.CENTER_HORIZONTAL);
            b.setPadding(0, 10 * d, 0, 9 * d);
            b.setBackground(new android.graphics.drawable.RippleDrawable(android.content.res.ColorStateList.valueOf(Tema.comAlfa(Tema.texto, 0x22)),
                h.fundoCor(Tema.trilho, 14), null));
            android.widget.ImageView ic = new android.widget.ImageView(h);
            ic.setImageResource(icones[i]);
            ic.setImageTintList(android.content.res.ColorStateList.valueOf(Tema.texto));
            b.addView(ic, new LinearLayout.LayoutParams(22 * d, 22 * d));
            TextView tx = h.texto(nomes[i], 11, Tema.texto2);
            tx.setTypeface(h.medio);
            tx.setPadding(0, 5 * d, 0, 0);
            tx.setGravity(Gravity.CENTER);
            tx.setSingleLine(true);
            b.addView(tx, new LinearLayout.LayoutParams(-1, -2));
            b.setOnClickListener(v -> {
                limparAlvo();
                switch (n) {
                    case 0: h.comida.porTexto(); break;
                    case 1: h.lerCodigo(); break;
                    case 2: h.comida.busca(); break;
                    case 3: h.comida.favoritos(); break;
                    default: h.escolherFoto();
                }
            });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
            if (i > 0) p.leftMargin = 6 * d;
            bts.addView(b, p);
        }
        k.addView(bts, h.margem(8));
        k.addView(h.texto(I18n.t("As refeições aparecem na linha do tempo, acima."), 12, Tema.texto3), h.margem(8));
        return k;
    }

    // Calorias que vieram de refeições marcadas como ultraprocessadas
    static double kcalUltra(JSONArray r) {
        double s = 0;
        if (r != null) for (int i = 0; i < r.length(); i++) {
            JSONObject x = r.optJSONObject(i);
            if (x != null && !x.optBoolean("planejado") && x.optBoolean("ultraprocessado")) s += x.optDouble("kcal", 0);
        }
        return s;
    }
}

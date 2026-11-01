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

// Diário: os hábitos do dia (marcados em um toque) e as refeições (por foto,
// lidas pela IA). Com alguns dias marcados, mostra o que mais mexe com a
// recuperação e o sono do dia SEGUINTE — comparando dias com e sem o hábito.
class Diario {
    static final String[][] HABITOS = {
        {"cafe_tarde", "☕", "Café após 14h"},
        {"alcool", "🍷", "Álcool"},
        {"treino", "🏋️", "Treinou"},
        {"tela", "📱", "Celular na cama"},
        {"janta_tarde", "🍝", "Jantou tarde"},
        {"estresse", "😣", "Dia estressante"},
        {"aulas", "🎓", "Muitas aulas"},
        {"cochilo", "😴", "Cochilo"},
        {"leitura", "📖", "Leitura à noite"},
        {"banho", "🚿", "Banho quente"},
        {"suplemento", "💊", "Suplemento"},
        {"doente", "🤒", "Doente"},
        {"agua", "💧", "Bebeu 2 L de água"},
        {"sol", "☀️", "Sol de manhã"},
        {"pet", "🐶", "Pet no quarto"},
        {"cama", "🛏️", "Cama dividida"},
    };
    // Só para os efeitos: o humor do dia vira "bom" (4–5) ou "ruim" (1–2)
    static final String[][] DERIVADOS = {
        {"humor_bom", "🙂", "Humor bom"},
        {"humor_ruim", "🙁", "Humor ruim"},
    };
    static final String[] ROSTOS = {"😫", "🙁", "😐", "🙂", "😄"};
    static final String[] HUMORES = {"Péssimo", "Ruim", "Normal", "Bom", "Ótimo"};
    static final int MINIMO = 3;   // dias com e sem o hábito para mostrar o efeito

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

    static void alternar(Context c, LocalDate d, String id) {
        TreeMap<LocalDate, JSONArray> m = ler(c, "diario.json");
        JSONArray a = m.getOrDefault(d, new JSONArray()), novo = new JSONArray();
        boolean tinha = false;
        for (int i = 0; i < a.length(); i++) {
            if (id.equals(a.optString(i))) tinha = true; else novo.put(a.optString(i));
        }
        if (!tinha) novo.put(id);
        m.put(d, novo);
        salvar(c, "diario.json", m);
    }

    static void adicionarRefeicao(Context c, JSONObject r) {
        TreeMap<LocalDate, JSONArray> m = ler(c, "refeicoes.json");
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        JSONArray a = m.getOrDefault(hoje, new JSONArray());
        a.put(r);
        m.put(hoje, a);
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
            if (r == null) continue;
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
            for (String[] x : HABITOS) if (marcado(h, x[0])) nomes.put(x[2]);
            resumo.put("diario_hoje", nomes);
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

    static final String[] PERCEBIDO = {"Muito leve", "Leve", "Moderado", "Pesado", "Exaustivo"};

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
        double rec, sono;      // diferença média (com − sem) no dia seguinte
        boolean pronto;
    }

    static List<Efeito> efeitos(Context c, TreeMap<LocalDate, JSONObject> hist) {
        TreeMap<LocalDate, JSONArray> diario = ler(c, "diario.json");
        List<Efeito> l = new ArrayList<>();
        if (diario.isEmpty() || hist == null) return l;
        List<String[]> todos = new ArrayList<>(java.util.Arrays.asList(HABITOS));
        todos.addAll(java.util.Arrays.asList(DERIVADOS));
        for (String[] h : todos) {
            Efeito e = new Efeito();
            e.id = h[0]; e.emoji = h[1]; e.nome = h[2];
            double sRecCom = 0, sRecSem = 0, sSonoCom = 0, sSonoSem = 0;
            int nRecCom = 0, nRecSem = 0;
            // só conta dias em que o diário foi aberto (dias sem nenhuma marca não dizem nada)
            for (java.util.Map.Entry<LocalDate, JSONArray> d : diario.entrySet()) {
                JSONObject seg = hist.get(d.getKey().plusDays(1));
                if (seg == null) continue;
                int rec = seg.optInt("rec", -1), sono = seg.optInt("sono", -1);
                if (rec < 0) continue;
                boolean m = marcado(d.getValue(), h[0]);
                if (m) { sRecCom += rec; sSonoCom += Math.max(0, sono); nRecCom++; }
                else { sRecSem += rec; sSonoSem += Math.max(0, sono); nRecSem++; }
            }
            e.com = nRecCom; e.sem = nRecSem;
            if (nRecCom > 0 || marcadoAlgumaVez(diario, h[0])) {
                e.pronto = nRecCom >= MINIMO && nRecSem >= MINIMO;
                if (e.pronto) {
                    e.rec = sRecCom / nRecCom - sRecSem / nRecSem;
                    e.sono = sSonoCom / nRecCom - sSonoSem / nRecSem;
                }
                l.add(e);
            }
        }
        l.sort((a, b) -> a.pronto != b.pronto ? (a.pronto ? -1 : 1) : Double.compare(Math.abs(b.rec), Math.abs(a.rec)));
        return l;
    }

    static boolean marcadoAlgumaVez(TreeMap<LocalDate, JSONArray> d, String id) {
        for (JSONArray a : d.values()) if (marcado(a, id)) return true;
        return false;
    }

    // ---- a página ----

    final Health h;
    final int d;
    LocalDate dia = LocalDate.now(Dia.FUSO);
    String analisando;          // texto enquanto a IA lê a foto

    Diario(Health h) { this.h = h; d = h.d; }

    void mostrar(LinearLayout c) {
        c.removeAllViews();
        LinearLayout tt = new LinearLayout(h);
        tt.setOrientation(LinearLayout.VERTICAL);
        tt.addView(h.rotulo(Health.dataHoje()));
        TextView t = h.texto("Diário", 32, Tema.texto);
        t.setTypeface(h.negrito);
        tt.addView(t);
        c.addView(tt);

        // hábitos
        LinearLayout k = h.cartao();
        LinearLayout cab = new LinearLayout(h);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView kt = h.texto("Como foi o dia?", 17, Tema.texto);
        kt.setTypeface(h.medio);
        cab.addView(kt, new LinearLayout.LayoutParams(0, -2, 1));
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        for (int i = 1; i >= 0; i--) {
            LocalDate dd = hoje.minusDays(i);
            TextView ch = h.texto(i == 0 ? "Hoje" : "Ontem", 12, 0);
            ch.setTypeface(h.medio);
            ch.setPadding(12 * d, 6 * d, 12 * d, 6 * d);
            boolean sel = dd.equals(dia);
            ch.setTextColor(sel ? Tema.textoBotao : Tema.texto2);
            ch.setBackground(h.fundoCor(sel ? Tema.botao : Tema.trilho, 14));
            ch.setOnClickListener(v -> { dia = dd; mostrar(c); });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-2, -2);
            p.leftMargin = 6 * d;
            cab.addView(ch, p);
        }
        k.addView(cab);
        k.addView(h.texto("Toque no que aconteceu. Marque todo dia: é assim que o app descobre o que mexe com você.", 12, Tema.texto3));
        JSONArray marcados = ler(h, "diario.json").get(dia);
        LinearLayout linha = null;
        for (int i = 0; i < HABITOS.length; i++) {
            if (i % 2 == 0) {
                linha = new LinearLayout(h);
                k.addView(linha, h.margem(i == 0 ? 14 : 8));
            }
            String[] x = HABITOS[i];
            boolean on = marcado(marcados, x[0]);
            TextView ch = h.texto(x[1] + "  " + x[2], 13, on ? Tema.textoBotao : Tema.texto);
            ch.setSingleLine(true);
            ch.setEllipsize(android.text.TextUtils.TruncateAt.END);
            ch.setPadding(12 * d, 11 * d, 12 * d, 11 * d);
            ch.setBackground(h.fundoCor(on ? Tema.botao : Tema.trilho, 14));
            ch.setOnClickListener(v -> {
                v.performHapticFeedback(android.view.HapticFeedbackConstants.KEYBOARD_TAP);
                alternar(h, dia, x[0]);
                mostrar(c);
            });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
            if (i % 2 == 1) p.leftMargin = 8 * d;
            linha.addView(ch, p);
        }
        // humor do dia
        LinearLayout hum = new LinearLayout(h);
        hum.setGravity(Gravity.CENTER_VERTICAL);
        TextView ht = h.texto("Humor", 14, Tema.texto2);
        hum.addView(ht, new LinearLayout.LayoutParams(0, -2, 1));
        int atual = humor(marcados);
        for (int i = 1; i <= 5; i++) {
            final int n = i;
            TextView r = h.texto(ROSTOS[i - 1], 22, Tema.texto);
            r.setGravity(Gravity.CENTER);
            r.setBackground(h.fundoCor(atual == i ? Tema.comAlfa(Tema.ENERGIA, 0x55) : Tema.trilho, 20));
            r.setAlpha(atual == 0 || atual == i ? 1f : 0.45f);
            r.setOnClickListener(v -> {
                v.performHapticFeedback(android.view.HapticFeedbackConstants.KEYBOARD_TAP);
                definirHumor(h, dia, n);
                mostrar(c);
            });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(42 * d, 42 * d);
            p.leftMargin = 6 * d;
            hum.addView(r, p);
        }
        k.addView(h.separador(), h.margem(16));
        k.addView(hum, h.margem(12));
        c.addView(k, h.margem(16));
        c.addView(cartaoLinhaDoTempo(), h.margem(12));

        c.addView(cartaoComida(c), h.margem(12));
        c.addView(cartaoEfeitos(), h.margem(12));
    }

    // O dia em ordem: sono, treinos, refeições (hábitos e humor no fim, porque não têm horário)
    View cartaoLinhaDoTempo() {
        LinearLayout k = h.cartao();
        TextView t = h.texto("Linha do tempo", 17, Tema.texto);
        t.setTypeface(h.medio);
        k.addView(t);
        Dia dd = h.dia != null && h.dia.alvo.equals(dia) ? h.dia : h.fonte != null ? new Dia(h, h.fonte, dia).calcular() : null;
        java.util.List<Object[]> itens = new ArrayList<>();      // {instante, cor, título, detalhe}
        if (dd != null) {
            if (dd.temSono) {
                itens.add(new Object[]{dd.deitou, Tema.SONO, "Deitou", "noite de " + Health.horas(dd.minDormindo) + " dormindo · nota " + dd.sono + "%"});
                itens.add(new Object[]{dd.levantou, Tema.SONO, "Acordou", "recuperação " + (dd.recuperacao < 0 ? "—" : dd.recuperacao + "%")});
            }
            for (Dia.Treino tr : dd.treinos) {
                int p = percebido(h, tr.id);
                itens.add(new Object[]{java.time.Instant.ofEpochMilli(tr.id), Tema.ESFORCO, tr.nome + " · " + Health.horas(tr.minutos),
                    "esforço " + tr.esforco + "%" + (tr.fcMedia > 0 ? " · média " + tr.fcMedia + " bpm" : "") + (p > 0 ? " · sentiu " + PERCEBIDO[p - 1].toLowerCase(Locale.ROOT) : "")});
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
        if (itens.isEmpty()) k.addView(h.texto("Nada registrado neste dia ainda.", 13, Tema.texto3), h.margem(8));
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
        for (String[] x : HABITOS) if (marcado(marc, x[0])) hab.append(hab.length() > 0 ? "  " : "").append(x[1]).append(' ').append(x[2]);
        int hu = humor(marc);
        if (hu > 0 || hab.length() > 0) {
            k.addView(h.separador(), h.margem(6));
            TextView x = h.texto((hu > 0 ? ROSTOS[hu - 1] + " Humor " + HUMORES[hu - 1].toLowerCase(Locale.ROOT) + (hab.length() > 0 ? "\n" : "") : "") + hab, 13, Tema.texto2);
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
        TextView t = h.texto("Alimentação de hoje", 17, Tema.texto);
        t.setTypeface(h.medio);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView metasBt = h.texto(Comida.metasDefinidas(h) ? "Metas" : "Definir metas", 12, Tema.texto2);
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
        // nota da alimentação + calorias
        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        int nota = Comida.nota(tot, meta, kcalUltra(r));
        Anel anel = new Anel(h, Tema.ENERGIA, 7);
        anel.sufixo = "";
        anel.definir(nota);
        topo.addView(anel, new LinearLayout.LayoutParams(66 * d, 66 * d));
        LinearLayout tt = new LinearLayout(h);
        tt.setOrientation(LinearLayout.VERTICAL);
        tt.setPadding(14 * d, 0, 0, 0);
        TextView kc = h.texto(Math.round(tot[0]) + " de " + Math.round(meta[0]) + " kcal", 20, Tema.texto);
        kc.setTypeface(h.medio);
        tt.addView(kc);
        tt.addView(h.texto(nota < 0 ? "Nota da alimentação aparece com a primeira refeição" : "Nota da alimentação · "
            + (nota >= 80 ? "ótima" : nota >= 60 ? "boa" : nota >= 40 ? "regular" : "fraca"), 12, Tema.texto3));
        topo.addView(tt, new LinearLayout.LayoutParams(0, -2, 1));
        k.addView(topo, h.margem(12));
        // barras das metas
        int[] cores = {Tema.ENERGIA, Tema.RECUPERACAO, Tema.AZUL, Tema.ESFORCO, 0xFF8BC34A, Tema.VERMELHO, 0xFFE57BC8};
        for (int i = 1; i < Comida.CHAVES.length; i++) {
            boolean limite = i >= 5;
            LinearLayout lin = new LinearLayout(h);
            lin.setGravity(Gravity.CENTER_VERTICAL);
            lin.addView(h.texto(Comida.NOMES[i], 13, Tema.texto2), new LinearLayout.LayoutParams(68 * d, -2));
            FrameLayout trilho = new FrameLayout(h);
            trilho.setBackground(h.fundoCor(Tema.trilho, 4));
            View b = new View(h);
            boolean passou = limite && tot[i] > meta[i];
            b.setBackground(h.fundoCor(passou ? Tema.VERMELHO : cores[i], 4));
            trilho.addView(b, new FrameLayout.LayoutParams(0, -1));
            double frac = Math.min(1, tot[i] / Math.max(1, meta[i]));
            trilho.post(() -> { b.getLayoutParams().width = (int) Math.round(trilho.getWidth() * frac); b.requestLayout(); });
            lin.addView(trilho, new LinearLayout.LayoutParams(0, 7 * d, 1));
            TextView v = h.texto(Math.round(tot[i]) + "/" + Math.round(meta[i]) + Comida.UNIDADES[i], 12, passou ? Tema.VERMELHO : Tema.texto3);
            v.setGravity(Gravity.END);
            lin.addView(v, new LinearLayout.LayoutParams(92 * d, -2));
            k.addView(lin, h.margem(i == 1 ? 14 : 8));
        }
        if (r != null) {
            for (int i = 0; i < r.length(); i++) {
                JSONObject x = r.optJSONObject(i);
                if (x == null) continue;
                final int idx = i;
                k.addView(h.separador(), h.margem(12));
                LinearLayout l = new LinearLayout(h);
                l.setGravity(Gravity.CENTER_VERTICAL);
                l.setPadding(0, 8 * d, 0, 0);
                LinearLayout e = new LinearLayout(h);
                e.setOrientation(LinearLayout.VERTICAL);
                TextView n = h.texto(x.optString("prato"), 14, Tema.texto);
                n.setTypeface(h.medio);
                e.addView(n);
                StringBuilder itens = new StringBuilder(x.optString("hora"));
                JSONArray it = x.optJSONArray("itens");
                if (it != null) for (int j = 0; j < it.length(); j++)
                    itens.append(j == 0 ? " · " : ", ").append(it.optJSONObject(j).optString("nome")).append(" (").append(it.optJSONObject(j).optString("porcao")).append(")");
                itens.append(String.format(Locale.ROOT, " · P %.0f g · C %.0f g · G %.0f g", x.optDouble("proteina_g", 0), x.optDouble("carbo_g", 0), x.optDouble("gordura_g", 0)));
                if (x.optBoolean("ultraprocessado")) itens.append(" · ultraprocessado");
                if ("baixa".equals(x.optString("confianca"))) itens.append(" · estimativa incerta");
                TextView sub = h.texto(itens.toString(), 12, Tema.texto3);
                sub.setLineSpacing(0, 1.15f);
                e.addView(sub);
                l.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
                TextView kcal = h.texto(Math.round(x.optDouble("kcal")) + " kcal", 14, Tema.texto2);
                kcal.setPadding(10 * d, 0, 0, 0);
                l.addView(kcal);
                l.setOnLongClickListener(v -> {
                    new android.app.AlertDialog.Builder(h).setTitle(x.optString("prato"))
                        .setItems(new String[]{"★ Favoritar", "Anotar de novo agora", "Apagar"}, (dl, w) -> {
                            try {
                                if (w == 0) { Comida.favoritar(h, x); android.widget.Toast.makeText(h, "Nos favoritos", android.widget.Toast.LENGTH_SHORT).show(); }
                                else if (w == 1) h.comida.registrar(new JSONObject(x.toString()));
                                else { apagarRefeicao(h, hoje, idx); mostrar(pagina); }
                            } catch (Exception ignored) {
                            }
                        }).show();
                    return true;
                });
                k.addView(l);
            }
        }
        if (analisando != null) {
            TextView a = h.texto(analisando, 13, Tema.SONO);
            a.setPadding(0, 12 * d, 0, 0);
            k.addView(a);
        }
        TextView foto = h.botao("📷  Foto da refeição");
        foto.setOnClickListener(v -> h.tirarFoto());
        k.addView(foto, h.margem(14));
        int[] icones = {R.drawable.ic_escrever, R.drawable.ic_codigo, R.drawable.ic_buscar, R.drawable.ic_favorito, R.drawable.ic_galeria};
        String[] nomes = {"Escrever", "Código", "Buscar", "Favoritos", "Galeria"};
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
            b.addView(tx);
            b.setOnClickListener(v -> {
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
        k.addView(h.texto("Segure uma refeição para favoritar, repetir ou apagar.", 12, Tema.texto3), h.margem(8));
        return k;
    }

    // Calorias que vieram de refeições marcadas como ultraprocessadas
    static double kcalUltra(JSONArray r) {
        double s = 0;
        if (r != null) for (int i = 0; i < r.length(); i++) {
            JSONObject x = r.optJSONObject(i);
            if (x != null && x.optBoolean("ultraprocessado")) s += x.optDouble("kcal", 0);
        }
        return s;
    }

    View cartaoEfeitos() {
        LinearLayout k = h.cartao();
        TextView t = h.texto("O que mais mexe com você", 17, Tema.texto);
        t.setTypeface(h.medio);
        k.addView(t);
        k.addView(h.texto("Recuperação e sono do dia seguinte: dias com o hábito contra dias sem", 12, Tema.texto3));
        List<Efeito> l = efeitos(h, h.historico);
        if (l.isEmpty()) {
            TextView x = h.texto("Marque o diário por alguns dias. Com " + MINIMO + " dias com e " + MINIMO
                + " sem cada hábito, aparece aqui quanto ele sobe ou derruba a sua recuperação.", 14, Tema.texto2);
            x.setLineSpacing(0, 1.2f);
            x.setPadding(0, 12 * d, 0, 0);
            k.addView(x);
            return k;
        }
        for (Efeito e : l) {
            LinearLayout lin = new LinearLayout(h);
            lin.setGravity(Gravity.CENTER_VERTICAL);
            lin.setPadding(0, 12 * d, 0, 0);
            TextView n = h.texto(e.emoji + "  " + e.nome, 14, Tema.texto);
            lin.addView(n, new LinearLayout.LayoutParams(0, -2, 1));
            TextView v;
            if (e.pronto) {
                v = h.texto(String.format(Locale.ROOT, "%+.0f recuperação · %+.0f sono", e.rec, e.sono), 13,
                    e.rec >= 2 ? Tema.RECUPERACAO : e.rec <= -2 ? Tema.VERMELHO : Tema.texto3);
                v.setTypeface(h.medio);
            } else {
                v = h.texto("faltam " + Math.max(0, MINIMO - e.com) + " com · " + Math.max(0, MINIMO - e.sem) + " sem", 12, Tema.texto3);
            }
            lin.addView(v);
            k.addView(lin);
        }
        return k;
    }
}

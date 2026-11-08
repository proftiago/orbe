package dev.orbe.health;

import android.app.AlertDialog;
import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.DayOfWeek;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.TreeMap;

// O dia em três momentos: o panorama da manhã, o plano da semana e o resumo da noite.
class MeuDia {
    final Health h;
    final int d;

    MeuDia(Health h) { this.h = h; d = h.d; }

    // ---- panorama ----

    void panorama() {
        Tela t = new Tela(h, I18n.t("Panorama do dia"));
        LinearLayout corpo = new LinearLayout(h);
        corpo.setOrientation(LinearLayout.VERTICAL);
        t.c.addView(corpo);
        Runnable[] redesenhar = {null};
        redesenhar[0] = () -> preencherPanorama(corpo, t);
        h.aoPerspectiva = redesenhar[0];
        t.aoFechar = () -> h.aoPerspectiva = null;
        h.erroPerspectiva = null;      // abrir o panorama tenta de novo, caso a última tentativa tenha falhado
        redesenhar[0].run();
        h.pedirPerspectiva(false);
    }

    static String nomeTema(String tema) {
        return I18n.t(tema.equals("sistema_nervoso") ? "Sistema nervoso" : tema.equals("sono") ? "Sono" : "Estresse e carga");
    }

    void preencherPanorama(LinearLayout c, Tela t) {
        c.removeAllViews();
        Dia dia = h.dia;
        JSONObject p = Perspectiva.deHoje(h);
        if (p != null) {
            LinearLayout k = h.cartao();
            k.addView(h.texto(p.optString("saudacao"), 14, Tema.texto2));
            TextView ti = h.texto(p.optString("titulo"), 24, Tema.texto);
            ti.setTypeface(Tema.fSemi);
            ti.setPadding(0, 4 * d, 0, 0);
            k.addView(ti);
            TextView fo = h.texto(p.optString("foco"), 16, Tema.texto);
            fo.setLineSpacing(0, 1.25f);
            fo.setPadding(0, 8 * d, 0, 0);
            k.addView(fo);
            c.addView(k, h.margem(14));
            JSONArray ins = p.optJSONArray("insights");
            if (ins != null) for (int i = 0; i < ins.length(); i++) {
                JSONObject x = ins.optJSONObject(i);
                LinearLayout q = h.cartao();
                q.addView(Tela.nomeForte(h, nomeTema(x.optString("tema"))));
                TextView qt = h.texto(x.optString("titulo"), 17, Tema.texto);
                qt.setTypeface(Tema.fSemi);
                qt.setPadding(0, 6 * d, 0, 0);
                q.addView(qt);
                TextView qx = h.texto(x.optString("texto"), 14, Tema.texto2);
                qx.setLineSpacing(0, 1.25f);
                qx.setPadding(0, 4 * d, 0, 0);
                q.addView(qx);
                c.addView(q, h.margem(10));
            }
            JSONArray rec = p.optJSONArray("recomendacoes");
            if (rec != null && rec.length() > 0) {
                LinearLayout r = h.cartao();
                r.addView(h.tituloCartao(I18n.t("Para hoje")));
                for (int i = 0; i < rec.length(); i++) {
                    JSONObject x = rec.optJSONObject(i);
                    TextView rt = h.texto(x.optString("titulo"), 15, Tema.texto);
                    rt.setTypeface(Tema.fSemi);
                    rt.setPadding(0, 10 * d, 0, 0);
                    r.addView(rt);
                    TextView rx = h.texto(x.optString("texto"), 14, Tema.texto2);
                    rx.setLineSpacing(0, 1.2f);
                    rx.setPadding(0, 2 * d, 0, 0);
                    r.addView(rx);
                }
                c.addView(r, h.margem(10));
            }
        } else {
            String aviso;
            if (h.perspectivaGerando) aviso = I18n.t("Preparando a sua perspectiva de hoje…");
            else if (h.ia.chave() == null) aviso = I18n.t("A perspectiva do dia precisa da IA ligada e da chave da API nos Ajustes.");
            else if (h.erroPerspectiva != null) aviso = I18n.t("Não consegui gerar a perspectiva agora. Verifique a internet e tente de novo.");
            else if (!Perspectiva.pronta(dia)) aviso = I18n.t("A sua perspectiva aparece quando o sono de hoje sincronizar.");
            else aviso = I18n.t("Preparando a sua perspectiva de hoje…");
            c.addView(Tela.explicacao(h, aviso, null, null), h.margem(14));
            if (h.erroPerspectiva != null && !h.perspectivaGerando) {
                TextView de = h.botao(I18n.t("Tentar de novo"));
                de.setOnClickListener(v -> h.pedirPerspectiva(true));
                c.addView(de, h.margem(10));
            }
        }

        c.addView(cartaoSugestoes(dia), h.margem(10));

        if (p != null) {
            JSONArray pg = p.optJSONArray("perguntas");
            if (pg != null) for (int i = 0; i < pg.length(); i++) {
                String q = pg.optString(i);
                TextView b = h.texto(q + "  →", 14, Tela.AZUL_LINK);
                b.setPadding(14 * d, 12 * d, 14 * d, 12 * d);
                b.setBackground(h.fundoCor(Tema.cartao, 14));
                b.setOnClickListener(v -> new Chat(h, null).abrir(q));
                c.addView(b, h.margem(i == 0 ? 10 : 6));
            }
        }

        LinearLayout k = h.cartao();
        k.setPadding(16 * d, 4 * d, 16 * d, 4 * d);
        k.addView(Tela.indicador(h, "Recuperação", dia.recuperacao < 0 ? "—" : dia.recuperacao + "%", 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Sono", dia.sono < 0 ? "—" : dia.sono + "%", 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Meta de esforço", Dia.e21(dia.alvoMin) + " – " + Dia.e21(dia.alvoMax), 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Deite às", dia.horaDeitar == null ? "—" : Planejador.deitar(dia), 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Aulas e compromissos", String.valueOf(dia.eventos), 0, true));
        Object[] cl = Clima.atual(h);
        if (cl != null) {
            k.addView(h.separador());
            k.addView(Tela.indicador(h, "Clima", Math.round((Float) cl[0]) + "°C", 0, true));
        }
        c.addView(k, h.margem(12));
        TextView jr = h.botao(I18n.t("Responder o diário"));
        jr.setOnClickListener(v -> { t.fechar(); h.diario.modo = 0; h.diario.dia = LocalDate.now(Dia.FUSO); h.irPara(3); });
        c.addView(jr, h.margem(14));
        if (p != null) {
            TextView re = h.texto(I18n.t("Refazer a perspectiva com os dados de agora"), 13, Tela.AZUL_LINK);
            re.setGravity(Gravity.CENTER);
            re.setPadding(0, 14 * d, 0, 4 * d);
            re.setOnClickListener(v -> h.pedirPerspectiva(true));
            c.addView(re);
        }
    }

    // Uma atividade para hoje. Caminhada vai até 1 h e o resto até 1h30: se isso não bastar,
    // chega = false e esforcoFinal diz até onde ela leva.
    static final class Sugestao { String nome; long minutos; int esforcoFinal; boolean chega; }
    static final int MAX_CAMINHADA = 60, MAX_OUTRAS = 90;

    static boolean ehCaminhada(String nome) { return nome.toLowerCase(java.util.Locale.ROOT).matches(".*(walk|caminh).*"); }

    // O que fazer para chegar à meta, com base nas atividades que você já faz, das mais frequentes para as menos
    static List<Sugestao> sugestoes(Context c, Dia dia) {
        List<Sugestao> r = new ArrayList<>();
        double alvoCarga = -220 * Math.log(1 - Math.min(99, dia.alvoMin) / 100.0), falta = alvoCarga - dia.carga;
        if (falta <= 0) return r;
        JSONObject tr = Cardio.ler(c);
        java.util.Map<String, List<Double>> ritmos = new java.util.HashMap<>();
        for (java.util.Iterator<String> it = tr.keys(); it.hasNext(); ) {
            JSONObject o = tr.optJSONObject(it.next());
            if (o == null || o.optBoolean("forca") || o.optLong("min") < 10 || o.optInt("esf") <= 0 || o.optInt("esf") >= 99) continue;
            double pontos = -220 * Math.log(1 - o.optInt("esf") / 100.0);
            ritmos.computeIfAbsent(o.optString("nome"), k -> new ArrayList<>()).add(pontos / o.optLong("min"));
        }
        List<String> nomes = new ArrayList<>(ritmos.keySet());
        nomes.sort((a, b) -> ritmos.get(b).size() - ritmos.get(a).size());
        for (String n : nomes) {
            if (r.size() == 3) break;
            double ritmo = Dia.mediana(ritmos.get(n));
            if (ritmo <= 0) continue;
            long precisa = (long) Math.ceil(falta / ritmo / 5) * 5, teto = ehCaminhada(n) ? MAX_CAMINHADA : MAX_OUTRAS;
            Sugestao x = new Sugestao();
            x.nome = n;
            x.minutos = Math.max(10, Math.min(precisa, teto));
            x.chega = precisa <= teto;
            x.esforcoFinal = (int) Math.round(100 * (1 - Math.exp(-(dia.carga + ritmo * x.minutos) / 220)));
            r.add(x);
        }
        return r;
    }

    View cartaoSugestoes(Dia dia) {
        LinearLayout k = h.cartao();
        k.addView(h.tituloCartao(I18n.t("Para chegar à meta de esforço")));
        List<Sugestao> l = sugestoes(h, dia);
        if (l.isEmpty()) {
            TextView t = h.texto(Treinar.textoMeta(dia), 14, Tema.texto2);
            t.setLineSpacing(0, 1.2f);
            t.setPadding(0, 8 * d, 0, 0);
            k.addView(t);
            return k;
        }
        for (Sugestao x : l) {
            String nome = x.nome;
            LinearLayout linha = new LinearLayout(h);
            linha.setGravity(Gravity.CENTER_VERTICAL);
            linha.setPadding(0, 10 * d, 0, 0);
            LinearLayout tx = new LinearLayout(h);
            tx.setOrientation(LinearLayout.VERTICAL);
            tx.addView(h.texto(nome + " · " + Health.horas(x.minutos), 15, Tema.texto));
            if (!x.chega) tx.addView(h.texto(I18n.t("Leva o esforço a ") + Dia.e21(x.esforcoFinal) + I18n.t(" (meta: ") + Dia.e21(dia.alvoMin) + ")", 12, Tema.texto3));
            linha.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
            String item = nome + " " + Health.horas(x.minutos);
            TextView b = h.texto(I18n.t(comprometido(nome) ? "Combinado" : "Vou fazer"), 13, comprometido(nome) ? Tela.BOM : Tela.AZUL_LINK);
            b.setTypeface(Tema.fSemi);
            b.setPadding(10 * d, 6 * d, 0, 6 * d);
            b.setOnClickListener(v -> {
                if (comprometido(nome)) return;
                comprometer(item, nome);
                b.setText(I18n.t("Combinado"));
                b.setTextColor(Tela.BOM);
            });
            linha.addView(b);
            k.addView(linha);
        }
        return k;
    }

    // O compromisso entra na agenda de treinos de hoje e aparece no calendário do Fitness
    boolean comprometido(String nome) {
        JSONArray a = Fitness.agenda(h).optJSONArray(LocalDate.now(Dia.FUSO).toString());
        if (a != null) for (int i = 0; i < a.length(); i++) if (a.optJSONObject(i).optString("nome").startsWith(nome)) return true;
        return false;
    }

    void comprometer(String item, String nome) {
        try {
            JSONObject ag = Fitness.agenda(h);
            String hoje = LocalDate.now(Dia.FUSO).toString();
            JSONArray a = ag.optJSONArray(hoje);
            if (a == null) a = new JSONArray();
            a.put(new JSONObject().put("nome", item).put("tipo", "cardio"));
            ag.put(hoje, a);
            Fitness.salvarAgenda(h, ag);
        } catch (Exception ignored) {
        }
    }

    // ---- o que já está calibrado ----

    // {nome, dias que tem, dias necessários}
    List<Object[]> marcosLidos;

    List<Object[]> marcos() {
        if (marcosLidos != null) return marcosLidos;
        Dia dia = h.dia;
        List<Object[]> l = new ArrayList<>();
        int histDias = h.historico == null ? 0 : h.historico.size(), c = Dia.DIAS_CALIBRAR;
        int noites = dia.sleepDias + (dia.temSono ? 1 : 0);
        l.add(new Object[]{"Relatório de sono", noites, 1});
        l.add(new Object[]{"Recuperação personalizada", dia.hrv.dias, c});
        l.add(new Object[]{"Meta de esforço personalizada", dia.hrv.dias, c});
        l.add(new Object[]{"Monitor de estresse", dia.repouso.dias, c});
        l.add(new Object[]{"Alerta de saúde", dia.hrv.dias, Saude.DIAS_ALERTA});
        l.add(new Object[]{"Carga de treino", histDias, 14});
        l.add(new Object[]{"Idade do corpo", Idade.doApp(h).dias, Idade.MINIMO_DIAS});
        marcosLidos = l;
        return l;
    }

    boolean calibrado() {
        if (h.dia == null) return true;
        for (Object[] m : marcos()) if ((Integer) m[1] < (Integer) m[2]) return false;
        return true;
    }

    String resumoCalibracao() {
        int ok = 0;
        List<Object[]> l = marcos();
        for (Object[] m : l) if ((Integer) m[1] >= (Integer) m[2]) ok++;
        return ok + I18n.t(" de ") + l.size() + I18n.t(" funções prontas");
    }

    void calibracao() {
        Tela t = new Tela(h, I18n.t("Aprendendo você"));
        TextView sub = h.texto(I18n.t("Algumas funções comparam você com você mesmo e precisam de alguns dias de dados. Até lá, usam valores de referência."), 13, Tema.texto2);
        sub.setLineSpacing(0, 1.2f);
        sub.setPadding(2 * d, 12 * d, 2 * d, 0);
        t.c.addView(sub);
        LinearLayout k = h.cartao();
        k.setPadding(16 * d, 4 * d, 16 * d, 4 * d);
        for (Object[] m : marcos()) {
            if (k.getChildCount() > 0) k.addView(h.separador());
            int tem = (Integer) m[1], precisa = (Integer) m[2];
            boolean pronto = tem >= precisa;
            LinearLayout l = new LinearLayout(h);
            l.setGravity(Gravity.CENTER_VERTICAL);
            l.setPadding(0, 12 * d, 0, 12 * d);
            l.addView(h.texto(I18n.t((String) m[0]), 14, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
            TextView v = h.texto(pronto ? I18n.t("Pronto") : tem + " / " + precisa, 13, pronto ? Tela.BOM : Tema.texto3);
            v.setTypeface(Tema.fSemi);
            l.addView(v);
            k.addView(l);
        }
        t.c.addView(k, h.margem(12));
        TextView nota = h.texto(I18n.t("Os efeitos do diário aparecem quando um hábito tiver 5 respostas \"sim\" e 5 \"não\". VO2 máximo não aparece porque o Fitbit Air não envia esse dado."), 12, Tema.texto3);
        nota.setLineSpacing(0, 1.2f);
        nota.setPadding(4 * d, 12 * d, 4 * d, 0);
        t.c.addView(nota);
    }

    // ---- resumo da noite ----

    static JSONObject reflexoes(Context c) {
        try {
            File f = new File(c.getFilesDir(), "reflexoes.json");
            if (f.exists()) return new JSONObject(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONObject();
    }

    void reflexao() {
        Dia dia = h.dia;
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        Tela t = new Tela(h, I18n.t("Resumo do dia"));
        LinearLayout c = t.c;
        JSONArray marc = Diario.ler(h, "diario.json").get(hoje);
        List<String[]> perg = Diario.perguntas(h);
        int resp = 0;
        for (String[] x : perg) if (Diario.resposta(marc, x[0]) != 0) resp++;
        LinearLayout k = h.cartao();
        k.setPadding(16 * d, 4 * d, 16 * d, 4 * d);
        k.addView(Tela.indicador(h, "Esforço", Dia.e21(dia.esforco) + " / " + Dia.e21(dia.alvoMin) + "–" + Dia.e21(dia.alvoMax), 0, true));
        k.addView(h.separador());
        double est = dia.estresse < 0 ? Double.NaN : dia.estresse * 3 / 100.0;
        k.addView(Tela.indicador(h, "Estresse médio", Double.isNaN(est) ? "—" : Tela.dec(est) + " · " + Monitor.nivel(est), 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Passos", String.valueOf(dia.passos), 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Diário", resp + I18n.t(" de ") + perg.size(), 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Deite às", dia.horaDeitar == null ? "—" : Planejador.deitar(dia), 0, true));
        c.addView(k, h.margem(14));

        LinearLayout n = h.cartao();
        TextView tt = h.texto(I18n.t("Como foi o seu dia?"), 16, Tema.texto);
        tt.setTypeface(Tema.fSemi);
        n.addView(tt);
        EditText campo = new EditText(h);
        campo.setHint(I18n.t("Uma frase sobre hoje (opcional)"));
        campo.setTextColor(Tema.texto);
        campo.setHintTextColor(Tema.texto3);
        campo.setText(reflexoes(h).optString(hoje.toString(), ""));
        n.addView(campo, h.margem(8));
        TextView salvar = h.botao(I18n.t("Salvar"));
        salvar.setOnClickListener(v -> {
            try {
                JSONObject o = reflexoes(h);
                String tx = campo.getText().toString().trim();
                if (tx.isEmpty()) o.remove(hoje.toString()); else o.put(hoje.toString(), tx);
                Files.write(new File(h.getFilesDir(), "reflexoes.json").toPath(), o.toString().getBytes(StandardCharsets.UTF_8));
            } catch (Exception ignored) {
            }
            t.fechar();
        });
        n.addView(salvar, h.margem(10));
        c.addView(n, h.margem(12));
    }

    // ---- plano da semana: metas {id, dias, evitar} ----

    static JSONArray metas(Context c) {
        try {
            File f = new File(c.getFilesDir(), "metas_semana.json");
            if (f.exists()) return new JSONArray(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONArray();
    }

    static void salvarMetas(Context c, JSONArray a) {
        try { Files.write(new File(c.getFilesDir(), "metas_semana.json").toPath(), a.toString().getBytes(StandardCharsets.UTF_8)); } catch (Exception ignored) { }
    }

    // Dias desta semana (de segunda até hoje) em que a meta foi cumprida
    static int feitos(Context c, TreeMap<LocalDate, JSONArray> diario, JSONObject meta) {
        LocalDate hoje = LocalDate.now(Dia.FUSO), dd = hoje.with(DayOfWeek.MONDAY);
        String tipo = meta.optString("tipo");
        if (!tipo.isEmpty()) {          // meta medida pelos dados do relógio
            TreeMap<LocalDate, JSONObject> hist = Historico.ler(c);
            int cont = 0;
            for (; !dd.isAfter(hoje); dd = dd.plusDays(1)) {
                JSONObject o = hist.get(dd);
                if (o != null && valorMeta(tipo, o) >= meta.optDouble("alvo")) cont++;
            }
            return cont;
        }
        int alvo = meta.optBoolean("evitar") ? -1 : 1, n = 0;
        for (; !dd.isAfter(hoje); dd = dd.plusDays(1)) if (Diario.resposta(diario.get(dd), meta.optString("id")) == alvo) n++;
        return n;
    }

    static double valorMeta(String tipo, JSONObject o) {
        switch (tipo) {
            case "passos": return o.optDouble("passos", 0);
            case "sono": return o.optDouble("dorm", 0);
            case "zonas": return o.optDouble("z2", 0) + o.optDouble("z3", 0) + o.optDouble("z4", 0) + o.optDouble("z5", 0);
            default: return 0;
        }
    }

    static String nomeMeta(JSONObject o, List<String[]> todos) {
        switch (o.optString("tipo")) {
            case "passos": return String.format(I18n.local, "%,d", o.optLong("alvo")) + I18n.t(" passos");
            case "sono": return I18n.t("Dormir ") + Health.horas(o.optLong("alvo"));
            case "zonas": return Health.horas(o.optLong("alvo")) + I18n.t(" em zona 2 ou mais");
        }
        String nome = o.optString("id");
        for (String[] x : todos) if (x[0].equals(o.optString("id"))) nome = x[2];
        return (o.optBoolean("evitar") ? I18n.t("Evitar: ") : "") + nome;
    }

    // Passos: um pouco acima da sua média dos últimos 7 dias
    long alvoPassos() {
        double soma = 0;
        int n = 0;
        TreeMap<LocalDate, JSONObject> hist = Historico.ler(h);
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        for (LocalDate x = hoje.minusDays(7); x.isBefore(hoje); x = x.plusDays(1)) {
            JSONObject o = hist.get(x);
            if (o != null && o.optDouble("passos", 0) > 0) { soma += o.optDouble("passos"); n++; }
        }
        return n == 0 ? 8000 : Math.round(soma / n * 1.08 / 100) * 100;
    }

    JSONObject meta(String tipo, double alvo, int dias) throws org.json.JSONException { return new JSONObject().put("tipo", tipo).put("alvo", alvo).put("id", tipo).put("dias", dias); }
    JSONObject habito(String id, int dias, boolean evitar) throws org.json.JSONException { return new JSONObject().put("id", id).put("dias", dias).put("evitar", evitar); }

    JSONArray metasDoPlano(int qual) throws org.json.JSONException {
        JSONArray a = new JSONArray();
        long sono = Ajustes.sonoMetaMin(h);
        if (qual == 0) {            // sentir-se melhor
            a.put(meta("passos", alvoPassos(), 5)).put(habito("agua", 5, false)).put(habito("alongamento", 3, false));
        } else if (qual == 1) {     // sono mais profundo
            a.put(meta("sono", sono, 5)).put(habito("horario_fixo", 5, false)).put(habito("tela", 5, true)).put(habito("cafe_tarde", 6, true));
        } else {                    // condicionamento
            a.put(meta("zonas", 30, 3)).put(meta("passos", alvoPassos(), 5)).put(habito("alongamento", 2, false));
        }
        return a;
    }

    void planosProntos(LinearLayout lista) {
        String[] nomes = {I18n.t("Sentir-se melhor"), I18n.t("Sono mais profundo"), I18n.t("Condicionamento")};
        new AlertDialog.Builder(h).setTitle(I18n.t("Plano de 7 dias")).setItems(nomes, (dl, q) -> {
            try {
                JSONArray a = metasDoPlano(q);
                List<String[]> todos = Diario.todos(h);
                StringBuilder sb = new StringBuilder();
                for (int i = 0; i < a.length(); i++)
                    sb.append("• ").append(nomeMeta(a.getJSONObject(i), todos)).append(" · ").append(a.getJSONObject(i).optInt("dias")).append(I18n.t(" dias")).append('\n');
                if (metas(h).length() > 0) sb.append('\n').append(I18n.t("Este plano substitui as suas metas atuais."));
                new AlertDialog.Builder(h).setTitle(nomes[q]).setMessage(sb.toString().trim())
                    .setPositiveButton(I18n.t("Começar"), (d2, w) -> {
                        // os hábitos do plano precisam aparecer no diário para poderem ser respondidos
                        for (int i = 0; i < a.length(); i++)
                            if (a.optJSONObject(i).optString("tipo").isEmpty()) Diario.definirAtivo(h, a.optJSONObject(i).optString("id"), true);
                        salvarMetas(h, a);
                        preencherPlano(lista);
                    }).setNegativeButton(I18n.t("Cancelar"), null).show();
            } catch (org.json.JSONException ignored) {
            }
        }).show();
    }

    String resumoPlano() {
        JSONArray m = metas(h);
        if (m.length() == 0) return I18n.t("Escolha metas para esta semana");
        TreeMap<LocalDate, JSONArray> diario = Diario.ler(h, "diario.json");
        int ok = 0;
        for (int i = 0; i < m.length(); i++) if (feitos(h, diario, m.optJSONObject(i)) >= m.optJSONObject(i).optInt("dias")) ok++;
        return ok + I18n.t(" de ") + m.length() + I18n.t(" metas cumpridas");
    }

    void plano() {
        Tela t = new Tela(h, I18n.t("Plano da semana"));
        t.aoFechar = h::mostrarHoje;
        TextView sub = h.texto(I18n.t("Escolha poucos hábitos e quantos dias na semana. O progresso vem das respostas do diário."), 13, Tema.texto2);
        sub.setLineSpacing(0, 1.2f);
        sub.setPadding(2 * d, 12 * d, 2 * d, 0);
        t.c.addView(sub);
        LinearLayout lista = new LinearLayout(h);
        lista.setOrientation(LinearLayout.VERTICAL);
        t.c.addView(lista);
        preencherPlano(lista);
    }

    void preencherPlano(LinearLayout c) {
        c.removeAllViews();
        JSONArray m = metas(h);
        TreeMap<LocalDate, JSONArray> diario = Diario.ler(h, "diario.json");
        List<String[]> todos = Diario.todos(h);
        for (int i = 0; i < m.length(); i++) {
            final int idx = i;
            JSONObject o = m.optJSONObject(i);
            String nome = nomeMeta(o, todos);
            int fe = feitos(h, diario, o), alvo = o.optInt("dias");
            LinearLayout k = h.cartao();
            LinearLayout cab = new LinearLayout(h);
            cab.setGravity(Gravity.CENTER_VERTICAL);
            cab.addView(h.texto(nome, 15, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
            TextView v = h.texto(fe + " / " + alvo + I18n.t(" dias"), 14, fe >= alvo ? Tela.BOM : Tema.texto2);
            v.setTypeface(Tema.fSemi);
            cab.addView(v);
            k.addView(cab);
            FrameLayout tr = new FrameLayout(h);
            tr.setBackground(h.fundoCor(Tema.trilho, 3));
            View b = new View(h);
            b.setBackground(h.fundoCor(Tela.BOM, 3));
            tr.addView(b, new FrameLayout.LayoutParams(0, -1));
            double fr = Math.min(1, fe / (double) Math.max(1, alvo));
            tr.post(() -> { b.getLayoutParams().width = (int) (tr.getWidth() * fr); b.requestLayout(); });
            LinearLayout.LayoutParams tp = new LinearLayout.LayoutParams(-1, 6 * d);
            tp.topMargin = 10 * d;
            k.addView(tr, tp);
            k.setOnLongClickListener(x -> {
                new AlertDialog.Builder(h).setTitle(I18n.t("Remover esta meta?"))
                    .setPositiveButton(I18n.t("Remover"), (dl, w) -> { m.remove(idx); salvarMetas(h, m); preencherPlano(c); })
                    .setNegativeButton(I18n.t("Cancelar"), null).show();
                return true;
            });
            c.addView(k, h.margem(10));
        }
        TextView prontos = h.botao(I18n.t("Usar um plano pronto de 7 dias"));
        prontos.setOnClickListener(v -> planosProntos(c));
        c.addView(prontos, h.margem(14));
        TextView nova = h.botao(I18n.t("Adicionar meta"));
        nova.setOnClickListener(v -> escolherHabito(c));
        c.addView(nova, h.margem(8));
        if (m.length() > 0) {
            TextView dica = h.texto(I18n.t("Toque e segure uma meta para remover."), 12, Tema.texto3);
            dica.setPadding(4 * d, 10 * d, 0, 0);
            c.addView(dica);
        }
    }

    void escolherHabito(LinearLayout c) {
        List<String[]> l = Diario.perguntas(h);
        if (l.isEmpty()) return;
        String[] nomes = new String[l.size()];
        for (int i = 0; i < nomes.length; i++) nomes[i] = l.get(i)[2];
        new AlertDialog.Builder(h).setTitle(I18n.t("Qual hábito?")).setItems(nomes, (dl, i) -> {
            String[] tipos = {I18n.t("Fazer"), I18n.t("Evitar")};
            new AlertDialog.Builder(h).setTitle(nomes[i]).setItems(tipos, (d2, tipo) -> {
                Regua dias = new Regua(h, 1, 7, 1, 5, v -> v + I18n.t(" dias"));
                Regua.dialogo(h, I18n.t("Quantos dias na semana?"), null, new Regua[]{dias}, () -> {
                    try {
                        JSONArray m = metas(h);
                        m.put(new JSONObject().put("id", l.get(i)[0]).put("dias", dias.valor).put("evitar", tipo == 1));
                        salvarMetas(h, m);
                        preencherPlano(c);
                    } catch (Exception ignored) {
                    }
                });
            }).show();
        }).show();
    }
}

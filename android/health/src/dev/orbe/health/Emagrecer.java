package dev.orbe.health;

import android.app.AlertDialog;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.Paint;
import android.graphics.Path;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.widget.EditText;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

// Plano de emagrecimento (ficha de 09/12/2026: 103 kg → 90 kg).
// - Cartão "Meta de peso" na Hoje: média de 7 dias, ritmo (regressão dos últimos 21 dias),
//   previsão para chegar a 90 kg e o gráfico contra o plano de −0,7% por semana.
// - Tela com peso e cintura (files/medidas.json, somados ao peso do Health Connect).
// - Ajuste das calorias a cada 14 dias: com ≥10 dias de comida anotada e ≥6 pesagens,
//   gasto real = consumo − ritmo × 7700 / 7; a meta nova mira o ritmo do plano.
// - Refeições do plano nos favoritos + fila "Refeições prontas" e "Para fechar o dia".
// - Avisos: proteína abaixo de 80 g entre 15h e 19h (id 17) e relatório de domingo ≥18h (id 18).
class Emagrecer {
    static final double META_KG = 90, PLANO_SEMANA = 0.007;
    static final LocalDate INICIO = LocalDate.of(2026, 12, 9);
    static final int AJUSTE_DIAS = 14;
    static final DateTimeFormatter CURTA = DateTimeFormatter.ofPattern("d/MM");

    static SharedPreferences prefs(Context c) { return c.getSharedPreferences("emagrecer", Context.MODE_PRIVATE); }

    // ---- medidas (files/medidas.json: [{data, peso?, cintura?}]) ----

    static JSONArray medidas(Context c) {
        try {
            File f = new File(c.getFilesDir(), "medidas.json");
            if (f.exists()) return new JSONArray(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONArray();
    }

    static void anotar(Context c, LocalDate d, double peso, double cintura) {
        JSONArray a = medidas(c), n = new JSONArray();
        JSONObject dia = null;
        for (int i = 0; i < a.length(); i++) {
            JSONObject o = a.optJSONObject(i);
            if (o.optString("data").equals(d.toString())) dia = o; else n.put(o);
        }
        try {
            if (dia == null) dia = new JSONObject().put("data", d.toString());
            if (peso > 0) dia.put("peso", peso);
            if (cintura > 0) dia.put("cintura", cintura);
            n.put(dia);
            Files.write(new File(c.getFilesDir(), "medidas.json").toPath(), n.toString().getBytes(StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
    }

    // Pesos por dia: o histórico do app + o Health Connect + o que foi anotado aqui (vale o anotado)
    static TreeMap<LocalDate, Double> pesos(Context c, TreeMap<LocalDate, JSONObject> hist, Dia.Fonte f) {
        TreeMap<LocalDate, Double> m = new TreeMap<>();
        if (hist != null) for (Map.Entry<LocalDate, JSONObject> e : hist.entrySet()) {
            double p = e.getValue().optDouble("peso", 0);
            if (p > 30) m.put(e.getKey(), p);
        }
        if (f != null) m.putAll(f.pesos);
        JSONArray a = medidas(c);
        for (int i = 0; i < a.length(); i++) {
            JSONObject o = a.optJSONObject(i);
            if (o.optDouble("peso", 0) > 30) m.put(LocalDate.parse(o.optString("data")), o.optDouble("peso"));
        }
        return m;
    }

    static TreeMap<LocalDate, Double> cinturas(Context c) {
        TreeMap<LocalDate, Double> m = new TreeMap<>();
        JSONArray a = medidas(c);
        for (int i = 0; i < a.length(); i++) {
            JSONObject o = a.optJSONObject(i);
            if (o.optDouble("cintura", 0) > 30) m.put(LocalDate.parse(o.optString("data")), o.optDouble("cintura"));
        }
        return m;
    }

    // ---- contas ----

    static final class Estado {
        double media7 = Double.NaN, ritmoSemana = Double.NaN, inicial = Double.NaN;
        int pesagens21;
        LocalDate previsao;               // quando chega a 90 kg no ritmo atual (null se não dá para dizer)
        TreeMap<LocalDate, Double> pesos;
    }

    static Estado estado(Context c, TreeMap<LocalDate, JSONObject> hist, Dia.Fonte f) {
        Estado e = new Estado();
        e.pesos = pesos(c, hist, f);
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        e.media7 = media(e.pesos.subMap(hoje.minusDays(6), true, hoje, true));
        if (Double.isNaN(e.media7) && !e.pesos.isEmpty()) e.media7 = e.pesos.lastEntry().getValue();
        Map<LocalDate, Double> ini = e.pesos.subMap(INICIO.minusDays(3), true, INICIO.plusDays(7), true);
        e.inicial = !ini.isEmpty() ? ini.values().iterator().next() : e.pesos.isEmpty() ? Double.NaN : e.pesos.firstEntry().getValue();
        Map<LocalDate, Double> j = e.pesos.subMap(hoje.minusDays(20), true, hoje, true);
        e.pesagens21 = j.size();
        e.ritmoSemana = inclinacao(j) * 7;
        if (!Double.isNaN(e.ritmoSemana) && e.ritmoSemana < -0.05 && e.media7 > META_KG)
            e.previsao = hoje.plusDays(Math.round((e.media7 - META_KG) / (-e.ritmoSemana / 7)));
        return e;
    }

    static double media(Map<LocalDate, Double> m) {
        if (m.isEmpty()) return Double.NaN;
        double s = 0;
        for (double v : m.values()) s += v;
        return s / m.size();
    }

    // Regressão linear: kg por dia (NaN com menos de 4 pesagens em pelo menos 7 dias)
    static double inclinacao(Map<LocalDate, Double> m) {
        if (m.size() < 4) return Double.NaN;
        LocalDate a = m.keySet().iterator().next();
        double sx = 0, sy = 0, sxx = 0, sxy = 0, n = m.size(), max = 0;
        for (Map.Entry<LocalDate, Double> e : m.entrySet()) {
            double x = ChronoUnit.DAYS.between(a, e.getKey()), y = e.getValue();
            sx += x; sy += y; sxx += x * x; sxy += x * y;
            max = Math.max(max, x);
        }
        if (max < 7) return Double.NaN;
        double den = n * sxx - sx * sx;
        return den == 0 ? Double.NaN : (n * sxy - sx * sy) / den;
    }

    // Peso do plano numa data: −0,7% por semana desde o início
    static double plano(double inicial, LocalDate d) {
        double semanas = ChronoUnit.DAYS.between(INICIO, d) / 7.0;
        return Math.max(META_KG, inicial * Math.pow(1 - PLANO_SEMANA, Math.max(0, semanas)));
    }

    // ---- ajuste das calorias (a cada 14 dias) ----

    static final class Ajuste {
        boolean pronto;
        String porque;                    // o que falta, quando não está pronto
        int diasComida, pesagens;
        double consumo, ritmoSemana, gasto, novaMeta, metaAtual;
        LocalDate proximo;
    }

    static Ajuste ajuste(Context c, Estado e, double metaAtual) {
        Ajuste a = new Ajuste();
        a.metaAtual = metaAtual;
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        String ult = prefs(c).getString("ultimo_ajuste", INICIO.toString());
        a.proximo = LocalDate.parse(ult).plusDays(AJUSTE_DIAS);
        LocalDate de = hoje.minusDays(AJUSTE_DIAS);
        TreeMap<LocalDate, JSONArray> ref = Diario.ler(c, "refeicoes.json");
        double soma = 0;
        for (Map.Entry<LocalDate, JSONArray> x : ref.subMap(de, true, hoje, false).entrySet()) {
            double k = Diario.totais(x.getValue())[0];
            if (k >= 600) { soma += k; a.diasComida++; }   // dia com quase nada anotado não conta
        }
        Map<LocalDate, Double> p = e.pesos.subMap(de, true, hoje, true);
        a.pesagens = p.size();
        a.ritmoSemana = inclinacao(p) * 7;
        if (hoje.isBefore(a.proximo)) { a.porque = I18n.t("Próximo ajuste em ") + a.proximo.format(CURTA); return a; }
        if (a.diasComida < 10) { a.porque = I18n.t("Precisa de 10 dias com a comida anotada nas últimas 2 semanas (tem ") + a.diasComida + ")"; return a; }
        if (a.pesagens < 6 || Double.isNaN(a.ritmoSemana)) { a.porque = I18n.t("Precisa de 6 pesagens nas últimas 2 semanas (tem ") + a.pesagens + ")"; return a; }
        a.consumo = soma / a.diasComida;
        a.gasto = a.consumo - a.ritmoSemana * 7700 / 7;
        double alvo = -PLANO_SEMANA * (Double.isNaN(e.media7) ? 100 : e.media7);     // kg/semana
        a.novaMeta = Math.round(Math.max(1700, a.gasto + alvo * 7700 / 7) / 50) * 50.0;
        a.pronto = true;
        return a;
    }

    static void aplicarAjuste(Context c, Ajuste a) {
        SharedPreferences m = c.getSharedPreferences("metas", Context.MODE_PRIVATE);
        double[] atual = Comida.metas(c, Double.NaN);
        // proteína e gordura ficam; o carbo absorve a diferença
        double carbo = Math.max(100, atual[2] + (a.novaMeta - atual[0]) / 4);
        m.edit().putFloat("kcal", (float) a.novaMeta).putFloat("carbo_g", (float) Math.round(carbo)).apply();
        prefs(c).edit().putString("ultimo_ajuste", LocalDate.now(Dia.FUSO).toString()).apply();
    }

    // ---- refeições do plano ----

    // {nome, horário (de-até), kcal, proteína, carbo, gordura, fibra} — a partir do que você já come (ficha)
    static final Object[][] REFEICOES = {
        {"Café: 3 ovos mexidos, 1 pão francês e café com leite desnatado", 5, 10, 430, 28, 40, 17, 2},
        {"Café: pão francês com 2 fatias de queijo branco e café com leite", 5, 10, 360, 22, 42, 11, 2},
        {"Vitamina: leite desnatado, banana, aveia e whey", 9, 18, 420, 38, 58, 5, 5},
        {"Almoço: arroz, feijão, salada e frango grelhado (150 g)", 11, 15, 610, 52, 70, 12, 10},
        {"Almoço: arroz, feijão, salada e patinho moído (150 g)", 11, 15, 640, 48, 70, 17, 10},
        {"Lanche: iogurte natural desnatado com fruta", 14, 18, 170, 10, 28, 1, 3},
        {"Jantar: arroz, feijão, salada e lombo de porco (150 g)", 18, 22, 620, 46, 68, 17, 10},
        {"Jantar: omelete de 3 ovos com legumes e 1 fatia de pão", 18, 22, 380, 24, 22, 20, 4},
        {"Ceia: leite desnatado com 4 biscoitos maizena", 20, 24, 190, 9, 30, 3, 1},
    };

    static JSONObject refeicao(Object[] r) throws Exception {
        return new JSONObject().put("prato", r[0]).put("kcal", r[3]).put("proteina_g", r[4]).put("carbo_g", r[5]).put("gordura_g", r[6])
            .put("fibra_g", r[7]).put("plano", true).put("de", r[1]).put("ate", r[2]);
    }

    // Uma vez: põe as refeições do plano nos favoritos
    static void semearFavoritos(Context c) {
        SharedPreferences p = prefs(c);
        if (p.getBoolean("favoritos_plano", false)) return;
        try { for (Object[] r : REFEICOES) Comida.favoritar(c, refeicao(r)); } catch (Exception ignored) { }
        p.edit().putBoolean("favoritos_plano", true).apply();
    }

    // As refeições do plano para esta hora (dos favoritos, então se você apagar uma, ela some daqui)
    static List<JSONObject> prontasAgora(Context c) {
        int h = java.time.LocalTime.now().getHour();
        List<JSONObject> l = new ArrayList<>();
        JSONArray f = Comida.favoritos(c);
        for (int i = 0; i < f.length(); i++) {
            JSONObject o = f.optJSONObject(i);
            if (o != null && o.optBoolean("plano") && h >= o.optInt("de") && h < o.optInt("ate")) l.add(o);
        }
        return l;
    }

    // "Para fechar o dia": porções simples (sem internet) para chegar perto das macros que faltam
    static List<String> fecharDia(double[] falta) {
        List<String> r = new ArrayList<>();
        double p = falta[1], cb = falta[2], g = falta[3], kcal = falta[0];
        if (kcal < 150) return r;
        if (p >= 15) {
            int gramas = (int) Math.min(250, Math.round(p / 0.31 / 10) * 10);
            r.add(gramas + I18n.t(" g de frango grelhado (") + Math.round(gramas * 0.31) + I18n.t(" g de proteína, ") + Math.round(gramas * 1.65) + " kcal)");
            kcal -= gramas * 1.65; g -= gramas * 0.036;
        }
        if (cb >= 20 && kcal > 100) {
            int gramas = (int) Math.min(250, Math.round(Math.min(cb, kcal / 4) / 0.28 / 10) * 10);
            if (gramas >= 50) {
                r.add(gramas + I18n.t(" g de arroz cozido (") + Math.round(gramas * 0.28) + I18n.t(" g de carbo, ") + Math.round(gramas * 1.28) + " kcal)");
                kcal -= gramas * 1.28;
            }
        }
        if (g >= 8 && kcal > 90) {
            int ovos = (int) Math.min(3, Math.max(1, Math.round(g / 5)));
            r.add(ovos + (ovos == 1 ? I18n.t(" ovo cozido (") : I18n.t(" ovos cozidos (")) + ovos * 5 + I18n.t(" g de gordura, ") + ovos * 70 + " kcal)");
        }
        if (r.isEmpty() && kcal >= 150) r.add(I18n.t("1 banana e 1 iogurte natural desnatado (~190 kcal)"));
        return r;
    }

    // ---- cartão na Hoje ----

    static View cartao(Health h) {
        int d = h.d;
        Estado e = estado(h, h.historico, h.fonte);
        LinearLayout c = h.cartao();
        c.addView(h.tituloCartao(I18n.t("Meta de peso")));
        if (e.pesos.isEmpty()) {
            c.addView(h.texto(I18n.t("Sem pesagens ainda. Pese-se de manhã, em jejum, ou anote aqui."), 13, Tema.texto3));
            TextView b = h.botao(I18n.t("Anotar peso"));
            b.setOnClickListener(v -> dialogo(h, () -> h.mostrarHoje()));
            c.addView(b, h.margem(12));
            return c;
        }
        LinearLayout nums = new LinearLayout(h);
        nums.addView(RelatorioTreino.numero(h, Tela.dec(e.media7) + " kg", I18n.t("média de 7 dias")), new LinearLayout.LayoutParams(0, -2, 1));
        nums.addView(RelatorioTreino.numero(h, Double.isNaN(e.ritmoSemana) ? "—" : String.format(I18n.local, "%+.1f", e.ritmoSemana), I18n.t("kg por semana")), new LinearLayout.LayoutParams(0, -2, 1));
        nums.addView(RelatorioTreino.numero(h, Tela.dec(Math.max(0, e.media7 - META_KG)) + " kg", I18n.t("até 90 kg")), new LinearLayout.LayoutParams(0, -2, 1));
        c.addView(nums, h.margem(6));
        Grafico g = new Grafico(h, e, 90);
        c.addView(g, new LinearLayout.LayoutParams(-1, 130 * d));
        c.addView(h.texto(frase(e), 13, Tema.texto2), h.margem(8));
        c.setOnClickListener(v -> { if (h.telaAberta == null) abrir(h); });
        return c;
    }

    static String frase(Estado e) {
        if (Double.isNaN(e.ritmoSemana)) return I18n.t("O ritmo aparece com 4 pesagens em pelo menos uma semana.");
        double planoHoje = Double.isNaN(e.inicial) ? Double.NaN : plano(e.inicial, LocalDate.now(Dia.FUSO));
        String vs = Double.isNaN(planoHoje) ? "" : e.media7 <= planoHoje + 0.3 ? I18n.t(" Você está no plano.") : String.format(I18n.local, I18n.t(" %.1f kg acima do plano."), e.media7 - planoHoje);
        if (e.previsao != null)
            return I18n.t("Neste ritmo, chega a 90 kg em ") + e.previsao.format(DateTimeFormatter.ofPattern(I18n.ingles ? "MMM yyyy" : "MMMM 'de' yyyy", I18n.local)) + "." + vs;
        return I18n.t("O peso não está caindo nas últimas 3 semanas.") + vs;
    }

    // ---- tela ----

    static void abrir(Health h) {
        int d = h.d;
        Tela t = new Tela(h, I18n.t("Meta de peso"));
        Estado e = estado(h, h.historico, h.fonte);
        LinearLayout c = t.c;

        LinearLayout k = h.cartao();
        k.addView(h.tituloCartao(I18n.t("Peso desde ") + INICIO.format(CURTA)));
        k.addView(new Grafico(h, e, 120), new LinearLayout.LayoutParams(-1, 200 * d));
        LinearLayout leg = new LinearLayout(h);
        leg.addView(h.texto(I18n.t("● pesagens   — média de 7 dias   ┄ plano −0,7%/semana"), 11, Tema.texto3));
        k.addView(leg, h.margem(6));
        k.addView(h.texto(frase(e), 13, Tema.texto2), h.margem(8));
        c.addView(k, h.margem(14));

        TextView anotar = h.botao(I18n.t("Anotar peso ou cintura"));
        anotar.setOnClickListener(v -> dialogo(h, () -> { t.fechar(); abrir(h); h.mostrarHoje(); }));
        c.addView(anotar, h.margem(12));

        // cintura
        TreeMap<LocalDate, Double> cin = cinturas(h);
        LinearLayout kc = h.cartao();
        kc.addView(h.tituloCartao(I18n.t("Cintura (umbigo)")));
        if (cin.isEmpty()) kc.addView(h.texto(I18n.t("Meça uma vez por semana, de manhã, na altura do umbigo."), 13, Tema.texto3));
        else {
            double prim = cin.firstEntry().getValue(), ult = cin.lastEntry().getValue();
            kc.addView(Tela.indicador(h, I18n.t("Última medida"), Tela.dec(ult) + " cm", 0, true));
            if (cin.size() > 1) kc.addView(Tela.indicador(h, I18n.t("Desde ") + cin.firstKey().format(CURTA), String.format(I18n.local, "%+.1f cm", ult - prim), ult < prim ? -1 : 1, ult < prim));
        }
        c.addView(kc, h.margem(12));

        // ajuste das calorias
        double[] metas = Comida.metas(h, e.media7);
        Ajuste a = ajuste(h, e, metas[0]);
        LinearLayout ka = h.cartao();
        ka.addView(h.tituloCartao(I18n.t("Ajuste das calorias")));
        ka.addView(Tela.indicador(h, I18n.t("Meta atual"), Math.round(metas[0]) + " kcal", 0, true));
        if (a.pronto) {
            ka.addView(Tela.indicador(h, I18n.t("Você comeu, em média"), Math.round(a.consumo) + " kcal", 0, true));
            ka.addView(Tela.indicador(h, I18n.t("Ritmo das 2 semanas"), String.format(I18n.local, "%+.2f kg/sem", a.ritmoSemana), 0, true));
            ka.addView(Tela.indicador(h, I18n.t("Seu gasto real"), Math.round(a.gasto) + " kcal", 0, true));
            ka.addView(Tela.indicador(h, I18n.t("Meta nova"), Math.round(a.novaMeta) + " kcal", 0, true));
            ka.addView(h.texto(I18n.t("Gasto = o que você comeu − ritmo × 7.700 kcal ÷ 7. A meta nova mira −0,7% do peso por semana; o carbo muda e a proteína fica."), 12, Tema.texto3), h.margem(6));
            TextView ap = h.botao(I18n.t("Aplicar ") + Math.round(a.novaMeta) + " kcal");
            ap.setOnClickListener(v -> { aplicarAjuste(h, a); Toast.makeText(h, I18n.t("Meta de calorias atualizada"), Toast.LENGTH_SHORT).show(); t.fechar(); abrir(h); h.mostrarHoje(); });
            ka.addView(ap, h.margem(12));
            TextView manter = h.texto(I18n.t("Manter como está"), 14, Tema.texto2);
            manter.setGravity(Gravity.CENTER);
            manter.setPadding(0, 12 * d, 0, 4 * d);
            manter.setOnClickListener(v -> { prefs(h).edit().putString("ultimo_ajuste", LocalDate.now(Dia.FUSO).toString()).apply(); t.fechar(); abrir(h); });
            ka.addView(manter);
        } else {
            ka.addView(h.texto(a.porque + ".", 13, Tema.texto3), h.margem(6));
            ka.addView(h.texto(String.format(I18n.local, I18n.t("Últimas 2 semanas: %d dias com comida anotada, %d pesagens."), a.diasComida, a.pesagens), 12, Tema.texto3), h.margem(4));
        }
        c.addView(ka, h.margem(12));

        // pesagens recentes
        LinearLayout kp = h.cartao();
        kp.addView(h.tituloCartao(I18n.t("Pesagens")));
        int n = 0;
        for (LocalDate x : e.pesos.descendingKeySet()) {
            if (n++ >= 14) break;
            kp.addView(Tela.indicador(h, x.format(DateTimeFormatter.ofPattern(I18n.ingles ? "EEE, MMM d" : "EEE, d/MM", I18n.local)), Tela.dec(e.pesos.get(x)) + " kg", 0, true));
        }
        c.addView(kp, h.margem(12));
    }

    static void dialogo(Health h, Runnable depois) {
        int d = h.d;
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(22 * d, 8 * d, 22 * d, 0);
        EditText p = new EditText(h), w = new EditText(h);
        p.setHint(I18n.t("Peso (kg)"));
        w.setHint(I18n.t("Cintura (cm), opcional"));
        for (EditText x : new EditText[]{p, w}) { x.setInputType(InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL); c.addView(x); }
        new AlertDialog.Builder(h).setTitle(I18n.t("Medidas de hoje")).setView(c)
            .setPositiveButton(I18n.t("Salvar"), (dl, b) -> {
                double kg = num(p.getText().toString()), cm = num(w.getText().toString());
                if (kg > 0 && (kg < 40 || kg > 250)) { Toast.makeText(h, I18n.t("Peso fora do normal; confira"), Toast.LENGTH_LONG).show(); return; }
                if (kg <= 0 && cm <= 0) return;
                anotar(h, LocalDate.now(Dia.FUSO), kg, cm);
                depois.run();
            })
            .setNegativeButton(I18n.t("Cancelar"), null).show();
        p.requestFocus();
    }

    static double num(String s) {
        try { return Double.parseDouble(s.trim().replace(',', '.')); } catch (Exception e) { return 0; }
    }

    // ---- avisos (do job da manhã, que roda de hora em hora) ----

    static void avisos(Context c, int hora, SharedPreferences p, LocalDate hoje) {
        // proteína baixa à tarde
        if (hora >= 15 && hora < 19 && !hoje.toString().equals(p.getString("aviso_proteina", ""))) {
            JSONArray r = Diario.ler(c, "refeicoes.json").get(hoje);
            double prot = Diario.totais(r)[1];
            if (r != null && r.length() > 0 && prot < 80) {
                Manha.avisar(c, 17, I18n.t("Proteína baixa hoje: ") + Math.round(prot) + " g",
                    I18n.t("Faltam ") + Math.round(Comida.metas(c, Double.NaN)[1] - prot) + I18n.t(" g. Um frango grelhado ou uma vitamina com whey no lanche resolve boa parte."), 0, false);
                p.edit().putString("aviso_proteina", hoje.toString()).apply();
            }
        }
        // relatório de domingo
        if (hoje.getDayOfWeek() == java.time.DayOfWeek.SUNDAY && hora >= 18 && !hoje.toString().equals(p.getString("relatorio_domingo", ""))) {
            Estado e = estado(c, Historico.ler(c), null);
            TreeMap<LocalDate, JSONArray> ref = Diario.ler(c, "refeicoes.json");
            int dias = 0;
            double soma = 0;
            for (JSONArray a : ref.subMap(hoje.minusDays(6), true, hoje, true).values()) {
                double k = Diario.totais(a)[0];
                if (k >= 600) { dias++; soma += k; }
            }
            double antes = media(e.pesos.subMap(hoje.minusDays(13), true, hoje.minusDays(7), true));
            StringBuilder t = new StringBuilder();
            if (!Double.isNaN(e.media7)) t.append(I18n.t("Média da semana: ")).append(Tela.dec(e.media7)).append(" kg");
            if (!Double.isNaN(antes) && !Double.isNaN(e.media7)) t.append(String.format(I18n.local, " (%+.1f)", e.media7 - antes));
            t.append(". ").append(dias).append(I18n.t(" de 7 dias com comida anotada"));
            if (dias > 0) t.append(I18n.t(", média de ")).append(Math.round(soma / dias)).append(" kcal");
            t.append(".");
            Ajuste a = ajuste(c, e, Comida.metas(c, Double.NaN)[0]);
            if (a.pronto) t.append(I18n.t(" O ajuste de calorias está pronto: ")).append(Math.round(a.novaMeta)).append(" kcal.");
            Manha.avisar(c, 18, I18n.t("Sua semana do plano"), t.toString(), 0, false);
            p.edit().putString("relatorio_domingo", hoje.toString()).apply();
        }
    }

    // ---- gráfico: pesagens, média de 7 dias, plano e a linha dos 90 kg ----

    static final class Grafico extends View {
        final Estado e;
        final int dias;
        final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

        Grafico(Context c, Estado e, int dias) { super(c); this.e = e; this.dias = dias; }

        @Override protected void onDraw(Canvas g) {
            float dp = getResources().getDisplayMetrics().density, w = getWidth(), hh = getHeight(), esq = 4 * dp, dir = w - 34 * dp, cima = 8 * dp, baixo = hh - 18 * dp;
            LocalDate hoje = LocalDate.now(Dia.FUSO), de = INICIO.isAfter(hoje.minusDays(dias)) ? INICIO.minusDays(3) : hoje.minusDays(dias);
            LocalDate ate = hoje.plusDays(Math.max(7, ChronoUnit.DAYS.between(de, hoje) / 6));
            Map<LocalDate, Double> pts = e.pesos.subMap(de, true, hoje, true);
            double min = META_KG - 1, max = META_KG + 1;
            for (double v : pts.values()) { min = Math.min(min, v); max = Math.max(max, v); }
            if (!Double.isNaN(e.inicial)) max = Math.max(max, e.inicial);
            min -= 0.5; max += 0.5;
            long total = Math.max(1, ChronoUnit.DAYS.between(de, ate));
            final double fmin = min, fmax = max;
            java.util.function.ToDoubleFunction<LocalDate> X = x -> esq + (dir - esq) * ChronoUnit.DAYS.between(de, x) / (double) total;
            java.util.function.DoubleUnaryOperator Y = v -> baixo - (baixo - cima) * (v - fmin) / (fmax - fmin);
            p.setTextSize(10 * dp);
            p.setTypeface(Tema.fNormal);
            // linha dos 90 kg
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeWidth(1 * dp);
            p.setColor(Tema.comAlfa(Tema.RECUPERACAO, 0x90));
            p.setPathEffect(null);
            float y90 = (float) Y.applyAsDouble(META_KG);
            g.drawLine(esq, y90, dir, y90, p);
            p.setStyle(Paint.Style.FILL);
            p.setColor(Tema.RECUPERACAO);
            g.drawText("90", dir + 6 * dp, y90 + 4 * dp, p);
            // plano
            if (!Double.isNaN(e.inicial)) {
                Path pl = new Path();
                boolean primeiro = true;
                for (LocalDate x = INICIO.isBefore(de) ? de : INICIO; !x.isAfter(ate); x = x.plusDays(1)) {
                    float px = (float) X.applyAsDouble(x), py = (float) Y.applyAsDouble(plano(e.inicial, x));
                    if (primeiro) pl.moveTo(px, py); else pl.lineTo(px, py);
                    primeiro = false;
                }
                p.setStyle(Paint.Style.STROKE);
                p.setStrokeWidth(1.5f * dp);
                p.setColor(Tema.texto3);
                p.setPathEffect(new DashPathEffect(new float[]{5 * dp, 4 * dp}, 0));
                g.drawPath(pl, p);
                p.setPathEffect(null);
            }
            // pesagens
            p.setStyle(Paint.Style.FILL);
            p.setColor(Tema.comAlfa(Tema.AZUL, 0x99));
            for (Map.Entry<LocalDate, Double> x : pts.entrySet())
                g.drawCircle((float) X.applyAsDouble(x.getKey()), (float) Y.applyAsDouble(x.getValue()), 3 * dp, p);
            // média de 7 dias
            Path m = new Path();
            boolean primeiro = true;
            for (LocalDate x = de; !x.isAfter(hoje); x = x.plusDays(1)) {
                double v = media(e.pesos.subMap(x.minusDays(6), true, x, true));
                if (Double.isNaN(v)) continue;
                float px = (float) X.applyAsDouble(x), py = (float) Y.applyAsDouble(v);
                if (primeiro) m.moveTo(px, py); else m.lineTo(px, py);
                primeiro = false;
            }
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeWidth(2 * dp);
            p.setStrokeCap(Paint.Cap.ROUND);
            p.setColor(Tema.AZUL);
            g.drawPath(m, p);
            // escala
            p.setStyle(Paint.Style.FILL);
            p.setColor(Tema.texto3);
            g.drawText(String.valueOf(Math.round(fmax)), dir + 6 * dp, cima + 8 * dp, p);
            g.drawText(de.format(CURTA), esq, hh - 4 * dp, p);
            p.setTextAlign(Paint.Align.RIGHT);
            g.drawText(I18n.t("hoje"), (float) X.applyAsDouble(hoje), hh - 4 * dp, p);
            p.setTextAlign(Paint.Align.LEFT);
        }
    }
}

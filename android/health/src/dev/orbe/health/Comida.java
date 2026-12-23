package dev.orbe.health;

import android.app.AlertDialog;
import android.content.Context;
import android.content.SharedPreferences;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

// Alimentação: metas do dia, nota de qualidade, Open Food Facts (código de
// barras e busca de produtos), registro por texto e favoritos. As refeições
// ficam em files/refeicoes.json (Diario) com o mesmo formato vindo da foto.
class Comida {
    // índices dos totais: kcal, proteína, carbo, gordura, fibra, sódio (mg), açúcar
    static final String[] CHAVES = {"kcal", "proteina_g", "carbo_g", "gordura_g", "fibra_g", "sodio_mg", "acucar_g"};
    static final String[] NOMES = {I18n.t("Calorias"), I18n.t("Proteína"), I18n.t("Carbo"), I18n.t("Gordura"), I18n.t("Fibras"), I18n.t("Sódio"), I18n.t("Açúcar")};
    static final String[] UNIDADES = {"", " g", " g", " g", " g", " mg", " g"};
    static final String AGENTE = "OrbeHealth/0.7 (app pessoal)";

    // ---- metas ----

    // Padrões a partir do peso: proteína 1,6 g/kg, calorias ~25 kcal/kg (manutenção aproximada), 45% carbo, 30% gordura
    static double[] metas(Context c, double peso) {
        SharedPreferences p = c.getSharedPreferences("metas", Context.MODE_PRIVATE);
        double pe = Double.isNaN(peso) ? 80 : peso;
        double kcal = p.getFloat("kcal", (float) Math.round(pe * 25 / 50) * 50);
        return new double[]{
            kcal,
            p.getFloat("proteina_g", (float) Math.round(pe * 1.6)),
            p.getFloat("carbo_g", (float) Math.round(kcal * 0.45 / 4)),
            p.getFloat("gordura_g", (float) Math.round(kcal * 0.30 / 9)),
            p.getFloat("fibra_g", 30),
            p.getFloat("sodio_mg", 2000),
            p.getFloat("acucar_g", 50),
        };
    }

    // Plano de dezembro/2026 (ficha de corpo: 103 kg → 90 kg): grava as metas uma vez só;
    // depois disso o usuário (ou o ajuste de 14 dias) muda à vontade
    static void aplicarPlano(Context c) {
        SharedPreferences p = c.getSharedPreferences("metas", Context.MODE_PRIVATE);
        if (p.getBoolean("plano_2026_12", false)) return;
        p.edit().putFloat("kcal", 2300).putFloat("proteina_g", 170).putFloat("carbo_g", 250).putFloat("gordura_g", 70)
            .putBoolean("plano_2026_12", true).apply();
    }

    static boolean metasDefinidas(Context c) {
        return c.getSharedPreferences("metas", Context.MODE_PRIVATE).contains("kcal");
    }

    // Nota de 0 a 100: proteína e fibras (bater a meta), sódio e açúcar (não passar),
    // calorias perto da meta e pouco ultraprocessado
    static int nota(double[] tot, double[] meta, double kcalUltra) {
        if (tot[0] <= 0) return -1;
        double prot = Math.min(1, tot[1] / meta[1]) * 25;
        double fib = Math.min(1, tot[4] / meta[4]) * 20;
        double sod = (tot[5] <= meta[5] ? 1 : Math.max(0, 1 - (tot[5] - meta[5]) / meta[5])) * 15;
        double acu = (tot[6] <= meta[6] ? 1 : Math.max(0, 1 - (tot[6] - meta[6]) / meta[6])) * 15;
        double ultra = (1 - Math.min(1, kcalUltra / tot[0])) * 15;
        double kc = Math.max(0, 1 - Math.abs(tot[0] - meta[0]) / meta[0]) * 10;   // perto da meta (no fim do dia)
        return (int) Math.round(prot + fib + sod + acu + ultra + kc);
    }

    // ---- Open Food Facts ----

    static JSONObject http(String url) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setConnectTimeout(12000);
        c.setReadTimeout(20000);
        c.setRequestProperty("User-Agent", AGENTE);
        int st = c.getResponseCode();
        String r = IA.ler(st < 400 ? c.getInputStream() : c.getErrorStream());
        if (st >= 400) throw new IllegalStateException(I18n.t("Open Food Facts ") + st);
        return new JSONObject(r);
    }

    static final String CAMPOS = "code,product_name,brands,nutriments,serving_size,serving_quantity,nova_group";

    static JSONObject produto(String codigo) throws Exception {
        JSONObject r = http("https://world.openfoodfacts.org/api/v2/product/" + codigo + ".json?fields=" + CAMPOS + ",nova_groups");
        return r.optInt("status") == 1 ? r.optJSONObject("product") : null;
    }

    static List<JSONObject> buscar(String termo) throws Exception {
        String q = URLEncoder.encode(termo + I18n.t(" countries_tags:\"en:brazil\""), "UTF-8");
        JSONObject r = http("https://search.openfoodfacts.org/search?q=" + q + "&page_size=20&fields=" + CAMPOS);
        List<JSONObject> l = new ArrayList<>();
        JSONArray a = r.optJSONArray("hits");
        if (a != null) for (int i = 0; i < a.length(); i++) {
            JSONObject p = a.optJSONObject(i);
            if (p != null && p.optJSONObject("nutriments") != null && kcal100(p) > 0) l.add(p);
        }
        return l;
    }

    static double kcal100(JSONObject p) {
        JSONObject n = p.optJSONObject("nutriments");
        if (n == null) return 0;
        double k = n.optDouble("energy-kcal_100g", Double.NaN);
        if (Double.isNaN(k)) k = n.optDouble("energy-kj_100g", 0) / 4.184;
        return k;
    }

    static String marca(JSONObject p) {
        Object b = p.opt("brands");
        if (b instanceof JSONArray) return ((JSONArray) b).length() > 0 ? ((JSONArray) b).optString(0) : "";
        return b == null ? "" : b.toString();
    }

    // Produto + gramas → refeição no formato do app
    static JSONObject paraRefeicao(JSONObject p, double gramas) throws Exception {
        JSONObject n = p.optJSONObject("nutriments");
        double f = gramas / 100.0;
        String nome = p.optString("product_name", "Produto");
        JSONObject r = new JSONObject();
        r.put("prato", nome + (marca(p).isEmpty() ? "" : " · " + marca(p)));
        r.put("itens", new JSONArray().put(new JSONObject().put("nome", nome).put("porcao", Math.round(gramas) + " g").put("kcal", Math.round(kcal100(p) * f))));
        r.put("kcal", Math.round(kcal100(p) * f));
        r.put("proteina_g", arred(n.optDouble("proteins_100g", 0) * f));
        r.put("carbo_g", arred(n.optDouble("carbohydrates_100g", 0) * f));
        r.put("gordura_g", arred(n.optDouble("fat_100g", 0) * f));
        r.put("fibra_g", arred(n.optDouble("fiber_100g", 0) * f));
        r.put("sodio_mg", Math.round(n.optDouble("sodium_100g", n.optDouble("salt_100g", 0) / 2.5) * 1000 * f));
        r.put("acucar_g", arred(n.optDouble("sugars_100g", 0) * f));
        int nova = p.optInt("nova_group", 0);
        if (nova == 0) try { nova = Integer.parseInt(p.optString("nova_groups", "0")); } catch (Exception ignored) { }
        r.put("ultraprocessado", nova == 4);
        r.put("confianca", "alta");
        r.put("origem", "Open Food Facts " + p.optString("code"));
        return r;
    }

    static double arred(double v) { return Math.round(v * 10) / 10.0; }

    // ---- favoritos (files/favoritos.json: lista de refeições) ----

    static JSONArray favoritos(Context c) {
        try {
            File f = new File(c.getFilesDir(), "favoritos.json");
            if (f.exists()) return new JSONArray(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONArray();
    }

    static void favoritar(Context c, JSONObject r) {
        JSONArray a = favoritos(c), novo = new JSONArray();
        for (int i = 0; i < a.length(); i++) if (!a.optJSONObject(i).optString("prato").equals(r.optString("prato"))) novo.put(a.optJSONObject(i));
        try {
            JSONObject x = new JSONObject(r.toString());
            x.remove("hora");
            novo.put(x);
            Files.write(new File(c.getFilesDir(), "favoritos.json").toPath(), novo.toString().getBytes(StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
    }

    static void desfavoritar(Context c, int i) {
        JSONArray a = favoritos(c);
        a.remove(i);
        try { Files.write(new File(c.getFilesDir(), "favoritos.json").toPath(), a.toString().getBytes(StandardCharsets.UTF_8)); } catch (Exception ignored) { }
    }

    // ---- janelas ----

    final Health h;
    final int d;

    Comida(Health h) { this.h = h; d = h.d; }

    void registrar(JSONObject r) {
        try { r.put("hora", Dia.hora(java.time.Instant.now())); } catch (Exception ignored) { }
        Diario.adicionarRefeicao(h, r);
        h.diario.analisando = null;
        h.diario.mostrarDia();
        h.mostrarHoje();
        h.pedirResumo(true);
        Toast.makeText(h, "Anotado: " + r.optString("prato") + " · " + Math.round(r.optDouble("kcal")) + " kcal", Toast.LENGTH_SHORT).show();
    }

    void erro(String s) {
        h.diario.analisando = s;
        h.diario.mostrarDia();
    }

    LinearLayout caixa() {
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(22 * d, 8 * d, 22 * d, 0);
        return c;
    }

    // Escrever o que comeu
    void porTexto() {
        LinearLayout c = caixa();
        EditText e = new EditText(h);
        e.setHint(I18n.t("Ex.: 2 pães com ovo e café com leite"));
        e.setMinLines(2);
        e.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES | InputType.TYPE_TEXT_FLAG_MULTI_LINE);
        c.addView(e);
        new AlertDialog.Builder(h).setTitle(I18n.t("O que você comeu?")).setView(c)
            .setPositiveButton(I18n.t("Anotar"), (dl, w) -> {
                String t = e.getText().toString().trim();
                if (t.isEmpty()) return;
                erro(I18n.t("✦  Calculando…"));
                h.rede.execute(() -> {
                    try {
                        JSONObject r = h.ia.refeicaoTexto(t);
                        r.put("nota", t);
                        h.principal.post(() -> registrar(r));
                    } catch (Exception x) {
                        h.principal.post(() -> erro(I18n.t("Não consegui calcular (") + x.getMessage() + ")"));
                    }
                });
            })
            .setNegativeButton(I18n.t("Cancelar"), null).show();
        e.requestFocus();
    }

    // Busca de produtos no Open Food Facts
    void busca() {
        LinearLayout c = caixa();
        EditText e = new EditText(h);
        e.setHint(I18n.t("Ex.: iogurte grego, granola, pão de forma"));
        e.setSingleLine(true);
        c.addView(e);
        TextView aviso = h.texto(I18n.t("Produtos de mercado (Open Food Facts). Para comida caseira, use Escrever ou Foto."), 12, Tema.texto3);
        aviso.setPadding(4 * d, 4 * d, 0, 6 * d);
        c.addView(aviso);
        LinearLayout res = new LinearLayout(h);
        res.setOrientation(LinearLayout.VERTICAL);
        ScrollView rol = new ScrollView(h);
        rol.addView(res);
        c.addView(rol, new LinearLayout.LayoutParams(-1, 360 * d));
        AlertDialog dl = new AlertDialog.Builder(h).setTitle(I18n.t("Buscar alimento")).setView(c).setNegativeButton(I18n.t("Fechar"), null).create();
        Runnable buscar = () -> {
            String t = e.getText().toString().trim();
            if (t.length() < 2) return;
            res.removeAllViews();
            res.addView(h.texto(I18n.t("Buscando…"), 13, Tema.texto3));
            h.rede.execute(() -> {
                try {
                    List<JSONObject> l = buscar(t);
                    h.principal.post(() -> {
                        res.removeAllViews();
                        if (l.isEmpty()) res.addView(h.texto(I18n.t("Nada encontrado. Tente outro nome ou use Escrever."), 13, Tema.texto3));
                        for (JSONObject p : l) {
                            LinearLayout lin = new LinearLayout(h);
                            lin.setOrientation(LinearLayout.VERTICAL);
                            lin.setPadding(4 * d, 10 * d, 4 * d, 10 * d);
                            TextView n = h.texto(p.optString("product_name"), 14, Tema.texto);
                            n.setTypeface(h.medio);
                            lin.addView(n);
                            lin.addView(h.texto((marca(p).isEmpty() ? "" : marca(p) + " · ") + Math.round(kcal100(p)) + I18n.t(" kcal em 100 g"), 12, Tema.texto3));
                            lin.setOnClickListener(v -> { dl.dismiss(); gramas(p); });
                            res.addView(lin);
                        }
                    });
                } catch (Exception x) {
                    h.principal.post(() -> { res.removeAllViews(); res.addView(h.texto(I18n.t("Erro na busca: ") + x.getMessage(), 13, Tema.VERMELHO)); });
                }
            });
        };
        e.setImeOptions(android.view.inputmethod.EditorInfo.IME_ACTION_SEARCH);
        e.setOnEditorActionListener((v, a, ev) -> { buscar.run(); return true; });
        dl.show();
        e.requestFocus();
    }

    // Quanto comeu do produto
    void gramas(JSONObject p) {
        LinearLayout c = caixa();
        double porcao = p.optDouble("serving_quantity", 0);
        c.addView(h.texto(Math.round(kcal100(p)) + " kcal em 100 g" + (porcao > 0 ? " · porção da embalagem: " + p.optString("serving_size") : ""), 13, Tema.texto3));
        EditText e = new EditText(h);
        e.setInputType(InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL);
        e.setHint("gramas");
        e.setText(String.valueOf(Math.round(porcao > 0 ? porcao : 100)));
        e.setSelectAllOnFocus(true);
        c.addView(e);
        new AlertDialog.Builder(h).setTitle(p.optString("product_name")).setView(c)
            .setPositiveButton(I18n.t("Anotar"), (dl, w) -> {
                try {
                    double g = Double.parseDouble(e.getText().toString().replace(',', '.'));
                    if (g > 0) registrar(paraRefeicao(p, g));
                } catch (Exception ignored) {
                }
            })
            .setNegativeButton(I18n.t("Cancelar"), null).show();
        e.requestFocus();
    }

    // Código lido (pelo app ou pela IA) → produto
    void codigoLido(String codigo, String fotoBase64) {
        if (codigo == null || codigo.length() < 8) {
            erro(I18n.t("Não achei código de barras na foto. Tente mais de perto, com o código reto e bem iluminado."));
            return;
        }
        erro(I18n.t("Procurando o produto ") + codigo + "…");
        h.rede.execute(() -> {
            try {
                JSONObject p = produto(codigo);
                h.principal.post(() -> {
                    if (p != null && kcal100(p) > 0) { h.diario.analisando = null; h.diario.mostrarDia(); gramas(p); }
                    else naoAchou(codigo, fotoBase64);
                });
            } catch (Exception x) {
                h.principal.post(() -> erro(I18n.t("Erro ao buscar o produto (") + x.getMessage() + ")"));
            }
        });
    }

    // Produto fora do banco: oferece ler a embalagem pela foto (IA)
    void naoAchou(String codigo, String fotoBase64) {
        h.diario.analisando = null;
        h.diario.mostrarDia();
        new AlertDialog.Builder(h).setTitle(I18n.t("Produto não encontrado"))
            .setMessage(I18n.t("O código ") + codigo + I18n.t(" não está no Open Food Facts. Quer que a IA estime pela foto da embalagem? (Uma foto da tabela nutricional dá o melhor resultado.)"))
            .setPositiveButton(I18n.t("Usar a IA"), (dl, w) -> {
                erro(I18n.t("✦  Lendo a embalagem…"));
                h.rede.execute(() -> {
                    try {
                        JSONObject r = h.ia.refeicao(fotoBase64, I18n.t("foto de embalagem; código ") + codigo);
                        h.principal.post(() -> registrar(r));
                    } catch (Exception x) {
                        h.principal.post(() -> erro(I18n.t("Não consegui ler (") + x.getMessage() + ")"));
                    }
                });
            })
            .setNegativeButton(I18n.t("Cancelar"), null).show();
    }

    // Favoritos: tocar anota de novo agora; segurar remove
    void favoritos() {
        JSONArray a = favoritos(h);
        LinearLayout c = caixa();
        if (a.length() == 0) c.addView(h.texto(I18n.t("Nenhum favorito ainda. Segure uma refeição anotada e escolha Favoritar."), 14, Tema.texto2));
        AlertDialog[] dl = new AlertDialog[1];
        for (int i = a.length() - 1; i >= 0; i--) {
            JSONObject r = a.optJSONObject(i);
            final int idx = i;
            LinearLayout lin = new LinearLayout(h);
            lin.setOrientation(LinearLayout.VERTICAL);
            lin.setPadding(4 * d, 10 * d, 4 * d, 10 * d);
            TextView n = h.texto("★  " + r.optString("prato"), 14, Tema.texto);
            n.setTypeface(h.medio);
            lin.addView(n);
            lin.addView(h.texto(Math.round(r.optDouble("kcal")) + " kcal · " + Math.round(r.optDouble("proteina_g")) + " g proteína", 12, Tema.texto3));
            lin.setOnClickListener(v -> {
                dl[0].dismiss();
                try { registrar(new JSONObject(r.toString())); } catch (Exception ignored) { }
            });
            lin.setOnLongClickListener(v -> { desfavoritar(h, idx); dl[0].dismiss(); favoritos(); return true; });
            c.addView(lin);
        }
        ScrollView rol = new ScrollView(h);
        rol.addView(c);
        dl[0] = new AlertDialog.Builder(h).setTitle(I18n.t("Favoritos")).setView(rol).setNegativeButton(I18n.t("Fechar"), null).show();
    }

    // Metas do dia (com sugestão pelo peso)
    void editarMetas() {
        double peso = h.dia != null ? h.dia.peso : Double.NaN;
        double[] m = metas(h, peso);
        LinearLayout c = caixa();
        c.addView(h.texto(Double.isNaN(peso) ? I18n.t("Ajuste como preferir.") : String.format(Dados.BR,
            I18n.t("Sugestão pelo seu peso (%.1f kg): proteína 1,6 g/kg e calorias de manutenção aproximadas. Para emagrecer, tire 300–500 kcal."), peso), 12, Tema.texto3));
        EditText[] campos = new EditText[CHAVES.length];
        for (int i = 0; i < CHAVES.length; i++) {
            LinearLayout lin = new LinearLayout(h);
            lin.setGravity(Gravity.CENTER_VERTICAL);
            TextView n = h.texto(NOMES[i] + (i == 0 ? I18n.t(" (kcal)") : i == 5 ? I18n.t(" (mg)") : I18n.t(" (g)")) + (i >= 5 ? I18n.t(" · máximo") : ""), 14, Tema.texto);
            lin.addView(n, new LinearLayout.LayoutParams(0, -2, 1));
            campos[i] = new EditText(h);
            campos[i].setInputType(InputType.TYPE_CLASS_NUMBER);
            campos[i].setText(String.valueOf(Math.round(m[i])));
            campos[i].setGravity(Gravity.END);
            campos[i].setSelectAllOnFocus(true);
            lin.addView(campos[i], new LinearLayout.LayoutParams(96 * d, -2));
            c.addView(lin);
        }
        ScrollView rol = new ScrollView(h);
        rol.addView(c);
        new AlertDialog.Builder(h).setTitle(I18n.t("Metas do dia")).setView(rol)
            .setPositiveButton(I18n.t("Salvar"), (dl, w) -> {
                SharedPreferences.Editor ed = h.getSharedPreferences("metas", Context.MODE_PRIVATE).edit();
                for (int i = 0; i < CHAVES.length; i++) {
                    try { ed.putFloat(CHAVES[i], Float.parseFloat(campos[i].getText().toString())); } catch (Exception ignored) { }
                }
                ed.apply();
                h.diario.mostrarDia();
            })
            .setNegativeButton(I18n.t("Cancelar"), null).show();
    }
}

package dev.orbe.health;

import android.app.AlertDialog;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.provider.MediaStore;
import android.view.Gravity;
import android.view.View;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONObject;

import java.io.File;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.LocalDate;

// Ajustes do app (prefs "ajustes"): perfil, metas, notificações, aparência,
// IA e dados. Cada opção muda algo de fato no cálculo ou no comportamento.
class Ajustes {
    // ---- valores lidos pelo resto do app ----

    static SharedPreferences p(Context c) { return c.getSharedPreferences("ajustes", Context.MODE_PRIVATE); }

    static int sonoMetaMin(Context c) { return p(c).getInt("sono_meta", 480); }
    static int cardioMetaMin(Context c) { return p(c).getInt("cardio_meta", 150); }
    static boolean resumoManha(Context c) { return p(c).getBoolean("manha", true); }
    static boolean lembreteDiario(Context c) { return p(c).getBoolean("lembrete", true); }
    static int horaLembrete(Context c) { return p(c).getInt("lembrete_hora", 21); }
    static boolean perguntaTreino(Context c) { return p(c).getBoolean("pos_treino", true); }
    static int tema(Context c) { return p(c).getInt("tema", 0); }                 // 0 sistema, 1 claro, 2 escuro
    static float lente(Context c) { return new float[]{0.55f, 1f, 1.5f}[p(c).getInt("lente", 1)]; }
    static boolean manchas(Context c) { return p(c).getBoolean("manchas", true); }
    static boolean iaAtiva(Context c) { return p(c).getBoolean("ia", true); }
    static boolean iaEconomica(Context c) { return p(c).getBoolean("ia_economica", false); }

    // ---- tela ----

    final Health h;
    final int d;
    ScrollView rol;
    LinearLayout corpo;

    Ajustes(Health h) { this.h = h; d = h.d; }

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
        TextView t = h.texto(I18n.t("Ajustes"), 17, Tema.texto);
        t.setTypeface(Tema.fSemi);
        t.setPadding(14 * d, 0, 0, 0);
        topo.addView(t);
        c.addView(topo);
        SharedPreferences pr = p(h);

        // Perfil
        LinearLayout perfil = secao(c, I18n.t("PERFIL"));
        SharedPreferences pf = h.getSharedPreferences("perfil", Context.MODE_PRIVATE);
        String nasc = pf.getString("nascimento", null);
        linha(perfil, I18n.t("Data de nascimento"), nasc == null ? I18n.t("não definida") : formatar(nasc) + " · " + (h.dia != null ? h.dia.idade + I18n.t(" anos") : ""), v -> {
            LocalDate atual = nasc == null ? LocalDate.of(1985, 1, 1) : LocalDate.parse(nasc);
            new android.app.DatePickerDialog(h, (dp, a, m, dd) -> {
                pf.edit().putString("nascimento", LocalDate.of(a, m + 1, dd).toString()).apply();
                recalcular();
            }, atual.getYear(), atual.getMonthValue() - 1, atual.getDayOfMonth()).show();
        });
        perfil.addView(h.texto(I18n.t("Usada nas zonas de batimento e na referência de HRV. O peso vem do app Health."), 12, Tema.texto3), h.margem(4));

        // Metas
        LinearLayout metas = secao(c, I18n.t("METAS"));
        int sono = sonoMetaMin(h);
        linha(metas, I18n.t("Sono por noite"), Health.horas(sono), v -> escolher(I18n.t("Sono por noite"), new String[]{"7h", "7h30", "8h", "8h30", "9h"},
            new int[]{420, 450, 480, 510, 540}, sono, x -> { pr.edit().putInt("sono_meta", x).apply(); recalcular(); }));
        int cardio = cardioMetaMin(h);
        linha(metas, I18n.t("Cardio por semana (zona 2+)"), cardio + I18n.t(" min"), v -> escolher(I18n.t("Cardio por semana"), new String[]{I18n.t("90 min"), I18n.t("150 min (OMS)"), I18n.t("200 min"), I18n.t("300 min")},
            new int[]{90, 150, 200, 300}, cardio, x -> { pr.edit().putInt("cardio_meta", x).apply(); montar(); }));
        linha(metas, I18n.t("Alimentação (calorias e macros)"), Comida.metasDefinidas(h) ? "personalizadas" : I18n.t("pelo seu peso"), v -> h.comida.editarMetas());

        // Notificações
        LinearLayout not = secao(c, I18n.t("NOTIFICAÇÕES"));
        chave(not, "Resumo da manhã", "As notas do dia quando a noite sincroniza", resumoManha(h), x -> pr.edit().putBoolean("manha", x).apply());
        chave(not, "Lembrete do diário", "Se você não marcou nada no dia", lembreteDiario(h), x -> { pr.edit().putBoolean("lembrete", x).apply(); montar(); });
        if (lembreteDiario(h)) {
            int hr = horaLembrete(h);
            linha(not, I18n.t("Horário do lembrete"), hr + "h", v -> escolher(I18n.t("Horário do lembrete"), new String[]{"19h", "20h", "21h", "22h"},
                new int[]{19, 20, 21, 22}, hr, x -> { pr.edit().putInt("lembrete_hora", x).apply(); montar(); }));
        }
        chave(not, "\"Como foi o treino?\"", "Pergunta depois de cada treino", perguntaTreino(h), x -> pr.edit().putBoolean("pos_treino", x).apply());

        // Aparência
        LinearLayout ap = secao(c, I18n.t("APARÊNCIA"));
        String[] temas = {I18n.t("Seguir o sistema"), I18n.t("Claro"), I18n.t("Escuro")};
        linha(ap, "Tema", temas[tema(h)], v -> escolher("Tema", temas, new int[]{0, 1, 2}, tema(h), x -> { pr.edit().putInt("tema", x).apply(); h.recreate(); }));
        String[] lentes = {I18n.t("Suave"), I18n.t("Normal"), I18n.t("Forte")};
        linha(ap, "Efeito de lente do vidro", lentes[pr.getInt("lente", 1)], v -> escolher("Efeito de lente", lentes, new int[]{0, 1, 2}, pr.getInt("lente", 1),
            x -> { pr.edit().putInt("lente", x).apply(); h.recreate(); }));
        chave(ap, "Cores no fundo", "As manchas coloridas que aparecem pelo vidro", manchas(h), x -> { pr.edit().putBoolean("manchas", x).apply(); Fundo.base = null; h.recreate(); });

        // IA
        LinearLayout ia = secao(c, I18n.t("ORBE INTELLIGENCE"));
        chave(ia, "IA ligada", "Resumo do dia, chat, fotos de refeição e planos", iaAtiva(h), x -> pr.edit().putBoolean("ia", x).apply());
        chave(ia, I18n.t("Modo econômico"), I18n.t("Usa a IA mais barata (Haiku) no chat e nos resumos; fotos e planos continuam na mais forte"), iaEconomica(h),
            x -> pr.edit().putBoolean("ia_economica", x).apply());
        linha(ia, I18n.t("Memória"), IA.memoria(h).isEmpty() ? "vazia" : I18n.t("ver e editar"), v -> h.intel.editarMemoria());
        linha(ia, I18n.t("Gasto deste mês"), IA.gastoMes(h), null);
        linha(ia, I18n.t("Chave da API"), h.ia.chaveInstalada() == null ? I18n.t("não instalada") : I18n.t("instalada"), v -> editarChave());

        // Dados
        LinearLayout dados = secao(c, I18n.t("DADOS"));
        linha(dados, I18n.t("Permissões do Health Connect"), "abrir", v -> {
            try { h.startActivity(new Intent("android.health.connect.action.MANAGE_HEALTH_PERMISSIONS").putExtra(Intent.EXTRA_PACKAGE_NAME, h.getPackageName())); }
            catch (Exception e) { h.startActivity(new Intent("android.health.connect.action.HEALTH_HOME_SETTINGS")); }
        });
        linha(dados, I18n.t("Recalcular histórico"), I18n.t("refaz as notas dos últimos 30 dias"), v -> {
            new File(h.getFilesDir(), "historico.json").delete();
            recalcular();
            Toast.makeText(h, I18n.t("Recalculando…"), Toast.LENGTH_SHORT).show();
        });
        linha(dados, I18n.t("Exportar meus dados"), I18n.t("arquivo JSON em Downloads"), v -> exportar());
        linha(dados, I18n.t("Apagar dados do app"), I18n.t("diário, refeições, treinos, memória"), v -> new AlertDialog.Builder(h)
            .setTitle(I18n.t("Apagar tudo?")).setMessage(I18n.t("Apaga o diário, as refeições, os treinos registrados, os planos, a memória da IA e o histórico guardado no app. Os dados do Health Connect não são tocados."))
            .setPositiveButton(I18n.t("Apagar"), (dl, w) -> apagarTudo()).setNegativeButton(I18n.t("Cancelar"), null).show());

        String versao = "";
        try { versao = h.getPackageManager().getPackageInfo(h.getPackageName(), 0).versionName; } catch (Exception ignored) { }
        TextView sobre = h.texto(I18n.t("Orbe Health ") + versao + I18n.t(" · dados do Health Connect, IA Claude (Anthropic)"), 12, Tema.texto3);
        sobre.setGravity(Gravity.CENTER);
        sobre.setPadding(0, 20 * d, 0, 0);
        c.addView(sobre);
    }

    // A chave fica só em files/anthropic.key; o campo nunca mostra a que já está salva
    void editarChave() {
        android.widget.EditText campo = new android.widget.EditText(h);
        campo.setHint("sk-ant-…");
        campo.setSingleLine(true);
        campo.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD);
        campo.setImeOptions(android.view.inputmethod.EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING);
        FrameLayout caixa = new FrameLayout(h);
        caixa.setPadding(22 * d, 8 * d, 22 * d, 0);
        caixa.addView(campo);
        AlertDialog.Builder b = new AlertDialog.Builder(h).setTitle(I18n.t("Chave da API"))
            .setMessage(I18n.t("Cole a chave da Anthropic. Ela fica guardada só dentro deste app."))
            .setView(caixa)
            .setPositiveButton(I18n.t("Salvar"), null)
            .setNegativeButton(I18n.t("Cancelar"), null);
        if (h.ia.chaveInstalada() != null) b.setNeutralButton(I18n.t("Remover"), (dl, w) -> {
            new File(h.getFilesDir(), "anthropic.key").delete();
            recalcular();
        });
        AlertDialog dlg = b.create();
        dlg.show();
        dlg.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            String k = campo.getText().toString().replaceAll("\\s", "");
            if (!k.startsWith("sk-ant-")) {
                campo.setError(I18n.t("A chave começa com sk-ant-"));
                return;
            }
            try {
                Files.write(new File(h.getFilesDir(), "anthropic.key").toPath(), k.getBytes(StandardCharsets.UTF_8));
            } catch (Exception e) {
                Toast.makeText(h, I18n.t("Não consegui salvar a chave"), Toast.LENGTH_LONG).show();
                return;
            }
            dlg.dismiss();
            recalcular();
            testarChave(k);
        });
    }

    // Testa de verdade: separa chave recusada de app sem internet (a Lunaris bloqueia app novo)
    void testarChave(String k) {
        new Thread(() -> {
            String res;
            try {
                java.net.HttpURLConnection c = (java.net.HttpURLConnection) new java.net.URL("https://api.anthropic.com/v1/models").openConnection();
                c.setConnectTimeout(10000);
                c.setReadTimeout(10000);
                c.setRequestProperty("x-api-key", k);
                c.setRequestProperty("anthropic-version", "2023-06-01");
                int st = c.getResponseCode();
                c.disconnect();
                res = st == 200 ? I18n.t("Chave salva e funcionando")
                    : st == 401 || st == 403 ? I18n.t("Chave salva, mas foi recusada")
                    : I18n.t("Chave salva; a API respondeu com erro ") + st;
            } catch (Exception e) {
                res = I18n.t("Chave salva, mas o app não conseguiu acessar a internet");
            }
            String fim = res;
            h.runOnUiThread(() -> Toast.makeText(h, fim, Toast.LENGTH_LONG).show());
        }).start();
    }

    void recalcular() {
        montar();
        h.carregar(true);
    }

    LinearLayout secao(LinearLayout c, String nome) {
        TextView t = h.rotulo(nome);
        t.setPadding(6 * d, 22 * d, 0, 8 * d);
        c.addView(t);
        LinearLayout k = h.cartao();
        k.setPadding(16 * d, 4 * d, 16 * d, 4 * d);
        c.addView(k);
        return k;
    }

    void divisor(LinearLayout k) {
        if (k.getChildCount() > 0) k.addView(h.separador());
    }

    void linha(LinearLayout k, String nome, String valor, View.OnClickListener ao) {
        divisor(k);
        LinearLayout l = new LinearLayout(h);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(0, 14 * d, 0, 14 * d);
        l.addView(h.texto(nome, 15, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
        TextView v = h.texto(valor + (ao != null ? "  ›" : ""), 14, Tema.texto2);
        v.setGravity(Gravity.END);
        l.addView(v, new LinearLayout.LayoutParams(0, -2, 0.9f));
        if (ao != null) l.setOnClickListener(ao);
        k.addView(l);
    }

    interface Muda { void x(boolean v); }

    void chave(LinearLayout k, String nome, String sub, boolean valor, Muda ao) {
        divisor(k);
        LinearLayout l = new LinearLayout(h);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(0, 12 * d, 0, 12 * d);
        LinearLayout e = new LinearLayout(h);
        e.setOrientation(LinearLayout.VERTICAL);
        e.addView(h.texto(nome, 15, Tema.texto));
        TextView s = h.texto(sub, 12, Tema.texto3);
        s.setPadding(0, 2 * d, 0, 0);
        e.addView(s);
        l.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
        Switch sw = new Switch(h);
        sw.setChecked(valor);
        sw.setThumbTintList(new android.content.res.ColorStateList(new int[][]{{android.R.attr.state_checked}, {}}, new int[]{0xFFFFFFFF, 0xFFB0B0B8}));
        sw.setTrackTintList(new android.content.res.ColorStateList(new int[][]{{android.R.attr.state_checked}, {}}, new int[]{Tema.RECUPERACAO, Tema.trilho}));
        sw.setOnCheckedChangeListener((b, x) -> ao.x(x));
        LinearLayout.LayoutParams sp = new LinearLayout.LayoutParams(-2, -2);
        sp.leftMargin = 12 * d;
        l.addView(sw, sp);
        l.setOnClickListener(v -> sw.toggle());
        k.addView(l);
    }

    interface Escolha { void x(int v); }

    void escolher(String titulo, String[] nomes, int[] valores, int atual, Escolha ao) {
        int sel = 0;
        for (int i = 0; i < valores.length; i++) if (valores[i] == atual) sel = i;
        new AlertDialog.Builder(h).setTitle(titulo)
            .setSingleChoiceItems(nomes, sel, (dl, w) -> { dl.dismiss(); ao.x(valores[w]); })
            .setNegativeButton(I18n.t("Cancelar"), null).show();
    }

    static String formatar(String iso) {
        try { return LocalDate.parse(iso).format(java.time.format.DateTimeFormatter.ofPattern("dd/MM/yyyy")); } catch (Exception e) { return iso; }
    }

    static final String[] ARQUIVOS = {"historico.json", "diario.json", "refeicoes.json", "favoritos.json", "forca.json", "musculacao.json",
        "treinos.json", "percebido.json", "planos.json", "memoria.txt", "journal_meus.json"};

    void exportar() {
        try {
            JSONObject o = new JSONObject();
            o.put("exportado", java.time.Instant.now().toString());
            for (String a : ARQUIVOS) {
                File f = new File(h.getFilesDir(), a);
                if (!f.exists()) continue;
                String s = new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8);
                Object v = s;
                try { v = s.trim().startsWith("[") ? new org.json.JSONArray(s) : new JSONObject(s); } catch (Exception ignored) { }
                o.put(a.replace(".json", "").replace(".txt", ""), v);
            }
            ContentValues cv = new ContentValues();
            cv.put(MediaStore.Downloads.DISPLAY_NAME, "orbe-health-" + LocalDate.now() + ".json");
            cv.put(MediaStore.Downloads.MIME_TYPE, "application/json");
            android.net.Uri u = h.getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
            try (OutputStream out = h.getContentResolver().openOutputStream(u)) {
                out.write(o.toString(2).getBytes(StandardCharsets.UTF_8));
            }
            Toast.makeText(h, I18n.t("Salvo em Downloads"), Toast.LENGTH_LONG).show();
        } catch (Exception e) {
            Toast.makeText(h, I18n.t("Não consegui exportar (") + e.getMessage() + ")", Toast.LENGTH_LONG).show();
        }
    }

    void apagarTudo() {
        for (String a : ARQUIVOS) new File(h.getFilesDir(), a).delete();
        for (String pr : new String[]{"ia", "metas", "manha", "widget", "gasto"}) h.getSharedPreferences(pr, Context.MODE_PRIVATE).edit().clear().apply();
        Toast.makeText(h, I18n.t("Dados do app apagados"), Toast.LENGTH_LONG).show();
        recalcular();
    }
}

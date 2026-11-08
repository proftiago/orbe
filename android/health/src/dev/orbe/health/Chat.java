package dev.orbe.health;

import android.app.AlertDialog;
import android.content.Context;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.view.animation.DecelerateInterpolator;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.Instant;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

// Conversa com o Orbe Intelligence em tela cheia. Ao fechar, a conversa fica
// salva (files/conversas.json) e aparece como cartão na aba Coach; tocar no
// cartão reabre e continua de onde parou.
class Chat {
    // ---- conversas salvas ----

    static JSONArray salvas(Context c) {
        try {
            File f = new File(c.getFilesDir(), "conversas.json");
            if (f.exists()) return new JSONArray(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONArray();
    }

    static void gravar(Context c, JSONArray a) {
        try { Files.write(new File(c.getFilesDir(), "conversas.json").toPath(), a.toString().getBytes(StandardCharsets.UTF_8)); } catch (Exception ignored) { }
    }

    static void apagar(Context c, long id) {
        JSONArray a = salvas(c), novo = new JSONArray();
        for (int i = 0; i < a.length(); i++) if (a.optJSONObject(i).optLong("id") != id) novo.put(a.optJSONObject(i));
        gravar(c, novo);
    }

    // ---- a janela ----

    final Health h;
    final int d;
    final long id;
    final List<String[]> mensagens = new ArrayList<>();   // {pergunta, resposta}
    FrameLayout tela;
    ScrollView rol;
    LinearLayout lista;
    Vidro entrada;
    EditText campo;
    boolean esperando;

    Chat(Health h, JSONObject salva) {
        this.h = h;
        d = h.d;
        id = salva == null ? System.currentTimeMillis() : salva.optLong("id");
        if (salva != null) {
            JSONArray m = salva.optJSONArray("mensagens");
            if (m != null) for (int i = 0; i < m.length(); i++) mensagens.add(new String[]{m.optJSONObject(i).optString("p"), m.optJSONObject(i).optString("r")});
        }
    }

    void abrir(String perguntaInicial) {
        tela = new FrameLayout(h);
        tela.setBackground(Fundo.drawable(h));
        tela.setClickable(true);
        rol = new ScrollView(h);
        rol.setVerticalScrollBarEnabled(false);
        rol.setClipToPadding(false);
        lista = new LinearLayout(h);
        lista.setOrientation(LinearLayout.VERTICAL);
        rol.addView(lista);
        tela.addView(rol, new FrameLayout.LayoutParams(-1, -1));

        // topo: fechar + título
        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        android.widget.ImageView fechar = h.botaoIcone(R.drawable.ic_fechar);
        fechar.setContentDescription(I18n.t("Fechar e salvar"));
        fechar.setOnClickListener(v -> fechar());
        topo.addView(fechar, new LinearLayout.LayoutParams(44 * d, 44 * d));
        LinearLayout tt = new LinearLayout(h);
        tt.setOrientation(LinearLayout.VERTICAL);
        tt.setPadding(14 * d, 0, 0, 0);
        TextView t = h.texto(I18n.t("Orbe Intelligence"), 20, Tema.texto);
        t.setTypeface(h.medio);
        tt.addView(t);
        tt.addView(h.texto(I18n.t("A conversa fica salva na aba Coach"), 12, Tema.texto3));
        topo.addView(tt);
        lista.addView(topo);

        if (mensagens.isEmpty()) sugestoes();
        for (String[] m : mensagens) {
            balao(m[0], true);
            h.intel.renderizar(bolhaIA(), m[1]);
        }

        // caixa de texto de vidro, presa embaixo (sobe com o teclado)
        entrada = new Vidro(h, 26 * d, rol);
        entrada.forca(0.7f);
        entrada.setOrientation(LinearLayout.HORIZONTAL);
        entrada.setGravity(Gravity.CENTER_VERTICAL);
        entrada.setPadding(16 * d, 4 * d, 6 * d, 4 * d);
        campo = new EditText(h);
        campo.setHint(I18n.t("Pergunte ao Orbe Intelligence"));
        campo.setHintTextColor(Tema.texto3);
        campo.setTextColor(Tema.texto);
        campo.setTextSize(15);
        campo.setBackground(null);
        campo.setMaxLines(4);
        campo.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES | InputType.TYPE_TEXT_FLAG_MULTI_LINE);
        campo.setImeOptions(EditorInfo.IME_ACTION_SEND);
        campo.setOnEditorActionListener((v, a, ev) -> { enviar(); return true; });
        entrada.addView(campo, new LinearLayout.LayoutParams(0, -2, 1));
        TextView env = h.texto("↑", 18, Tema.textoBotao);
        env.setGravity(Gravity.CENTER);
        env.setTypeface(h.negrito);
        env.setBackground(h.fundoCor(Tema.botao, 20));
        env.setOnClickListener(v -> enviar());
        entrada.addView(env, new LinearLayout.LayoutParams(40 * d, 40 * d));
        FrameLayout.LayoutParams ep = new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM);
        ep.setMargins(14 * d, 0, 14 * d, h.baixoInset + 12 * d);
        tela.addView(entrada, ep);
        rol.setOnScrollChangeListener((v, x, y, ox, oy) -> entrada.invalidate());

        tela.setOnApplyWindowInsetsListener((v, ins) -> {
            int ime = ins.getInsets(WindowInsets.Type.ime()).bottom;
            int base = Math.max(ime, h.baixoInset);
            ((FrameLayout.LayoutParams) entrada.getLayoutParams()).bottomMargin = base + 12 * d;
            entrada.requestLayout();
            rol.setPadding(18 * d, h.topoInset + 12 * d, 18 * d, base + 96 * d);
            if (ime > 0) rol.post(() -> rol.fullScroll(View.FOCUS_DOWN));
            return ins;
        });
        rol.setPadding(18 * d, h.topoInset + 12 * d, 18 * d, h.baixoInset + 96 * d);

        h.raiz.addView(tela, new FrameLayout.LayoutParams(-1, -1));
        tela.setTranslationY(h.raiz.getHeight());
        tela.animate().translationY(0).setDuration(300).setInterpolator(new DecelerateInterpolator(2f)).start();
        h.telaAberta = this::fechar;
        if (perguntaInicial != null) perguntar(perguntaInicial);
        else if (mensagens.isEmpty()) campo.post(() -> {
            campo.requestFocus();
            h.getSystemService(InputMethodManager.class).showSoftInput(campo, 0);
        });
        else rol.post(() -> rol.fullScroll(View.FOCUS_DOWN));
    }

    void sugestoes() {
        HorizontalScrollView hs = new HorizontalScrollView(h);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout sug = new LinearLayout(h);
        for (String s : new String[]{I18n.t("Posso treinar pesado hoje?"), I18n.t("Mostre meu sono no último mês"), I18n.t("Por que minha recuperação está assim?"), I18n.t("Tabela da minha semana"), I18n.t("Como dormir melhor hoje?")}) {
            TextView ch = h.texto(s, 13, Tema.texto);
            ch.setPadding(14 * d, 9 * d, 14 * d, 9 * d);
            ch.setBackground(h.fundoCor(Tema.comAlfa(Tema.cartao, 0xCC), 16));
            ch.setOnClickListener(v -> { if (!esperando) perguntar(s); });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-2, -2);
            p.rightMargin = 8 * d;
            sug.addView(ch, p);
        }
        hs.addView(sug);
        hs.setTag("sugestoes");
        lista.addView(hs, h.margem(18));
    }

    void enviar() {
        String s = campo.getText().toString().trim();
        if (s.isEmpty() || esperando) return;
        campo.setText("");
        perguntar(s);
    }

    void perguntar(String pergunta) {
        View sug = lista.findViewWithTag("sugestoes");
        if (sug != null) lista.removeView(sug);
        if (h.dia == null || h.ia.chave() == null) {
            balao(pergunta, true);
            h.intel.renderizar(bolhaIA(), h.ia.chaveInstalada() == null ? I18n.t("A IA ainda não tem a chave.") : I18n.t("A IA está desligada nos Ajustes."));
            return;
        }
        esperando = true;
        balao(pergunta, true);
        LinearLayout bolha = bolhaIA();
        List<String[]> hist = new ArrayList<>(mensagens);
        JSONObject r = h.dia.resumo();
        Diario.complementar(h, r);
        try { r.put("historico_30_dias", h.historicoCompacto()); } catch (Exception ignored) { }
        h.rede.execute(() -> {
            String resp;
            boolean ok = true;
            try {
                resp = h.ia.responder(r, hist, pergunta);
            } catch (Exception e) {
                resp = I18n.t("Não consegui responder agora (") + e.getMessage() + ").";
                ok = false;
            }
            String f = resp;
            boolean deu = ok;
            h.principal.post(() -> {
                esperando = false;
                if (deu) { mensagens.add(new String[]{pergunta, f}); salvar(); }
                h.intel.renderizar(bolha, f);
                rol.post(() -> rol.fullScroll(View.FOCUS_DOWN));
            });
            // memória: o modelo leve decide se há algo durável para lembrar
            if (deu) {
                try {
                    String antes = IA.memoria(h);
                    h.ia.atualizarMemoria(pergunta, f);
                    if (!antes.equals(IA.memoria(h))) h.principal.post(h::recarregarCoach);
                } catch (Exception ignored) {
                }
            }
        });
    }

    LinearLayout bolhaIA() {
        Vidro b = new Vidro(h, 20 * d);
        b.setPadding(16 * d, 12 * d, 16 * d, 14 * d);
        h.vidros.add(b);
        b.addView(h.texto("…", 15, Tema.texto));
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
        p.topMargin = 10 * d;
        p.rightMargin = 12 * d;
        lista.addView(b, p);
        rol.post(() -> rol.fullScroll(View.FOCUS_DOWN));
        return b;
    }

    void balao(String s, boolean meu) {
        TextView t = h.texto(s, 15, meu ? Tema.textoBotao : Tema.texto);
        t.setLineSpacing(0, 1.25f);
        t.setPadding(14 * d, 10 * d, 14 * d, 10 * d);
        t.setBackground(h.fundoCor(meu ? Tema.botao : Tema.cartao, 18));
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-2, -2);
        p.topMargin = 14 * d;
        p.gravity = Gravity.END;
        p.leftMargin = 48 * d;
        lista.addView(t, p);
    }

    // Salva a cada resposta (fechar no meio não perde nada)
    void salvar() {
        if (mensagens.isEmpty()) return;
        JSONArray a = Chat.salvas(h), novo = new JSONArray();
        try {
            JSONArray m = new JSONArray();
            for (String[] x : mensagens) m.put(new JSONObject().put("p", x[0]).put("r", x[1]));
            JSONObject o = new JSONObject().put("id", id).put("atualizada", System.currentTimeMillis())
                .put("titulo", mensagens.get(0)[0]).put("mensagens", m);
            novo.put(o);                                   // a mais recente primeiro
            for (int i = 0; i < a.length(); i++) if (a.optJSONObject(i).optLong("id") != id) novo.put(a.optJSONObject(i));
        } catch (Exception ignored) {
        }
        Chat.gravar(h, novo);
    }

    void fechar() {
        salvar();
        h.getSystemService(InputMethodManager.class).hideSoftInputFromWindow(campo.getWindowToken(), 0);
        h.telaAberta = null;
        View t = tela;
        t.animate().translationY(h.raiz.getHeight()).setDuration(240).withEndAction(() -> h.raiz.removeView(t)).start();
        h.recarregarCoach();
    }

    // ---- cartões das conversas na aba Coach ----

    static View cartoes(Health h) {
        int d = h.d;
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        JSONArray a = salvas(h);
        if (a.length() == 0) return c;
        TextView t = h.rotulo(I18n.t("CONVERSAS"));
        t.setPadding(6 * d, 22 * d, 0, 0);
        c.addView(t);
        DateTimeFormatter dia = DateTimeFormatter.ofPattern("dd/MM");
        for (int i = 0; i < a.length(); i++) {
            JSONObject o = a.optJSONObject(i);
            LinearLayout k = h.cartao();
            TextView titulo = h.texto(o.optString("titulo"), 16, Tema.texto);
            titulo.setTypeface(h.medio);
            titulo.setMaxLines(2);
            titulo.setEllipsize(android.text.TextUtils.TruncateAt.END);
            k.addView(titulo);
            JSONArray m = o.optJSONArray("mensagens");
            String ultima = m == null || m.length() == 0 ? "" : m.optJSONObject(m.length() - 1).optString("r");
            ultima = Health.limparMarkdown(ultima.replaceAll("(?s)```.*?```", I18n.t("[gráfico]"))).replaceAll("\\s+", " ").trim();
            TextView prev = h.texto(ultima, 13, Tema.texto2);
            prev.setMaxLines(3);
            prev.setEllipsize(android.text.TextUtils.TruncateAt.END);
            prev.setLineSpacing(0, 1.2f);
            prev.setPadding(0, 6 * d, 0, 0);
            k.addView(prev);
            Instant at = Instant.ofEpochMilli(o.optLong("atualizada"));
            LocalDate dd = Dia.dia(at);
            String quando = dd.equals(LocalDate.now(Dia.FUSO)) ? I18n.t("hoje às ") + Dia.hora(at)
                : dd.equals(LocalDate.now(Dia.FUSO).minusDays(1)) ? I18n.t("ontem às ") + Dia.hora(at) : dd.format(dia);
            int n = m == null ? 0 : m.length();
            TextView meta = h.texto(quando + " · " + n + (n == 1 ? I18n.t(" pergunta") : I18n.t(" perguntas")), 12, Tema.texto3);
            meta.setPadding(0, 8 * d, 0, 0);
            k.addView(meta);
            k.setOnClickListener(v -> { if (h.telaAberta == null) new Chat(h, o).abrir(null); });
            k.setOnLongClickListener(v -> {
                new AlertDialog.Builder(h).setMessage(I18n.t("Apagar esta conversa?"))
                    .setPositiveButton("Apagar", (dl, w) -> { apagar(h, o.optLong("id")); h.recarregarCoach(); })
                    .setNegativeButton(I18n.t("Cancelar"), null).show();
                return true;
            });
            c.addView(k, h.margem(10));
        }
        return c;
    }
}

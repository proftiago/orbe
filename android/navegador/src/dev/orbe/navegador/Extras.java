package dev.orbe.navegador;

import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.text.Html;
import android.text.method.LinkMovementMethod;
import android.view.Gravity;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.webkit.WebView;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import org.json.JSONArray;
import org.json.JSONObject;
import java.util.ArrayList;
import java.util.List;

/** v0.3: Espiada (link por cima, sem criar aba), Chat com a IA (pelo PC) e Brief da manhã (do PC). */
final class Extras {
    final Main m;
    Extras(Main m) { this.m = m; }
    int dp(float v) { return m.dp(v); }

    // ================================================================ ESPIADA
    WebView peekView;
    void peek(String url) {
        m.closeOverlay();
        FrameLayout dim = m.dimLayer();
        int h = (int) ((m.root.getHeight() - m.insTop - m.insBottom) * 0.86f);
        LinearLayout p = m.bottomPanel(dim, h);
        p.setPadding(dp(10), dp(10), dp(10), dp(10));
        LinearLayout head = new LinearLayout(m);
        head.setGravity(Gravity.CENTER_VERTICAL);
        head.setPadding(dp(6), 0, 0, dp(8));
        TextView host = m.label(Main.host(url), 14, Main.FG, true);
        head.addView(host, new LinearLayout.LayoutParams(0, -2, 1));
        TextView asTab = m.label("Abrir como aba", 13, 0xff000000, true);
        asTab.setGravity(Gravity.CENTER);
        asTab.setPadding(dp(14), 0, dp(14), 0);
        asTab.setBackground(Main.round(0xffffffff, dp(16), 0));
        head.addView(asTab, new LinearLayout.LayoutParams(-2, dp(34)));
        TextView x = m.iconBtn("✕");
        x.setTextSize(15);
        head.addView(x, new LinearLayout.LayoutParams(dp(42), dp(34)));
        p.addView(head);
        FrameLayout box = new FrameLayout(m);
        box.setBackground(Main.round(Color.WHITE, dp(16), 0));
        box.setClipToOutline(true);
        peekView = m.makeView(new Store.Tab(url, ""));
        box.addView(peekView, new FrameLayout.LayoutParams(-1, -1));
        p.addView(box, new LinearLayout.LayoutParams(-1, 0, 1));
        peekView.loadUrl(url);
        final WebView pv = peekView;
        asTab.setOnClickListener(v -> { String u = pv.getUrl(); closePeek(); m.openNewTab(u == null ? url : u); });
        x.setOnClickListener(v -> closePeek());
        dim.setOnClickListener(v -> closePeek());
    }
    boolean peekOpen() { return peekView != null; }
    void closePeek() {
        if (peekView != null) { m.destroy(peekView); peekView = null; }
        m.closeOverlay();
    }

    // ================================================================ CHAT (a pergunta vai para o PC, que chama a IA)
    final List<String[]> history = new ArrayList<>();       // {role, text}
    String chatUrl = "";
    LinearLayout chatList; ScrollView chatScroll;

    void chat() {
        if (!m.st.paired()) { m.toast("Conecte ao computador primeiro (⋯ › Conectar ao computador)"); return; }
        Store.Tab t = m.curTab();
        String url = t == null ? "" : t.url;
        if (!url.equals(chatUrl)) { history.clear(); chatUrl = url; }
        m.closeOverlay();
        FrameLayout dim = m.dimLayer();
        int h = (int) ((m.root.getHeight() - m.insTop - m.insBottom) * 0.86f);
        LinearLayout p = m.bottomPanel(dim, h);
        TextView title = m.label("✦ Chat" + (url.isEmpty() ? "" : " · " + Main.host(url)), 15, Main.FG, true);
        title.setPadding(dp(6), 0, 0, dp(6));
        p.addView(title);
        chatScroll = new ScrollView(m);
        chatList = new LinearLayout(m);
        chatList.setOrientation(LinearLayout.VERTICAL);
        chatList.setPadding(0, dp(6), 0, dp(6));
        chatScroll.addView(chatList);
        p.addView(chatScroll, new LinearLayout.LayoutParams(-1, 0, 1));
        if (history.isEmpty()) {
            TextView hint = m.label("Pergunte sobre esta página, ou use @agenda e @gmail. A resposta vem da IA pelo seu computador.", 13, Main.DIM, false);
            hint.setSingleLine(false);
            hint.setPadding(dp(6), dp(8), dp(6), dp(8));
            chatList.addView(hint);
        } else for (String[] e : history) bubble(e[0], e[1]);

        HorizontalScrollView hs = new HorizontalScrollView(m);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout chips = new LinearLayout(m);
        EditText in = new EditText(m);
        String[] sug = url.isEmpty() ? new String[]{"O que tenho hoje? @agenda", "E-mails importantes? @gmail"}
                                     : new String[]{"Resuma esta página", "Pontos principais em lista", "O que tenho hoje? @agenda", "E-mails importantes? @gmail"};
        for (String s : sug) {
            TextView c = m.label(s, 13, Main.FG, false);
            c.setPadding(dp(14), 0, dp(14), 0);
            c.setGravity(Gravity.CENTER);
            c.setBackground(Main.round(0x16ffffff, dp(16), 0));
            LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(-2, dp(34)); cl.rightMargin = dp(8);
            chips.addView(c, cl);
            c.setOnClickListener(v -> send(s, url));
        }
        hs.addView(chips);
        LinearLayout.LayoutParams hl = new LinearLayout.LayoutParams(-1, -2); hl.setMargins(0, dp(6), 0, dp(8));
        p.addView(hs, hl);

        LinearLayout row = new LinearLayout(m);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setBackground(Main.round(Main.PILL, dp(24), 0x33ffffff));
        row.setPadding(dp(16), 0, dp(6), 0);
        in.setBackground(null);
        in.setTextColor(Main.FG); in.setHintTextColor(Main.FAINT); in.setTextSize(15);
        in.setHint("Pergunte algo…");
        in.setMaxLines(4);
        in.setImeOptions(EditorInfo.IME_ACTION_SEND);
        in.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        row.addView(in, new LinearLayout.LayoutParams(0, -2, 1));
        TextView go = m.label("↑", 18, 0xff000000, true);
        go.setGravity(Gravity.CENTER);
        go.setBackground(Main.round(0xffffffff, dp(18), 0));
        row.addView(go, new LinearLayout.LayoutParams(dp(36), dp(36)));
        p.addView(row, new LinearLayout.LayoutParams(-1, dp(52)));
        Runnable sendIt = () -> { String q = in.getText().toString().trim(); if (!q.isEmpty()) { in.setText(""); send(q, url); } };
        go.setOnClickListener(v -> sendIt.run());
        in.setOnEditorActionListener((v, id, e) -> { sendIt.run(); return true; });
        scrollDown();
    }

    void bubble(String role, String text) {
        boolean me = role.equals("user");
        TextView b = new TextView(m);
        b.setTextSize(15);
        b.setTextColor(me ? 0xff000000 : Main.FG);
        b.setLineSpacing(dp(2), 1f);
        b.setPadding(dp(14), dp(10), dp(14), dp(10));
        b.setBackground(Main.round(me ? 0xffe9e9ef : 0x14ffffff, dp(18), 0));
        b.setText(me ? text : Html.fromHtml(md(text), Html.FROM_HTML_MODE_COMPACT));
        b.setTextIsSelectable(!me);
        b.setMovementMethod(LinkMovementMethod.getInstance());
        LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(-2, -2);
        l.gravity = me ? Gravity.END : Gravity.START;
        l.setMargins(me ? dp(48) : 0, dp(4), me ? 0 : dp(24), dp(4));
        chatList.addView(b, l);
    }
    void scrollDown() { if (chatScroll != null) chatScroll.post(() -> chatScroll.fullScroll(View.FOCUS_DOWN)); }

    /** Markdown simples → HTML para o TextView: títulos, negrito, itálico, listas, links. */
    static String md(String s) {
        StringBuilder out = new StringBuilder();
        for (String line : s.split("\n")) {
            String l = Html.escapeHtml(line);
            l = l.replaceAll("\\*\\*(.+?)\\*\\*", "<b>$1</b>").replaceAll("(?<![*\\w])\\*(?!\\s)(.+?)\\*(?!\\w)", "<i>$1</i>")
                 .replaceAll("`([^`]+)`", "<tt>$1</tt>").replaceAll("\\[([^\\]]+)\\]\\((https?://[^)]+)\\)", "<a href=\"$2\">$1</a>");
            if (l.matches("^#{1,6} .*")) l = "<b>" + l.replaceFirst("^#{1,6} ", "") + "</b>";
            else if (l.matches("^\\s*[-*] .*")) l = "• " + l.replaceFirst("^\\s*[-*] ", "");
            out.append(l).append("<br>");
        }
        return out.toString();
    }

    void send(String q, String url) {
        if (chatList == null) return;
        if (history.isEmpty() && chatList.getChildCount() > 0) chatList.removeAllViews();
        bubble("user", q);
        TextView wait = m.label("pensando…", 14, Main.DIM, false);
        wait.setPadding(dp(14), dp(8), dp(14), dp(8));
        chatList.addView(wait);
        scrollDown();
        final List<String[]> hist = new ArrayList<>(history);
        history.add(new String[]{"user", q});
        WebView v = m.curView();
        boolean usesPage = v != null && !url.isEmpty() && !q.contains("@agenda") && !q.contains("@gmail") || (v != null && q.toLowerCase().contains("página"));
        if (usesPage) v.evaluateJavascript("(document.body ? document.body.innerText : '').slice(0, 60000)", txt -> ask(q, url, txt, hist, wait));
        else ask(q, url, null, hist, wait);
    }
    void ask(String q, String url, String jsText, List<String[]> hist, TextView wait) {
        new Thread(() -> {
            String ans;
            try {
                JSONObject body = new JSONObject().put("question", q);
                if (jsText != null) {
                    String txt = jsText.startsWith("\"") ? new JSONArray("[" + jsText + "]").getString(0) : jsText;
                    Store.Tab t = m.curTab();
                    body.put("page", new JSONObject().put("url", url).put("title", t == null ? "" : t.title).put("text", txt));
                }
                JSONArray h = new JSONArray();
                for (String[] e : hist) h.put(new JSONObject().put("role", e[0]).put("text", e[1]));
                body.put("history", h);
                JSONObject r = Sync.call(m.st.pcHost, m.st.pcToken, "/chat", body);
                ans = r.has("answer") ? r.getString("answer") : "⚠ " + r.optString("erro", "sem resposta");
            } catch (Exception e) {
                ans = "⚠ O computador não respondeu (ele está ligado, com o Orbe Navegador aberto e no mesmo Wi-Fi?)";
            }
            final String A = ans;
            m.ui.post(() -> {
                if (!A.startsWith("⚠")) history.add(new String[]{"assistant", A}); else history.remove(history.size() - 1);
                if (wait.getParent() != null) ((LinearLayout) wait.getParent()).removeView(wait);
                if (chatList != null && chatList.isAttachedToWindow()) { bubble("assistant", A); scrollDown(); }
            });
        }, "orbe-chat").start();
    }

    // ================================================================ BRIEF DA MANHÃ (montado no PC)
    void brief() {
        if (!m.st.paired()) { m.toast("Conecte ao computador primeiro (⋯ › Conectar ao computador)"); return; }
        m.closeOverlay();
        FrameLayout dim = m.dimLayer();
        int h = (int) ((m.root.getHeight() - m.insTop - m.insBottom) * 0.92f);
        LinearLayout p = m.bottomPanel(dim, h);
        ScrollView sv = new ScrollView(m);
        LinearLayout col = new LinearLayout(m);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(dp(8), dp(4), dp(8), dp(20));
        sv.addView(col);
        p.addView(sv, new LinearLayout.LayoutParams(-1, 0, 1));
        TextView wait = m.label("Buscando o Brief no computador…", 14, Main.DIM, false);
        wait.setPadding(0, dp(20), 0, 0);
        col.addView(wait);
        loadBrief(col, 0);
    }
    void loadBrief(LinearLayout col, int tries) {
        new Thread(() -> {
            JSONObject r = null; String err = null;
            try { r = Sync.call(m.st.pcHost, m.st.pcToken, "/brief", null); } catch (Exception e) { err = "O computador não respondeu"; }
            final JSONObject R = r; final String E = err;
            m.ui.post(() -> {
                if (!col.isAttachedToWindow()) return;
                if (E != null || (R != null && R.has("erro"))) { col.removeAllViews(); col.addView(m.label("⚠ " + (E != null ? E : R.optString("erro")), 14, Main.DIM, false)); return; }
                if (R.optBoolean("pendente")) {
                    col.removeAllViews();
                    col.addView(m.label("Montando o Brief no computador… (" + (tries * 5) + " s)", 14, Main.DIM, false));
                    if (tries < 24) m.ui.postDelayed(() -> loadBrief(col, tries + 1), 5000);
                    return;
                }
                showBrief(col, R);
            });
        }, "orbe-brief").start();
    }
    void showBrief(LinearLayout col, JSONObject b) {
        col.removeAllViews();
        TextView t = new TextView(m);
        t.setText(b.optString("titulo", "Brief de hoje"));
        t.setTextColor(Main.FG); t.setTextSize(30);
        t.setTypeface(Typeface.create("serif", Typeface.BOLD));
        col.addView(t);
        TextView ab = m.label(b.optString("abertura"), 16, Main.DIM, false);
        ab.setSingleLine(false); ab.setLineSpacing(dp(3), 1f);
        ab.setPadding(0, dp(10), 0, dp(14));
        col.addView(ab);
        JSONArray af = b.optJSONArray("afazeres");
        if (af != null && af.length() > 0) {
            col.addView(section("AFAZERES"));
            for (int i = 0; i < af.length(); i++) {
                JSONObject a = af.optJSONObject(i);
                final int I = i;
                LinearLayout row = new LinearLayout(m);
                row.setPadding(dp(12), dp(12), dp(12), dp(12));
                row.setBackground(Main.round(0x0affffff, dp(14), 0));
                TextView ck = m.label(a.optBoolean("feito") ? "◉" : "○", 18, a.optBoolean("feito") ? 0xff30d158 : Main.DIM, false);
                row.addView(ck, new LinearLayout.LayoutParams(dp(30), -2));
                LinearLayout tx = new LinearLayout(m);
                tx.setOrientation(LinearLayout.VERTICAL);
                TextView tt = m.label(a.optString("titulo"), 15, Main.FG, true); tt.setSingleLine(false);
                if (a.optBoolean("feito")) tt.setPaintFlags(tt.getPaintFlags() | android.graphics.Paint.STRIKE_THRU_TEXT_FLAG);
                tx.addView(tt);
                TextView dd = m.label(a.optString("detalhe") + (a.optString("fonte").isEmpty() ? "" : "  · " + a.optString("fonte")), 13, Main.FAINT, false); dd.setSingleLine(false);
                tx.addView(dd);
                row.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
                LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-1, -2); rl.bottomMargin = dp(6);
                col.addView(row, rl);
                row.setOnClickListener(v -> {
                    boolean done = !a.optBoolean("feito");
                    try { a.put("feito", done); } catch (Exception ignored) { }
                    ck.setText(done ? "◉" : "○"); ck.setTextColor(done ? 0xff30d158 : Main.DIM);
                    tt.setPaintFlags(done ? tt.getPaintFlags() | android.graphics.Paint.STRIKE_THRU_TEXT_FLAG : tt.getPaintFlags() & ~android.graphics.Paint.STRIKE_THRU_TEXT_FLAG);
                    new Thread(() -> { try { Sync.call(m.st.pcHost, m.st.pcToken, "/brief/feito", new JSONObject().put("i", I).put("done", done)); } catch (Exception ignored) { } }).start();
                });
            }
        }
        JSONArray nv = b.optJSONArray("novidades");
        if (nv != null && nv.length() > 0) {
            col.addView(section("NOVIDADES"));
            for (int i = 0; i < nv.length(); i++) {
                JSONObject a = nv.optJSONObject(i);
                TextView tt = m.label(a.optString("titulo"), 15, Main.FG, true); tt.setSingleLine(false);
                tt.setPadding(dp(4), dp(6), 0, 0);
                col.addView(tt);
                TextView dd = m.label(a.optString("detalhe"), 13, Main.DIM, false); dd.setSingleLine(false);
                dd.setPadding(dp(4), dp(2), 0, dp(6));
                col.addView(dd);
            }
        }
        JSONObject em = b.optJSONObject("empurrao");
        if (em != null) {
            col.addView(section("O EMPURRÃO DO DIA"));
            LinearLayout card = new LinearLayout(m);
            card.setOrientation(LinearLayout.VERTICAL);
            card.setPadding(dp(16), dp(14), dp(16), dp(16));
            GradientDrawable g = new GradientDrawable(GradientDrawable.Orientation.TL_BR, new int[]{0xff2b2e5c, 0xff4a2b4f});
            g.setCornerRadius(dp(18));
            card.setBackground(g);
            TextView tt = m.label(em.optString("titulo"), 16, Main.FG, true); tt.setSingleLine(false);
            card.addView(tt);
            TextView dd = m.label(em.optString("texto"), 14, 0xffd6d6e0, false); dd.setSingleLine(false);
            dd.setPadding(0, dp(6), 0, 0);
            card.addView(dd);
            col.addView(card);
        }
    }
    TextView section(String s) {
        TextView t = m.label(s, 11, Main.FAINT, true);
        t.setLetterSpacing(0.12f);
        t.setPadding(dp(4), dp(18), 0, dp(8));
        return t;
    }
}

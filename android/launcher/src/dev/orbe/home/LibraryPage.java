package dev.orbe.home;

import android.text.Editable;
import android.text.InputType;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/** Biblioteca de Apps (depois da última página): cartões por categoria e busca em lista. */
final class LibraryPage extends ScrollView {
    final Home home;
    private final LinearLayout col, cards, results;
    private final EditText search;
    private boolean searching;

    LibraryPage(Home h) {
        super(h);
        home = h;
        setVerticalScrollBarEnabled(false);
        setClipToPadding(false);
        col = new LinearLayout(h);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(Ui.dp(20), 0, Ui.dp(20), 0);
        addView(col);
        search = new EditText(h);
        search.setHint(Tr.t("Biblioteca de Apps"));
        search.setHintTextColor(Ui.ON_GLASS2);
        search.setTextColor(Ui.ON_GLASS);
        search.setTextSize(17);
        search.setSingleLine();
        search.setGravity(Gravity.CENTER);
        search.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        search.setImeOptions(EditorInfo.IME_ACTION_GO);
        search.setBackground(Ui.glass(12));
        search.setPadding(Ui.dp(14), 0, Ui.dp(14), 0);
        col.addView(search, new LinearLayout.LayoutParams(-1, Ui.dp(42)));
        cards = new LinearLayout(h);
        cards.setOrientation(LinearLayout.VERTICAL);
        cards.setPadding(0, Ui.dp(18), 0, 0);
        col.addView(cards);
        results = new LinearLayout(h);
        results.setOrientation(LinearLayout.VERTICAL);
        results.setVisibility(GONE);
        col.addView(results);
        search.setOnFocusChangeListener((v, f) -> { if (f) setSearching(true); });
        search.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int a, int b, int c) { }
            @Override public void onTextChanged(CharSequence s, int a, int b, int c) { }
            @Override public void afterTextChanged(Editable s) { if (searching) filter(); }
        });
        search.setOnEditorActionListener((v, a, e) -> {
            String q = Ui.norm(search.getText().toString().trim());
            for (AppInfo ai : home.model.sorted())
                if (!q.isEmpty() && Ui.norm(ai.label).contains(q)) { home.launch(ai, null); exitSearch(); break; }
            return true;
        });
    }

    void setInsets(int top, int bottom) { setPadding(0, top + Ui.dp(12), 0, bottom + Ui.dp(20)); }

    private void setSearching(boolean on) {
        searching = on;
        cards.setVisibility(on ? GONE : VISIBLE);
        results.setVisibility(on ? VISIBLE : GONE);
        search.setGravity(on ? Gravity.CENTER_VERTICAL | Gravity.START : Gravity.CENTER);
        if (on) filter();
    }

    /** Sai da busca (voltar / botão início). Devolve true se estava buscando. */
    boolean exitSearch() {
        if (!searching) return false;
        search.setText("");
        search.clearFocus();
        home.hideKeyboard();
        setSearching(false);
        return true;
    }

    private void filter() {
        results.removeAllViews();
        String q = Ui.norm(search.getText().toString().trim());
        char letter = 0;
        for (AppInfo a : home.model.sorted()) {
            if (!q.isEmpty() && !Ui.norm(a.label).contains(q)) continue;
            char c = Ui.norm(a.label).isEmpty() ? '#' : Character.toUpperCase(Ui.norm(a.label).charAt(0));
            if (!Character.isLetter(c)) c = '#';
            if (q.isEmpty() && c != letter) {
                letter = c;
                TextView hd = Ui.text(home, String.valueOf(c), 14, 0xB3FFFFFF, 700);
                hd.setPadding(Ui.dp(4), Ui.dp(14), 0, Ui.dp(4));
                results.addView(hd);
            }
            LinearLayout r = new LinearLayout(home);
            r.setGravity(Gravity.CENTER_VERTICAL);
            r.setBackground(home.getDrawable(android.R.drawable.list_selector_background));
            ImageView iv = new ImageView(home);
            iv.setImageBitmap(a.icon);
            r.addView(iv, new LinearLayout.LayoutParams(Ui.dp(40), Ui.dp(40)));
            TextView t = Ui.text(home, a.label, 16, Ui.WHITE, 400);
            t.setSingleLine();
            t.setEllipsize(TextUtils.TruncateAt.END);
            Ui.shadow(t);
            LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1);
            tl.leftMargin = Ui.dp(14);
            r.addView(t, tl);
            r.setOnClickListener(v -> { home.launch(a, iv); exitSearch(); });
            r.setOnLongClickListener(v -> { Ui.haptic(v); home.sheets.libraryMenu(iv, a); return true; });
            results.addView(r, new LinearLayout.LayoutParams(-1, Ui.dp(54)));
        }
    }

    void rebuild() {
        if (!home.loaded) return;
        if (searching) { filter(); return; }
        cards.removeAllViews();
        int gap = Ui.dp(18);
        int cs = (home.screenW - Ui.dp(40) - gap) / 2;
        ArrayList<String> names = new ArrayList<>();
        ArrayList<List<AppInfo>> lists = new ArrayList<>();
        ArrayList<Boolean> allBig = new ArrayList<>();
        List<AppInfo> sug = home.model.mostUsed(4);
        if (!sug.isEmpty()) { names.add(Tr.t("Sugestões")); lists.add(sug); allBig.add(true); }
        names.add(Tr.t("Adicionados Recentemente"));
        lists.add(home.model.recent(4));
        allBig.add(true);
        for (Map.Entry<String, List<AppInfo>> e : home.model.categories()) {
            names.add(e.getKey());
            lists.add(e.getValue());
            allBig.add(false);
        }
        LinearLayout row = null;
        for (int i = 0; i < names.size(); i++) {
            if (i % 2 == 0) {
                row = new LinearLayout(home);
                LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-1, -2);
                rl.bottomMargin = Ui.dp(14);
                cards.addView(row, rl);
            }
            LinearLayout cell = new LinearLayout(home);
            cell.setOrientation(LinearLayout.VERTICAL);
            cell.setGravity(Gravity.CENTER_HORIZONTAL);
            cell.addView(card(names.get(i), lists.get(i), allBig.get(i), cs), new LinearLayout.LayoutParams(cs, cs));
            TextView t = Ui.text(home, names.get(i), 12, Ui.WHITE, 500);
            t.setSingleLine();
            t.setEllipsize(TextUtils.TruncateAt.END);
            t.setPadding(0, Ui.dp(6), 0, 0);
            Ui.shadow(t);
            cell.addView(t);
            LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(cs, -2);
            if (i % 2 == 1) cl.leftMargin = gap;
            row.addView(cell, cl);
        }
        // Apps ocultos: no fim, abre com a digital
        int nh = home.model.hiddenApps().size();
        if (nh > 0) {
            TextView hid = Ui.text(home, Tr.t("🔒  Apps Ocultos (") + nh + ")", 15, Ui.ON_GLASS, 600);
            hid.setGravity(Gravity.CENTER);
            hid.setBackground(Ui.glass(14));
            hid.setOnClickListener(v -> home.openHidden());
            LinearLayout.LayoutParams hl = new LinearLayout.LayoutParams(-1, Ui.dp(48));
            hl.topMargin = Ui.dp(10);
            hl.bottomMargin = Ui.dp(20);
            cards.addView(hid, hl);
        }
    }

    /** Cartão 2×2: três ícones grandes e, no quarto canto, quatro pequenos que abrem a categoria. */
    private View card(String name, List<AppInfo> apps, boolean allBig, int cs) {
        FrameLayout c = new FrameLayout(home);
        c.setBackground(Ui.glass(26));
        int pad = Math.round(cs * 0.1f), gap = Math.round(cs * 0.08f);
        int big = (cs - 2 * pad - gap) / 2;
        boolean cluster = !allBig && apps.size() > 4;
        int nBig = cluster ? 3 : Math.min(4, apps.size());
        for (int i = 0; i < nBig; i++) {
            AppInfo a = apps.get(i);
            ImageView iv = new ImageView(home);
            iv.setImageBitmap(a.icon);
            FrameLayout.LayoutParams l = new FrameLayout.LayoutParams(big, big);
            l.leftMargin = pad + (i % 2) * (big + gap);
            l.topMargin = pad + (i / 2) * (big + gap);
            iv.setOnClickListener(v -> home.launch(a, iv));
            iv.setOnLongClickListener(v -> { Ui.haptic(v); home.sheets.libraryMenu(iv, a); return true; });
            c.addView(iv, l);
        }
        if (cluster) {
            FrameLayout cl = new FrameLayout(home);
            int tg = Math.round(big * 0.1f), tiny = (big - tg) / 2;
            for (int i = 0; i < 4 && 3 + i < apps.size(); i++) {
                ImageView iv = new ImageView(home);
                iv.setImageBitmap(apps.get(3 + i).icon);
                FrameLayout.LayoutParams l = new FrameLayout.LayoutParams(tiny, tiny);
                l.leftMargin = (i % 2) * (tiny + tg);
                l.topMargin = (i / 2) * (tiny + tg);
                cl.addView(iv, l);
            }
            FrameLayout.LayoutParams l = new FrameLayout.LayoutParams(big, big);
            l.leftMargin = pad + big + gap;
            l.topMargin = pad + big + gap;
            cl.setOnClickListener(v -> home.sheets.category(name, apps));
            c.addView(cl, l);
        }
        return c;
    }
}

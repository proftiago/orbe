package dev.orbe.ratio;

import android.graphics.drawable.GradientDrawable;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.function.Consumer;

/** Folhas que sobem de baixo (menus, pedir um texto) e telas inteiras (conversa). */
final class Sheet {
    final Ratio r;
    private final ArrayList<View> stack = new ArrayList<>();

    Sheet(Ratio r) { this.r = r; }

    boolean closeTop() {
        if (stack.isEmpty()) return false;
        View v = stack.remove(stack.size() - 1);
        r.hideKeyboard();
        v.setClickable(false);
        v.animate().alpha(0f).setDuration(140).withEndAction(() -> r.overlays.removeView(v)).start();
        return true;
    }

    boolean closeAll() {
        boolean any = !stack.isEmpty();
        while (closeTop()) { }
        return any;
    }

    void push(View v) {
        r.overlays.addView(v, new FrameLayout.LayoutParams(-1, -1));
        stack.add(v);
        v.setAlpha(0f);
        v.animate().alpha(1f).setDuration(160).start();
    }

    /** Fundo escurecido + folha embaixo; devolve o conteúdo da folha. */
    LinearLayout bottom(String title) {
        FrameLayout l = new FrameLayout(r);
        l.setBackgroundColor(0x99000000);
        l.setClickable(true);
        l.setOnClickListener(v -> closeTop());
        LinearLayout sheet = new LinearLayout(r);
        sheet.setOrientation(LinearLayout.VERTICAL);
        GradientDrawable g = new GradientDrawable();
        g.setColor(Ui.card);
        float rad = Ui.dp(24);
        g.setCornerRadii(new float[]{rad, rad, rad, rad, 0, 0, 0, 0});
        if (Ui.mode == 2) g.setStroke(Ui.dp(1.5f), 0xFF000000);
        sheet.setBackground(g);
        sheet.setClickable(true);
        sheet.setPadding(Ui.dp(20), Ui.dp(20), Ui.dp(20), r.bottomInset + Ui.dp(16));
        if (title != null) {
            TextView t = Ui.text(r, title, 20, Ui.fg, 700);
            t.setPadding(0, 0, 0, Ui.dp(12));
            sheet.addView(t);
        }
        l.addView(sheet, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));
        sheet.setTranslationY(Ui.dp(60));
        sheet.animate().translationY(0).setDuration(200).start();
        push(l);
        return sheet;
    }

    /** Lista de opções. */
    void menu(String title, String[] items, Runnable[] actions) {
        LinearLayout s = bottom(title);
        ScrollView sv = new ScrollView(r);
        LinearLayout list = new LinearLayout(r);
        list.setOrientation(LinearLayout.VERTICAL);
        sv.addView(list);
        for (int i = 0; i < items.length; i++) {
            TextView t = Ui.text(r, items[i], 17, items[i].startsWith("✕ ") ? 0xFFFF453A : Ui.fg, 500);
            t.setGravity(Gravity.CENTER_VERTICAL);
            t.setPadding(Ui.dp(4), 0, 0, 0);
            t.setBackground(r.getDrawable(android.R.drawable.list_selector_background));
            Runnable a = actions[i];
            t.setOnClickListener(v -> { closeTop(); if (a != null) a.run(); });
            list.addView(t, new LinearLayout.LayoutParams(-1, Ui.dp(52)));
            if (i < items.length - 1) {
                View d = new View(r);
                d.setBackgroundColor(Ui.line);
                list.addView(d, new LinearLayout.LayoutParams(-1, Math.max(1, Ui.dp(0.6f))));
            }
        }
        LinearLayout.LayoutParams sl = new LinearLayout.LayoutParams(-1, -2);
        s.addView(sv, sl);
        if (items.length > 9) sl.height = (int) (r.screenH * 0.55f);
    }

    /** Pede um texto (nota, tarefa, nome de grupo…). */
    void prompt(String title, String hint, String initial, boolean multi, Consumer<String> done) {
        LinearLayout s = bottom(title);
        EditText e = field(hint, multi);
        if (initial != null) e.setText(initial);
        s.addView(e, new LinearLayout.LayoutParams(-1, multi ? Ui.dp(180) : Ui.dp(48)));
        TextView ok = button("Salvar");
        LinearLayout.LayoutParams ol = new LinearLayout.LayoutParams(-1, Ui.dp(48));
        ol.topMargin = Ui.dp(12);
        s.addView(ok, ol);
        Runnable go = () -> {
            String v = e.getText().toString().trim();
            closeTop();
            if (!v.isEmpty()) done.accept(v);
        };
        ok.setOnClickListener(v -> go.run());
        if (!multi) e.setOnEditorActionListener((v, a, ev) -> { go.run(); return true; });
        e.requestFocus();
        r.ui.postDelayed(() -> r.getSystemService(InputMethodManager.class).showSoftInput(e, 0), 150);
    }

    EditText field(String hint, boolean multi) {
        EditText e = new EditText(r);
        e.setHint(hint);
        e.setHintTextColor(Ui.faint);
        e.setTextColor(Ui.fg);
        e.setTextSize(16);
        e.setBackground(Ui.outline(12));
        e.setPadding(Ui.dp(14), Ui.dp(10), Ui.dp(14), Ui.dp(10));
        if (multi) {
            e.setGravity(Gravity.TOP | Gravity.START);
            e.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        } else {
            e.setSingleLine();
            e.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
            e.setImeOptions(EditorInfo.IME_ACTION_DONE);
        }
        return e;
    }

    TextView button(String label) {
        TextView t = Ui.text(r, label, 16, Ui.bg, 700);
        t.setGravity(Gravity.CENTER);
        t.setBackground(Ui.rounded(Ui.fg, 24));
        return t;
    }

    /** Tela inteira (conversa): devolve o conteúdo. */
    FrameLayout full() {
        FrameLayout l = new FrameLayout(r);
        l.setBackgroundColor(Ui.bg);
        l.setClickable(true);
        push(l);
        return l;
    }
}

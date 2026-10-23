package dev.orbe.ratio;

import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.PorterDuff;
import android.provider.AlarmClock;
import android.text.TextUtils;
import android.view.GestureDetector;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/** Tela principal (como a Ratio 4): relógio, widgets fixados e os drawers de apps que abrem e fecham. */
final class TilesPanel extends FrameLayout {
    static final String[] STYLES = {"Clássico", "Destaque claro", "Destaque escuro", "Marcador"};

    final Ratio r;
    private final ScrollView sv;
    private final LinearLayout col, pinned, drawers;
    private final TextView clock, date;
    private final SharedPreferences sp;
    private final Set<String> open = new HashSet<>();      // drawers abertos
    private final Set<String> unlocked = new HashSet<>();  // drawers trancados já abertos com a digital

    TilesPanel(Ratio r) {
        super(r);
        this.r = r;
        sp = r.getSharedPreferences("ajustes", 0);
        open.addAll(sp.getStringSet("abertos", new HashSet<>()));
        sv = new ScrollView(r);
        sv.setVerticalScrollBarEnabled(false);
        sv.setClipToPadding(false);
        addView(sv, new LayoutParams(-1, -1));
        col = new LinearLayout(r);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(Ui.dp(22), 0, Ui.dp(22), 0);
        sv.addView(col);

        // Relógio: toque abre os alarmes, toque longo abre os ajustes
        clock = Ui.text(r, "", 64, Ui.fg, 200);
        clock.setLetterSpacing(-0.02f);
        clock.setOnClickListener(v -> {
            try { r.startActivity(new Intent(AlarmClock.ACTION_SHOW_ALARMS)); } catch (Exception ignored) { }
        });
        clock.setOnLongClickListener(v -> { Ui.haptic(v); r.settings(); return true; });
        col.addView(clock);
        date = Ui.text(r, "", 15, Ui.dim, 600);
        date.setPadding(Ui.dp(2), 0, 0, Ui.dp(8));
        col.addView(date);
        pinned = new LinearLayout(r);
        pinned.setOrientation(LinearLayout.VERTICAL);
        col.addView(pinned);
        drawers = new LinearLayout(r);
        drawers.setOrientation(LinearLayout.VERTICAL);
        col.addView(drawers);

        // Puxar para baixo (no topo) e toque duplo
        GestureDetector gd = new GestureDetector(r, new GestureDetector.SimpleOnGestureListener() {
            @Override public boolean onDoubleTap(MotionEvent e) {
                if (sp.getBoolean("toqueDuplo", true)) Su.run("input keyevent 223");
                return true;
            }
        });
        float[] down = new float[2];
        sv.setOnTouchListener((v, e) -> {
            gd.onTouchEvent(e);
            if (e.getActionMasked() == MotionEvent.ACTION_DOWN) { down[0] = e.getY(); down[1] = sv.getScrollY(); }
            if (e.getActionMasked() == MotionEvent.ACTION_UP && down[1] == 0 && sv.getScrollY() == 0 && e.getY() - down[0] > Ui.dp(90)) {
                if (sp.getBoolean("puxarNotificacoes", false)) r.expandNotifications();
                else toggleAll();
            }
            return false;
        });
        tick();
    }

    void setInsets(int top, int bottom, int ime) { sv.setPadding(0, top + Ui.dp(10), 0, bottom + Ui.dp(24)); }

    void tick() {
        Date now = new Date();
        clock.setText(new SimpleDateFormat("HH:mm", RootPanel.BR).format(now));
        String d = new SimpleDateFormat("EEEE, d 'de' MMMM", RootPanel.BR).format(now);
        date.setText(d.substring(0, 1).toUpperCase() + d.substring(1));
        if (r.loaded) r.rootPanel.fillPinned(pinned);
    }

    private void saveOpen() { sp.edit().putStringSet("abertos", new HashSet<>(open)).apply(); }

    /** Puxar para baixo: abre todos os drawers (ou fecha, se já estavam abertos). */
    void toggleAll() {
        Map<String, List<Apps.App>> g = r.apps.groups();
        boolean allOpen = open.containsAll(g.keySet());
        open.clear();
        if (!allOpen) open.addAll(g.keySet());
        open.remove(Apps.HIDDEN);
        saveOpen();
        rebuild();
    }

    static String dur(long ms) {
        long m = ms / 60_000L;
        if (m < 1) return "";
        return m >= 60 ? (m / 60) + "h " + (m % 60) + "m" : m + "m";
    }

    void rebuild() {
        tick();
        if (!r.loaded) return;
        drawers.removeAllViews();
        int style = sp.getInt("estiloTile", 0);
        int cols = sp.getBoolean("tilesPequenos", false) ? 5 : 4;
        if (style == 3) cols = sp.getBoolean("tilesPequenos", false) ? 3 : 2;      // marcador: só o nome, precisa de espaço
        boolean names = sp.getBoolean("nomes", true);
        for (Map.Entry<String, List<Apps.App>> e : r.apps.groups().entrySet()) {
            String name = e.getKey();
            List<Apps.App> l = e.getValue();
            boolean locked = r.apps.lockedGroups.contains(name);
            boolean isOpen = open.contains(name);
            LinearLayout hdr = new LinearLayout(r);
            hdr.setGravity(Gravity.CENTER_VERTICAL);
            hdr.setPadding(0, Ui.dp(16), 0, Ui.dp(10));
            TextView t = Ui.text(r, name, 26, isOpen ? Ui.fg : Ui.dim, 700);
            hdr.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
            String info = (locked ? "🔒  " : "") + dur(r.apps.todayOf(l));
            hdr.addView(Ui.text(r, info, 13, Ui.dim, 600));
            hdr.setOnClickListener(v -> {
                if (locked && !unlocked.contains(name) && !open.contains(name)) {
                    r.unlock(name, () -> { unlocked.add(name); open.add(name); saveOpen(); rebuild(); });
                    return;
                }
                if (!open.remove(name)) open.add(name);
                saveOpen();
                rebuild();
            });
            hdr.setOnLongClickListener(v -> { Ui.haptic(v); drawerMenu(name); return true; });
            drawers.addView(hdr);
            if (!isOpen || (locked && !unlocked.contains(name))) continue;
            if (l.isEmpty()) {
                TextView em = Ui.text(r, "Drawer vazio. Mova apps para cá pela página do app.", 14, Ui.faint, 500);
                em.setPadding(0, 0, 0, Ui.dp(8));
                drawers.addView(em);
                continue;
            }
            LinearLayout row = null;
            for (int i = 0; i < l.size(); i++) {
                if (i % cols == 0) {
                    row = new LinearLayout(r);
                    LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-1, -2);
                    rl.bottomMargin = Ui.dp(style == 0 || style == 3 ? 2 : 8);
                    drawers.addView(row, rl);
                }
                LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(0, tileH(style, names), 1);
                if (style == 1 || style == 2) cl.leftMargin = cl.rightMargin = Ui.dp(4);
                row.addView(tile(l.get(i), style, names, locked), cl);
            }
            int rest = l.size() % cols;
            if (rest != 0) for (int i = rest; i < cols; i++) {
                LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(0, 1, 1);
                if (style == 1 || style == 2) cl.leftMargin = cl.rightMargin = Ui.dp(4);
                row.addView(new View(r), cl);
            }
        }
        View end = new View(r);
        drawers.addView(end, new LinearLayout.LayoutParams(1, Ui.dp(40)));
    }

    private int tileH(int style, boolean names) {
        if (style == 3) return Ui.dp(44);
        return names ? Ui.dp(style == 0 ? 84 : 92) : Ui.dp(style == 0 ? 60 : 70);
    }

    /** Um app. Estilos: 0 clássico, 1 destaque claro, 2 destaque escuro, 3 marcador (só o nome). */
    private View tile(Apps.App a, int style, boolean names, boolean inLockedDrawer) {
        LinearLayout c = new LinearLayout(r);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setGravity(Gravity.CENTER);
        boolean colored = r.apps.colored.contains(a.key);
        int textColor = style == 1 ? Ui.bg : Ui.fg;
        if (style == 1) c.setBackground(Ui.rounded(Ui.fg, 18));
        else if (style == 2) c.setBackground(Ui.card(18));
        if (style == 3) {
            TextView t = Ui.text(r, a.label, 15, Ui.fg, 700);
            t.setSingleLine();
            t.setEllipsize(TextUtils.TruncateAt.END);
            t.setPadding(Ui.dp(6), Ui.dp(3), Ui.dp(6), Ui.dp(3));
            t.setBackground(Ui.rounded(colored ? 0x66FFD60A : Ui.press, 4));
            c.setGravity(Gravity.CENTER_VERTICAL | Gravity.START);
            c.addView(t);
        } else {
            FrameLayout f = new FrameLayout(r);
            ImageView iv = new ImageView(r);
            iv.setImageBitmap(a.icon);
            if (style == 1 && !colored && a.glyph) iv.setColorFilter(Ui.bg, PorterDuff.Mode.SRC_IN);
            f.addView(iv, new LayoutParams(-1, -1));
            if (r.apps.locked.contains(a.key)) f.addView(Ui.text(r, "🔒", 10, textColor, 400), new LayoutParams(-2, -2, Gravity.END | Gravity.BOTTOM));
            int s = Ui.dp(r.getSharedPreferences("ajustes", 0).getBoolean("tilesPequenos", false) ? 34 : 40);
            c.addView(f, new LinearLayout.LayoutParams(s, s));
            if (names) {
                TextView t = Ui.text(r, a.label, 11, textColor, 600);
                t.setSingleLine();
                t.setEllipsize(TextUtils.TruncateAt.END);
                t.setGravity(Gravity.CENTER);
                t.setPadding(Ui.dp(2), Ui.dp(7), Ui.dp(2), 0);
                c.addView(t, new LinearLayout.LayoutParams(-1, -2));
            }
        }
        c.setOnClickListener(v -> {
            if (inLockedDrawer && !r.apps.locked.contains(a.key)) r.start(a, c);   // drawer já aberto com a digital
            else r.launch(a, c);
        });
        c.setOnLongClickListener(v -> { Ui.haptic(v); appPage(a); return true; });
        return c;
    }

    // ---------- Página do app (toque longo) ----------

    void appPage(Apps.App a) {
        LinearLayout s = r.sheet.bottom(null);
        LinearLayout head = new LinearLayout(r);
        head.setGravity(Gravity.CENTER_VERTICAL);
        ImageView iv = new ImageView(r);
        iv.setImageBitmap(a.icon);
        head.addView(iv, new LinearLayout.LayoutParams(Ui.dp(52), Ui.dp(52)));
        LinearLayout tx = new LinearLayout(r);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(Ui.dp(14), 0, 0, 0);
        TextView n = Ui.text(r, a.label + "  ✎", 22, Ui.fg, 800);
        n.setOnClickListener(v -> { r.sheet.closeTop(); r.sheet.prompt("Renomear", null, a.label, false, nm -> {
            r.apps.names.put(a.key, nm);
            a.label = nm;
            r.apps.save();
            rebuild();
        }); });
        tx.addView(n);
        String used = dur(r.apps.todayOf(a));
        tx.addView(Ui.text(r, (used.isEmpty() ? "Não usado hoje" : "Hoje: " + used) + "  ·  " + a.category, 13, Ui.dim, 600));
        head.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        s.addView(head);
        View sp0 = new View(r);
        s.addView(sp0, new LinearLayout.LayoutParams(1, Ui.dp(14)));
        boolean lk = r.apps.locked.contains(a.key), col = r.apps.colored.contains(a.key), hid = r.apps.hidden.contains(a.key);
        action(s, "Abrir", () -> r.launch(a, null));
        action(s, col ? "Deixar em preto e branco" : "Deixar colorido", () -> {
            if (col) r.apps.colored.remove(a.key); else r.apps.colored.add(a.key);
            r.apps.redraw(a);
            r.apps.save();
            rebuild();
        });
        action(s, lk ? "Destrancar" : "Trancar (abre com a digital)", () -> {
            if (lk) r.unlock("Destrancar " + a.label, () -> { r.apps.locked.remove(a.key); r.apps.save(); rebuild(); });
            else { r.apps.locked.add(a.key); r.apps.save(); rebuild(); }
        });
        action(s, "Mover para outro drawer", () -> moveMenu(a));
        action(s, hid ? "Mostrar nos drawers" : "Esconder", () -> {
            if (hid) r.apps.hidden.remove(a.key); else r.apps.hidden.add(a.key);
            r.apps.save();
            rebuild();
        });
        action(s, "Informações do app", () -> r.appDetails(a));
        action(s, "✕ Desinstalar", () -> r.uninstall(a));
    }

    private void action(LinearLayout s, String label, Runnable run) {
        TextView t = Ui.text(r, label, 17, label.startsWith("✕") ? 0xFFFF453A : Ui.fg, 600);
        t.setGravity(Gravity.CENTER_VERTICAL);
        t.setBackground(r.getDrawable(android.R.drawable.list_selector_background));
        t.setOnClickListener(v -> { r.sheet.closeTop(); run.run(); });
        s.addView(t, new LinearLayout.LayoutParams(-1, Ui.dp(50)));
    }

    private void moveMenu(Apps.App a) {
        ArrayList<String> cats = new ArrayList<>(r.apps.categoryNames());
        cats.remove(a.category);
        String[] items = new String[cats.size() + 1];
        Runnable[] acts = new Runnable[items.length];
        items[0] = "+ Novo drawer…";
        acts[0] = () -> r.sheet.prompt("Novo drawer", "Nome do drawer", null, false, n -> move(a, n));
        for (int i = 0; i < cats.size(); i++) {
            String c = cats.get(i);
            items[i + 1] = c;
            acts[i + 1] = () -> move(a, c);
        }
        r.sheet.menu("Mover " + a.label + " para", items, acts);
    }

    private void move(Apps.App a, String cat) {
        a.category = cat;
        r.apps.moved.put(a.key, cat);
        r.apps.hidden.remove(a.key);
        open.add(cat);
        saveOpen();
        r.apps.save();
        rebuild();
    }

    // ---------- Drawers ----------

    void newDrawer() {
        r.sheet.prompt("Novo drawer", "Nome do drawer", null, false, n -> {
            r.apps.extraDrawers.add(n);
            open.add(n);
            saveOpen();
            r.apps.save();
            rebuild();
        });
    }

    private void drawerMenu(String name) {
        boolean lk = r.apps.lockedGroups.contains(name);
        r.sheet.menu(name, new String[]{"Mover para cima", "Mover para baixo", lk ? "Destrancar drawer" : "Trancar drawer (abre com a digital)",
                "Renomear", "Novo drawer", "✕ Apagar drawer (apps vão para Outros)"},
            new Runnable[]{() -> shift(name, -1), () -> shift(name, 1),
                () -> {
                    if (lk) r.unlock("Destrancar " + name, () -> { r.apps.lockedGroups.remove(name); r.apps.save(); rebuild(); });
                    else { r.apps.lockedGroups.add(name); unlocked.remove(name); open.remove(name); saveOpen(); r.apps.save(); rebuild(); }
                },
                () -> r.sheet.prompt("Renomear drawer", null, name, false, n -> {
                    for (Apps.App a : r.apps.all.values()) if (a.category.equals(name)) { a.category = n; r.apps.moved.put(a.key, n); }
                    if (r.apps.lockedGroups.remove(name)) r.apps.lockedGroups.add(n);
                    if (r.apps.extraDrawers.remove(name)) r.apps.extraDrawers.add(n);
                    int i = r.apps.order.indexOf(name);
                    if (i >= 0) r.apps.order.set(i, n);
                    if (open.remove(name)) open.add(n);
                    saveOpen();
                    r.apps.save();
                    rebuild();
                }),
                this::newDrawer,
                () -> {
                    for (Apps.App a : r.apps.all.values()) if (a.category.equals(name)) { a.category = "Outros"; r.apps.moved.put(a.key, "Outros"); }
                    r.apps.extraDrawers.remove(name);
                    r.apps.order.remove(name);
                    r.apps.save();
                    rebuild();
                }});
    }

    private void shift(String name, int dir) {
        r.apps.freezeOrder();
        int i = r.apps.order.indexOf(name), j = i + dir;
        if (i < 0 || j < 0 || j >= r.apps.order.size()) return;
        java.util.Collections.swap(r.apps.order, i, j);
        r.apps.save();
        rebuild();
    }

    // ---------- Busca (toque no botão Ratio) ----------

    void search() {
        android.widget.FrameLayout f = r.sheet.full();
        LinearLayout v = new LinearLayout(r);
        v.setOrientation(LinearLayout.VERTICAL);
        v.setPadding(Ui.dp(20), r.topInset + Ui.dp(14), Ui.dp(20), 0);
        f.addView(v, new FrameLayout.LayoutParams(-1, -1));
        android.widget.EditText q = r.sheet.field("Buscar app", false);
        q.setImeOptions(android.view.inputmethod.EditorInfo.IME_ACTION_GO);
        v.addView(q, new LinearLayout.LayoutParams(-1, Ui.dp(48)));
        ScrollView s2 = new ScrollView(r);
        LinearLayout res = new LinearLayout(r);
        res.setOrientation(LinearLayout.VERTICAL);
        res.setPadding(0, Ui.dp(10), 0, Ui.dp(40));
        s2.addView(res);
        v.addView(s2, new LinearLayout.LayoutParams(-1, -1));
        Apps.App[] first = new Apps.App[1];
        Runnable fill = () -> {
            res.removeAllViews();
            first[0] = null;
            String nq = Ui.norm(q.getText().toString().trim());
            for (Apps.App a : r.apps.sorted()) {
                if (r.apps.hidden.contains(a.key) && nq.isEmpty()) continue;
                if (!nq.isEmpty() && !Ui.norm(a.label).contains(nq)) continue;
                if (first[0] == null) first[0] = a;
                LinearLayout row = new LinearLayout(r);
                row.setGravity(Gravity.CENTER_VERTICAL);
                row.setBackground(r.getDrawable(android.R.drawable.list_selector_background));
                ImageView iv = new ImageView(r);
                iv.setImageBitmap(a.icon);
                row.addView(iv, new LinearLayout.LayoutParams(Ui.dp(30), Ui.dp(30)));
                TextView t = Ui.text(r, a.label, 19, Ui.fg, 600);
                LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, -2, 1);
                tl.leftMargin = Ui.dp(14);
                row.addView(t, tl);
                row.setOnClickListener(x -> { r.sheet.closeAll(); r.launch(a, null); });
                row.setOnLongClickListener(x -> { Ui.haptic(x); appPage(a); return true; });
                res.addView(row, new LinearLayout.LayoutParams(-1, Ui.dp(54)));
            }
        };
        q.addTextChangedListener(new android.text.TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s0, int a, int b, int c) { }
            @Override public void onTextChanged(CharSequence s0, int a, int b, int c) { }
            @Override public void afterTextChanged(android.text.Editable s0) { fill.run(); }
        });
        q.setOnEditorActionListener((x, a, e) -> { if (first[0] != null) { r.sheet.closeAll(); r.launch(first[0], null); } return true; });
        fill.run();
        q.requestFocus();
        r.ui.postDelayed(() -> r.getSystemService(android.view.inputmethod.InputMethodManager.class).showSoftInput(q, 0), 150);
    }

    boolean exitSearch() { return false; }
}

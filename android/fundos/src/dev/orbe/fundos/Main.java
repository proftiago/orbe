package dev.orbe.fundos;

import android.app.Activity;
import android.app.WallpaperManager;
import android.content.ContentValues;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Outline;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;
import android.text.TextUtils;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewOutlineProvider;
import android.view.WindowInsets;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;
import android.window.OnBackInvokedDispatcher;
import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Orbe Fundos: wallpapers do Wallhaven (só SFW, verticais) organizados por categoria,
 * com wallpaper do dia, busca por palavra/cor, favoritos e aplicar/baixar.
 * Interface toda em código (sem XML), no estilo dos outros apps do Orbe.
 */
public class Main extends Activity {
    static final int BG = 0xFF0B0B0F, CARD = 0xFF17171D, LINE = 0x22FFFFFF, FG = 0xFFF4F4F6, DIM = 0xFF9A9AA6, FAINT = 0xFF63636E;

    /** Categorias: nome, busca, cor, parâmetro extra. */
    static final String[][] CATS = {
        {"Natureza", "nature", "#3FA66B", ""}, {"Montanhas", "mountains", "#5B7DB1", ""}, {"Oceano", "ocean", "#1E88C8", ""},
        {"Espaço", "space", "#6A4BD6", ""}, {"Cidades", "city", "#E0913A", ""}, {"Minimalista", "minimalism", "#8E95A3", ""},
        {"Abstrato", "abstract", "#D94F8A", ""}, {"AMOLED", "black background", "#3A3A44", ""}, {"Anime", "", "#EF5DA8", "categories=010"},
        {"Carros", "cars", "#D64545", ""}, {"Arquitetura", "architecture", "#B08D57", ""}, {"Animais", "animals", "#8BB04A", ""},
        {"Games", "video games", "#5865F2", ""}, {"Pixel art", "pixel art", "#22A6A6", ""}, {"Flores", "flowers", "#E57399", ""},
        {"Arte digital", "digital art", "#8E44AD", ""},
    };
    static final String[][] SORTS = {{"Populares", "sorting=favorites"}, {"Em alta", "sorting=toplist&topRange=1y"},
        {"Recentes", "sorting=date_added"}, {"Aleatório", "sorting=random"}};
    static final String[] COLORS = {"000000", "424153", "336600", "0066cc", "660066", "cc0000", "ff6600", "ffcc33", "999999", "ffffff", "66cccc", "ff9999"};

    final Handler ui = new Handler(Looper.getMainLooper());
    final ExecutorService pool = Executors.newFixedThreadPool(5);
    final ExecutorService big = Executors.newSingleThreadExecutor();
    final ExecutorService slow = Executors.newSingleThreadExecutor();   // capas das categorias (depois do resto)
    SharedPreferences prefs;
    float dens;
    int screenW, screenH, topInset, bottomInset;

    FrameLayout root, pages;
    View statusScrim;
    View[] tabs = new View[4];
    LinearLayout nav;
    final List<View> stack = new ArrayList<>();   // telas abertas por cima (lista, prévia)
    int tab = 0;

    int dp(float v) { return Math.round(v * dens); }

    // ===================================================================== início
    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        dens = getResources().getDisplayMetrics().density;
        DisplayMetrics m = new DisplayMetrics();
        getWindowManager().getDefaultDisplay().getRealMetrics(m);
        screenW = m.widthPixels; screenH = m.heightPixels;
        prefs = getSharedPreferences("fundos", MODE_PRIVATE);
        Net.init(this);
        pool.execute(Net::trim);
        getWindow().setDecorFitsSystemWindows(false);

        root = new FrameLayout(this);
        root.setBackgroundColor(BG);
        pages = new FrameLayout(this);
        root.addView(pages, new FrameLayout.LayoutParams(-1, -1));
        setContentView(root);
        statusScrim = new View(this);
        statusScrim.setBackground(new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, new int[]{0xF50B0B0F, 0xD90B0B0F, 0x000B0B0F}));
        root.addView(statusScrim, new FrameLayout.LayoutParams(-1, dp(40)));
        root.setOnApplyWindowInsetsListener((v, ins) -> {
            android.graphics.Insets s = ins.getInsets(WindowInsets.Type.systemBars());
            boolean first = topInset == 0 && s.top > 0;
            topInset = s.top; bottomInset = s.bottom;
            statusScrim.getLayoutParams().height = topInset + dp(26); statusScrim.requestLayout();
            if (first) build();
            return ins;
        });
        root.requestApplyInsets();
        ui.postDelayed(() -> { if (nav == null) build(); }, 400);

        getOnBackInvokedDispatcher().registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::back);
    }

    void back() {
        if (!stack.isEmpty()) { closeTop(); return; }
        if (tab != 0) { showTab(0); return; }
        finish();
    }
    @Override public boolean onKeyDown(int code, KeyEvent e) {
        if (code == KeyEvent.KEYCODE_BACK) { back(); return true; }
        return super.onKeyDown(code, e);
    }

    void build() {
        if (nav != null) return;
        tabs[0] = homePage(); tabs[1] = catsPage(); tabs[2] = searchPage(); tabs[3] = favsPage();
        for (View v : tabs) { pages.addView(v, new FrameLayout.LayoutParams(-1, -1)); v.setVisibility(View.GONE); }
        buildNav();
        showTab(0);
    }

    // ===================================================================== barra de baixo
    final ImageView[] navIc = new ImageView[4];
    final TextView[] navTx = new TextView[4];

    void buildNav() {
        nav = new LinearLayout(this);
        nav.setOrientation(LinearLayout.HORIZONTAL);
        nav.setGravity(Gravity.CENTER);
        nav.setPadding(dp(8), dp(6), dp(8), dp(6));
        nav.setBackground(round(0xF01A1A21, 28, 0x18FFFFFF));
        nav.setElevation(dp(12));
        String[][] items = {{"home", "Início"}, {"grid", "Categorias"}, {"search", "Buscar"}, {"heart", "Favoritos"}};
        for (int i = 0; i < 4; i++) {
            final int I = i;
            LinearLayout it = new LinearLayout(this);
            it.setOrientation(LinearLayout.VERTICAL); it.setGravity(Gravity.CENTER);
            it.setPadding(dp(14), dp(6), dp(14), dp(6));
            ImageView ic = new ImageView(this);
            ic.setImageDrawable(new Ic(items[i][0], DIM));
            it.addView(ic, new LinearLayout.LayoutParams(dp(24), dp(24)));
            TextView t = text(items[i][1], 10.5f, DIM, false);
            t.setPadding(0, dp(2), 0, 0);
            t.setSingleLine(true);
            it.addView(t, new LinearLayout.LayoutParams(-2, -2));
            it.setMinimumWidth(dp(70));
            navIc[i] = ic; navTx[i] = t;
            it.setOnClickListener(v -> { while (!stack.isEmpty()) closeTop(); showTab(I); });
            nav.addView(it);
        }
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
        lp.bottomMargin = bottomInset + dp(10);
        root.addView(nav, lp);
    }

    void showTab(int i) {
        tab = i;
        for (int k = 0; k < 4; k++) {
            tabs[k].setVisibility(k == i ? View.VISIBLE : View.GONE);
            int c = k == i ? FG : FAINT;
            ((Ic) navIc[k].getDrawable()).color(c);
            navTx[k].setTextColor(c);
            navTx[k].setTypeface(Typeface.create("sans-serif-medium", k == i ? Typeface.BOLD : Typeface.NORMAL));
        }
        if (i == 3) refreshFavs();
        if (i == 2 && searchGrid != null && searchGrid.count == 0 && !searchLoaded) { searchLoaded = true; runSearch(""); }
    }

    // ===================================================================== helpers de UI
    TextView text(String s, float sp, int color, boolean bold) {
        TextView t = new TextView(this);
        t.setText(s); t.setTextSize(sp); t.setTextColor(color);
        t.setTypeface(Typeface.create(bold ? "sans-serif" : "sans-serif", bold ? Typeface.BOLD : Typeface.NORMAL));
        return t;
    }
    TextView title(String s, float sp) {
        TextView t = text(s, sp, FG, true);
        t.setLetterSpacing(-0.02f);
        return t;
    }
    TextView kicker(String s, int color) {
        TextView t = text(s.toUpperCase(Locale.ROOT), 10.5f, color, true);
        t.setLetterSpacing(0.16f);
        return t;
    }
    GradientDrawable round(int color, float r, int stroke) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color); g.setCornerRadius(dp(r));
        if (stroke != 0) g.setStroke(Math.max(1, dp(0.8f)), stroke);
        return g;
    }
    void clip(View v, float r) {
        v.setOutlineProvider(new ViewOutlineProvider() {
            @Override public void getOutline(View view, Outline o) { o.setRoundRect(0, 0, view.getWidth(), view.getHeight(), dp(r)); }
        });
        v.setClipToOutline(true);
    }
    View shade(int top, int bottom) {
        View s = new View(this);
        s.setBackground(new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, new int[]{top, bottom}));
        return s;
    }
    LinearLayout.LayoutParams lin(int w, int h, int l, int t, int r, int b) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(w, h);
        p.setMargins(dp(l), dp(t), dp(r), dp(b));
        return p;
    }
    void pressable(View v) {
        v.setOnTouchListener((vv, e) -> {
            switch (e.getActionMasked()) {
                case android.view.MotionEvent.ACTION_DOWN: vv.animate().scaleX(0.97f).scaleY(0.97f).setDuration(90).start(); break;
                case android.view.MotionEvent.ACTION_UP: case android.view.MotionEvent.ACTION_CANCEL: vv.animate().scaleX(1f).scaleY(1f).setDuration(140).start(); break;
            }
            return false;
        });
    }
    View iconButton(String icon, int bg, int fg, float size, View.OnClickListener l) {
        FrameLayout f = new FrameLayout(this);
        f.setBackground(round(bg, size / 2, 0));
        ImageView ic = new ImageView(this);
        ic.setImageDrawable(new Ic(icon, fg));
        f.addView(ic, new FrameLayout.LayoutParams(dp(size * 0.48f), dp(size * 0.48f), Gravity.CENTER));
        f.setOnClickListener(l);
        pressable(f);
        return f;
    }
    void toast(String s) { ui.post(() -> Toast.makeText(this, s, Toast.LENGTH_SHORT).show()); }

    /** Carrega a imagem numa ImageView (fundo = cor principal do wallpaper enquanto carrega). */
    void load(ImageView iv, String url, int targetW) {
        iv.setTag(url);
        android.graphics.Bitmap hit = Net.mem.get(url + "@" + targetW);
        if (hit != null) { iv.setImageBitmap(hit); return; }
        iv.setImageDrawable(null);
        pool.execute(() -> {
            try {
                Bitmap bm = Net.bitmap(url, targetW);
                ui.post(() -> {
                    if (!url.equals(iv.getTag()) || bm == null) return;
                    iv.setAlpha(0f); iv.setImageBitmap(bm);
                    iv.animate().alpha(1f).setDuration(220).start();
                });
            } catch (Exception ignored) {}
        });
    }

    String today() { return new SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(new Date()); }

    // ===================================================================== aba Início
    LinearLayout homeCol;

    View homePage() {
        ScrollView sv = new ScrollView(this);
        sv.setVerticalScrollBarEnabled(false);
        homeCol = new LinearLayout(this);
        homeCol.setOrientation(LinearLayout.VERTICAL);
        homeCol.setPadding(0, topInset + dp(14), 0, bottomInset + dp(110));
        sv.addView(homeCol);

        LinearLayout head = new LinearLayout(this);
        head.setGravity(Gravity.CENTER_VERTICAL);
        head.setPadding(dp(20), 0, dp(14), 0);
        LinearLayout ht = new LinearLayout(this); ht.setOrientation(LinearLayout.VERTICAL);
        ht.addView(kicker(new SimpleDateFormat("EEEE, d 'de' MMMM", new Locale("pt", "BR")).format(new Date()), DIM));
        ht.addView(title("Fundos", 30));
        head.addView(ht, new LinearLayout.LayoutParams(0, -2, 1));
        head.addView(iconButton("search", CARD, FG, 44, v -> showTab(2)), new LinearLayout.LayoutParams(dp(44), dp(44)));
        homeCol.addView(head);

        // wallpaper do dia
        FrameLayout hero = new FrameLayout(this);
        int hw = screenW - dp(32);
        hero.setBackground(round(CARD, 28, 0));
        clip(hero, 28);
        homeCol.addView(hero, lin(-1, Math.round(hw * 1.28f), 16, 18, 16, 0));
        heroFill(hero, hw);

        // categorias
        homeCol.addView(sectionHead("Categorias", "Ver todas", v -> showTab(1)));
        HorizontalScrollView hs = new HorizontalScrollView(this);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout row = new LinearLayout(this);
        row.setPadding(dp(16), 0, dp(10), 0);
        for (String[] c : CATS) row.addView(catTile(c, 118, 156), lin(dp(118), dp(156), 0, 0, 8, 0));
        hs.addView(row);
        homeCol.addView(hs);

        homeCol.addView(sectionHead("Em alta hoje", "Ver mais", v -> openList("Em alta hoje", "sorting=toplist&topRange=3d", "#E0913A")));
        homeCol.addView(strip("sorting=toplist&topRange=3d"));
        homeCol.addView(sectionHead("Destaques da semana", "Ver mais", v -> openList("Destaques da semana", "sorting=toplist&topRange=1w", "#D94F8A")));
        homeCol.addView(strip("sorting=toplist&topRange=1w"));
        homeCol.addView(sectionHead("Busque por cor", null, null));
        homeCol.addView(colorRow());
        homeCol.addView(sectionHead("Descobrir", null, null));
        String seed = "sorting=random&seed=" + today().replace("-", "");
        String[] mix = {"nature", "space", "landscape", "night city", "minimalism", "ocean", "mountains", "abstract", "forest", "architecture"};
        String[] qs = new String[mix.length];
        for (int i = 0; i < mix.length; i++) qs[i] = "q=" + Net.enc(mix[i]) + "&" + seed;
        Grid g = new Grid(qs);
        homeCol.addView(g.view);
        sv.setOnScrollChangeListener((v, x, y, ox, oy) -> {
            if (y + sv.getHeight() > homeCol.getHeight() - dp(900)) g.more();
        });
        g.more();
        return sv;
    }

    View sectionHead(String t, String action, View.OnClickListener l) {
        LinearLayout h = new LinearLayout(this);
        h.setGravity(Gravity.BOTTOM);
        h.setPadding(dp(20), dp(26), dp(20), dp(12));
        h.addView(title(t, 19), new LinearLayout.LayoutParams(0, -2, 1));
        if (action != null) {
            TextView a = text(action, 13, DIM, false);
            a.setOnClickListener(l);
            h.addView(a);
        }
        return h;
    }

    void heroFill(FrameLayout hero, int hw) {
        String cached = prefs.getString("day_" + today(), null);
        if (cached != null) {
            try { heroShow(hero, hw, Net.W.of(new JSONObject(cached))); return; } catch (Exception ignored) {}
        }
        pool.execute(() -> {
            Net.W pick = null;
            // tema do dia (gira por data) e, dentro dele, um dos mais curtidos: fica sempre "cara de wallpaper"
            String[] themes = {"landscape", "space", "nature", "minimalism", "night city", "mountains", "ocean", "aurora", "forest", "sunset", "abstract", "lake"};
            int d = (int) (System.currentTimeMillis() / 86400000L);
            String theme = themes[d % themes.length];
            for (String r : new String[]{"sorting=toplist&topRange=1M", "sorting=toplist&topRange=1y", "sorting=favorites"}) {
                try {
                    List<Net.W> l = Net.search("q=" + Net.enc(theme) + "&" + r);
                    if (l.isEmpty()) continue;
                    int st = (d / themes.length) % Math.min(5, l.size());
                    for (int i = 0; i < Math.min(8, l.size()) && pick == null; i++) {
                        Net.W c = l.get((st + i) % l.size());
                        if (!Net.hasPeople(c.id)) pick = c;
                    }
                    if (pick != null) break;
                } catch (Exception ignored) {}
            }
            final Net.W w = pick;
            if (w == null) { ui.post(() -> heroError(hero)); return; }
            prefs.edit().putString("day_" + today(), w.json().toString()).apply();
            ui.post(() -> heroShow(hero, hw, w));
        });
    }

    void heroError(FrameLayout hero) {
        TextView t = text("Sem conexão. Toque para tentar de novo.", 14, DIM, false);
        t.setGravity(Gravity.CENTER);
        hero.addView(t, new FrameLayout.LayoutParams(-1, -1));
        hero.setOnClickListener(v -> { hero.removeAllViews(); heroFill(hero, screenW - dp(32)); });
    }

    void heroShow(FrameLayout hero, int hw, Net.W w) {
        hero.removeAllViews();
        hero.setBackground(round(w.color(), 28, 0));
        ImageView iv = new ImageView(this);
        iv.setScaleType(ImageView.ScaleType.CENTER_CROP);
        hero.addView(iv, new FrameLayout.LayoutParams(-1, -1));
        load(iv, w.thumb, 300);   // prévia rápida
        pool.execute(() -> {       // depois a imagem de verdade, na largura do cartão
            try {
                Bitmap bm = Net.bitmap(w.full, hw);
                ui.post(() -> { if (bm != null) iv.setImageBitmap(bm); });
            } catch (Exception ignored) {}
        });
        hero.addView(shade(0x00000000, 0xCC000000), new FrameLayout.LayoutParams(-1, Math.round(hw * 1.28f * 0.55f), Gravity.BOTTOM));

        LinearLayout info = new LinearLayout(this);
        info.setOrientation(LinearLayout.VERTICAL);
        info.setPadding(dp(20), 0, dp(20), dp(20));
        LinearLayout chip = new LinearLayout(this);
        chip.setGravity(Gravity.CENTER_VERTICAL);
        chip.setPadding(dp(10), dp(5), dp(12), dp(5));
        chip.setBackground(round(0x33FFFFFF, 20, 0x33FFFFFF));
        ImageView sp = new ImageView(this); sp.setImageDrawable(new Ic("sparkle", FG));
        chip.addView(sp, new LinearLayout.LayoutParams(dp(14), dp(14)));
        TextView ct = kicker("Wallpaper do dia", FG); ct.setPadding(dp(6), 0, 0, 0);
        chip.addView(ct);
        LinearLayout chipRow = new LinearLayout(this); chipRow.addView(chip);
        info.addView(chipRow);
        TextView t = title(heroTitle(), 24);
        t.setPadding(0, dp(10), 0, dp(2));
        info.addView(t);
        LinearLayout meta = new LinearLayout(this);
        meta.setGravity(Gravity.CENTER_VERTICAL);
        meta.addView(text(w.res + "  ·  ♥ " + w.favs, 13, 0xCCFFFFFF, false));
        for (int i = 0; i < Math.min(5, w.colors.length); i++) {
            View d = new View(this); d.setBackground(round(w.colors[i], 6, 0x55FFFFFF));
            meta.addView(d, lin(dp(12), dp(12), i == 0 ? 10 : 4, 0, 0, 0));
        }
        info.addView(meta);
        LinearLayout acts = new LinearLayout(this);
        acts.setPadding(0, dp(14), 0, 0);
        acts.setGravity(Gravity.CENTER_VERTICAL);
        TextView apply = pill("Aplicar", FG, 0xFF111111);
        apply.setOnClickListener(v -> applySheet(w));
        acts.addView(apply, new LinearLayout.LayoutParams(-2, dp(46)));
        TextView see = pill("Ver", 0x33FFFFFF, FG);
        see.setOnClickListener(v -> openDetail(w));
        acts.addView(see, lin(-2, dp(46), 8, 0, 0, 0));
        info.addView(acts);
        hero.addView(info, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));
        hero.setOnClickListener(v -> openDetail(w));
    }

    String heroTitle() {
        String[] t = {"Paisagem", "Espaço", "Natureza", "Minimalista", "Cidade à noite", "Montanhas", "Oceano", "Aurora", "Floresta", "Pôr do sol", "Abstrato", "Lago"};
        return t[(int) (System.currentTimeMillis() / 86400000L) % t.length];
    }

    TextView pill(String s, int bg, int fg) {
        TextView t = text(s, 15, fg, true);
        t.setGravity(Gravity.CENTER);
        t.setPadding(dp(24), 0, dp(24), 0);
        t.setBackground(round(bg, 23, 0));
        pressable(t);
        return t;
    }

    View catTile(String[] c, int w, int h) {
        FrameLayout f = new FrameLayout(this);
        int col = Color.parseColor(c[2]);
        f.setBackground(round(col, 20, 0));
        clip(f, 20);
        ImageView iv = new ImageView(this);
        iv.setScaleType(ImageView.ScaleType.CENTER_CROP);
        f.addView(iv, new FrameLayout.LayoutParams(-1, -1));
        f.addView(shade(0x00000000, (col & 0x00FFFFFF) | 0xE6000000), new FrameLayout.LayoutParams(-1, dp(h * 0.62f), Gravity.BOTTOM));
        TextView t = title(c[0], 16);
        t.setPadding(dp(12), 0, dp(10), dp(12));
        f.addView(t, new FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM));
        String query = catQuery(c);
        // capa: o mais popular do mês na categoria, guardado por dia
        String key = "cover_" + c[0] + "_" + today();
        String cached = prefs.getString(key, null);
        if (cached != null) load(iv, cached, dp(w));
        else slow.execute(() -> {
            try {
                List<Net.W> l = Net.search(query + "&sorting=favorites");
                if (l.isEmpty()) return;
                String u = null;
                boolean anime = c[3].contains("010");
                int start = Math.abs(today().hashCode()) % Math.min(5, l.size());
                for (int i = 0; i < Math.min(8, l.size()) && u == null; i++) {
                    Net.W cand = l.get((start + i) % l.size());
                    if (anime || !Net.hasPeople(cand.id)) u = cand.thumb;
                }
                if (u == null) u = l.get(start).thumb;
                final String fu = u;
                prefs.edit().putString(key, fu).apply();
                ui.post(() -> load(iv, fu, dp(w)));
            } catch (Exception ignored) {}
        });
        f.setOnClickListener(v -> openList(c[0], query, c[2]));
        pressable(f);
        return f;
    }

    String catQuery(String[] c) {
        String q = c[1].isEmpty() ? "" : "q=" + Net.enc(c[1]);
        if (!c[3].isEmpty()) q = q.isEmpty() ? c[3] : q + "&" + c[3];
        return q;
    }

    /** Fileira horizontal de cartões. */
    View strip(String query) {
        HorizontalScrollView hs = new HorizontalScrollView(this);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout row = new LinearLayout(this);
        row.setPadding(dp(16), 0, dp(10), 0);
        hs.addView(row);
        for (int i = 0; i < 4; i++) { View ph = new View(this); ph.setBackground(round(CARD, 18, 0)); row.addView(ph, lin(dp(128), dp(220), 0, 0, 8, 0)); }
        pool.execute(() -> {
            try {
                List<Net.W> l = Net.search(query);
                ui.post(() -> {
                    row.removeAllViews();
                    for (Net.W w : l.subList(0, Math.min(12, l.size()))) row.addView(card(w, 128, 220, 18), lin(dp(128), dp(220), 0, 0, 8, 0));
                });
            } catch (Exception e) {
                ui.post(() -> {
                    row.removeAllViews();
                    TextView t = text("Não carregou. Toque para tentar de novo.", 13, DIM, false);
                    t.setPadding(dp(4), dp(20), dp(4), dp(20));
                    t.setOnClickListener(v -> { ViewGroup par = (ViewGroup) hs.getParent(); int i = par.indexOfChild(hs); par.removeView(hs); par.addView(strip(query), i); });
                    row.addView(t);
                });
            }
        });
        return hs;
    }

    View card(Net.W w, int wd, int ht, float r) {
        ImageView iv = new ImageView(this);
        iv.setScaleType(ImageView.ScaleType.CENTER_CROP);
        iv.setBackground(round(w.color(), r, 0));
        clip(iv, r);
        load(iv, w.thumb, dp(wd));
        iv.setOnClickListener(v -> openDetail(w));
        pressable(iv);
        return iv;
    }

    View colorRow() {
        HorizontalScrollView hs = new HorizontalScrollView(this);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout row = new LinearLayout(this);
        row.setPadding(dp(16), 0, dp(10), 0);
        for (String c : COLORS) {
            View d = new View(this);
            d.setBackground(round(0xFF000000 | Integer.parseInt(c, 16), 22, 0x33FFFFFF));
            d.setOnClickListener(v -> openList("Cor #" + c.toUpperCase(Locale.ROOT), "colors=" + c, "#" + c));
            pressable(d);
            row.addView(d, lin(dp(44), dp(44), 0, 0, 10, 0));
        }
        hs.addView(row);
        return hs;
    }

    // ===================================================================== grade em 2 colunas (alturas variadas)
    final class Grid {
        final LinearLayout view, a, b;
        final String query;
        int page = 1, count = 0, ha = 0, hb = 0;
        boolean loading = false, end = false;
        final int colW;
        final TextView status;

        String[] mixed;
        Grid(String[] qs) { this(qs[0], 0); mixed = qs; }
        Grid(String query, int sidePad) {
            this.query = query;
            view = new LinearLayout(Main.this);
            view.setOrientation(LinearLayout.VERTICAL);
            LinearLayout cols = new LinearLayout(Main.this);
            cols.setPadding(dp(16), 0, dp(16), 0);
            a = new LinearLayout(Main.this); a.setOrientation(LinearLayout.VERTICAL);
            b = new LinearLayout(Main.this); b.setOrientation(LinearLayout.VERTICAL);
            cols.addView(a, new LinearLayout.LayoutParams(0, -2, 1));
            View gap = new View(Main.this); cols.addView(gap, new LinearLayout.LayoutParams(dp(10), 1));
            cols.addView(b, new LinearLayout.LayoutParams(0, -2, 1));
            view.addView(cols);
            status = text("", 13, DIM, false);
            status.setGravity(Gravity.CENTER);
            status.setPadding(0, dp(18), 0, dp(18));
            view.addView(status, new LinearLayout.LayoutParams(-1, -2));
            colW = (screenW - dp(42)) / 2;
        }

        void more() {
            if (loading || end) return;
            loading = true;
            status.setText(count == 0 ? "Carregando…" : "");
            final int p = page;
            // grade misturada: cada página vem de um tema, em rodízio
            final String q = mixed == null ? query + "&page=" + p : mixed[(p - 1) % mixed.length] + "&page=" + ((p - 1) / mixed.length + 1);
            pool.execute(() -> {
                try {
                    List<Net.W> l = Net.search(q);
                    ui.post(() -> {
                        loading = false; page++;
                        if (l.isEmpty()) { end = true; status.setText(count == 0 ? "Nada encontrado" : "Isso é tudo"); return; }
                        status.setText("");
                        for (Net.W w : l) add(w);
                    });
                } catch (Exception e) {
                    ui.post(() -> { loading = false; status.setText("Sem conexão. Toque para tentar de novo."); status.setOnClickListener(v -> more()); });
                }
            });
        }

        void add(Net.W w) {
            float r = Math.max(1.35f, Math.min(2.2f, w.ratio()));
            int h = Math.round(colW * r);
            View c = card(w, colW / Math.max(1, (int) dens), h, 18);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, h);
            lp.bottomMargin = dp(10);
            if (ha <= hb) { a.addView(c, lp); ha += h; } else { b.addView(c, lp); hb += h; }
            count++;
        }

        void clear() { a.removeAllViews(); b.removeAllViews(); ha = hb = 0; count = 0; page = 1; end = false; }
    }

    // ===================================================================== aba Categorias
    View catsPage() {
        ScrollView sv = new ScrollView(this);
        sv.setVerticalScrollBarEnabled(false);
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(dp(16), topInset + dp(14), dp(16), bottomInset + dp(110));
        TextView k = kicker("Explore por tema", DIM); k.setPadding(dp(4), 0, 0, 0);
        col.addView(k);
        TextView t = title("Categorias", 30); t.setPadding(dp(4), 0, 0, dp(16));
        col.addView(t);
        int w = (screenW - dp(32) - dp(10)) / 2;
        LinearLayout row = null;
        for (int i = 0; i < CATS.length; i++) {
            if (i % 2 == 0) { row = new LinearLayout(this); col.addView(row, lin(-1, -2, 0, 0, 0, 10)); }
            row.addView(catTile(CATS[i], Math.round(w / dens), 200), new LinearLayout.LayoutParams(0, dp(200), 1));
            if (i % 2 == 0) row.addView(new View(this), new LinearLayout.LayoutParams(dp(10), 1));
        }
        sv.addView(col);
        return sv;
    }

    // ===================================================================== lista (categoria, cor, seção)
    void openList(String name, String query, String color) {
        FrameLayout screen = new FrameLayout(this);
        screen.setBackgroundColor(BG);
        ScrollView sv = new ScrollView(this);
        sv.setVerticalScrollBarEnabled(false);
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(0, topInset + dp(64), 0, bottomInset + dp(110));
        sv.addView(col);
        screen.addView(sv, new FrameLayout.LayoutParams(-1, -1));

        int accent = Color.parseColor(color.length() == 7 ? color : "#888888");
        TextView k = kicker("Wallpapers", accent == 0xFF000000 || accent == 0xFFFFFFFF ? DIM : brighten(accent));
        k.setPadding(dp(20), 0, 0, 0);
        col.addView(k);
        TextView t = title(name, 30); t.setPadding(dp(20), 0, dp(20), dp(12));
        col.addView(t);

        final Grid[] grid = {new Grid(query + "&" + SORTS[0][1], 0)};
        LinearLayout chips = new LinearLayout(this);
        chips.setPadding(dp(16), 0, dp(16), dp(14));
        final List<TextView> cs = new ArrayList<>();
        boolean section = query.contains("sorting=");
        if (!section) {
            for (int i = 0; i < SORTS.length; i++) {
                final int I = i;
                TextView c = text(SORTS[i][0], 13, i == 0 ? 0xFF111111 : FG, true);
                c.setPadding(dp(14), dp(8), dp(14), dp(8));
                c.setBackground(round(i == 0 ? FG : CARD, 18, i == 0 ? 0 : LINE));
                c.setOnClickListener(v -> {
                    for (int j = 0; j < cs.size(); j++) {
                        cs.get(j).setTextColor(j == I ? 0xFF111111 : FG);
                        cs.get(j).setBackground(round(j == I ? FG : CARD, 18, j == I ? 0 : LINE));
                    }
                    int pos = col.indexOfChild(grid[0].view);
                    col.removeView(grid[0].view);
                    grid[0] = new Grid(query + "&" + SORTS[I][1], 0);
                    col.addView(grid[0].view, pos);
                    grid[0].more();
                });
                cs.add(c);
                chips.addView(c, lin(-2, -2, 0, 0, 8, 0));
            }
            HorizontalScrollView hs = new HorizontalScrollView(this);
            hs.setHorizontalScrollBarEnabled(false);
            hs.addView(chips);
            col.addView(hs);
        } else grid[0] = new Grid(query, 0);
        col.addView(grid[0].view);
        grid[0].more();
        sv.setOnScrollChangeListener((v, x, y, ox, oy) -> {
            if (y + sv.getHeight() > col.getHeight() - dp(900)) grid[0].more();
        });

        View top = topBar(screen, null);
        pushScreen(screen);
    }

    int brighten(int c) {
        float[] hsv = new float[3]; Color.colorToHSV(c, hsv);
        hsv[2] = Math.max(hsv[2], 0.85f); hsv[1] = Math.min(hsv[1], 0.7f);
        return Color.HSVToColor(hsv);
    }

    View topBar(FrameLayout screen, String extraIcon) {
        View b = iconButton("back", 0xCC1A1A21, FG, 44, v -> closeTop());
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(dp(44), dp(44), Gravity.TOP | Gravity.START);
        lp.topMargin = topInset + dp(10); lp.leftMargin = dp(14);
        screen.addView(b, lp);
        return b;
    }

    void pushScreen(View v) { pushScreen(v, false); }
    void pushScreen(View v, boolean overScrim) {
        stack.add(v);
        root.addView(v, overScrim ? root.indexOfChild(nav) : root.indexOfChild(statusScrim), new FrameLayout.LayoutParams(-1, -1));
        v.setTranslationX(screenW * 0.25f); v.setAlpha(0f);
        v.animate().translationX(0).alpha(1f).setDuration(220).setInterpolator(new android.view.animation.DecelerateInterpolator(2f)).start();
    }

    void closeTop() {
        if (stack.isEmpty()) return;
        View v = stack.remove(stack.size() - 1);
        v.animate().translationX(screenW * 0.25f).alpha(0f).setDuration(180).withEndAction(() -> root.removeView(v)).start();
        if (nav != null) nav.setVisibility(View.VISIBLE);
    }

    // ===================================================================== aba Buscar
    Grid searchGrid;
    LinearLayout searchCol;
    EditText searchBox;
    boolean searchLoaded = false;

    View searchPage() {
        ScrollView sv = new ScrollView(this);
        sv.setVerticalScrollBarEnabled(false);
        searchCol = new LinearLayout(this);
        searchCol.setOrientation(LinearLayout.VERTICAL);
        searchCol.setPadding(0, topInset + dp(14), 0, bottomInset + dp(110));
        sv.addView(searchCol);
        TextView k = kicker("Encontre o seu", DIM); k.setPadding(dp(20), 0, 0, 0);
        searchCol.addView(k);
        TextView t = title("Buscar", 30); t.setPadding(dp(20), 0, 0, dp(14));
        searchCol.addView(t);

        LinearLayout box = new LinearLayout(this);
        box.setGravity(Gravity.CENTER_VERTICAL);
        box.setPadding(dp(16), 0, dp(8), 0);
        box.setBackground(round(CARD, 26, LINE));
        ImageView si = new ImageView(this); si.setImageDrawable(new Ic("search", DIM));
        box.addView(si, new LinearLayout.LayoutParams(dp(20), dp(20)));
        searchBox = new EditText(this);
        searchBox.setHint("lago, neon, gatos, aurora…");
        searchBox.setHintTextColor(FAINT); searchBox.setTextColor(FG); searchBox.setTextSize(16);
        searchBox.setBackground(null); searchBox.setSingleLine(true);
        searchBox.setImeOptions(EditorInfo.IME_ACTION_SEARCH);
        searchBox.setPadding(dp(10), 0, dp(4), 0);
        searchBox.setOnEditorActionListener((v, a, e) -> { runSearch(searchBox.getText().toString()); hideKb(); return true; });
        box.addView(searchBox, new LinearLayout.LayoutParams(0, dp(52), 1));
        searchCol.addView(box, lin(-1, dp(52), 16, 0, 16, 12));

        String[] sug = {"aurora", "neon", "praia", "chuva", "pôr do sol", "lua", "floresta", "gatos", "cyberpunk", "lago", "neve", "Rio de Janeiro"};
        String[] sugEn = {"aurora", "neon", "beach", "rain", "sunset", "moon", "forest", "cats", "cyberpunk", "lake", "snow", "rio de janeiro"};
        HorizontalScrollView hs = new HorizontalScrollView(this);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout chips = new LinearLayout(this);
        chips.setPadding(dp(16), 0, dp(16), dp(12));
        for (int i = 0; i < sug.length; i++) {
            final String q = sugEn[i], label = sug[i];
            TextView c = text(label, 13, FG, false);
            c.setPadding(dp(14), dp(8), dp(14), dp(8));
            c.setBackground(round(CARD, 18, LINE));
            c.setOnClickListener(v -> { searchBox.setText(label); runSearch(q); hideKb(); });
            chips.addView(c, lin(-2, -2, 0, 0, 8, 0));
        }
        hs.addView(chips);
        searchCol.addView(hs);
        searchCol.addView(colorRow());
        View sp = new View(this); searchCol.addView(sp, new LinearLayout.LayoutParams(1, dp(14)));
        searchGrid = new Grid("sorting=toplist&topRange=1M", 0);
        searchCol.addView(searchGrid.view);
        sv.setOnScrollChangeListener((v, x, y, ox, oy) -> {
            if (y + sv.getHeight() > searchCol.getHeight() - dp(900)) searchGrid.more();
        });
        return sv;
    }

    /** Termos comuns em português viram a palavra em inglês que o Wallhaven entende. */
    static String translate(String q) {
        String[][] d = {{"praia", "beach"}, {"chuva", "rain"}, {"pôr do sol", "sunset"}, {"por do sol", "sunset"}, {"lua", "moon"},
            {"floresta", "forest"}, {"gato", "cat"}, {"gatos", "cats"}, {"cachorro", "dog"}, {"lago", "lake"}, {"neve", "snow"}, {"mar", "sea"},
            {"céu", "sky"}, {"ceu", "sky"}, {"estrelas", "stars"}, {"montanha", "mountain"}, {"carro", "car"}, {"flor", "flower"},
            {"cidade", "city"}, {"noite", "night"}, {"escuro", "dark"}, {"preto", "black"}, {"azul", "blue"}, {"vermelho", "red"},
            {"verde", "green"}, {"roxo", "purple"}, {"rosa", "pink"}, {"amarelo", "yellow"}, {"deserto", "desert"}, {"inverno", "winter"},
            {"outono", "autumn"}, {"espaço", "space"}, {"planeta", "planet"}, {"natureza", "nature"}, {"cachoeira", "waterfall"}};
        String s = q.trim().toLowerCase(new Locale("pt", "BR"));
        for (String[] p : d) if (s.equals(p[0])) return p[1];
        return q.trim();
    }

    void runSearch(String q) {
        int pos = searchCol.indexOfChild(searchGrid.view);
        searchCol.removeView(searchGrid.view);
        String qq = translate(q);
        searchGrid = new Grid(qq.isEmpty() ? "sorting=toplist&topRange=1M" : "q=" + Net.enc(qq) + "&sorting=relevance", 0);
        searchCol.addView(searchGrid.view, pos);
        searchGrid.more();
    }

    void hideKb() {
        InputMethodManager im = (InputMethodManager) getSystemService(INPUT_METHOD_SERVICE);
        im.hideSoftInputFromWindow(searchBox.getWindowToken(), 0);
        searchBox.clearFocus();
    }

    // ===================================================================== aba Favoritos
    LinearLayout favCol;
    Grid favGrid;

    View favsPage() {
        ScrollView sv = new ScrollView(this);
        sv.setVerticalScrollBarEnabled(false);
        favCol = new LinearLayout(this);
        favCol.setOrientation(LinearLayout.VERTICAL);
        favCol.setPadding(0, topInset + dp(14), 0, bottomInset + dp(110));
        sv.addView(favCol);
        return sv;
    }

    JSONArray favs() { try { return new JSONArray(prefs.getString("favs", "[]")); } catch (Exception e) { return new JSONArray(); } }
    boolean isFav(String id) { JSONArray a = favs(); for (int i = 0; i < a.length(); i++) if (id.equals(a.optJSONObject(i).optString("id"))) return true; return false; }
    void toggleFav(Net.W w) {
        JSONArray a = favs(), n = new JSONArray();
        boolean had = false;
        for (int i = 0; i < a.length(); i++) { JSONObject o = a.optJSONObject(i); if (w.id.equals(o.optString("id"))) had = true; else n.put(o); }
        if (!had) { JSONArray m = new JSONArray(); m.put(w.json()); for (int i = 0; i < n.length(); i++) m.put(n.opt(i)); n = m; }
        prefs.edit().putString("favs", n.toString()).apply();
        toast(had ? "Removido dos favoritos" : "Salvo nos favoritos");
    }

    void refreshFavs() {
        favCol.removeAllViews();
        TextView k = kicker("Sua coleção", DIM); k.setPadding(dp(20), 0, 0, 0);
        favCol.addView(k);
        TextView t = title("Favoritos", 30); t.setPadding(dp(20), 0, 0, dp(16));
        favCol.addView(t);
        JSONArray a = favs();
        if (a.length() == 0) {
            LinearLayout e = new LinearLayout(this);
            e.setOrientation(LinearLayout.VERTICAL); e.setGravity(Gravity.CENTER_HORIZONTAL);
            e.setPadding(dp(30), dp(80), dp(30), 0);
            ImageView ic = new ImageView(this); ic.setImageDrawable(new Ic("heart", FAINT));
            e.addView(ic, new LinearLayout.LayoutParams(dp(48), dp(48)));
            TextView m = text("Nenhum favorito ainda", 17, FG, true); m.setPadding(0, dp(14), 0, dp(4)); m.setGravity(Gravity.CENTER);
            e.addView(m);
            TextView m2 = text("Toque no coração de um wallpaper para guardar aqui.", 14, DIM, false); m2.setGravity(Gravity.CENTER);
            e.addView(m2);
            favCol.addView(e);
            return;
        }
        favGrid = new Grid("", 0);
        favGrid.end = true;
        for (int i = 0; i < a.length(); i++) favGrid.add(Net.W.of(a.optJSONObject(i)));
        favCol.addView(favGrid.view);
    }

    // ===================================================================== prévia em tela cheia
    void openDetail(Net.W w) {
        FrameLayout screen = new FrameLayout(this);
        screen.setBackgroundColor(w.color());
        ImageView iv = new ImageView(this);
        iv.setScaleType(ImageView.ScaleType.CENTER_CROP);
        screen.addView(iv, new FrameLayout.LayoutParams(-1, -1));
        load(iv, w.thumb, 300);
        ProgressLine prog = new ProgressLine();
        big.execute(() -> {
            try {
                Bitmap bm = Net.bitmap(w.full, screenW);
                ui.post(() -> { if (bm != null) { iv.setImageBitmap(bm); } prog.done(); });
            } catch (Exception e) { ui.post(prog::done); }
        });
        screen.addView(shade(0x66000000, 0x00000000), new FrameLayout.LayoutParams(-1, topInset + dp(90), Gravity.TOP));
        screen.addView(shade(0x00000000, 0xE6000000), new FrameLayout.LayoutParams(-1, dp(300) + bottomInset, Gravity.BOTTOM));
        FrameLayout.LayoutParams plp = new FrameLayout.LayoutParams(dp(120), dp(3), Gravity.TOP | Gravity.CENTER_HORIZONTAL);
        plp.topMargin = topInset + dp(30);
        screen.addView(prog.view, plp);

        LinearLayout panel = new LinearLayout(this);
        panel.setOrientation(LinearLayout.VERTICAL);
        panel.setPadding(dp(22), 0, dp(22), bottomInset + dp(22));
        TextView cat = kicker(catName(w.category), 0xCCFFFFFF);
        panel.addView(cat);
        TextView res = title(w.res, 24); res.setPadding(0, dp(4), 0, dp(4));
        panel.addView(res);
        LinearLayout meta = new LinearLayout(this);
        meta.setGravity(Gravity.CENTER_VERTICAL);
        meta.addView(text("♥ " + w.favs + "   ·   " + w.views + " visualizações", 13, 0xB3FFFFFF, false));
        panel.addView(meta);
        LinearLayout dots = new LinearLayout(this);
        dots.setPadding(0, dp(12), 0, 0);
        for (int c : w.colors) {
            final String hex = String.format("%06x", c & 0xFFFFFF);
            View d = new View(this); d.setBackground(round(c, 13, 0x66FFFFFF));
            d.setOnClickListener(v -> openList("Cor #" + hex.toUpperCase(Locale.ROOT), "colors=" + hex, "#" + hex));
            dots.addView(d, lin(dp(26), dp(26), 0, 0, 8, 0));
        }
        panel.addView(dots);
        LinearLayout acts = new LinearLayout(this);
        acts.setGravity(Gravity.CENTER_VERTICAL);
        acts.setPadding(0, dp(18), 0, 0);
        TextView apply = pill("Aplicar", FG, 0xFF111111);
        apply.setOnClickListener(v -> applySheet(w));
        acts.addView(apply, new LinearLayout.LayoutParams(0, dp(52), 1));
        View dl = iconButton("download", 0x33FFFFFF, FG, 52, v -> download(w));
        acts.addView(dl, lin(dp(52), dp(52), 10, 0, 0, 0));
        final boolean[] fav = {isFav(w.id)};
        FrameLayout hb = (FrameLayout) iconButton("heart", fav[0] ? 0xFFE5484D : 0x33FFFFFF, FG, 52, null);
        hb.setOnClickListener(v -> { toggleFav(w); fav[0] = !fav[0]; hb.setBackground(round(fav[0] ? 0xFFE5484D : 0x33FFFFFF, 26, 0)); if (tab == 3) refreshFavs(); });
        acts.addView(hb, lin(dp(52), dp(52), 10, 0, 0, 0));
        panel.addView(acts);
        screen.addView(panel, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));
        topBar(screen, null);
        // tocar na imagem esconde/mostra os controles (ver o wallpaper limpo)
        iv.setOnClickListener(v -> {
            float a = panel.getAlpha() > 0.5f ? 0f : 1f;
            panel.animate().alpha(a).setDuration(180).start();
        });
        pushScreen(screen, true);
        nav.setVisibility(View.GONE);
    }

    String catName(String c) {
        if ("anime".equals(c)) return "Anime";
        if ("people".equals(c)) return "Pessoas";
        return "Wallpaper";
    }

    /** Linha fina de carregamento (indeterminada). */
    final class ProgressLine {
        final FrameLayout view = new FrameLayout(Main.this);
        final View bar = new View(Main.this);
        ProgressLine() {
            view.setBackground(round(0x33FFFFFF, 2, 0));
            bar.setBackground(round(FG, 2, 0));
            view.addView(bar, new FrameLayout.LayoutParams(dp(36), -1));
            clip(view, 2);
            anim();
        }
        void anim() {
            bar.setTranslationX(-dp(36));
            bar.animate().translationX(dp(120)).setDuration(900).withEndAction(() -> { if (view.getAlpha() > 0) anim(); }).start();
        }
        void done() { view.animate().alpha(0f).setDuration(200).start(); }
    }

    // ===================================================================== aplicar e baixar
    void applySheet(Net.W w) {
        FrameLayout dim = new FrameLayout(this);
        dim.setBackgroundColor(0x99000000);
        LinearLayout sheet = new LinearLayout(this);
        sheet.setOrientation(LinearLayout.VERTICAL);
        sheet.setPadding(dp(20), dp(12), dp(20), bottomInset + dp(20));
        GradientDrawable g = new GradientDrawable();
        g.setColor(0xFF16161C);
        float r = dp(28); g.setCornerRadii(new float[]{r, r, r, r, 0, 0, 0, 0});
        sheet.setBackground(g);
        View grab = new View(this); grab.setBackground(round(0x44FFFFFF, 3, 0));
        LinearLayout.LayoutParams glp = new LinearLayout.LayoutParams(dp(40), dp(5)); glp.gravity = Gravity.CENTER_HORIZONTAL; glp.bottomMargin = dp(16);
        sheet.addView(grab, glp);
        sheet.addView(title("Aplicar wallpaper", 20));
        TextView sub = text("Onde você quer usar este wallpaper?", 14, DIM, false); sub.setPadding(0, dp(4), 0, dp(14));
        sheet.addView(sub);
        Object[][] opts = {{"phone", "Tela inicial", WallpaperManager.FLAG_SYSTEM}, {"lock", "Tela de bloqueio", WallpaperManager.FLAG_LOCK},
            {"sparkle", "As duas", WallpaperManager.FLAG_SYSTEM | WallpaperManager.FLAG_LOCK}};
        for (Object[] o : opts) {
            LinearLayout it = new LinearLayout(this);
            it.setGravity(Gravity.CENTER_VERTICAL);
            it.setPadding(dp(16), 0, dp(16), 0);
            it.setBackground(round(0xFF1F1F27, 18, 0));
            FrameLayout icb = new FrameLayout(this); icb.setBackground(round(0xFF2A2A34, 14, 0));
            ImageView ic = new ImageView(this); ic.setImageDrawable(new Ic((String) o[0], FG));
            icb.addView(ic, new FrameLayout.LayoutParams(dp(20), dp(20), Gravity.CENTER));
            it.addView(icb, new LinearLayout.LayoutParams(dp(40), dp(40)));
            TextView tx = text((String) o[1], 16, FG, true); tx.setPadding(dp(14), 0, 0, 0);
            it.addView(tx);
            final int flags = (Integer) o[2];
            it.setOnClickListener(v -> { root.removeView(dim); apply(w, flags); });
            pressable(it);
            sheet.addView(it, lin(-1, dp(64), 0, 0, 0, 8));
        }
        dim.addView(sheet, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));
        dim.setOnClickListener(v -> root.removeView(dim));
        sheet.setOnClickListener(v -> {});
        root.addView(dim, new FrameLayout.LayoutParams(-1, -1));
        sheet.setTranslationY(dp(320));
        sheet.animate().translationY(0).setDuration(260).setInterpolator(new android.view.animation.DecelerateInterpolator(2.2f)).start();
    }

    void apply(Net.W w, int flags) {
        toast("Aplicando…");
        big.execute(() -> {
            try {
                Bitmap src = Net.bitmap(w.full, screenW);
                // corta o centro na proporção exata da tela
                float sr = (float) screenH / screenW, ir = (float) src.getHeight() / src.getWidth();
                Rect crop;
                if (ir > sr) { int h = Math.round(src.getWidth() * sr); int y = (src.getHeight() - h) / 2; crop = new Rect(0, y, src.getWidth(), y + h); }
                else { int ww = Math.round(src.getHeight() / sr); int x = (src.getWidth() - ww) / 2; crop = new Rect(x, 0, x + ww, src.getHeight()); }
                Bitmap out = Bitmap.createBitmap(src, crop.left, crop.top, crop.width(), crop.height());
                WallpaperManager.getInstance(this).setBitmap(out, null, true, flags);
                toast("Wallpaper aplicado ✓");
            } catch (Exception e) {
                toast("Não consegui aplicar: " + e.getMessage());
            }
        });
    }

    void download(Net.W w) {
        toast("Baixando…");
        big.execute(() -> {
            try {
                File f = Net.file(w.full);
                String name = "wallhaven-" + w.id + (w.full.endsWith(".png") ? ".png" : ".jpg");
                ContentValues cv = new ContentValues();
                cv.put(MediaStore.Images.Media.DISPLAY_NAME, name);
                cv.put(MediaStore.Images.Media.MIME_TYPE, w.full.endsWith(".png") ? "image/png" : "image/jpeg");
                cv.put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Orbe Fundos");
                Uri u = getContentResolver().insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, cv);
                try (InputStream in = new FileInputStream(f); OutputStream out = getContentResolver().openOutputStream(u)) {
                    byte[] buf = new byte[64 * 1024]; int n;
                    while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                }
                toast("Salvo em Imagens › Orbe Fundos");
            } catch (Exception e) {
                toast("Não consegui baixar: " + e.getMessage());
            }
        });
    }
}

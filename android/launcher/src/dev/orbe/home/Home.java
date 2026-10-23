package dev.orbe.home;

import android.animation.ValueAnimator;
import android.app.Activity;
import android.app.ActivityOptions;
import android.appwidget.AppWidgetHost;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProviderInfo;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.LauncherApps;
import android.content.pm.ShortcutInfo;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Insets;
import android.graphics.Rect;
import android.graphics.RenderEffect;
import android.graphics.Shader;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.Drawable;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.UserHandle;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.view.inputmethod.InputMethodManager;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;
import android.window.OnBackInvokedDispatcher;

import java.io.File;
import java.io.FileOutputStream;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Orbe Início: launcher no estilo do iPhone. */
public class Home extends Activity {
    static final int HOST_ID = 1024, REQ_BIND = 11, REQ_CONFIG = 12, REQ_CONTACTS = 5, REQ_WIDGET_PERMS = 6;

    Model model;
    AppWidgetHost host;
    AppWidgetManager awm;
    LauncherApps la;
    final Handler ui = new Handler(Looper.getMainLooper());
    final ExecutorService bg = Executors.newSingleThreadExecutor();

    Root root;
    FrameLayout work, dock, overlays;
    ImageView wallView, dockBg;
    Pager pager;
    LinearLayout dots, editBar;
    DockView dockView;
    TodayPage today;
    LibraryPage library;
    Sheets sheets;
    final ArrayList<PageView> pageViews = new ArrayList<>();

    int iconPx, screenW, screenH, topInset, bottomInset, imeInset;
    boolean editing, loaded;
    boolean selecting;                                   // marcando vários para tirar da tela
    final java.util.Set<Item> selected = java.util.Collections.newSetFromMap(new java.util.IdentityHashMap<>());
    LinearLayout selectBar;
    TextView selectBtn, selRemove, selAll;
    Bitmap wallpaper;
    float lastRawX, lastRawY;

    // ---------- Ciclo de vida ----------

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        Ui.init(this);
        Rect bounds = getSystemService(WindowManager.class).getCurrentWindowMetrics().getBounds();
        screenW = bounds.width();
        screenH = bounds.height();
        Prefs.init(this);
        int[] g = Prefs.GRID_DIMS[Ui.clamp(Prefs.grid(), 0, Prefs.GRID_DIMS.length - 1)];
        Model.COLS = g[0];
        Model.ROWS = g[1];
        Model.free = Prefs.free();
        iconPx = Ui.dp(Prefs.SIZE_DP[Ui.clamp(Prefs.size(), 0, 2)] - (Model.COLS > 4 ? 6 : 0));
        Icons.style = Prefs.style();
        try {
            android.app.WallpaperColors wc = android.app.WallpaperManager.getInstance(this)
                .getWallpaperColors(android.app.WallpaperManager.FLAG_SYSTEM);
            if (wc != null) Icons.tint = wc.getPrimaryColor().toArgb();
        } catch (Exception ignored) {
        }
        getWindow().setDecorFitsSystemWindows(false);
        model = new Model(this, iconPx);
        la = getSystemService(LauncherApps.class);
        awm = AppWidgetManager.getInstance(this);
        host = new AppWidgetHost(this, HOST_ID);
        sheets = new Sheets(this);
        buildViews();
        setContentView(root);
        getOnBackInvokedDispatcher().registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::onBack);
        loadWallpaper(false);
        bg.execute(() -> {
            model.loadAll();
            boolean had = model.load();
            ui.post(() -> {
                if (!had) model.firstRun();
                else { model.purge(); dropDeadWidgets(); model.normalize(); model.save(); }
                loaded = true;
                bindAll();
            });
        });
        la.registerCallback(appsChanged, ui);
        Badges.listener = () -> {
            refreshBadges();
            if (OrbeWidgets.media == null) OrbeWidgets.initMedia(this);
        };
        OrbeWidgets.initMedia(this);
        IntentFilter f = new IntentFilter(Intent.ACTION_WALLPAPER_CHANGED);
        f.addAction(Intent.ACTION_TIME_TICK);
        f.addAction(Intent.ACTION_DATE_CHANGED);
        f.addAction(Intent.ACTION_BATTERY_CHANGED);
        f.addAction(Intent.ACTION_POWER_CONNECTED);
        f.addAction(Intent.ACTION_POWER_DISCONNECTED);
        registerReceiver(receiver, f, Context.RECEIVER_EXPORTED);
    }

    @Override protected void onDestroy() {
        super.onDestroy();
        try { la.unregisterCallback(appsChanged); } catch (Exception ignored) { }
        Badges.listener = null;
        try { unregisterReceiver(receiver); } catch (Exception ignored) { }
    }

    @Override protected void onStart() {
        super.onStart();
        try { host.startListening(); } catch (Exception ignored) { }
    }

    private long shownAt, hiddenAt;
    private int lastBattery = -2;
    private boolean launchedApp;

    @Override protected void onStop() {
        super.onStop();
        hiddenAt = android.os.SystemClock.uptimeMillis();
        try { host.stopListening(); } catch (Exception ignored) { }
    }

    @Override protected void onResume() {
        super.onResume();
        shownAt = android.os.SystemClock.uptimeMillis();
        // Voltando de um app: os ícones "chegam" de mais perto, como no iPhone
        if (launchedApp && Prefs.anim()) {
            work.setScaleX(1.12f);
            work.setScaleY(1.12f);
            work.setAlpha(0.2f);
            work.animate().scaleX(1f).scaleY(1f).alpha(1f).setDuration(340)
                .setInterpolator(new android.view.animation.DecelerateInterpolator(2f)).start();
        }
        launchedApp = false;
        refreshBadges();
        today.tick();
        if (loaded) bg.execute(() -> {
            model.loadUsage();
            ui.post(() -> library.rebuild());
        });
    }

    @Override protected void onPause() {
        super.onPause();
        if (dragging) drop();
    }

    @Override protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        if (!Intent.ACTION_MAIN.equals(i.getAction())) return;
        // Já estava na tela inicial (não voltando de um app): Início leva à página 1
        boolean wasHere = shownAt > hiddenAt;
        hideKeyboard();
        if (sheets.closeAll()) return;
        if (library.exitSearch()) return;
        if (editing) { setEditing(false); return; }
        if (wasHere) pager.snapTo(1, true);
    }

    private void onBack() {
        if (dragging) { drop(); return; }
        if (sheets.closeTop()) return;
        if (library.exitSearch()) return;
        if (selecting) { setSelecting(false); return; }
        if (editing) { setEditing(false); return; }
        if (pager.page != 1) pager.snapTo(1, true);
    }

    private final BroadcastReceiver receiver = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) {
            String a = i.getAction();
            if (Intent.ACTION_WALLPAPER_CHANGED.equals(a)) loadWallpaper(true);
            else if (Intent.ACTION_BATTERY_CHANGED.equals(a)) {
                int lv = i.getIntExtra(android.os.BatteryManager.EXTRA_LEVEL, -1);
                if (lv != lastBattery) { lastBattery = lv; OrbeWidgets.refreshAll(); }
            } else {
                today.tick();
                OrbeWidgets.refreshAll();
            }
        }
    };

    private final LauncherApps.Callback appsChanged = new LauncherApps.Callback() {
        @Override public void onPackageRemoved(String pkg, UserHandle u) { reloadPackage(pkg, u, false); }
        @Override public void onPackageAdded(String pkg, UserHandle u) { reloadPackage(pkg, u, true); }
        @Override public void onPackageChanged(String pkg, UserHandle u) { reloadPackage(pkg, u, false); }
        @Override public void onPackagesAvailable(String[] pkgs, UserHandle u, boolean r) { for (String p : pkgs) reloadPackage(p, u, false); }
        @Override public void onPackagesUnavailable(String[] pkgs, UserHandle u, boolean r) { for (String p : pkgs) reloadPackage(p, u, false); }
    };

    private void reloadPackage(String pkg, UserHandle u, boolean added) {
        bg.execute(() -> {
            List<AppInfo> l = model.buildPackage(pkg, u);
            ui.post(() -> {
                model.replacePackage(pkg, u, l);
                if (added && model.addNewToHome)
                    for (AppInfo a : l) if (!model.onHome(a.key)) model.addToHome(a.key);
                model.purge();
                model.normalize();
                model.save();
                refreshAll();
            });
        });
    }

    // ---------- Montagem da tela ----------

    /** Raiz: enquanto um ícone é arrastado, todos os toques vão para o arraste. */
    final class Root extends FrameLayout {
        Root(Context c) { super(c); }

        @Override public boolean dispatchTouchEvent(MotionEvent e) {
            lastRawX = e.getRawX();
            lastRawY = e.getRawY();
            if (dragging) { dragEvent(e); return true; }
            if (pendingDrag != null) {
                int a = e.getActionMasked();
                if (a == MotionEvent.ACTION_MOVE && Math.hypot(e.getRawX() - pendX, e.getRawY() - pendY) > Ui.dp(12)) {
                    View v = pendingDrag;
                    pendingDrag = null;
                    MotionEvent c = MotionEvent.obtain(e);
                    c.setAction(MotionEvent.ACTION_CANCEL);
                    super.dispatchTouchEvent(c);
                    c.recycle();
                    sheets.closeAll();
                    if (pendFolder != null) {
                        Item f = pendFolder;
                        pendFolder = null;
                        Home.this.startFolderDrag(f, pendKey);
                    } else Home.this.startDrag(v, pendItem, pendList);
                    return true;
                }
                if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_CANCEL) { pendingDrag = null; pendFolder = null; }
            }
            return super.dispatchTouchEvent(e);
        }
    }

    private void buildViews() {
        root = new Root(this);
        work = new FrameLayout(this);
        root.addView(work, new FrameLayout.LayoutParams(-1, -1));
        wallView = new ImageView(this);
        wallView.setScaleType(ImageView.ScaleType.CENTER_CROP);
        wallView.setAlpha(0f);
        work.addView(wallView, new FrameLayout.LayoutParams(-1, -1));

        pager = new Pager(this);
        work.addView(pager, new FrameLayout.LayoutParams(-1, -1));
        today = new TodayPage(this);
        library = new LibraryPage(this);

        dots = new LinearLayout(this);
        dots.setGravity(Gravity.CENTER);
        dots.setOnClickListener(v -> { if (editing && !selecting) sheets.pages(); });
        work.addView(dots, new FrameLayout.LayoutParams(-1, Ui.dp(22), Gravity.BOTTOM));

        // Dock de vidro: o papel de parede desfocado por trás, recortado no formato do dock
        dock = new FrameLayout(this);
        dockBg = new ImageView(this);
        dockBg.setScaleType(ImageView.ScaleType.CENTER_CROP);
        dockBg.setRenderEffect(RenderEffect.createBlurEffect(Ui.dp(26), Ui.dp(26), Shader.TileMode.CLAMP));
        dock.addView(dockBg, new FrameLayout.LayoutParams(screenW, screenH));
        View tint = new View(this);
        tint.setBackground(Ui.glass(34));
        dock.addView(tint, new FrameLayout.LayoutParams(-1, -1));
        dockView = new DockView(this);
        dock.addView(dockView, new FrameLayout.LayoutParams(-1, -1));
        Ui.roundClip(dock, 34);
        FrameLayout.LayoutParams dl = new FrameLayout.LayoutParams(-1, iconPx + Ui.dp(30), Gravity.BOTTOM);
        dl.leftMargin = dl.rightMargin = Ui.dp(10);
        work.addView(dock, dl);
        dock.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> {
            dockBg.setTranslationX(-l);
            dockBg.setTranslationY(-t);
        });

        // Barra do modo de edição: "+" (widgets) e "OK"
        editBar = new LinearLayout(this);
        editBar.setGravity(Gravity.CENTER_VERTICAL);
        TextView plus = pill("+");
        plus.setTextSize(22);
        plus.setOnClickListener(v -> sheets.add());
        TextView gear = pill("⚙");
        gear.setTextSize(18);
        gear.setOnClickListener(v -> sheets.settings());
        View space = new View(this);
        selectBtn = pill("Selecionar");
        selectBtn.setOnClickListener(v -> setSelecting(!selecting));
        TextView done = pill("OK");
        done.setOnClickListener(v -> setEditing(false));
        editBar.addView(plus, new LinearLayout.LayoutParams(Ui.dp(44), Ui.dp(34)));
        LinearLayout.LayoutParams gl = new LinearLayout.LayoutParams(Ui.dp(44), Ui.dp(34));
        gl.leftMargin = Ui.dp(8);
        editBar.addView(gear, gl);
        editBar.addView(space, new LinearLayout.LayoutParams(0, 1, 1));
        LinearLayout.LayoutParams sbl = new LinearLayout.LayoutParams(Ui.dp(112), Ui.dp(34));
        sbl.rightMargin = Ui.dp(10);
        editBar.addView(selectBtn, sbl);
        editBar.addView(done, new LinearLayout.LayoutParams(Ui.dp(70), Ui.dp(34)));
        editBar.setVisibility(View.GONE);
        root.addView(editBar, new FrameLayout.LayoutParams(-1, Ui.dp(34), Gravity.TOP));

        // Barra da seleção: "Todos da página" e "Remover (n)"
        selectBar = new LinearLayout(this);
        selectBar.setGravity(Gravity.CENTER);
        selectBar.setPadding(Ui.dp(8), Ui.dp(8), Ui.dp(8), Ui.dp(8));
        selectBar.setBackground(Ui.rounded(Ui.SHEET, 26));
        selectBar.setElevation(Ui.dp(10));
        selAll = Ui.text(this, "Todos", 15, Ui.WHITE, 600);
        selAll.setGravity(Gravity.CENTER);
        selAll.setBackground(Ui.rounded(0x33FFFFFF, 18));
        selAll.setOnClickListener(v -> selectPage());
        selRemove = Ui.text(this, "Remover", 15, Ui.WHITE, 700);
        selRemove.setGravity(Gravity.CENTER);
        selRemove.setBackground(Ui.rounded(Ui.RED, 18));
        selRemove.setOnClickListener(v -> removeSelected());
        selectBar.addView(selAll, new LinearLayout.LayoutParams(0, Ui.dp(40), 1));
        TextView selMove = Ui.text(this, "Mover", 15, Ui.WHITE, 600);
        selMove.setGravity(Gravity.CENTER);
        selMove.setBackground(Ui.rounded(Ui.BLUE, 18));
        selMove.setOnClickListener(v -> { if (!selected.isEmpty()) sheets.move(); });
        LinearLayout.LayoutParams ml = new LinearLayout.LayoutParams(0, Ui.dp(40), 1);
        ml.leftMargin = Ui.dp(8);
        selectBar.addView(selMove, ml);
        LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(0, Ui.dp(40), 1);
        rl.leftMargin = Ui.dp(8);
        selectBar.addView(selRemove, rl);
        selectBar.setVisibility(View.GONE);
        FrameLayout.LayoutParams sbp = new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM);
        sbp.leftMargin = sbp.rightMargin = Ui.dp(14);
        root.addView(selectBar, sbp);

        overlays = new FrameLayout(this);
        root.addView(overlays, new FrameLayout.LayoutParams(-1, -1));

        root.setOnApplyWindowInsetsListener((v, ins) -> {
            Insets s = ins.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            topInset = s.top;
            bottomInset = s.bottom;
            imeInset = ins.getInsets(WindowInsets.Type.ime()).bottom;
            applyInsets();
            sheets.onIme(imeInset);
            return WindowInsets.CONSUMED;
        });
        pager.setPages(today, pageViews, library);
    }

    TextView pill(String s) {
        TextView t = Ui.text(this, s, 15, 0xFF000000, 600);
        t.setGravity(Gravity.CENTER);
        t.setBackground(Ui.rounded(0xE6E5E5EA, 17));
        return t;
    }

    private void applyInsets() {
        int dockH = iconPx + Ui.dp(30);
        int dockBottom = bottomInset + Ui.dp(8);
        FrameLayout.LayoutParams dl = (FrameLayout.LayoutParams) dock.getLayoutParams();
        dl.bottomMargin = dockBottom;
        dock.setLayoutParams(dl);
        FrameLayout.LayoutParams tl = (FrameLayout.LayoutParams) dots.getLayoutParams();
        tl.bottomMargin = dockBottom + dockH + Ui.dp(6);
        dots.setLayoutParams(tl);
        FrameLayout.LayoutParams el = (FrameLayout.LayoutParams) editBar.getLayoutParams();
        el.topMargin = topInset + Ui.dp(4);
        el.leftMargin = el.rightMargin = Ui.dp(18);
        editBar.setLayoutParams(el);
        FrameLayout.LayoutParams sl = (FrameLayout.LayoutParams) selectBar.getLayoutParams();
        sl.bottomMargin = dockBottom + dockH + Ui.dp(10);
        selectBar.setLayoutParams(sl);
        for (PageView p : pageViews) padPage(p);
        today.setInsets(topInset, bottomInset);
        library.setInsets(topInset, bottomInset);
    }

    private void padPage(PageView p) {
        int dockH = iconPx + Ui.dp(30);
        p.setPadding(Ui.dp(14), topInset + Ui.dp(40), Ui.dp(14), bottomInset + Ui.dp(8) + dockH + Ui.dp(34));
    }

    // ---------- Papel de parede (para o vidro desfocado) ----------

    void loadWallpaper(boolean fresh) {
        File cache = new File(getFilesDir(), "wall.jpg");
        bg.execute(() -> {
            Bitmap b = null;
            if (!fresh && cache.exists()) b = BitmapFactory.decodeFile(cache.getPath());
            if (b == null) {
                try {
                    Drawable d = android.app.WallpaperManager.getInstance(this).getDrawable();
                    if (d instanceof BitmapDrawable) b = ((BitmapDrawable) d).getBitmap();
                } catch (Throwable ignored) {
                }
                if (b == null) {
                    byte[] bytes = Su.read("/data/system/users/0/wallpaper");
                    if (bytes != null) b = BitmapFactory.decodeByteArray(bytes, 0, bytes.length);
                }
                if (b != null) {
                    b = cropToScreen(b);
                    try (FileOutputStream o = new FileOutputStream(cache)) {
                        b.compress(Bitmap.CompressFormat.JPEG, 90, o);
                    } catch (Exception ignored) {
                    }
                }
            }
            Bitmap fb = b;
            ui.post(() -> {
                wallpaper = fb;
                wallView.setImageBitmap(fb);
                dockBg.setImageBitmap(fb);
                if (fb == null) dockBg.setBackgroundColor(0x33000000);
            });
        });
    }

    /** Recorta no formato da tela (centro) e reduz para 1/3: vai ser desfocado mesmo. */
    private Bitmap cropToScreen(Bitmap src) {
        float target = screenW / (float) screenH, ratio = src.getWidth() / (float) src.getHeight();
        int w = src.getWidth(), h = src.getHeight(), x = 0, y = 0;
        if (ratio > target) { w = Math.round(h * target); x = (src.getWidth() - w) / 2; }
        else { h = Math.round(w / target); y = (src.getHeight() - h) / 2; }
        Bitmap c = Bitmap.createBitmap(src, x, y, w, h);
        return Bitmap.createScaledBitmap(c, Math.max(1, screenW / 3), Math.max(1, screenH / 3), true);
    }

    // ---------- Desfoque por trás de pastas, menus e busca ----------

    private ValueAnimator blurAnim;
    private float blurLevel;

    void blur(boolean on) {
        if (blurAnim != null) blurAnim.cancel();
        blurAnim = ValueAnimator.ofFloat(blurLevel, on ? 1f : 0f);
        blurAnim.setDuration(on ? 240 : 200);
        blurAnim.addUpdateListener(a -> {
            blurLevel = (float) a.getAnimatedValue();
            if (blurLevel < 0.01f) {
                work.setRenderEffect(null);
                wallView.setAlpha(0f);
            } else {
                float r = Ui.dp(28) * blurLevel;
                work.setRenderEffect(RenderEffect.createBlurEffect(r, r, Shader.TileMode.CLAMP));
                wallView.setAlpha(wallpaper != null ? Math.min(1f, blurLevel * 1.6f) : 0f);
            }
        });
        blurAnim.start();
    }

    // ---------- Ligar o modelo aos views ----------

    void bindAll() {
        syncPages();
        pager.snapTo(1, false);
        dockView.setItems(model.dock);
        today.rebuild();
        library.rebuild();
        setEditing(editing);
    }

    void refreshAll() {
        if (!loaded) return;
        syncPages();
        dockView.setItems(model.dock);
        for (PageView p : pageViews) for (Item i : p.items) p.rebind(i);
        for (Item i : model.dock) dockView.rebind(i);
        today.rebuild();
        library.rebuild();
        setEditing(editing);
        if (selecting) refreshSelect();
    }

    void syncPages() {
        List<ArrayList<Item>> vis = model.visiblePages();
        boolean changed = pageViews.size() != vis.size();
        while (pageViews.size() < vis.size()) {
            PageView p = new PageView(this);
            padPage(p);
            pageViews.add(p);
        }
        while (pageViews.size() > vis.size()) pageViews.remove(pageViews.size() - 1);
        for (int i = 0; i < pageViews.size(); i++) pageViews.get(i).setItems(vis.get(i));
        if (changed) {
            // A Biblioteca é sempre a última: se estava nela, continua nela
            boolean onLibrary = pager.page == pager.last() && pager.getChildCount() > 2;
            int keep = pager.page;
            pager.setPages(today, pageViews, library);
            pager.snapTo(onLibrary ? pager.last() : Ui.clamp(keep, 0, pager.last()), false);
            buildDots();
        }
        onPagerScroll(pager.getWidth() > 0 ? pager.getScrollX() / (float) pager.getWidth() : pager.page);
    }

    private void buildDots() {
        dots.removeAllViews();
        for (int i = 0; i < pageViews.size(); i++) {
            View d = new View(this);
            d.setBackground(Ui.rounded(Ui.WHITE, 4));
            LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(Ui.dp(7), Ui.dp(7));
            l.leftMargin = l.rightMargin = Ui.dp(4);
            dots.addView(d, l);
        }
    }

    /** Cria o view de um item e liga os toques. parent == null: está em Hoje. */
    View makeView(Item it, ItemGroup parent) {
        List<Item> list = parent != null ? parent.items : model.today;
        if (it.type == Item.GHOST) return new View(this);
        if (it.type == Item.STACK) {
            StackView s = new StackView(this, it, parent != null && Prefs.labels());
            s.onLong = () -> onItemLongPress(s, it, listFor(it, parent));
            s.onRemove = () -> askRemove(it);
            s.onTap = () -> { if (selecting && parent != null) toggleSelect(it); };
            s.setEditing(editing);
            return s;
        }
        if (it.type == Item.WIDGET || it.type == Item.ORBE) {
            WidgetFrame w = new WidgetFrame(this, it, parent != null && Prefs.labels());
            w.onLong = () -> onItemLongPress(w, it, listFor(it, parent));
            w.onRemove = () -> askRemove(it);
            w.onTap = () -> { if (selecting && parent != null) toggleSelect(it); };
            w.setEditing(editing);
            return w;
        }
        IconView v = new IconView(this, it, !(parent instanceof DockView));
        v.onTap = () -> {
            if (selecting && parent != null) toggleSelect(it);
            else if (it.type == Item.FOLDER) sheets.folder(it, v);
            else if (!editing) launch(model.app(it.key), v.img);
        };
        v.onLong = () -> onItemLongPress(v, it, listFor(it, parent));
        v.onRemove = () -> askRemove(it);
        v.setEditing(editing);
        return v;
    }

    private List<Item> listFor(Item it, ItemGroup parent) {
        List<Item> l = model.listOf(it);
        return l != null ? l : parent != null ? parent.items : model.today;
    }

    // ---------- Páginas e gestos ----------

    void onPageChanged(int p) {
        if (selecting) refreshSelect();
        if (p == 0 || p == pager.last()) hideKeyboard();
    }

    void onPagerScroll(float pos) {
        int n = pageViews.size();
        float a = pos < 1 ? pos : pos > n ? Math.max(0f, 1f - (pos - n)) : 1f;
        a = Math.max(0f, Math.min(1f, a));
        dock.setAlpha(a);
        dock.setTranslationY((1f - a) * Ui.dp(40));
        dots.setAlpha(a);
        // Escondidos (em Hoje e na Biblioteca) não podem receber toques
        int vis = a < 0.05f ? View.INVISIBLE : View.VISIBLE;
        if (dock.getVisibility() != vis) dock.setVisibility(vis);
        if (dots.getVisibility() != vis) dots.setVisibility(vis);
        int cur = Math.round(pos) - 1;
        for (int i = 0; i < dots.getChildCount(); i++) dots.getChildAt(i).setAlpha(i == cur ? 1f : 0.35f);
    }

    void onEmptyTap() { if (editing && !selecting) setEditing(false); }

    void onEmptyDoubleTap() {
        if (editing) return;
        Su.run("input keyevent 223");      // apaga a tela
    }

    void onEmptyLongPress() {
        if (!pager.isHomePage(pager.current())) return;
        Ui.haptic(pager);
        setEditing(true);
    }

    void onSwipeDown(float startY) {
        if (startY < screenH * 0.28f) expandNotifications();
        else sheets.spotlight();
    }

    void onSwipeUp() { pager.snapTo(pager.last(), true); }

    void expandNotifications() {
        try {
            Object sb = getSystemService("statusbar");
            sb.getClass().getMethod("expandNotificationsPanel").invoke(sb);
        } catch (Throwable t) {
            Su.run("cmd statusbar expand-notifications");
        }
    }

    void setEditing(boolean e) {
        if (!e && selecting) setSelecting(false);
        editing = e;
        // No modo de edição os pontinhos viram um botão para "Editar Páginas" (como no iPhone)
        dots.setBackground(e ? Ui.rounded(0x40FFFFFF, 11) : null);
        dots.setPadding(e ? Ui.dp(10) : 0, 0, e ? Ui.dp(10) : 0, 0);
        FrameLayout.LayoutParams dlp = (FrameLayout.LayoutParams) dots.getLayoutParams();
        dlp.width = e ? FrameLayout.LayoutParams.WRAP_CONTENT : -1;
        dlp.gravity = Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL;
        dots.setLayoutParams(dlp);
        for (PageView p : pageViews) p.setEditing(e);
        dockView.setEditing(e);
        today.setEditing(e);
        if (e && editBar.getVisibility() != View.VISIBLE) {
            editBar.setVisibility(View.VISIBLE);
            editBar.setAlpha(0f);
            editBar.animate().alpha(1f).setDuration(180).start();
        } else if (!e && editBar.getVisibility() == View.VISIBLE) {
            editBar.animate().alpha(0f).setDuration(150).withEndAction(() -> editBar.setVisibility(View.GONE)).start();
        }
    }

    // ---------- Bolinhas de notificação ----------

    void refreshBadges() {
        ArrayList<ItemGroup> groups = new ArrayList<>(pageViews);
        groups.add(dockView);
        for (ItemGroup g : groups)
            for (View v : g.views.values()) if (v instanceof IconView) ((IconView) v).updateBadge();
    }

    /** Liga o acesso às notificações (abre a tela do Android para o "Orbe Início"). */
    void askBadgeAccess() {
        Intent i = new Intent(android.provider.Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS);
        i.putExtra(android.provider.Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
            new android.content.ComponentName(this, Badges.class).flattenToString());
        try { startActivity(i); } catch (Exception e) {
            startActivity(new Intent(android.provider.Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS));
        }
    }

    /** Aplica ajustes que mudam ícones/grade: recria a tela inteira. */
    void applySettings() {
        sheets.closeAll();
        setEditing(false);
        recreate();
    }

    // ---------- Apps ocultos ----------

    void hideApp(AppInfo a) {
        model.hidden.add(a.key);
        model.removeEverywhere(a.key);
        model.save();
        refreshAll();
        Toast.makeText(this, a.label + " ocultado. Fica em Apps Ocultos, no fim da Biblioteca.", Toast.LENGTH_LONG).show();
    }

    void unhideApp(AppInfo a) {
        model.hidden.remove(a.key);
        model.save();
        refreshAll();
        Toast.makeText(this, a.label + " voltou para a Biblioteca", Toast.LENGTH_SHORT).show();
    }

    /** Pede a digital (ou o PIN) antes de mostrar os apps ocultos. */
    void openHidden() {
        try {
            android.hardware.biometrics.BiometricPrompt p = new android.hardware.biometrics.BiometricPrompt.Builder(this)
                .setTitle("Apps Ocultos")
                .setSubtitle("Use a digital ou o PIN para ver")
                .setAllowedAuthenticators(android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_WEAK
                    | android.hardware.biometrics.BiometricManager.Authenticators.DEVICE_CREDENTIAL)
                .build();
            p.authenticate(new android.os.CancellationSignal(), getMainExecutor(),
                new android.hardware.biometrics.BiometricPrompt.AuthenticationCallback() {
                    @Override public void onAuthenticationSucceeded(android.hardware.biometrics.BiometricPrompt.AuthenticationResult r) {
                        sheets.hidden();
                    }
                });
        } catch (Exception e) {
            Toast.makeText(this, "Configure uma digital ou PIN para usar Apps Ocultos", Toast.LENGTH_LONG).show();
        }
    }

    // ---------- Organizar ----------

    /** Junta os apps soltos das páginas em pastas por categoria (dá para desfazer). */
    void autoOrganize() {
        String before = model.snapshot();
        java.util.LinkedHashMap<String, ArrayList<String>> cats = new java.util.LinkedHashMap<>();
        java.util.HashMap<String, Item> folders = new java.util.HashMap<>();
        for (List<Item> p : model.pages)
            for (Item i : p) if (i.type == Item.FOLDER && i.name != null) folders.put(Ui.norm(i.name), i);
        int moved = 0;
        for (List<Item> p : model.pages) {
            for (int k = p.size() - 1; k >= 0; k--) {
                Item i = p.get(k);
                if (i.type != Item.APP || i.big()) continue;
                AppInfo a = model.app(i.key);
                if (a == null) continue;
                cats.computeIfAbsent(a.category, c -> new ArrayList<>()).add(0, i.key);
                p.remove(k);
            }
        }
        int made = 0;
        List<Item> target = model.visiblePages().get(0);
        for (java.util.Map.Entry<String, ArrayList<String>> e : cats.entrySet()) {
            Item f = folders.get(Ui.norm(e.getKey()));
            if (f != null) { f.apps.addAll(e.getValue()); moved += e.getValue().size(); }
            else if (e.getValue().size() >= 2) {
                target.add(Item.folder(e.getKey(), e.getValue()));
                moved += e.getValue().size();
                made++;
            } else target.add(Item.app(e.getValue().get(0)));
        }
        model.normalize();
        model.save();
        refreshAll();
        pager.snapTo(1, true);
        sheets.alert("Tela organizada", moved + " apps foram para pastas por categoria" + (made > 0 ? " (" + made + " pastas novas)." : "."),
            new String[]{"OK", "Desfazer"}, new int[]{Ui.BLUE, Ui.RED},
            new Runnable[]{null, () -> { model.restore(before); refreshAll(); }});
    }

    /** Move os selecionados para uma pasta (existente ou nova) ou para uma página. */
    void moveSelected(Item folder, String newFolderName, List<Item> page) {
        ArrayList<Item> items = new ArrayList<>(selected);
        if (items.isEmpty()) return;
        if (folder != null || newFolderName != null) {
            ArrayList<String> keys = new ArrayList<>();
            int skipped = 0;
            for (Item i : items) {
                if (i.type != Item.APP || i == folder) { skipped++; continue; }
                List<Item> l = model.listOf(i);
                if (l != null) l.remove(i);
                keys.add(i.key);
            }
            if (folder != null) folder.apps.addAll(keys);
            else if (!keys.isEmpty()) currentPage().add(keys.size() == 1 ? Item.app(keys.get(0)) : Item.folder(newFolderName, keys));
            if (skipped > 0) Toast.makeText(this, "Pastas e widgets não entram em pastas", Toast.LENGTH_SHORT).show();
        } else if (page != null) {
            for (Item i : items) {
                List<Item> l = model.listOf(i);
                if (l != null && l != page) { l.remove(i); page.add(i); }
            }
        }
        model.normalize();
        model.save();
        setSelecting(false);
        refreshAll();
        if (page != null) for (int i = 0; i < pageViews.size(); i++) if (pageViews.get(i).items == page) { pager.snapTo(i + 1, true); break; }
    }

    // ---------- Selecionar vários ----------

    void setSelecting(boolean on) {
        selecting = on;
        selected.clear();
        if (on && !editing) setEditing(true);
        selectBtn.setText(on ? "Cancelar" : "Selecionar");
        if (on) {
            selectBar.setVisibility(View.VISIBLE);
            selectBar.setTranslationY(Ui.dp(30));
            selectBar.setAlpha(0f);
            selectBar.animate().translationY(0).alpha(1f).setDuration(200).start();
        } else {
            selectBar.animate().alpha(0f).setDuration(150).withEndAction(() -> selectBar.setVisibility(View.GONE)).start();
        }
        refreshSelect();
    }

    void toggleSelect(Item it) {
        if (!selected.remove(it)) selected.add(it);
        Ui.haptic(root);
        refreshSelect();
    }

    /** Marca tudo da página à mostra (ou desmarca, se já estava tudo marcado). */
    void selectPage() {
        if (!pager.isHomePage(pager.page)) return;
        List<Item> l = pageViews.get(pager.page - 1).items;
        boolean all = selected.containsAll(l);
        if (all) l.forEach(selected::remove);
        else selected.addAll(l);
        refreshSelect();
    }

    void refreshSelect() {
        for (PageView p : pageViews) p.setSelect(selecting, selected);
        dockView.setSelect(selecting, selected);
        int n = selected.size();
        selRemove.setText(n == 0 ? "Remover" : "Remover (" + n + ")");
        selRemove.setAlpha(n == 0 ? 0.45f : 1f);
        boolean all = pager.isHomePage(pager.page) && !currentPage().isEmpty()
            && selected.containsAll(currentPage());
        selAll.setText(all ? "Nenhum" : "Todos");
    }

    void removeSelected() {
        int n = selected.size();
        if (n == 0) return;
        int apps = 0;
        for (Item i : selected) if (i.type == Item.APP || i.type == Item.FOLDER) apps++;
        String msg = apps > 0 ? "Os apps continuam instalados e ficam na Biblioteca de Apps." : null;
        sheets.alert(n == 1 ? "Tirar 1 item da Tela de Início?" : "Tirar " + n + " itens da Tela de Início?", msg,
            new String[]{"Remover", "Cancelar"}, new int[]{Ui.RED, Ui.BLUE},
            new Runnable[]{() -> {
                for (Item i : new ArrayList<>(selected)) {
                    List<Item> l = model.listOf(i);
                    if (l != null) l.remove(i);
                    for (int id : idsOf(i)) try { host.deleteAppWidgetId(id); } catch (Exception ignored) { }
                }
                model.normalize();
                model.save();
                setSelecting(false);
                refreshAll();
            }, null});
    }

    void hideKeyboard() {
        InputMethodManager imm = getSystemService(InputMethodManager.class);
        imm.hideSoftInputFromWindow(root.getWindowToken(), 0);
    }

    // ---------- Abrir apps ----------

    void launch(AppInfo a, View from) {
        if (a == null) return;
        try {
            Rect r = new Rect();
            if (from != null) from.getGlobalVisibleRect(r);
            // O app "sai" do ícone: revela a partir do retângulo do ícone (como no iPhone)
            Bundle opts = from != null
                ? ActivityOptions.makeClipRevealAnimation(from, 0, 0, from.getWidth(), from.getHeight()).toBundle() : null;
            la.startMainActivity(a.cn, a.user, from != null ? r : null, opts);
            launchedApp = true;
        } catch (Exception e) {
            Toast.makeText(this, "Não deu para abrir " + a.label, Toast.LENGTH_SHORT).show();
        }
    }

    void appDetails(AppInfo a) {
        try { la.startAppDetailsActivity(a.cn, a.user, null, null); } catch (Exception ignored) { }
    }

    void uninstall(AppInfo a) {
        Intent i = new Intent(Intent.ACTION_DELETE, Uri.parse("package:" + a.pkg()));
        i.putExtra(Intent.EXTRA_USER, a.user);
        try { startActivity(i); } catch (Exception ignored) { }
    }

    List<ShortcutInfo> shortcuts(AppInfo a) {
        try {
            if (!la.hasShortcutHostPermission()) return new ArrayList<>();
            LauncherApps.ShortcutQuery q = new LauncherApps.ShortcutQuery();
            q.setPackage(a.pkg());
            q.setActivity(a.cn);
            q.setQueryFlags(LauncherApps.ShortcutQuery.FLAG_MATCH_DYNAMIC | LauncherApps.ShortcutQuery.FLAG_MATCH_MANIFEST);
            List<ShortcutInfo> l = la.getShortcuts(q, a.user);
            if (l == null) return new ArrayList<>();
            ArrayList<ShortcutInfo> out = new ArrayList<>(l);
            out.sort((x, y) -> x.isDeclaredInManifest() != y.isDeclaredInManifest()
                ? (x.isDeclaredInManifest() ? -1 : 1) : Integer.compare(x.getRank(), y.getRank()));
            return out.subList(0, Math.min(4, out.size()));
        } catch (Exception e) {
            return new ArrayList<>();
        }
    }

    void startShortcut(ShortcutInfo s) {
        try { la.startShortcut(s, null, null); } catch (Exception e) {
            Toast.makeText(this, "Atalho indisponível", Toast.LENGTH_SHORT).show();
        }
    }

    // ---------- Toque longo, remover ----------

    private View pendingDrag;
    private Item pendItem;
    private List<Item> pendList;
    private float pendX, pendY;
    private Item pendFolder;          // arrastando um app para fora desta pasta
    private String pendKey;

    /** Toque longo num app dentro da pasta: se o dedo andar, o app sai da pasta e vem junto. */
    void pendingFolderDrag(View v, Item folder, String key) {
        pendingDrag = v;
        pendFolder = folder;
        pendKey = key;
        pendX = lastRawX;
        pendY = lastRawY;
    }

    void startFolderDrag(Item folder, String key) {
        AppInfo a = model.app(key);
        if (a == null) return;
        if (!editing) setEditing(true);
        folder.apps.remove(key);
        Item it = Item.app(key);
        List<Item> page = currentPage();
        page.add(it);
        refreshAll();
        beginDrag(a.icon, lastRawX - iconPx / 2f, lastRawY - iconPx / 2f, iconPx, iconPx, it, page);
    }

    void onItemLongPress(View v, Item it, List<Item> list) {
        Ui.haptic(v);
        if (selecting) {
            if (list != model.today) toggleSelect(it);
            return;
        }
        boolean draggable = list != model.today;
        if (editing) {
            if (draggable) startDrag(v, it, list);
            else sheets.itemMenu(v, it, list);
            return;
        }
        sheets.itemMenu(v, it, list);
        if (draggable) {
            pendingDrag = v;
            pendItem = it;
            pendList = list;
            pendX = lastRawX;
            pendY = lastRawY;
        }
    }

    void askRemove(Item it) {
        if (it.type == Item.APP) {
            AppInfo a = model.app(it.key);
            if (a == null) { removeItem(it); return; }
            sheets.alert("Remover “" + a.label + "”?",
                "Excluir o app apaga também os dados dele. Tirar da Tela de Início deixa o app na Biblioteca de Apps.",
                new String[]{"Excluir App", "Remover da Tela de Início", "Cancelar"},
                new int[]{Ui.RED, Ui.BLUE, Ui.BLUE},
                new Runnable[]{() -> uninstall(a), () -> removeItem(it), null});
        } else if (it.type == Item.FOLDER) {
            sheets.alert("Remover a pasta “" + it.name + "”?", "Os apps continuam na Biblioteca de Apps.",
                new String[]{"Remover Pasta", "Cancelar"}, new int[]{Ui.RED, Ui.BLUE},
                new Runnable[]{() -> removeItem(it), null});
        } else if (it.widgetLike()) {
            sheets.alert(it.type == Item.STACK ? "Remover a pilha?" : "Remover o widget?",
                it.type == Item.STACK ? "Todos os widgets da pilha saem da tela." : null, new String[]{"Remover", "Cancelar"}, new int[]{Ui.RED, Ui.BLUE},
                new Runnable[]{() -> removeItem(it), null});
        }
    }

    void removeItem(Item it) {
        List<Item> l = model.listOf(it);
        if (l == null) return;
        l.remove(it);
        for (int id : idsOf(it)) try { host.deleteAppWidgetId(id); } catch (Exception ignored) { }
        model.normalize();
        model.save();
        refreshAll();
    }

    void addAppToHome(AppInfo a) {
        if (model.onHome(a.key)) {
            Toast.makeText(this, a.label + " já está na Tela de Início", Toast.LENGTH_SHORT).show();
            return;
        }
        model.addToHome(a.key);
        model.save();
        refreshAll();
        Toast.makeText(this, a.label + " adicionado", Toast.LENGTH_SHORT).show();
    }

    static List<Integer> idsOf(Item it) {
        if (it.type == Item.STACK) return it.ids;
        if (it.type == Item.WIDGET) return java.util.Collections.singletonList(it.widgetId);
        return java.util.Collections.emptyList();
    }

    /** Muda o tamanho (em células) e reorganiza a página. */
    void resize(Item it, int w, int h) {
        if (it.w == w && it.h == h) return;
        it.w = w;
        it.h = h;
        model.normalize();
        model.save();
        refreshAll();
    }

    /** Lista da página à mostra (ou da primeira, se estiver em Hoje/Biblioteca). */
    List<Item> currentPage() {
        if (pager.isHomePage(pager.page) && pager.page - 1 < pageViews.size()) return pageViews.get(pager.page - 1).items;
        List<ArrayList<Item>> vis = model.visiblePages();
        return vis.isEmpty() ? model.pages.get(0) : vis.get(0);
    }

    /** Coloca um item novo na página à mostra (ou na primeira) e vai até ela. */
    void addToPage(Item it) {
        currentPage().add(it);
        model.normalize();
        model.save();
        refreshAll();
        for (int i = 0; i < pageViews.size(); i++) if (pageViews.get(i).items.contains(it)) { pager.snapTo(i + 1, true); break; }
    }

    /** Separa uma pilha: o widget à mostra sai dela e vai para a mesma página. */
    void unstack(Item st) {
        List<Item> l = model.listOf(st);
        if (l == null || st.ids.size() < 2) return;
        int id = st.ids.remove(st.cur);
        st.cur = 0;
        l.add(l.indexOf(st) + 1, Item.widget(id, st.w, st.h));
        if (st.ids.size() == 1) l.set(l.indexOf(st), Item.widget(st.ids.get(0), st.w, st.h));
        model.normalize();
        model.save();
        refreshAll();
    }

    // ---------- Mudar o tamanho de widgets pela alça ----------

    private Item rsItem;
    private PageView rsPage;
    private View rsBox;
    private int rsW, rsH;

    void resizeStart(Item it) {
        rsPage = null;
        for (PageView p : pageViews) if (p.items.contains(it)) rsPage = p;
        if (rsPage == null) return;
        rsItem = it;
        rsW = it.w;
        rsH = it.h;
        rsBox = new View(this);
        android.graphics.drawable.GradientDrawable g = Ui.rounded(0x26FFFFFF, 22);
        g.setStroke(Ui.dp(2.5f), Ui.WHITE);
        rsBox.setBackground(g);
        overlays.addView(rsBox, new FrameLayout.LayoutParams(1, 1));
        Ui.haptic(rsPage);
        placeResizeBox();
    }

    void resizeMove(float rx, float ry) {
        if (rsItem == null) return;
        int i = rsPage.items.indexOf(rsItem);
        if (i < 0 || i >= rsPage.pos.length || rsPage.pos[i] == null) return;
        int[] p = rsPage.pos[i], loc = new int[2];
        rsPage.getLocationOnScreen(loc);
        int[] cell = rsPage.cellAt(rx - loc[0], ry - loc[1]);
        int w = Ui.clamp(cell[0] - p[0] + 1, 1, Model.COLS - p[0]), h = Ui.clamp(cell[1] - p[1] + 1, 1, Model.ROWS - p[1]);
        if (rsItem.type == Item.ORBE) {            // widgets do Orbe: só pequeno, médio e grande
            w = w >= 3 && p[0] + 4 <= Model.COLS ? 4 : 2;
            h = w == 2 ? 2 : (h >= 3 && p[1] + 4 <= Model.ROWS ? 4 : 2);
        }
        if (w == rsW && h == rsH) return;
        rsW = w;
        rsH = h;
        Ui.haptic(rsPage);
        placeResizeBox();
    }

    private void placeResizeBox() {
        int i = rsPage.items.indexOf(rsItem);
        if (i < 0 || i >= rsPage.pos.length || rsPage.pos[i] == null) return;
        int[] p = rsPage.pos[i], loc = new int[2], ol = new int[2];
        rsPage.getLocationOnScreen(loc);
        overlays.getLocationOnScreen(ol);
        int x = rsPage.getPaddingLeft() + p[0] * rsPage.cellW + rsPage.iconLeft();
        int y = rsPage.getPaddingTop() + p[1] * rsPage.cellH + rsPage.iconTop();
        int w = (rsW - 1) * rsPage.cellW + iconPx, h = (rsH * rsPage.cellH) - 2 * rsPage.iconTop();
        FrameLayout.LayoutParams lp = (FrameLayout.LayoutParams) rsBox.getLayoutParams();
        lp.width = w;
        lp.height = h;
        rsBox.setLayoutParams(lp);
        rsBox.setX(loc[0] - ol[0] + x);
        rsBox.setY(loc[1] - ol[1] + y);
    }

    void resizeEnd() {
        if (rsBox != null) overlays.removeView(rsBox);
        rsBox = null;
        Item it = rsItem;
        rsItem = null;
        if (it != null && (rsW != it.w || rsH != it.h)) resize(it, rsW, rsH);
    }

    // ---------- Arrastar ----------

    boolean dragging;
    private Item dragItem, ghost, folderCand;
    private List<Item> ghostList;
    private ImageView dragView;
    private float dragOffX, dragOffY;
    private View folderCandView;
    private boolean folderArmed;
    private int edgeDir;
    private Runnable edgeRun, reorderRun, folderRun;
    private List<Item> pendingReorderList;
    private int pendingReorderIdx = -1;

    void startDrag(View v, Item it, List<Item> list) {
        if (list == model.today || !list.contains(it)) return;
        sheets.closeAll();
        if (!editing) setEditing(true);
        Bitmap bmp;
        boolean small = v instanceof IconView && !it.big() && ((IconView) v).iconBitmap() != null;
        View src = small ? ((IconView) v).img : v;
        if (small) bmp = ((IconView) v).iconBitmap();
        else {
            bmp = Bitmap.createBitmap(Math.max(1, v.getWidth()), Math.max(1, v.getHeight()), Bitmap.Config.ARGB_8888);
            float rot = v.getRotation();
            v.setRotation(0);
            v.draw(new Canvas(bmp));
            v.setRotation(rot);
        }
        int[] loc = new int[2];
        src.getLocationOnScreen(loc);
        int w = small ? iconPx : v.getWidth(), h = small ? iconPx : v.getHeight();
        beginDrag(bmp, loc[0], loc[1], w, h, it, list);
    }

    private void beginDrag(Bitmap bmp, float x, float y, int w, int h, Item it, List<Item> list) {
        if (!list.contains(it)) return;
        dragView = new ImageView(this);
        dragView.setImageBitmap(bmp);
        dragView.setScaleType(ImageView.ScaleType.FIT_XY);
        overlays.addView(dragView, new FrameLayout.LayoutParams(w, h));
        dragView.setX(x);
        dragView.setY(y);
        dragView.setElevation(Ui.dp(12));
        dragView.animate().scaleX(1.12f).scaleY(1.12f).alpha(0.94f).setDuration(150).start();
        dragOffX = lastRawX - x;
        dragOffY = lastRawY - y;
        ghost = Item.ghost(it.w, it.h);
        ghost.x = it.x;
        ghost.y = it.y;
        list.set(list.indexOf(it), ghost);
        ghostList = list;
        dragItem = it;
        dragging = true;
        refreshList(list);
    }

    private void dragEvent(MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_MOVE:
                moveDrag(e.getRawX(), e.getRawY());
                break;
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_CANCEL:
                drop();
                break;
        }
    }

    private void refreshList(List<Item> l) {
        if (l == model.dock) { dockView.setItems(l); return; }
        for (PageView p : pageViews) if (p.items == l) p.setItems(l);
    }

    private void moveDrag(float rx, float ry) {
        if (dragView == null) return;
        dragView.setX(rx - dragOffX);
        dragView.setY(ry - dragOffY);
        float cx = dragView.getX() + dragView.getWidth() / 2f, cy = dragView.getY() + dragView.getHeight() / 2f;
        int cur = pager.page;
        if (!pager.isHomePage(cur)) return;
        // Segurar na borda: troca de página (passando da última, cria uma nova)
        int edge = Ui.dp(22);
        if (rx < edge && cur > 1) scheduleEdge(-1);
        else if (rx > screenW - edge) scheduleEdge(1);
        else cancelEdge();
        // Dock
        int[] dl = new int[2];
        dock.getLocationOnScreen(dl);
        if (dragItem.type != Item.WIDGET && ry > dl[1] - Ui.dp(6)) {
            clearFolderHover();
            int[] dv = new int[2];
            dockView.getLocationOnScreen(dv);
            int count = model.dock.size() - (ghostList == model.dock ? 1 : 0);
            if (ghostList != model.dock && count >= Model.DOCK) return;
            scheduleReorder(model.dock, dockView.indexAt(cx - dv[0], count));
            return;
        }
        PageView pv = pageViews.get(cur - 1);
        int[] pl = new int[2];
        pv.getLocationOnScreen(pl);
        float x = cx - pl[0], y = cy - pl[1];
        // Em cima de outro ícone, no meio dele: vira pasta
        Item occ = pv.itemAt(x, y);
        boolean smallApp = dragItem.type == Item.APP && !dragItem.big();
        if (occ != null && smallApp && ((occ.type == Item.APP && !occ.big()) || occ.type == Item.FOLDER)) {
            View ov = pv.viewOf(occ);
            if (ov instanceof IconView) {
                IconView iv = (IconView) ov;
                float ox = ov.getLeft() + ov.getWidth() / 2f, oy = ov.getTop() + iv.iconCenterY();
                if (Math.hypot(x - ox, y - oy) < iv.iconSize() * 0.42f) {
                    hoverFolder(occ, ov);
                    return;
                }
            }
        }
        // Widget em cima de widget do mesmo tamanho: vira pilha
        if (occ != null && dragItem.appWidget() && occ.appWidget() && occ.w == dragItem.w && occ.h == dragItem.h) {
            View ov = pv.viewOf(occ);
            if (ov != null && Math.abs(x - (ov.getLeft() + ov.getWidth() / 2f)) < ov.getWidth() * 0.3f
                    && Math.abs(y - (ov.getTop() + ov.getHeight() / 2f)) < ov.getHeight() * 0.3f) {
                hoverFolder(occ, ov);
                return;
            }
        }
        clearFolderHover();
        if (Model.free) {
            // Posição livre: a célula sob o centro do que está sendo arrastado
            int[] cell = pv.cellAt(x, y);
            int gw = Math.min(dragItem.w, Model.COLS), gh = Math.min(dragItem.h, Model.ROWS);
            int c = Ui.clamp(cell[0] - (gw - 1) / 2, 0, Model.COLS - gw), r = Ui.clamp(cell[1] - (gh - 1) / 2, 0, Model.ROWS - gh);
            scheduleFree(pv, c, r);
            return;
        }
        int idx;
        if (occ != null) {
            ArrayList<Item> without = new ArrayList<>(pv.items);
            without.remove(ghost);
            idx = without.indexOf(occ);
            View ov = pv.viewOf(occ);
            if (ov != null && x > ov.getLeft() + ov.getWidth() / 2f) idx++;
        } else {
            int[] cell = pv.cellAt(x, y);
            Item under = pv.itemAt(x, y);
            if (under == null && ghostList == pv.items && ghostAt(pv, cell)) return;
            idx = pv.countBefore(cell[0], cell[1], ghost);
        }
        scheduleReorder(pv.items, idx);
    }

    private int pendingFreeC = -1, pendingFreeR = -1;
    private PageView pendingFreePage;

    private void scheduleFree(PageView pv, int c, int r) {
        if (pv == pendingFreePage && c == pendingFreeC && r == pendingFreeR) return;
        if (reorderRun != null) ui.removeCallbacks(reorderRun);
        pendingFreePage = pv;
        pendingFreeC = c;
        pendingFreeR = r;
        pendingReorderList = pv.items;
        pendingReorderIdx = -1;
        reorderRun = () -> applyFree(pv, c, r);
        ui.postDelayed(reorderRun, 90);
    }

    /** Leva o "buraco" para (c, r). Se a área tiver um item do mesmo tamanho, os dois trocam de lugar. */
    private void applyFree(PageView pv, int c, int r) {
        if (!dragging) return;
        List<Item> list = pv.items;
        boolean samePage = ghostList == list;
        int oldX = ghost.x, oldY = ghost.y;
        java.util.ArrayList<Item> hit = new java.util.ArrayList<>();
        for (int i = 0; i < list.size() && i < pv.pos.length; i++) {
            Item it = list.get(i);
            int[] p = pv.pos[i];
            if (it == ghost || p == null) continue;
            int iw = Math.min(it.w, Model.COLS), ih = Math.min(it.h, Model.ROWS);
            if (p[0] < c + ghost.w && c < p[0] + iw && p[1] < r + ghost.h && r < p[1] + ih) hit.add(it);
        }
        if (!hit.isEmpty()) {
            Item o = hit.get(0);
            if (hit.size() > 1 || o.w != ghost.w || o.h != ghost.h) return;   // não cabe aqui
            o.x = samePage ? oldX : -1;
            o.y = samePage ? oldY : -1;
        }
        if (!samePage) {
            ghostList.remove(ghost);
            refreshList(ghostList);
            list.add(ghost);
            ghostList = list;
        }
        ghost.x = c;
        ghost.y = r;
        refreshList(list);
    }

    private boolean ghostAt(PageView pv, int[] cell) {
        int gi = pv.items.indexOf(ghost);
        if (gi < 0 || gi >= pv.pos.length || pv.pos[gi] == null) return false;
        int[] p = pv.pos[gi];
        return cell[0] >= p[0] && cell[0] < p[0] + ghost.w && cell[1] >= p[1] && cell[1] < p[1] + ghost.h;
    }

    private void scheduleReorder(List<Item> list, int idx) {
        if (list == pendingReorderList && idx == pendingReorderIdx) return;
        if (reorderRun != null) ui.removeCallbacks(reorderRun);
        pendingFreePage = null;
        pendingReorderList = list;
        pendingReorderIdx = idx;
        reorderRun = () -> applyGhost(list, idx);
        ui.postDelayed(reorderRun, 110);
    }

    private void applyGhost(List<Item> list, int idx) {
        if (!dragging) return;
        if (ghostList == list) {
            int cur = list.indexOf(ghost);
            if (cur == idx) return;
            list.remove(ghost);
            list.add(Ui.clamp(idx, 0, list.size()), ghost);
            refreshList(list);
        } else {
            ghostList.remove(ghost);
            refreshList(ghostList);
            list.add(Ui.clamp(idx, 0, list.size()), ghost);
            ghostList = list;
            refreshList(list);
        }
    }

    private void scheduleEdge(int dir) {
        if (edgeDir == dir) return;
        cancelEdge();
        edgeDir = dir;
        edgeRun = () -> {
            int np = pager.page + dir;
            if (np < 1) return;
            if (np > pageViews.size()) {
                List<Item> lastP = pageViews.get(pageViews.size() - 1).items;
                if (lastP.size() <= (ghostList == lastP ? 1 : 0)) return;
                model.pages.add(model.pages.indexOf(lastP) + 1, new ArrayList<>());
                syncPages();
            }
            pager.snapTo(np, true);
            edgeDir = 0;
            ui.postDelayed(() -> { if (dragging) moveDrag(lastRawX, lastRawY); }, 420);
        };
        ui.postDelayed(edgeRun, 650);
    }

    private void cancelEdge() {
        if (edgeRun != null) ui.removeCallbacks(edgeRun);
        edgeRun = null;
        edgeDir = 0;
    }

    private void hoverFolder(Item occ, View ov) {
        if (folderCand == occ) return;
        clearFolderHover();
        if (reorderRun != null) ui.removeCallbacks(reorderRun);
        pendingReorderList = null;
        pendingReorderIdx = -1;
        folderCand = occ;
        folderCandView = ov;
        folderRun = () -> {
            folderArmed = true;
            if (ov instanceof IconView) ((IconView) ov).setFolderHover(true);
            else ov.animate().scaleX(0.92f).scaleY(0.92f).alpha(0.75f).setDuration(160).start();
        };
        ui.postDelayed(folderRun, 260);
    }

    private void clearFolderHover() {
        if (folderRun != null) ui.removeCallbacks(folderRun);
        if (folderCandView instanceof IconView && folderArmed) ((IconView) folderCandView).setFolderHover(false);
        else if (folderCandView != null && folderArmed) folderCandView.animate().scaleX(1f).scaleY(1f).alpha(1f).setDuration(160).start();
        folderCand = null;
        folderCandView = null;
        folderArmed = false;
    }

    void drop() {
        if (!dragging) return;
        // Mudança de lugar que ainda estava esperando: vale a última posição do dedo
        if (reorderRun != null) {
            ui.removeCallbacks(reorderRun);
            if (!folderArmed && pendingFreePage != null && Model.free) applyFree(pendingFreePage, pendingFreeC, pendingFreeR);
            else if (!folderArmed && pendingReorderList != null && pendingReorderIdx >= 0) applyGhost(pendingReorderList, pendingReorderIdx);
        }
        dragging = false;
        cancelEdge();
        pendingReorderList = null;
        pendingFreePage = null;
        pendingFreeC = pendingFreeR = -1;
        pendingReorderIdx = -1;
        Item landed = dragItem;
        if (folderArmed && folderCand != null) {
            List<Item> hostList = model.listOf(folderCand);
            ghostList.remove(ghost);
            if (folderCand.widgetLike() && hostList != null) {
                ArrayList<Integer> ids = new ArrayList<>(idsOf(folderCand));
                ids.addAll(idsOf(dragItem));
                Item st = Item.stack(ids, folderCand.w, folderCand.h);
                st.cur = ids.size() - 1;
                st.x = folderCand.x;
                st.y = folderCand.y;
                hostList.set(hostList.indexOf(folderCand), st);
                landed = st;
            } else if (folderCand.type == Item.APP && hostList != null) {
                AppInfo a = model.app(folderCand.key);
                Item f = Item.folder(a != null ? a.category : "Pasta", Arrays.asList(folderCand.key, dragItem.key));
                f.x = folderCand.x;
                f.y = folderCand.y;
                hostList.set(hostList.indexOf(folderCand), f);
                landed = f;
            } else {
                folderCand.apps.add(dragItem.key);
                landed = folderCand;
            }
            clearFolderHover();
        } else {
            int gi = ghostList.indexOf(ghost);
            dragItem.x = ghostList == model.dock ? -1 : ghost.x;
            dragItem.y = ghostList == model.dock ? -1 : ghost.y;
            if (gi >= 0) ghostList.set(gi, dragItem);
            else model.pages.get(0).add(dragItem);
        }
        model.normalize();
        model.save();
        refreshAll();
        Item target = landed;
        ImageView dv = dragView;
        dragView = null;
        ui.post(() -> {
            View tv = findView(target);
            if (tv != null && tv.isShown() && tv.getWidth() > 0) {
                View dst = tv instanceof IconView ? ((IconView) tv).img : tv;
                int[] l = new int[2];
                dst.getLocationOnScreen(l);
                tv.setAlpha(0f);
                dv.animate().x(l[0]).y(l[1]).scaleX(1f).scaleY(1f).alpha(1f).setDuration(200)
                    .withEndAction(() -> { tv.setAlpha(1f); overlays.removeView(dv); }).start();
            } else {
                dv.animate().alpha(0f).setDuration(150).withEndAction(() -> overlays.removeView(dv)).start();
            }
        });
        dragItem = null;
        ghost = null;
        ghostList = null;
    }

    View findView(Item it) {
        for (PageView p : pageViews) { View v = p.viewOf(it); if (v != null) return v; }
        return dockView.viewOf(it);
    }

    // ---------- Widgets ----------

    private int pendingWidgetId = -1, pendingW, pendingH;
    private boolean pendingToday;
    private AppWidgetProviderInfo pendingInfo;
    Item pendingStack;          // widget novo vai para esta pilha

    int cellW() { return pageViews.isEmpty() ? screenW / 4 : Math.max(1, pageViews.get(0).cellW); }

    int cellH() { return pageViews.isEmpty() ? Ui.dp(110) : Math.max(1, pageViews.get(0).cellH); }

    /** Widget do Orbe: pede as permissões que ele usa e coloca na página (ou em Hoje). */
    void addOrbeWidget(String kind, int w, int h) {
        ArrayList<String> need = new ArrayList<>();
        for (String p : OrbeWidgets.perms(kind)) if (checkSelfPermission(p) != android.content.pm.PackageManager.PERMISSION_GRANTED) need.add(p);
        if (!need.isEmpty()) requestPermissions(need.toArray(new String[0]), REQ_WIDGET_PERMS);
        Item it = Item.orbe(kind, w, h);
        sheets.closeAll();
        if (pager.page == 0) {
            model.today.add(0, it);
            model.save();
            refreshAll();
        } else addToPage(it);
    }

    void addWidget(AppWidgetProviderInfo info, int w, int h) {
        pendingToday = pager.page == 0;
        pendingInfo = info;
        pendingW = w;
        pendingH = h;
        pendingWidgetId = host.allocateAppWidgetId();
        Bundle opts = new Bundle();
        float d = getResources().getDisplayMetrics().density;
        int wd = Math.round(w * cellW() / d), hd = Math.round(h * cellH() / d);
        opts.putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, wd);
        opts.putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, wd);
        opts.putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, hd);
        opts.putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, hd);
        boolean ok = false;
        try { ok = awm.bindAppWidgetIdIfAllowed(pendingWidgetId, info.getProfile(), info.provider, opts); } catch (Exception ignored) { }
        if (ok) configureOrPlace();
        else {
            Intent i = new Intent(AppWidgetManager.ACTION_APPWIDGET_BIND);
            i.putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, pendingWidgetId);
            i.putExtra(AppWidgetManager.EXTRA_APPWIDGET_PROVIDER, info.provider);
            i.putExtra(AppWidgetManager.EXTRA_APPWIDGET_PROVIDER_PROFILE, info.getProfile());
            i.putExtra(AppWidgetManager.EXTRA_APPWIDGET_OPTIONS, opts);
            startActivityForResult(i, REQ_BIND);
        }
    }

    private void configureOrPlace() {
        boolean optional = (pendingInfo.widgetFeatures & AppWidgetProviderInfo.WIDGET_FEATURE_CONFIGURATION_OPTIONAL) != 0;
        if (pendingInfo.configure != null && !optional) {
            try {
                host.startAppWidgetConfigureActivityForResult(this, pendingWidgetId, 0, REQ_CONFIG, null);
                return;
            } catch (Exception ignored) {
            }
        }
        placeWidget();
    }

    private void placeWidget() {
        Item it = Item.widget(pendingWidgetId, pendingW, pendingH);
        int id = pendingWidgetId;
        pendingWidgetId = -1;
        sheets.closeAll();
        if (pendingStack != null) {
            Item st = pendingStack;
            pendingStack = null;
            List<Item> l = model.listOf(st);
            if (l != null) {
                if (st.type == Item.WIDGET) {
                    Item ns = Item.stack(java.util.Arrays.asList(st.widgetId, id), st.w, st.h);
                    ns.cur = 1;
                    l.set(l.indexOf(st), ns);
                } else {
                    st.ids.add(id);
                    st.cur = st.ids.size() - 1;
                }
                model.save();
                refreshAll();
                return;
            }
        }
        if (pendingToday) {
            model.today.add(0, it);
        } else {
            currentPage().add(0, it);
        }
        model.normalize();
        model.save();
        refreshAll();
    }

    @Override protected void onActivityResult(int req, int res, Intent data) {
        super.onActivityResult(req, res, data);
        if (pendingWidgetId < 0) return;
        if (req == REQ_BIND) {
            if (res == RESULT_OK) configureOrPlace();
            else { host.deleteAppWidgetId(pendingWidgetId); pendingWidgetId = -1; }
        } else if (req == REQ_CONFIG) {
            if (res == RESULT_OK) placeWidget();
            else { host.deleteAppWidgetId(pendingWidgetId); pendingWidgetId = -1; }
        }
    }

    private void dropDeadWidgets() {
        ArrayList<List<Item>> all = new ArrayList<>(model.pages);
        all.add(model.today);
        for (List<Item> l : all) {
            l.removeIf(i -> i.type == Item.WIDGET && awm.getAppWidgetInfo(i.widgetId) == null);
            for (int k = 0; k < l.size(); k++) {
                Item i = l.get(k);
                if (i.type != Item.STACK) continue;
                i.ids.removeIf(id -> awm.getAppWidgetInfo(id) == null);
                if (i.ids.size() == 1) l.set(k, Item.widget(i.ids.get(0), i.w, i.h));
            }
            l.removeIf(i -> i.type == Item.STACK && i.ids.isEmpty());
        }
    }

    @Override public void onRequestPermissionsResult(int req, String[] perms, int[] res) {
        super.onRequestPermissionsResult(req, perms, res);
        if (req == REQ_CONTACTS) sheets.refreshSearch();
        if (req == REQ_WIDGET_PERMS) Weather.refresh(this, true, OrbeWidgets::refreshAll);
    }

    static ViewGroup.LayoutParams match() { return new ViewGroup.LayoutParams(-1, -1); }
}

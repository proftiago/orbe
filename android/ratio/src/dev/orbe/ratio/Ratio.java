package dev.orbe.ratio;

import android.app.Activity;
import android.app.ActivityOptions;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.graphics.Insets;
import android.graphics.Rect;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.view.inputmethod.InputMethodManager;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;
import android.window.OnBackInvokedDispatcher;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Orbe Ratio: launcher em preto e branco com três telas — Root (essencial), Tiles (apps) e Tree (conversas). */
public class Ratio extends Activity {
    static final int REQ_PERMS = 7;

    final Handler ui = new Handler(Looper.getMainLooper());
    final ExecutorService bg = Executors.newSingleThreadExecutor();
    Apps apps;
    Sheet sheet;
    FrameLayout root, overlays;
    Panels panels;
    RootPanel rootPanel;
    TilesPanel tiles;
    TreePanel tree;
    LinearLayout nav, dots;
    int screenW, screenH, topInset, bottomInset;
    boolean loaded;
    private long shownAt, hiddenAt;

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        Ui.init(this);
        TreeStore.init(this);
        Rect bounds = getSystemService(WindowManager.class).getCurrentWindowMetrics().getBounds();
        screenW = bounds.width();
        screenH = bounds.height();
        getWindow().setDecorFitsSystemWindows(false);
        int back = Ui.wallpaper ? (Ui.bg & 0x00FFFFFF) | 0x99000000 : Ui.bg;
        if (Ui.wallpaper) {
            getWindow().addFlags(WindowManager.LayoutParams.FLAG_SHOW_WALLPAPER);
            getWindow().setBackgroundDrawable(new android.graphics.drawable.ColorDrawable(0));
        } else getWindow().getDecorView().setBackgroundColor(Ui.bg);
        WindowInsetsController wic = getWindow().getInsetsController();
        if (wic != null) {
            int light = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
            wic.setSystemBarsAppearance(Ui.light() ? light : 0, light);
        }
        apps = new Apps(this, Ui.dp(40));
        sheet = new Sheet(this);

        root = new FrameLayout(this);
        root.setBackgroundColor(back);
        panels = new Panels(this);
        root.addView(panels, new FrameLayout.LayoutParams(-1, -1));
        rootPanel = new RootPanel(this);
        tiles = new TilesPanel(this);
        tree = new TreePanel(this);
        panels.addView(rootPanel);
        panels.addView(tiles);
        panels.addView(tree);

        // Embaixo: pontinhos das telas e o botão Ratio
        nav = new LinearLayout(this);
        nav.setOrientation(LinearLayout.VERTICAL);
        nav.setGravity(Gravity.CENTER_HORIZONTAL);
        dots = new LinearLayout(this);
        dots.setGravity(Gravity.CENTER);
        for (int i = 0; i < 3; i++) {
            View d = new View(this);
            d.setBackground(Ui.rounded(Ui.fg, 3));
            LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(Ui.dp(5), Ui.dp(5));
            l.leftMargin = l.rightMargin = Ui.dp(4);
            dots.addView(d, l);
        }
        nav.addView(dots, new LinearLayout.LayoutParams(-2, Ui.dp(14)));
        nav.addView(ratioButton(), new LinearLayout.LayoutParams(Ui.dp(52), Ui.dp(52)));
        root.addView(nav, new FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL));

        overlays = new FrameLayout(this);
        root.addView(overlays, new FrameLayout.LayoutParams(-1, -1));
        root.setOnApplyWindowInsetsListener((v, ins) -> {
            Insets s = ins.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            int ime = ins.getInsets(WindowInsets.Type.ime()).bottom;
            topInset = s.top;
            bottomInset = s.bottom;
            nav.setPadding(0, 0, 0, bottomInset + Ui.dp(6));
            rootPanel.setInsets(topInset, bottomInset + Ui.dp(76), ime);
            tiles.setInsets(topInset, bottomInset + Ui.dp(76), ime);
            tree.setInsets(topInset, bottomInset + Ui.dp(76), ime);
            overlays.setPadding(0, 0, 0, ime);
            return WindowInsets.CONSUMED;
        });
        setContentView(root);
        getOnBackInvokedDispatcher().registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::onBack);
        onPanel(1);
        TreeStore.listener = () -> tree.refresh();
        bg.execute(() -> {
            apps.load();
            ui.post(() -> {
                loaded = true;
                tiles.rebuild();
                rootPanel.refresh();
                tree.refresh();
            });
        });
        IntentFilter f = new IntentFilter(Intent.ACTION_TIME_TICK);
        f.addAction(Intent.ACTION_PACKAGE_ADDED);
        f.addAction(Intent.ACTION_PACKAGE_REMOVED);
        registerReceiver(tick, f, Context.RECEIVER_EXPORTED);
        IntentFilter pf = new IntentFilter();
        pf.addAction(Intent.ACTION_PACKAGE_ADDED);
        pf.addAction(Intent.ACTION_PACKAGE_REMOVED);
        pf.addAction(Intent.ACTION_PACKAGE_CHANGED);
        pf.addDataScheme("package");
        registerReceiver(pkgs, pf, Context.RECEIVER_EXPORTED);
        if ("dev.orbe.ratio.TREE".equals(getIntent().getAction())) panels.snapTo(2, false);
    }

    @Override protected void onDestroy() {
        super.onDestroy();
        try { unregisterReceiver(tick); unregisterReceiver(pkgs); } catch (Exception ignored) { }
        TreeStore.listener = null;
    }

    private final BroadcastReceiver tick = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) { rootPanel.refresh(); tiles.tick(); }
    };

    private final BroadcastReceiver pkgs = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) {
            bg.execute(() -> { apps.load(); ui.post(() -> tiles.rebuild()); });
        }
    };

    @Override protected void onResume() {
        super.onResume();
        shownAt = android.os.SystemClock.uptimeMillis();
        if (loaded) {
            rootPanel.refresh();
            tree.refresh();
            bg.execute(() -> { apps.loadUsage(); ui.post(() -> tiles.rebuild()); });
        }
    }

    @Override protected void onStop() {
        super.onStop();
        hiddenAt = android.os.SystemClock.uptimeMillis();
    }

    @Override protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        boolean wasHere = shownAt > hiddenAt;
        hideKeyboard();
        if ("dev.orbe.ratio.TREE".equals(i.getAction())) { sheet.closeAll(); panels.snapTo(2, true); return; }
        if (!Intent.ACTION_MAIN.equals(i.getAction())) return;
        if (sheet.closeAll()) return;
        if (tiles.exitSearch()) return;
        if (wasHere) panels.snapTo(1, true);
    }

    private void onBack() {
        if (sheet.closeTop()) return;
        if (tiles.exitSearch()) return;
        if (panels.page != 1) panels.snapTo(1, true);
    }

    void onPanel(int p) {
        onPanelScroll(p);
        hideKeyboard();
    }

    void onPanelScroll(float pos) {
        int p = Math.round(pos);
        for (int i = 0; i < dots.getChildCount(); i++) dots.getChildAt(i).setAlpha(i == p ? 1f : 0.3f);
    }

    /** Botão Ratio: toque = busca; segurar = menu; deslizar para cima = ajustes dos tiles. */
    private View ratioButton() {
        FrameLayout b = new FrameLayout(this);
        b.setBackground(Ui.rounded(Ui.fg, 26));
        View inner = new View(this);
        inner.setBackground(Ui.rounded(Ui.bg, 9));
        b.addView(inner, new FrameLayout.LayoutParams(Ui.dp(18), Ui.dp(18), Gravity.CENTER));
        float[] st = new float[1];
        boolean[] longDone = new boolean[1];
        Runnable lp = () -> { longDone[0] = true; Ui.haptic(b); ratioMenu(); };
        b.setOnTouchListener((v, e) -> {
            switch (e.getActionMasked()) {
                case android.view.MotionEvent.ACTION_DOWN:
                    st[0] = e.getRawY();
                    longDone[0] = false;
                    b.animate().scaleX(0.9f).scaleY(0.9f).setDuration(90).start();
                    ui.postDelayed(lp, 450);
                    return true;
                case android.view.MotionEvent.ACTION_MOVE:
                    if (st[0] - e.getRawY() > Ui.dp(40) && !longDone[0]) {
                        ui.removeCallbacks(lp);
                        longDone[0] = true;
                        tilesSettings();
                    }
                    return true;
                case android.view.MotionEvent.ACTION_UP:
                case android.view.MotionEvent.ACTION_CANCEL:
                    ui.removeCallbacks(lp);
                    b.animate().scaleX(1f).scaleY(1f).setDuration(120).start();
                    if (!longDone[0] && e.getActionMasked() == android.view.MotionEvent.ACTION_UP) tiles.search();
                    return true;
            }
            return false;
        });
        return b;
    }

    private void ratioMenu() {
        sheet.menu("Ratio", new String[]{"Buscar app", "Novo drawer", "Abrir / fechar todos os drawers", "Tema", "Tiles", "Ajustes"},
            new Runnable[]{() -> tiles.search(), () -> tiles.newDrawer(), () -> { panels.snapTo(1, true); tiles.toggleAll(); },
                this::themeMenu, this::tilesSettings, this::settings});
    }

    void themeMenu() {
        sheet.menu("Tema", new String[]{"Escuro", "Foco (escuro e apagado)", "Claro", "Sol (contraste máximo)",
                Ui.wallpaper ? "Tirar o papel de parede" : "Mostrar o papel de parede (Escuro e Claro)"},
            new Runnable[]{() -> setMode(0), () -> setMode(3), () -> setMode(1), () -> setMode(2),
                () -> { android.content.SharedPreferences sp = getSharedPreferences("ajustes", MODE_PRIVATE);
                    sp.edit().putBoolean("papel", !sp.getBoolean("papel", false)).apply(); recreate(); }});
    }

    void tilesSettings() {
        android.content.SharedPreferences sp = getSharedPreferences("ajustes", MODE_PRIVATE);
        int st = sp.getInt("estiloTile", 0);
        String[] items = new String[TilesPanel.STYLES.length + 2];
        Runnable[] acts = new Runnable[items.length];
        for (int i = 0; i < TilesPanel.STYLES.length; i++) {
            int ii = i;
            items[i] = (i == st ? "● " : "○ ") + "Estilo: " + TilesPanel.STYLES[i];
            acts[i] = () -> { sp.edit().putInt("estiloTile", ii).apply(); tiles.rebuild(); };
        }
        boolean small = sp.getBoolean("tilesPequenos", false), names = sp.getBoolean("nomes", true);
        items[items.length - 2] = small ? "Tiles normais (4 por linha)" : "Tiles pequenos (5 por linha)";
        acts[items.length - 2] = () -> { sp.edit().putBoolean("tilesPequenos", !small).apply(); tiles.rebuild(); };
        items[items.length - 1] = names ? "Esconder nomes dos apps" : "Mostrar nomes dos apps";
        acts[items.length - 1] = () -> { sp.edit().putBoolean("nomes", !names).apply(); tiles.rebuild(); };
        sheet.menu("Tiles", items, acts);
    }

    void expandNotifications() {
        try {
            Object sb = getSystemService("statusbar");
            sb.getClass().getMethod("expandNotificationsPanel").invoke(sb);
        } catch (Throwable t) {
            Su.run("cmd statusbar expand-notifications");
        }
    }

    void hideKeyboard() {
        getSystemService(InputMethodManager.class).hideSoftInputFromWindow(root.getWindowToken(), 0);
    }

    // ---------- Apps ----------

    void launch(Apps.App a, View from) {
        if (a == null) return;
        if (apps.isLocked(a)) { unlock("Abrir " + a.label, () -> start(a, from)); return; }
        start(a, from);
    }

    void start(Apps.App a, View from) {
        try {
            Rect rr = new Rect();
            if (from != null) from.getGlobalVisibleRect(rr);
            Bundle opts = from != null ? ActivityOptions.makeScaleUpAnimation(from, 0, 0, from.getWidth(), from.getHeight()).toBundle() : null;
            apps.la.startMainActivity(a.cn, a.user, from != null ? rr : null, opts);
        } catch (Exception e) {
            Toast.makeText(this, "Não deu para abrir " + a.label, Toast.LENGTH_SHORT).show();
        }
    }

    void appDetails(Apps.App a) {
        try { apps.la.startAppDetailsActivity(a.cn, a.user, null, null); } catch (Exception ignored) { }
    }

    void uninstall(Apps.App a) {
        try { startActivity(new Intent(Intent.ACTION_DELETE, Uri.parse("package:" + a.pkg()))); } catch (Exception ignored) { }
    }

    /** Digital ou PIN antes de abrir um app (ou grupo) trancado. */
    void unlock(String title, Runnable ok) {
        try {
            android.hardware.biometrics.BiometricPrompt p = new android.hardware.biometrics.BiometricPrompt.Builder(this)
                .setTitle(title)
                .setAllowedAuthenticators(android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_WEAK
                    | android.hardware.biometrics.BiometricManager.Authenticators.DEVICE_CREDENTIAL)
                .build();
            p.authenticate(new android.os.CancellationSignal(), getMainExecutor(),
                new android.hardware.biometrics.BiometricPrompt.AuthenticationCallback() {
                    @Override public void onAuthenticationSucceeded(android.hardware.biometrics.BiometricPrompt.AuthenticationResult r) { ok.run(); }
                });
        } catch (Exception e) {
            Toast.makeText(this, "Configure uma digital ou PIN para usar apps trancados", Toast.LENGTH_LONG).show();
        }
    }

    // ---------- Ajustes ----------

    void settings() {
        android.content.SharedPreferences sp = getSharedPreferences("ajustes", MODE_PRIVATE);
        boolean pull = sp.getBoolean("puxarNotificacoes", false), dbl = sp.getBoolean("toqueDuplo", true);
        String[] items = {"Tema", "Tiles (estilo, tamanho, nomes)",
            pull ? "Puxar para baixo: abre as notificações" : "Puxar para baixo: abre/fecha os drawers",
            dbl ? "Toque duplo bloqueia a tela: ligado" : "Toque duplo bloqueia a tela: desligado",
            "Widgets do Root (mostrar os escondidos)", "Acesso às notificações (Tree e música)", "Tela inicial padrão"};
        sheet.menu("Ajustes", items, new Runnable[]{
            this::themeMenu, this::tilesSettings,
            () -> sp.edit().putBoolean("puxarNotificacoes", !pull).apply(),
            () -> sp.edit().putBoolean("toqueDuplo", !dbl).apply(),
            () -> rootPanel.showHidden(),
            () -> startActivity(new Intent(android.provider.Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)),
            () -> startActivity(new Intent(android.provider.Settings.ACTION_HOME_SETTINGS))});
    }

    private void setMode(int m) {
        getSharedPreferences("ajustes", MODE_PRIVATE).edit().putInt("modo", m).apply();
        recreate();
    }

    @Override public void onRequestPermissionsResult(int req, String[] p, int[] res) {
        super.onRequestPermissionsResult(req, p, res);
        Weather.refresh(this, true, () -> rootPanel.refresh());
        rootPanel.refresh();
    }
}

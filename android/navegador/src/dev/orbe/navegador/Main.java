package dev.orbe.navegador;

import android.Manifest;
import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.DownloadManager;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.Outline;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.text.Editable;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.GestureDetector;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewOutlineProvider;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.webkit.CookieManager;
import android.webkit.GeolocationPermissions;
import android.webkit.PermissionRequest;
import android.webkit.URLUtil;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.GridLayout;
import android.widget.HorizontalScrollView;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;
import java.io.File;
import java.io.FileOutputStream;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.HashMap;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * Orbe Navegador para Android (v0.1). Uma Activity só, interface montada em código:
 * página flutuando num cartão arredondado sobre o fundo com a cor do espaço (como no PC),
 * barra embaixo (abas · endereço · menu), gaveta com espaços/atalhos/abas, tela de busca.
 */
public class Main extends Activity {
    // ---- cores (visual Orbe escuro)
    static final int BG = 0xff09090c, CARD = 0xff121217, PILL = 0xff1e1e25, FG = 0xfff4f4f7, DIM = 0xffa0a0ac, FAINT = 0xff6e6e7a, LINE = 0x1affffff, BLUE = 0xff3d8bff;
    static final int MAX_VIVAS = 5;                      // abas com página carregada ao mesmo tempo (as outras recarregam ao voltar)
    static final String DESKTOP_UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36";

    Store st;
    final Extras ex = new Extras(this);       // v0.3: espiada, chat, Brief
    final AdBlock ad = new AdBlock();
    final Handler ui = new Handler(Looper.getMainLooper());
    final LinkedHashMap<Store.Tab, WebView> views = new LinkedHashMap<>(16, 0.75f, true);
    final Map<String, Bitmap> icons = new HashMap<>();
    final Map<WebView, String> pageHosts = new java.util.concurrent.ConcurrentHashMap<>();

    FrameLayout root, page, overlayHost;
    View chrome, progress;
    LinearLayout bar;
    TextView addr, tabsBtn;
    int insTop, insBottom, insIme;
    View fullView; WebChromeClient.CustomViewCallback fullCb;
    ValueCallback<Uri[]> pendingFiles;
    PermissionRequest pendingPerm;
    GeolocationPermissions.Callback pendingGeoCb; String pendingGeoOrigin;

    int dp(float v) { return Math.round(v * getResources().getDisplayMetrics().density); }

    // ================================================================ ciclo de vida
    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().setDecorFitsSystemWindows(false);
        st = new Store(this);
        ad.load(this);
        loadIcons();
        CookieManager.getInstance().setAcceptCookie(true);
        buildUi();
        // Android 13+ (alvo 36): o "voltar" só chega por aqui; onBackPressed não é mais chamado
        getOnBackInvokedDispatcher().registerOnBackInvokedCallback(android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::back);
        if (!handleIntent(getIntent())) showCurrent();
    }
    @Override protected void onNewIntent(Intent i) { super.onNewIntent(i); handleIntent(i); }
    @Override protected void onPause() { super.onPause(); st.save(); CookieManager.getInstance().flush(); for (WebView v : views.values()) v.onPause(); }
    @Override protected void onResume() { super.onResume(); WebView v = curView(); if (v != null) v.onResume(); ui.removeCallbacks(syncLoop); ui.post(syncLoop); }
    @Override protected void onStop() { super.onStop(); ui.removeCallbacks(syncLoop); }

    // ================================================================ sincronização com o PC (Sync.java ↔ celular.py)
    final Runnable syncLoop = new Runnable() { public void run() { syncNow(false); ui.postDelayed(this, 45000); } };
    volatile boolean syncing = false;
    void syncNow(boolean verbose) {
        if (!st.paired() || syncing) return;
        syncing = true;
        final String tok = st.pcToken;
        final long localPins = st.pinsUpdated;
        final org.json.JSONArray myPins = pinsJson();
        org.json.JSONArray tabs0;
        try { tabs0 = Sync.tabsJson(st); } catch (Exception e) { tabs0 = new org.json.JSONArray(); }
        final org.json.JSONArray myTabs = tabs0;
        new Thread(() -> {
            String host = st.pcHost;
            org.json.JSONObject est = null, fila = null;
            String err = null;
            try {
                try { est = Sync.call(host, tok, "/estado", null); }
                catch (Sync.Erro e) { throw e; }
                catch (Exception e) {            // o PC mudou de endereço: procura de novo na rede
                    String h2 = Sync.discover(host);
                    if (h2 == null) throw new Sync.Erro("computador fora da rede");
                    host = h2;
                    est = Sync.call(host, tok, "/estado", null);
                }
                if (localPins > est.optLong("pinsUpdated", 0))
                    Sync.call(host, tok, "/pins", new org.json.JSONObject().put("updated", localPins).put("pins", myPins));
                Sync.call(host, tok, "/abas", new org.json.JSONObject().put("device", Sync.DEVICE).put("tabs", myTabs));
                fila = Sync.call(host, tok, "/fila", null);
            } catch (Sync.Erro e) { err = e.getMessage(); }
            catch (Exception e) { err = "sem conexão"; }
            final String H = host, E = err;
            final org.json.JSONObject EST = est, FILA = fila;
            ui.post(() -> {
                syncing = false;
                if ("desconectado".equals(E)) { st.pcToken = ""; saveSoon(); toast("O computador desconectou este celular"); return; }
                if (E != null) { if (verbose) toast("Não sincronizou: " + E); return; }
                st.pcHost = H;
                applyPc(EST);
                if (FILA != null) {
                    org.json.JSONArray u = FILA.optJSONArray("urls");
                    for (int i = 0; u != null && i < u.length(); i++) openBackground(u.optString(i));
                    if (u != null && u.length() > 0) toast(u.length() == 1 ? "Do computador: " + host(u.optString(0)) : u.length() + " abas do computador");
                }
                if (verbose) toast("Sincronizado com " + st.pcName);
                saveSoon();
            });
        }, "orbe-sync").start();
    }
    org.json.JSONArray pinsJson() {
        org.json.JSONArray a = new org.json.JSONArray();
        try { for (Store.Pin p : st.pins) a.put(new org.json.JSONObject().put("name", p.name).put("url", p.url)); } catch (Exception ignored) { }
        return a;
    }
    void pinsChanged() { st.pinsUpdated = System.currentTimeMillis(); saveSoon(); ui.postDelayed(() -> syncNow(false), 800); }
    void applyPc(org.json.JSONObject e) {
        if (e == null) return;
        st.pcName = e.optString("machine", st.pcName);
        // atalhos: o lado mais novo vence
        long remote = e.optLong("pinsUpdated", 0);
        org.json.JSONArray pins = e.optJSONArray("pins");
        if (pins != null && remote > st.pinsUpdated) {
            st.pins.clear();
            for (int i = 0; i < pins.length(); i++) { org.json.JSONObject p = pins.optJSONObject(i); st.pins.add(new Store.Pin(p.optString("name"), p.optString("url"))); }
            st.pinsUpdated = remote;
        }
        // espaços: mesmos nomes e cores do PC (os que só existem no celular ficam)
        st.pcTabs.clear();
        org.json.JSONArray sp = e.optJSONArray("spaces");
        for (int i = 0; sp != null && i < sp.length(); i++) {
            org.json.JSONObject s = sp.optJSONObject(i);
            String name = s.optString("name");
            Store.Space mine = null;
            for (Store.Space x : st.spaces) if (x.name.equalsIgnoreCase(name)) mine = x;
            if (mine == null) { mine = new Store.Space(name, s.optString("color")); st.spaces.add(mine); }
            if (!s.optString("color").isEmpty()) mine.color = s.optString("color");
            List<String[]> l = new ArrayList<>();
            org.json.JSONArray t = s.optJSONArray("tabs");
            for (int j = 0; t != null && j < t.length(); j++) { org.json.JSONObject x = t.optJSONObject(j); l.add(new String[]{x.optString("url"), x.optString("title")}); }
            st.pcTabs.put(name.toLowerCase(), l);
        }
        st.pcHistory.clear();
        org.json.JSONArray h = e.optJSONArray("history");
        for (int i = 0; h != null && i < h.length(); i++) { org.json.JSONObject x = h.optJSONObject(i); st.pcHistory.add(new String[]{x.optString("url"), x.optString("title")}); }
        paintSpace();
        if (drawerOpen) openDrawer();
        else if (curTab() == null || curTab().url.isEmpty()) showCurrent();
    }
    void connectPc() {
        prompt("Código que aparece no PC (Ajustes › Apps › Celular)", "", code -> {
            toast("Procurando o computador…");
            new Thread(() -> {
                try {
                    String[] r = Sync.pair(st.pcHost, code);
                    ui.post(() -> { st.pcHost = r[0]; st.pcToken = r[1]; st.pcName = r[2]; st.save(); toast("Conectado a " + r[2]); syncNow(true); });
                } catch (Exception ex) {
                    String m = ex instanceof Sync.Erro ? ex.getMessage() : "Não deu para conectar";
                    ui.post(() -> toast(m));
                }
            }, "orbe-parear").start();
        });
    }
    void openOnPc(String url) {
        new Thread(() -> {
            try { Sync.call(st.pcHost, st.pcToken, "/abrir", new org.json.JSONObject().put("url", url)); ui.post(() -> toast("Aberto no computador")); }
            catch (Exception e) { ui.post(() -> toast("O computador não respondeu")); }
        }).start();
    }

    boolean handleIntent(Intent i) {
        if (i == null) return false;
        String url = null;
        if (Intent.ACTION_VIEW.equals(i.getAction()) && i.getData() != null) url = i.getData().toString();
        else if (Intent.ACTION_WEB_SEARCH.equals(i.getAction())) url = resolve(i.getStringExtra("query"));
        else if (Intent.ACTION_SEND.equals(i.getAction())) url = resolve(i.getStringExtra(Intent.EXTRA_TEXT));
        if (url == null) return false;
        openNewTab(url);
        openedFromIntent.add(curTab());      // voltar nesta aba devolve ao app que mandou o link
        return true;
    }

    // ================================================================ interface
    // v0.4.2: uma barra flutuante só (‹ · endereço · abas · ⋯), como o Safari/Arc atuais; faixa de status com a cor do site
    ImageView reloadBtn, backBtn, fwdBtn, shareBtn, moreBtn, lockIc;
    FrameLayout pillWrap;
    View statusBg;
    boolean loading = false;
    int barH() { return dp(10 + 48 + 10); }

    void buildUi() {
        root = new FrameLayout(this);
        root.setBackgroundColor(BG);
        chrome = new View(this);
        root.addView(chrome, new FrameLayout.LayoutParams(-1, -1));
        statusBg = new View(this);
        statusBg.setBackgroundColor(BG);
        root.addView(statusBg, new FrameLayout.LayoutParams(-1, 0, Gravity.TOP));

        // a página: largura inteira, cantos de baixo arredondados
        page = new FrameLayout(this);
        page.setBackgroundColor(CARD);
        page.setClipToOutline(true);
        page.setOutlineProvider(new ViewOutlineProvider() {
            @Override public void getOutline(View v, Outline o) { o.setRoundRect(0, -dp(30), v.getWidth(), v.getHeight(), dp(26)); }
        });
        root.addView(page, new FrameLayout.LayoutParams(-1, -1));

        bar = new LinearLayout(this);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setPadding(dp(6), dp(10), dp(6), dp(10));

        backBtn = icon("back", FG, 24);
        backBtn.setBackground(ripple());
        bar.addView(backBtn, new LinearLayout.LayoutParams(dp(48), dp(48)));
        backBtn.setOnClickListener(v -> { WebView w = curView(); if (w != null && w.canGoBack()) w.goBack(); });
        backBtn.setOnLongClickListener(v -> { WebView w = curView(); if (w != null && w.canGoForward()) w.goForward(); return true; });

        // pílula do endereço: [cadeado + site] centralizados, recarregar à direita
        pillWrap = new FrameLayout(this);
        pillWrap.setBackground(round(PILL, dp(24), LINE));
        pillWrap.setElevation(dp(3));
        pillWrap.setClipToOutline(true);
        pillWrap.setOutlineProvider(new ViewOutlineProvider() {
            @Override public void getOutline(View v, Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), dp(24)); }
        });
        LinearLayout mid = new LinearLayout(this);
        mid.setGravity(Gravity.CENTER_VERTICAL);
        lockIc = icon("lock", DIM, 14);
        mid.addView(lockIc, new LinearLayout.LayoutParams(dp(16), dp(16)));
        addr = new TextView(this);
        addr.setTextColor(FG); addr.setTextSize(15);
        addr.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        addr.setSingleLine(true); addr.setEllipsize(TextUtils.TruncateAt.END);
        addr.setPadding(dp(6), 0, 0, 0);
        mid.addView(addr, new LinearLayout.LayoutParams(-2, -2));
        FrameLayout.LayoutParams ml = new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER);
        ml.setMargins(dp(40), 0, dp(40), 0);
        pillWrap.addView(mid, ml);
        reloadBtn = icon("reload", DIM, 18);
        pillWrap.addView(reloadBtn, new FrameLayout.LayoutParams(dp(42), -1, Gravity.END));
        reloadBtn.setOnClickListener(v -> { WebView w = curView(); if (w == null) return; if (loading) w.stopLoading(); else w.reload(); });
        progress = new View(this);
        progress.setBackground(new GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT, new int[]{BLUE, 0xff8ab8ff}));
        progress.setVisibility(View.GONE);
        pillWrap.addView(progress, new FrameLayout.LayoutParams(0, dp(2.5f), Gravity.BOTTOM));
        LinearLayout.LayoutParams pwl = new LinearLayout.LayoutParams(0, dp(48), 1); pwl.setMargins(dp(4), 0, dp(4), 0);
        bar.addView(pillWrap, pwl);

        tabsBtn = new TextView(this);
        tabsBtn.setGravity(Gravity.CENTER);
        tabsBtn.setTextColor(FG); tabsBtn.setTextSize(12);
        tabsBtn.setTypeface(Typeface.create("sans-serif-medium", Typeface.BOLD));
        tabsBtn.setIncludeFontPadding(false);
        GradientDrawable tb = new GradientDrawable(); tb.setCornerRadius(dp(7)); tb.setStroke(dp(2), FG);
        tabsBtn.setBackground(tb);
        FrameLayout tabsCell = new FrameLayout(this);
        tabsCell.setBackground(ripple());
        tabsCell.addView(tabsBtn, new FrameLayout.LayoutParams(dp(24), dp(24), Gravity.CENTER));
        bar.addView(tabsCell, new LinearLayout.LayoutParams(dp(48), dp(48)));
        tabsCell.setOnClickListener(v -> openDrawer());
        tabsCell.setOnLongClickListener(v -> { openCommand(true); return true; });

        moreBtn = icon("dots", FG, 22);
        moreBtn.setBackground(ripple());
        bar.addView(moreBtn, new LinearLayout.LayoutParams(dp(48), dp(48)));
        moreBtn.setOnClickListener(v -> openMenu());
        // fwd/share continuam existindo (menu), só fora da barra
        fwdBtn = new ImageView(this); shareBtn = new ImageView(this);
        root.addView(bar, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));

        // toque no endereço: busca; deslizar para os lados: troca de aba; segurar: copia o link
        GestureDetector gd = new GestureDetector(this, new GestureDetector.SimpleOnGestureListener() {
            @Override public boolean onDown(MotionEvent e) { return true; }
            @Override public boolean onSingleTapUp(MotionEvent e) { openCommand(false); return true; }
            @Override public void onLongPress(MotionEvent e) { Store.Tab t = st.space().current(); if (t != null && !t.url.isEmpty()) copy(t.url, "Link copiado"); }
            @Override public boolean onFling(MotionEvent a, MotionEvent b, float vx, float vy) {
                if (Math.abs(vx) < Math.abs(vy) || Math.abs(vx) < 600) return false;
                switchTab(vx < 0 ? 1 : -1); return true;
            }
        });
        pillWrap.setOnTouchListener((v, e) -> gd.onTouchEvent(e));

        overlayHost = new FrameLayout(this);
        overlayHost.setTranslationZ(dp(40));
        root.addView(overlayHost, new FrameLayout.LayoutParams(-1, -1));

        root.setOnApplyWindowInsetsListener((v, ins) -> {
            insTop = ins.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout()).top;
            insBottom = ins.getInsets(WindowInsets.Type.systemBars()).bottom;
            insIme = ins.getInsets(WindowInsets.Type.ime()).bottom;
            layoutChrome();
            return WindowInsets.CONSUMED;
        });
        setContentView(root);
        paintSpace();
    }

    void layoutChrome() {
        bar.setPadding(dp(6), dp(10), dp(6), dp(10) + insBottom);
        FrameLayout.LayoutParams sl = (FrameLayout.LayoutParams) statusBg.getLayoutParams();
        sl.height = insTop; statusBg.setLayoutParams(sl);
        FrameLayout.LayoutParams pl = (FrameLayout.LayoutParams) page.getLayoutParams();
        pl.setMargins(0, insTop, 0, insBottom + barH());
        page.setLayoutParams(pl);
        for (int i = 0; i < overlayHost.getChildCount(); i++) overlayHost.getChildAt(i).requestLayout();
        overlayHost.setPadding(0, insTop, 0, Math.max(insBottom, insIme));
    }

    /** Faixa da barra de status com a cor do site (meta theme-color, senão o fundo da página). */
    int siteColor = 0;
    void tintStatus(int c) {
        siteColor = c;
        int from = ((android.graphics.drawable.ColorDrawable) statusBg.getBackground()).getColor();
        int to = c == 0 ? BG : (0xff000000 | c);
        android.animation.ValueAnimator va = android.animation.ValueAnimator.ofArgb(from, to);
        va.setDuration(220);
        va.addUpdateListener(a -> statusBg.setBackgroundColor((int) a.getAnimatedValue()));
        va.start();
        boolean claro = Color.luminance(to) > 0.5f;
        WindowInsetsController ic = getWindow().getInsetsController();
        if (ic != null) ic.setSystemBarsAppearance(claro ? WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS : 0, WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS);
    }
    static final String JS_COR = "(function(){var m=document.querySelector('meta[name=\"theme-color\"]:not([media]),meta[name=\"theme-color\"][media*=\"dark\"],meta[name=\"theme-color\"]');"
        + "var c=m&&m.content;if(!c){var e=document.elementFromPoint(innerWidth/2,2)||document.body;while(e){var b=getComputedStyle(e).backgroundColor;if(b&&b!='rgba(0, 0, 0, 0)'&&b!='transparent'){c=b;break}e=e.parentElement}}"
        + "if(!c)c=getComputedStyle(document.body).backgroundColor;var d=document.createElement('div');d.style.color=c;document.body.appendChild(d);var r=getComputedStyle(d).color;d.remove();return r})()";
    void readSiteColor(WebView w) {
        if (w == null || tabOf(w) != curTab()) return;
        w.evaluateJavascript(JS_COR, r -> {
            if (tabOf(w) != curTab() || r == null) return;
            java.util.regex.Matcher m = java.util.regex.Pattern.compile("rgba?\\((\\d+),\\s*(\\d+),\\s*(\\d+)(?:,\\s*([\\d.]+))?").matcher(r);
            if (!m.find()) { tintStatus(0xffffff); return; }
            if (m.group(4) != null && Float.parseFloat(m.group(4)) < 0.5f) { tintStatus(0xffffff); return; }
            tintStatus(Color.rgb(Integer.parseInt(m.group(1)), Integer.parseInt(m.group(2)), Integer.parseInt(m.group(3))));
        });
    }

    /** Fundo com a cor do espaço (degradê suave por cima do preto), igual ao navegador do PC. */
    void paintSpace() {
        int[] c = Store.COLORS.get(st.space().color);
        int a = c == null ? BG : blend(BG, c[0], 0.26f), z = c == null ? BG : blend(BG, c[1], 0.12f);
        GradientDrawable g = new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, new int[]{a, BG, z});
        chrome.setBackground(g);
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        tabsBtn.setText(String.valueOf(st.space().tabs.size()));
    }
    static int blend(int base, int c, float k) {
        int r = Math.round(Color.red(base) * (1 - k) + Color.red(c) * k), g = Math.round(Color.green(base) * (1 - k) + Color.green(c) * k), b = Math.round(Color.blue(base) * (1 - k) + Color.blue(c) * k);
        return Color.rgb(r, g, b);
    }
    static GradientDrawable round(int color, int radius, int stroke) {
        GradientDrawable d = new GradientDrawable();
        d.setColor(color); d.setCornerRadius(radius);
        if (stroke != 0) d.setStroke(1, stroke);
        return d;
    }
    android.graphics.drawable.Drawable ripple() {
        return new android.graphics.drawable.RippleDrawable(android.content.res.ColorStateList.valueOf(0x26ffffff), null, null);
    }
    /** Botão com ícone vetorial (sizeDp = tamanho do desenho; o toque ocupa a célula inteira). */
    ImageView icon(String name, int color, int sizeDp) {
        ImageView iv = new ImageView(this);
        Ic d = new Ic(name, color);
        d.size = dp(sizeDp);
        iv.setImageDrawable(d);
        iv.setScaleType(ImageView.ScaleType.CENTER);
        iv.setTag(sizeDp);
        return iv;
    }
    void setIc(ImageView iv, String name, int color, int sizeDp) { Ic d = new Ic(name, color); d.size = dp(sizeDp); iv.setImageDrawable(d); }
    /** Ícone para pôr ao lado de um texto (setCompoundDrawablesRelative). */
    Ic inline(String name, int color, int sizeDp) {
        Ic d = new Ic(name, color, 2f, false);
        d.setBounds(0, 0, dp(sizeDp), dp(sizeDp));
        return d;
    }
    TextView iconBtn(String glyph) {
        TextView t = new TextView(this);
        if ("✕".equals(glyph)) {
            t.setForeground(new android.graphics.drawable.InsetDrawable(new Ic("close", FG), dp(11)));
        } else {
            t.setText(glyph); t.setTextColor(FG); t.setTextSize(20); t.setGravity(Gravity.CENTER);
        }
        return t;
    }
    TextView label(String s, float size, int color, boolean bold) {
        TextView t = new TextView(this);
        t.setText(s); t.setTextSize(size); t.setTextColor(color);
        if (bold) t.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        t.setSingleLine(true); t.setEllipsize(TextUtils.TruncateAt.END);
        return t;
    }

    // ================================================================ abas
    Store.Tab curTab() { return st.space().current(); }
    WebView curView() { Store.Tab t = curTab(); return t == null ? null : views.get(t); }

    void openNewTab(String url) {
        Store.Space s = st.space();
        Store.Tab t = new Store.Tab(url == null ? "" : url, "");
        int at = s.tabs.isEmpty() ? 0 : Math.min(s.tabs.size(), s.active + 1);
        s.tabs.add(at, t);
        s.active = at;
        showCurrent();
        saveSoon();
    }
    void closeTab(Store.Space s, Store.Tab t) {
        int i = s.tabs.indexOf(t);
        if (i < 0) return;
        WebView v = views.remove(t);
        if (v != null) destroy(v);
        s.tabs.remove(i);
        if (s.active >= s.tabs.size()) s.active = s.tabs.size() - 1;
        if (s.active < 0) s.active = 0;
        if (s == st.space()) showCurrent();
        saveSoon();
    }
    void switchTab(int d) {
        Store.Space s = st.space();
        if (s.tabs.size() < 2) return;
        s.active = (s.active + d + s.tabs.size()) % s.tabs.size();
        page.setTranslationX(-d * dp(40)); page.setAlpha(0.6f);
        page.animate().translationX(0).alpha(1).setDuration(180).start();
        showCurrent();
    }
    void switchSpace(int k) {
        if (k < 0 || k >= st.spaces.size() || k == st.cur) return;
        st.cur = k;
        paintSpace();
        showCurrent();
        saveSoon();
    }

    /** Mostra a aba ativa do espaço: página do site, ou a tela inicial (aba vazia). */
    void showCurrent() {
        snap();
        Store.Tab t = curTab();
        page.removeAllViews();
        progress.setVisibility(View.GONE);
        loading = false;
        if (t == null || t.url.isEmpty()) {
            page.addView(startView(), new FrameLayout.LayoutParams(-1, -1));
            addr.setText("Pesquisar");
            addr.setTextColor(DIM);
            setIc(lockIc, "search", DIM, 15);
            tintStatus(0);
            updateNav();
        } else {
            WebView v = views.get(t);
            if (v == null) {
                v = makeView(t);
                views.put(t, v);
                v.loadUrl(t.url);
                trimViews();
            }
            if (v.getParent() != null) ((ViewGroup) v.getParent()).removeView(v);
            page.addView(v, new FrameLayout.LayoutParams(-1, -1));
            v.onResume();
            t.seen = System.currentTimeMillis();
            updateBar(t);
            readSiteColor(v);
        }
        tabsBtn.setText(String.valueOf(st.space().tabs.size()));
    }
    void trimViews() {
        Store.Tab cur = curTab();
        Iterator<Map.Entry<Store.Tab, WebView>> it = views.entrySet().iterator();
        while (views.size() > MAX_VIVAS && it.hasNext()) {
            Map.Entry<Store.Tab, WebView> e = it.next();
            if (e.getKey() == cur) continue;
            destroy(e.getValue());
            it.remove();
        }
    }
    void destroy(WebView v) {
        pageHosts.remove(v);
        if (v.getParent() != null) ((ViewGroup) v.getParent()).removeView(v);
        v.stopLoading(); v.destroy();
    }
    void updateBar(Store.Tab t) {
        String h = host(t.url);
        addr.setText(h.isEmpty() ? (t.title.isEmpty() ? t.url : t.title) : h);
        addr.setTextColor(FG);
        boolean seguro = t.url.startsWith("https:");
        setIc(lockIc, seguro ? "lock" : "globe", seguro ? DIM : 0xffffb340, 14);
        updateNav();
    }
    /** Liga/desliga ‹ › e compartilhar conforme a aba; recarregar vira ✕ enquanto carrega. */
    void updateNav() {
        WebView v = curView();
        Store.Tab t = curTab();
        boolean web = t != null && !t.url.isEmpty();
        backBtn.setAlpha(v != null && v.canGoBack() ? 1f : 0.3f);
        fwdBtn.setAlpha(v != null && v.canGoForward() ? 1f : 0.3f);
        shareBtn.setAlpha(web ? 1f : 0.3f);
        reloadBtn.setVisibility(web ? View.VISIBLE : View.INVISIBLE);
        setIc(reloadBtn, loading ? "close" : "reload", DIM, loading ? 15 : 18);
        tabsBtn.setText(String.valueOf(st.space().tabs.size()));
    }

    // ---- miniaturas das abas (para a grade de abas)
    final Map<Store.Tab, Bitmap> thumbs = new java.util.WeakHashMap<>();
    void snap() {
        if (page == null || page.getChildCount() == 0 || !(page.getChildAt(0) instanceof WebView)) return;
        WebView v = (WebView) page.getChildAt(0);
        Store.Tab t = tabOf(v);
        if (t == null || v.getWidth() == 0 || v.getHeight() == 0) return;
        try {
            float k = 0.42f;
            int w = Math.round(v.getWidth() * k), h = Math.round(Math.min(v.getHeight(), v.getWidth() * 1.25f) * k);
            Bitmap b = Bitmap.createBitmap(w, h, Bitmap.Config.RGB_565);
            android.graphics.Canvas c = new android.graphics.Canvas(b);
            c.scale(k, k);
            c.translate(-v.getScrollX(), -v.getScrollY());
            v.draw(c);
            thumbs.put(t, b);
        } catch (Throwable ignored) { }
    }
    static String host(String url) {
        try { String h = Uri.parse(url).getHost(); return h == null ? "" : h.replaceFirst("^www\\.", ""); } catch (Exception e) { return ""; }
    }

    // ================================================================ a WebView de cada aba
    @SuppressLint("SetJavaScriptEnabled")
    WebView makeView(Store.Tab t) {
        WebView v = new WebView(this);
        v.setBackgroundColor(Color.WHITE);
        WebSettings s = v.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setSupportMultipleWindows(true);
        s.setJavaScriptCanOpenWindowsAutomatically(true);
        s.setLoadWithOverviewMode(true);
        s.setUseWideViewPort(true);
        s.setBuiltInZoomControls(true); s.setDisplayZoomControls(false);
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE);
        s.setGeolocationEnabled(true);
        if (st.desktop) s.setUserAgentString(DESKTOP_UA);
        CookieManager.getInstance().setAcceptThirdPartyCookies(v, true);

        v.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView w, WebResourceRequest r) {
                String u = r.getUrl().toString();
                if (u.startsWith("http:") || u.startsWith("https:") || u.startsWith("about:") || u.startsWith("data:") || u.startsWith("blob:")) return false;
                // intent://, mailto:, tel:, whatsapp:… → app do sistema
                try {
                    Intent i = u.startsWith("intent:") ? Intent.parseUri(u, Intent.URI_INTENT_SCHEME) : new Intent(Intent.ACTION_VIEW, Uri.parse(u));
                    i.addCategory(Intent.CATEGORY_BROWSABLE); i.setComponent(null); i.setSelector(null);
                    startActivity(i);
                } catch (Exception e) {
                    try {
                        Intent i = Intent.parseUri(u, Intent.URI_INTENT_SCHEME);
                        String fb = i.getStringExtra("browser_fallback_url");
                        if (fb != null) w.loadUrl(fb);
                    } catch (Exception ignored) { }
                }
                return true;
            }
            @Override public WebResourceResponse shouldInterceptRequest(WebView w, WebResourceRequest r) {
                if (!st.adblock || r.isForMainFrame()) return null;
                if (ad.shouldBlock(r.getUrl().getHost(), pageHosts.get(w))) { ad.blocked++; return AdBlock.empty(); }
                return null;
            }
            @Override public void onPageStarted(WebView w, String url, Bitmap fav) {
                pageHosts.put(w, url == null ? "" : String.valueOf(Uri.parse(url).getHost()));
                Store.Tab tab = tabOf(w);
                if (tab != null) { tab.url = url; if (tab == curTab()) { loading = true; updateBar(tab); progress.setVisibility(View.VISIBLE); } }
            }
            @Override public void doUpdateVisitedHistory(WebView w, String url, boolean reload) { if (tabOf(w) == curTab()) updateNav(); }
            @Override public void onPageCommitVisible(WebView w, String url) { hideAdSlots(w); readSiteColor(w); }
            @Override public void onPageFinished(WebView w, String url) {
                hideAdSlots(w);
                Store.Tab tab = tabOf(w);
                if (tab == null) return;
                tab.url = url;
                if (w.getTitle() != null) tab.title = w.getTitle();
                st.visit(url, tab.title);
                if (tab == curTab()) { loading = false; updateBar(tab); progress.setVisibility(View.GONE); readSiteColor(w); }
                saveSoon();
            }
        });
        v.setWebChromeClient(new WebChromeClient() {
            @Override public void onProgressChanged(WebView w, int p) {
                if (tabOf(w) != curTab()) return;
                FrameLayout.LayoutParams l = (FrameLayout.LayoutParams) progress.getLayoutParams();
                l.width = (int) (pillWrap.getWidth() * Math.max(8, p) / 100f);
                progress.setLayoutParams(l);
                progress.setVisibility(p >= 100 ? View.GONE : View.VISIBLE);
                boolean was = loading; loading = p < 100;
                if (was != loading) updateNav();
            }
            @Override public void onReceivedTitle(WebView w, String title) { Store.Tab tab = tabOf(w); if (tab != null) tab.title = title; }
            @Override public void onReceivedIcon(WebView w, Bitmap icon) {
                String h = host(w.getUrl());
                Bitmap old = icons.get(h);
                if (!h.isEmpty() && icon != null && (old == null || old.getWidth() < icon.getWidth())) { icons.put(h, icon); saveIcon(h, icon); }
            }
            @Override public boolean onCreateWindow(WebView w, boolean dialog, boolean gesture, android.os.Message msg) {
                // target=_blank / window.open: nova aba (a página recebe a nova WebView)
                Store.Space sp = st.space();
                Store.Tab nt = new Store.Tab("", "");
                int at = Math.min(sp.tabs.size(), sp.active + 1);
                sp.tabs.add(at, nt);
                WebView nv = makeView(nt);
                views.put(nt, nv);
                sp.active = at;
                nt.url = "about:blank";
                showCurrent();
                ((WebView.WebViewTransport) msg.obj).setWebView(nv);
                msg.sendToTarget();
                return true;
            }
            @Override public void onCloseWindow(WebView w) { Store.Tab tab = tabOf(w); if (tab != null) closeTab(st.space(), tab); }
            @Override public void onPermissionRequest(PermissionRequest r) { ui.post(() -> askPermission(r)); }
            @Override public void onGeolocationPermissionsShowPrompt(String origin, GeolocationPermissions.Callback cb) {
                if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED) { cb.invoke(origin, true, false); return; }
                pendingGeoCb = cb; pendingGeoOrigin = origin;
                requestPermissions(new String[]{Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION}, 21);
            }
            @Override public boolean onShowFileChooser(WebView w, ValueCallback<Uri[]> cb, FileChooserParams p) {
                if (pendingFiles != null) pendingFiles.onReceiveValue(null);
                pendingFiles = cb;
                try { startActivityForResult(p.createIntent(), 42); } catch (ActivityNotFoundException e) { pendingFiles = null; return false; }
                return true;
            }
            @Override public void onShowCustomView(View view, CustomViewCallback cb) {
                fullView = view; fullCb = cb;
                root.addView(view, new FrameLayout.LayoutParams(-1, -1));
                WindowInsetsController c = getWindow().getInsetsController();
                if (c != null) { c.hide(WindowInsets.Type.systemBars()); c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE); }
            }
            @Override public void onHideCustomView() { exitFullscreen(); }
        });
        v.setDownloadListener((url, ua, cd, mime, len) -> download(url, ua, cd, mime));
        v.setOnLongClickListener(x -> longPress((WebView) x));
        return v;
    }
    static final String AD_CSS = ".adsbygoogle,ins.adsbygoogle,[id^=\\\"google_ads\\\"],[id^=\\\"div-gpt-ad\\\"],iframe[src*=\\\"doubleclick\\\"],iframe[src*=\\\"googlesyndication\\\"],"
        + ".ad-container,.ad-slot,.advertisement,[data-ad-slot],[aria-label=\\\"Publicidade\\\"],[aria-label=\\\"Advertisement\\\"],"
        + "[class*=\\\"publicidade\\\"],[id*=\\\"publicidade\\\"],[class*=\\\"tag-manager-publicidade\\\"]{display:none !important}";
    void hideAdSlots(WebView w) {
        if (!st.adblock || w == null) return;
        w.evaluateJavascript("(function(){if(document.getElementById('__orbeAds'))return;var s=document.createElement('style');s.id='__orbeAds';"
            + "s.textContent=\"" + AD_CSS + "\";(document.head||document.documentElement).appendChild(s)})()", null);
    }
    Store.Tab tabOf(WebView w) {
        for (Map.Entry<Store.Tab, WebView> e : views.entrySet()) if (e.getValue() == w) return e.getKey();
        return null;
    }
    void exitFullscreen() {
        if (fullView == null) return;
        root.removeView(fullView);
        fullView = null;
        if (fullCb != null) fullCb.onCustomViewHidden();
        fullCb = null;
        WindowInsetsController c = getWindow().getInsetsController();
        if (c != null) c.show(WindowInsets.Type.systemBars());
    }

    // ---- câmera/microfone (Meet), localização, arquivos
    void askPermission(PermissionRequest r) {
        List<String> need = new ArrayList<>();
        for (String res : r.getResources()) {
            if (PermissionRequest.RESOURCE_VIDEO_CAPTURE.equals(res)) need.add(Manifest.permission.CAMERA);
            if (PermissionRequest.RESOURCE_AUDIO_CAPTURE.equals(res)) need.add(Manifest.permission.RECORD_AUDIO);
        }
        List<String> missing = new ArrayList<>();
        for (String p : need) if (checkSelfPermission(p) != PackageManager.PERMISSION_GRANTED) missing.add(p);
        if (missing.isEmpty()) { r.grant(r.getResources()); return; }
        pendingPerm = r;
        requestPermissions(missing.toArray(new String[0]), 20);
    }
    @Override public void onRequestPermissionsResult(int code, String[] perms, int[] res) {
        boolean ok = res.length > 0;
        for (int g : res) ok &= g == PackageManager.PERMISSION_GRANTED;
        if (code == 20 && pendingPerm != null) { if (ok) pendingPerm.grant(pendingPerm.getResources()); else pendingPerm.deny(); pendingPerm = null; }
        if (code == 21 && pendingGeoCb != null) { pendingGeoCb.invoke(pendingGeoOrigin, ok, false); pendingGeoCb = null; }
    }
    @Override protected void onActivityResult(int code, int result, Intent data) {
        if (code == 42 && pendingFiles != null) {
            pendingFiles.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(result, data));
            pendingFiles = null;
            return;
        }
        super.onActivityResult(code, result, data);
    }
    void download(String url, String ua, String cd, String mime) {
        try {
            String name = URLUtil.guessFileName(url, cd, mime);
            DownloadManager.Request r = new DownloadManager.Request(Uri.parse(url));
            r.setMimeType(mime);
            r.addRequestHeader("User-Agent", ua);
            String ck = CookieManager.getInstance().getCookie(url);
            if (ck != null) r.addRequestHeader("Cookie", ck);
            r.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED);
            r.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, name);
            ((DownloadManager) getSystemService(DOWNLOAD_SERVICE)).enqueue(r);
            toast("Baixando " + name);
        } catch (Exception e) { toast("Não deu para baixar"); }
    }

    // ---- segurar um link ou imagem
    boolean longPress(WebView v) {
        WebView.HitTestResult h = v.getHitTestResult();
        int type = h.getType();
        String extra = h.getExtra();
        if (extra == null) return false;
        List<Object[]> items = new ArrayList<>();
        if (type == WebView.HitTestResult.SRC_ANCHOR_TYPE || type == WebView.HitTestResult.SRC_IMAGE_ANCHOR_TYPE) {
            String link = extra;
            if (type == WebView.HitTestResult.SRC_IMAGE_ANCHOR_TYPE) {
                android.os.Message m = ui.obtainMessage();
                v.requestFocusNodeHref(m);
                String href = m.getData().getString("url");
                if (href != null) link = href;
            }
            final String L = link;
            items.add(new Object[]{"eye", "Espiar (abre por cima)", (Runnable) () -> ex.peek(L)});
            items.add(new Object[]{"plus", "Abrir em nova aba", (Runnable) () -> openBackground(L)});
            items.add(new Object[]{"copy", "Copiar link", (Runnable) () -> copy(L, "Link copiado")});
            items.add(new Object[]{"share", "Compartilhar", (Runnable) () -> share(L)});
            sheet(host(L), items);
            return true;
        }
        if (type == WebView.HitTestResult.IMAGE_TYPE) {
            items.add(new Object[]{"plus", "Abrir imagem em nova aba", (Runnable) () -> openBackground(extra)});
            items.add(new Object[]{"download", "Baixar imagem", (Runnable) () -> download(extra, v.getSettings().getUserAgentString(), null, null)});
            items.add(new Object[]{"copy", "Copiar endereço da imagem", (Runnable) () -> copy(extra, "Endereço copiado")});
            sheet("Imagem", items);
            return true;
        }
        return false;
    }
    void openBackground(String url) {
        Store.Space s = st.space();
        s.tabs.add(Math.min(s.tabs.size(), s.active + 1), new Store.Tab(url, host(url)));
        tabsBtn.setText(String.valueOf(s.tabs.size()));
        toast("Aberta em nova aba");
        saveSoon();
    }

    // ================================================================ tela inicial (aba vazia): saudação, busca, favoritos, recentes
    View startView() {
        ScrollView sv = new ScrollView(this);
        sv.setBackgroundColor(CARD);
        sv.setVerticalScrollBarEnabled(false);
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(dp(20), dp(52), dp(20), dp(28));

        int hr = java.util.Calendar.getInstance().get(java.util.Calendar.HOUR_OF_DAY);
        TextView dia = label(new SimpleDateFormat("EEEE, d 'de' MMMM", new Locale("pt", "BR")).format(new Date()).toUpperCase(new Locale("pt", "BR")), 11.5f, FAINT, true);
        dia.setLetterSpacing(0.08f);
        col.addView(dia, new LinearLayout.LayoutParams(-1, -2));
        TextView oi = label(hr < 5 ? "Boa noite" : hr < 12 ? "Bom dia" : hr < 18 ? "Boa tarde" : "Boa noite", 32, FG, true);
        LinearLayout.LayoutParams ol = new LinearLayout.LayoutParams(-1, -2); ol.topMargin = dp(4);
        col.addView(oi, ol);

        // busca
        TextView busca = label("Pesquisar ou digitar endereço", 15.5f, DIM, false);
        busca.setCompoundDrawablesRelative(inline("search", DIM, 19), null, null, null);
        busca.setCompoundDrawablePadding(dp(12));
        busca.setBackground(round(PILL, dp(27), LINE));
        busca.setPadding(dp(18), 0, dp(18), 0);
        busca.setGravity(Gravity.CENTER_VERTICAL);
        busca.setElevation(dp(2));
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(-1, dp(54)); bl.setMargins(0, dp(24), 0, 0);
        col.addView(busca, bl);
        busca.setOnClickListener(v -> openCommand(false));

        if (st.paired()) {
            LinearLayout chipsRow = new LinearLayout(this);
            chipsRow.addView(chip("sun", "Brief de hoje", v -> ex.brief()));
            View gap = new View(this); chipsRow.addView(gap, new LinearLayout.LayoutParams(dp(8), 1));
            chipsRow.addView(chip("sparkle", "Chat com a IA", v -> ex.chat()));
            LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(-2, -2); cl.topMargin = dp(12);
            col.addView(chipsRow, cl);
        }

        if (!st.pins.isEmpty()) {
            col.addView(section("Favoritos"));
            col.addView(pinGrid(false), new LinearLayout.LayoutParams(-1, -2));
        }

        // recentes (histórico deste celular, mais novos primeiro)
        List<Map.Entry<String, Store.Visit>> rec = new ArrayList<>(st.history.entrySet());
        rec.sort((x, y) -> Long.compare(y.getValue().t, x.getValue().t));
        java.util.Set<String> vistos = new java.util.HashSet<>();
        LinearLayout box = card();
        int n = 0;
        for (Map.Entry<String, Store.Visit> e : rec) {
            String u = e.getKey(), h = host(u);
            if (h.isEmpty() || u.matches("^https?://(accounts\\.google\\.[^/]+|[^/]*/(signin|login|ServiceLogin|oauth)).*")) continue;
            String tt = e.getValue().title == null || e.getValue().title.isEmpty() ? h : e.getValue().title;
            if (!vistos.add(h + "|" + tt)) continue;
            if (n > 0) box.addView(divider());
            box.addView(listRow(h, tt, h + " · " + ago(e.getValue().t), null, () -> goUrl(u)));
            if (++n >= 5) break;
        }
        if (n > 0) { col.addView(section("Recentes")); col.addView(box); }

        List<String[]> pc = st.pcTabs.get(st.space().name.toLowerCase());
        if (st.paired() && pc != null && !pc.isEmpty()) {
            LinearLayout pbox = card();
            int k = 0;
            for (String[] x : pc) {
                if (k > 0) pbox.addView(divider());
                pbox.addView(listRow(host(x[0]), x[1].isEmpty() ? host(x[0]) : x[1], host(x[0]), "laptop", () -> openNewTab(x[0])));
                if (++k >= 4) break;
            }
            col.addView(section("Aberto em " + (st.pcName.isEmpty() ? "computador" : st.pcName)));
            col.addView(pbox);
        }
        sv.addView(col);
        return sv;
    }
    /** Abre na aba atual se estiver vazia; senão numa aba nova. */
    void goUrl(String url) {
        Store.Tab t = curTab();
        if (t != null && t.url.isEmpty()) { t.url = url; showCurrent(); saveSoon(); } else openNewTab(url);
    }
    static String ago(long t) {
        long m = (System.currentTimeMillis() - t) / 60000;
        if (m < 1) return "agora";
        if (m < 60) return "há " + m + " min";
        if (m < 60 * 24) return "há " + (m / 60) + " h";
        long d = m / (60 * 24);
        return d == 1 ? "ontem" : "há " + d + " dias";
    }
    TextView section(String s) {
        TextView t = label(s, 17, FG, true);
        t.setPadding(dp(2), dp(30), 0, dp(12));
        return t;
    }
    TextView chip(String ic, String s, View.OnClickListener on) {
        TextView c = label(s, 13.5f, FG, true);
        c.setCompoundDrawablesRelative(inline(ic, FG, 15), null, null, null);
        c.setCompoundDrawablePadding(dp(7));
        c.setGravity(Gravity.CENTER_VERTICAL);
        c.setPadding(dp(14), 0, dp(16), 0);
        c.setBackground(round(0x12ffffff, dp(18), LINE));
        c.setLayoutParams(new LinearLayout.LayoutParams(-2, dp(36)));
        c.setOnClickListener(on);
        return c;
    }
    LinearLayout card() {
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setBackground(round(0xff1b1b22, dp(18), LINE));
        c.setPadding(0, dp(4), 0, dp(4));
        return c;
    }
    View divider() {
        View d = new View(this);
        d.setBackgroundColor(0x14ffffff);
        LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(-1, 1); l.setMargins(dp(62), 0, 0, 0);
        d.setLayoutParams(l);
        return d;
    }
    /** Linha com ícone do site, título e subtítulo; ic (opcional) = ícone à direita. */
    View listRow(String h, String title, String sub, String ic, Runnable act) {
        LinearLayout r = new LinearLayout(this);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(dp(14), dp(10), dp(14), dp(10));
        r.setBackground(ripple());
        r.addView(favicon(h, title, dp(34)));
        LinearLayout t = new LinearLayout(this);
        t.setOrientation(LinearLayout.VERTICAL);
        t.setPadding(dp(14), 0, dp(8), 0);
        t.addView(label(title, 15, FG, false));
        if (sub != null && !sub.isEmpty()) t.addView(label(sub, 12.5f, FAINT, false));
        r.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        if (ic != null) r.addView(icon(ic, FAINT, 18), new LinearLayout.LayoutParams(dp(24), dp(24)));
        r.setOnClickListener(v -> act.run());
        return r;
    }
    GridLayout pinGrid(boolean inDrawer) {
        GridLayout g = new GridLayout(this);
        g.setColumnCount(4);
        for (Store.Pin p : st.pins) {
            LinearLayout cell = new LinearLayout(this);
            cell.setOrientation(LinearLayout.VERTICAL);
            cell.setGravity(Gravity.CENTER_HORIZONTAL);
            cell.setPadding(0, dp(6), 0, dp(10));
            cell.setBackground(round(0, dp(16), 0));
            cell.addView(favicon(host(p.url), p.name, dp(60)));
            TextView n = label(p.name.replaceFirst("^\\(\\d+\\)\\s*", ""), 12, DIM, false);
            n.setGravity(Gravity.CENTER);
            LinearLayout.LayoutParams nl = new LinearLayout.LayoutParams(-1, -2); nl.topMargin = dp(7);
            cell.addView(n, nl);
            GridLayout.LayoutParams gl = new GridLayout.LayoutParams(GridLayout.spec(GridLayout.UNDEFINED), GridLayout.spec(GridLayout.UNDEFINED, 1f));
            gl.width = 0;
            g.addView(cell, gl);
            cell.setOnClickListener(v -> { closeOverlay(); goPin(p); });
            cell.setOnLongClickListener(v -> {
                List<Object[]> items = new ArrayList<>();
                items.add(new Object[]{"plus", "Abrir em nova aba", (Runnable) () -> { closeOverlay(); openNewTab(p.url); }});
                items.add(new Object[]{"pencil", "Renomear", (Runnable) () -> prompt("Nome do favorito", p.name, nm -> { if (!nm.trim().isEmpty()) { p.name = nm.trim(); pinsChanged(); } refreshOverlayOrStart(); })});
                items.add(new Object[]{"trash", "Tirar dos favoritos", (Runnable) () -> { st.pins.remove(p); pinsChanged(); refreshOverlayOrStart(); }});
                sheet(p.name, items);
                return true;
            });
        }
        return g;
    }
    /** Atalho: se a aba atual está vazia, abre nela; senão, numa aba nova (como os atalhos do topo no PC). */
    void goPin(Store.Pin p) { goUrl(p.url); }

    /** Ícone do site num quadrado arredondado; sem ícone guardado, letra sobre degradê e busca o ícone grande. */
    View favicon(String h, String name, int size) {
        FrameLayout f = new FrameLayout(this);
        f.setClipToOutline(true);
        f.setOutlineProvider(new ViewOutlineProvider() {
            @Override public void getOutline(View v, Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), size * 0.3f); }
        });
        Bitmap b = icons.get(h);
        if (b != null) {
            showIcon(f, b, size);
            if (b.getWidth() < 64 && !h.isEmpty()) fetchIcon(h, bmp -> { f.removeAllViews(); showIcon(f, bmp, size); });
        } else {
            String[] keys = Store.COLORS.keySet().toArray(new String[0]);
            java.util.Arrays.sort(keys);
            int[] c = Store.COLORS.get(keys[Math.abs((h.isEmpty() ? name : h).hashCode()) % keys.length]);
            f.setBackground(new GradientDrawable(GradientDrawable.Orientation.TL_BR, new int[]{c[0], c[1]}));
            TextView t = label(name.isEmpty() ? "?" : name.substring(0, 1).toUpperCase(), 12, 0xffffffff, true);
            t.setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX, size * 0.42f);
            t.setIncludeFontPadding(false);
            t.setGravity(Gravity.CENTER);
            f.addView(t, new FrameLayout.LayoutParams(-1, -1));
            if (!h.isEmpty()) fetchIcon(h, bmp -> { f.removeAllViews(); showIcon(f, bmp, size); });
        }
        f.setLayoutParams(new LinearLayout.LayoutParams(size, size));
        return f;
    }
    void showIcon(FrameLayout f, Bitmap b, int size) {
        f.setBackground(round(0xfff4f4f6, 0, 0));
        ImageView iv = new ImageView(this);
        iv.setImageBitmap(b);
        iv.setScaleType(ImageView.ScaleType.FIT_CENTER);
        int s = Math.round(size * 0.58f);
        f.addView(iv, new FrameLayout.LayoutParams(s, s, Gravity.CENTER));
    }
    interface Got { void on(Bitmap b); }
    final java.util.Set<String> iconAsked = new java.util.HashSet<>();
    final Map<String, List<Got>> iconWaiting = new HashMap<>();
    /** Ícone grande do site (serviço de favicons do Google), guardado em files/icones. */
    void fetchIcon(String h, Got cb) {
        List<Got> w = iconWaiting.get(h);
        if (w != null) { w.add(cb); return; }
        if (!iconAsked.add(h)) return;
        w = new ArrayList<>(); w.add(cb); iconWaiting.put(h, w);
        new Thread(() -> {
            Bitmap b = null;
            try {
                java.net.HttpURLConnection c = (java.net.HttpURLConnection) new java.net.URL("https://www.google.com/s2/favicons?sz=128&domain=" + Uri.encode(h)).openConnection();
                c.setConnectTimeout(6000); c.setReadTimeout(8000);
                if (c.getResponseCode() == 200) try (java.io.InputStream in = c.getInputStream()) { b = BitmapFactory.decodeStream(in); }
            } catch (Exception ignored) { }
            final Bitmap B = b != null && b.getWidth() >= 48 ? b : null;   // ícone genérico de 16 px = site sem ícone
            ui.post(() -> {
                List<Got> l = iconWaiting.remove(h);
                if (B == null) return;
                icons.put(h, B); saveIcon(h, B);
                if (l != null) for (Got g : l) g.on(B);
            });
        }, "orbe-icone").start();
    }

    // ================================================================ painéis por cima (gaveta, busca, menus)
    View panel;
    void closeOverlay() {
        if (ex.peekView != null) { WebView pv = ex.peekView; ex.peekView = null; destroy(pv); }   // espiada não fica viva escondida
        overlayHost.removeAllViews();
        panel = null;
        hideKeyboard();
    }
    boolean overlayOpen() { return overlayHost.getChildCount() > 0; }
    void refreshOverlayOrStart() {
        if (drawerOpen) { closeOverlay(); openDrawer(); }
        else { closeOverlay(); showCurrent(); }
    }
    FrameLayout dimLayer() {
        FrameLayout dim = new FrameLayout(this);
        dim.setBackgroundColor(0xaa000000);
        dim.setOnClickListener(v -> { drawerOpen = false; closeOverlay(); });
        dim.setAlpha(0); dim.animate().alpha(1).setDuration(160).start();
        overlayHost.addView(dim, new FrameLayout.LayoutParams(-1, -1));
        return dim;
    }
    LinearLayout bottomPanel(FrameLayout dim, int heightPx) {
        LinearLayout p = new LinearLayout(this);
        p.setOrientation(LinearLayout.VERTICAL);
        p.setClickable(true);
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(0xff131318);
        bg.setCornerRadii(new float[]{dp(30), dp(30), dp(30), dp(30), dp(30), dp(30), dp(30), dp(30)});
        bg.setStroke(1, LINE);
        p.setBackground(bg);
        p.setElevation(dp(16));
        p.setPadding(dp(14), dp(10), dp(14), dp(14));
        View grip = new View(this);
        grip.setBackground(round(0x44ffffff, dp(3), 0));
        LinearLayout.LayoutParams gl = new LinearLayout.LayoutParams(dp(40), dp(5)); gl.gravity = Gravity.CENTER_HORIZONTAL; gl.bottomMargin = dp(10);
        p.addView(grip, gl);
        FrameLayout.LayoutParams l = new FrameLayout.LayoutParams(-1, heightPx, Gravity.BOTTOM);
        l.setMargins(dp(8), 0, dp(8), dp(8));
        dim.addView(p, l);
        p.setTranslationY(dp(60)); p.setAlpha(0);
        p.animate().translationY(0).alpha(1).setDuration(200).setInterpolator(new android.view.animation.DecelerateInterpolator(2f)).start();
        panel = p;
        return p;
    }

    // ---- abas: grade de miniaturas, espaços em cima (deslizar para os lados troca de espaço; jogar um cartão para o lado fecha a aba)
    boolean drawerOpen = false;
    void openDrawer() {
        boolean wasOpen = drawerOpen && overlayOpen();
        snap();
        closeOverlay();
        drawerOpen = true;
        Store.Space s = st.space();
        int[] sc = Store.COLORS.get(s.color);
        int accent = sc != null ? blend(0xffffffff, sc[0], 0.55f) : BLUE;

        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setClickable(true);
        box.setBackground(new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
            new int[]{sc != null ? blend(0xff09090c, sc[0], 0.20f) : 0xff09090c, 0xff09090c, 0xff09090c}));
        overlayHost.addView(box, new FrameLayout.LayoutParams(-1, -1));
        if (!wasOpen) { box.setAlpha(0); box.setScaleX(1.04f); box.setScaleY(1.04f); box.animate().alpha(1).scaleX(1).scaleY(1).setDuration(180).setInterpolator(new android.view.animation.DecelerateInterpolator(2f)).start(); }
        panel = box;

        // espaços
        HorizontalScrollView hs = new HorizontalScrollView(this);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout chips = new LinearLayout(this);
        chips.setPadding(dp(14), dp(10), dp(14), dp(6));
        for (int k = 0; k < st.spaces.size(); k++) {
            final int K = k;
            Store.Space x = st.spaces.get(k);
            int[] c = Store.COLORS.get(x.color);
            LinearLayout chip = new LinearLayout(this);
            chip.setGravity(Gravity.CENTER_VERTICAL);
            chip.setPadding(dp(12), 0, dp(14), 0);
            boolean on = k == st.cur;
            chip.setBackground(round(on ? 0xffffffff : 0x14ffffff, dp(18), on ? 0 : LINE));
            View dot = new View(this);
            dot.setBackground(c != null ? new GradientDrawable(GradientDrawable.Orientation.TL_BR, new int[]{c[0], c[1]}) : round(DIM, 0, 0));
            ((GradientDrawable) dot.getBackground()).setShape(GradientDrawable.OVAL);
            chip.addView(dot, new LinearLayout.LayoutParams(dp(10), dp(10)));
            TextView tx = label(x.name + "  " + x.tabs.size(), 14, on ? 0xff000000 : FG, true);
            tx.setPadding(dp(8), 0, 0, 0);
            chip.addView(tx);
            LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(-2, dp(36)); cl.rightMargin = dp(8);
            chips.addView(chip, cl);
            chip.setOnClickListener(v -> { switchSpace(K); openDrawer(); });
            chip.setOnLongClickListener(v -> { spaceMenu(K); return true; });
        }
        ImageView add = icon("plus", FG, 18);
        add.setBackground(round(0x14ffffff, dp(18), LINE));
        chips.addView(add, new LinearLayout.LayoutParams(dp(44), dp(36)));
        add.setOnClickListener(v -> addSpace());
        hs.addView(chips);
        box.addView(hs);

        // grade
        ScrollView sv = new ScrollView(this);
        sv.setVerticalScrollBarEnabled(false);
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(dp(10), dp(8), dp(10), dp(16));
        GridLayout g = new GridLayout(this);
        g.setColumnCount(2);
        int thumbH = dp(212);
        int cardW = (getResources().getDisplayMetrics().widthPixels - dp(20)) / 2;   // metade da tela, mesmo com 1 aba
        for (int i = 0; i < s.tabs.size(); i++) {
            final int I = i;
            Store.Tab t = s.tabs.get(i);
            boolean on = i == s.active;
            LinearLayout card = new LinearLayout(this);
            card.setOrientation(LinearLayout.VERTICAL);
            card.setPadding(dp(5), dp(5), dp(5), dp(5));

            FrameLayout th = new FrameLayout(this);
            th.setClipToOutline(true);
            th.setOutlineProvider(new ViewOutlineProvider() {
                @Override public void getOutline(View v, Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), dp(16)); }
            });
            th.setBackgroundColor(CARD);
            Bitmap tb = thumbs.get(t);
            if (tb != null) {
                ImageView iv = new ImageView(this);
                iv.setImageBitmap(tb);
                iv.setScaleType(ImageView.ScaleType.MATRIX);
                iv.addOnLayoutChangeListener((v, l, tp, r, bt, a1, a2, a3, a4) -> {   // encosta no topo, largura inteira
                    float k = (r - l) / (float) tb.getWidth();
                    android.graphics.Matrix m = new android.graphics.Matrix(); m.setScale(k, k);
                    ((ImageView) v).setImageMatrix(m);
                });
                th.addView(iv, new FrameLayout.LayoutParams(-1, -1));
            } else {
                LinearLayout ph = new LinearLayout(this);
                ph.setOrientation(LinearLayout.VERTICAL);
                ph.setGravity(Gravity.CENTER);
                if (t.url.isEmpty()) ph.addView(icon("search", FAINT, 28), new LinearLayout.LayoutParams(dp(40), dp(40)));
                else ph.addView(favicon(host(t.url), t.title.isEmpty() ? host(t.url) : t.title, dp(52)));
                th.addView(ph, new FrameLayout.LayoutParams(-1, -1));
            }
            if (on) {
                View ring = new View(this);
                GradientDrawable rd = new GradientDrawable(); rd.setCornerRadius(dp(16)); rd.setStroke(dp(2.5f), accent);
                ring.setBackground(rd);
                th.addView(ring, new FrameLayout.LayoutParams(-1, -1));
            }
            ImageView x = icon("close", 0xffffffff, 13);
            x.setBackground(round(0xcc1c1c22, dp(14), 0x33ffffff));
            FrameLayout.LayoutParams xl = new FrameLayout.LayoutParams(dp(28), dp(28), Gravity.TOP | Gravity.END); xl.setMargins(0, dp(8), dp(8), 0);
            th.addView(x, xl);
            x.setOnClickListener(v -> { thumbs.remove(t); closeTab(s, t); openDrawer(); });
            card.addView(th, new LinearLayout.LayoutParams(-1, thumbH));

            LinearLayout cap = new LinearLayout(this);
            cap.setGravity(Gravity.CENTER_VERTICAL);
            cap.setPadding(dp(4), dp(8), dp(4), dp(4));
            if (!t.url.isEmpty()) { View fv = favicon(host(t.url), t.title.isEmpty() ? host(t.url) : t.title, dp(16)); cap.addView(fv); }
            TextView tt = label(t.url.isEmpty() ? "Nova aba" : (t.title.isEmpty() ? host(t.url) : t.title), 12.5f, on ? FG : DIM, on);
            tt.setPadding(dp(t.url.isEmpty() ? 0 : 7), 0, 0, 0);
            cap.addView(tt, new LinearLayout.LayoutParams(0, -2, 1));
            card.addView(cap);

            GridLayout.LayoutParams gl = new GridLayout.LayoutParams();
            gl.width = cardW;
            g.addView(card, gl);
            card.setOnClickListener(v -> { s.active = I; drawerOpen = false; closeOverlay(); showCurrent(); });
            GestureDetector cgd = new GestureDetector(this, new GestureDetector.SimpleOnGestureListener() {
                @Override public boolean onDown(MotionEvent e) { return true; }
                @Override public boolean onSingleTapUp(MotionEvent e) { card.performClick(); return true; }
                @Override public boolean onFling(MotionEvent a, MotionEvent b, float vx, float vy) {
                    if (Math.abs(vx) < 1000 || Math.abs(vx) < Math.abs(vy) * 1.5f) return false;
                    card.animate().translationX(Math.signum(vx) * card.getWidth()).alpha(0).setDuration(160)
                        .withEndAction(() -> { thumbs.remove(t); closeTab(s, t); openDrawer(); }).start();
                    return true;
                }
            });
            card.setOnTouchListener((v, e) -> cgd.onTouchEvent(e));
        }
        col.addView(g, new LinearLayout.LayoutParams(-1, -2));
        if (s.tabs.isEmpty()) {
            TextView vazio = label("Nenhuma aba neste espaço", 14, FAINT, false);
            vazio.setGravity(Gravity.CENTER);
            col.addView(vazio, new LinearLayout.LayoutParams(-1, dp(200)));
        }

        // abertas no computador (espaço com o mesmo nome)
        List<String[]> pc = st.pcTabs.get(s.name.toLowerCase());
        if (st.paired() && pc != null && !pc.isEmpty()) {
            TextView ch = section("No " + (st.pcName.isEmpty() ? "computador" : st.pcName) + " · " + pc.size());
            ch.setPadding(dp(8), dp(22), 0, dp(10));
            col.addView(ch);
            LinearLayout pbox = card();
            for (int k = 0; k < pc.size(); k++) {
                String[] x = pc.get(k);
                if (k > 0) pbox.addView(divider());
                pbox.addView(listRow(host(x[0]), x[1].isEmpty() ? host(x[0]) : x[1], host(x[0]), "laptop", () -> { drawerOpen = false; closeOverlay(); openNewTab(x[0]); }));
            }
            LinearLayout.LayoutParams pl = new LinearLayout.LayoutParams(-1, -2); pl.setMargins(dp(4), 0, dp(4), 0);
            col.addView(pbox, pl);
        }
        sv.addView(col);
        box.addView(sv, new LinearLayout.LayoutParams(-1, 0, 1));

        // barra de baixo: espaço · ＋ · Concluído
        LinearLayout bot = new LinearLayout(this);
        bot.setGravity(Gravity.CENTER_VERTICAL);
        bot.setPadding(dp(18), dp(6), dp(18), dp(8));
        TextView sp = label(s.tabs.size() == 1 ? "1 aba" : s.tabs.size() + " abas", 14, DIM, true);
        bot.addView(sp, new LinearLayout.LayoutParams(0, -2, 1));
        ImageView nova = icon("plus", 0xff000000, 22);
        nova.setBackground(round(0xffffffff, dp(24), 0));
        nova.setElevation(dp(4));
        bot.addView(nova, new LinearLayout.LayoutParams(dp(56), dp(48)));
        nova.setOnClickListener(v -> { drawerOpen = false; closeOverlay(); openCommand(true); });
        TextView ok = label("Concluído", 15, FG, true);
        ok.setGravity(Gravity.END | Gravity.CENTER_VERTICAL);
        bot.addView(ok, new LinearLayout.LayoutParams(0, dp(48), 1));
        ok.setOnClickListener(v -> { drawerOpen = false; closeOverlay(); });
        box.addView(bot);

        GestureDetector gd = new GestureDetector(this, new GestureDetector.SimpleOnGestureListener() {
            @Override public boolean onFling(MotionEvent a, MotionEvent b, float vx, float vy) {
                if (a == null || Math.abs(vx) < Math.abs(vy) * 1.5 || Math.abs(vx) < 900) return false;
                int k = st.cur + (vx < 0 ? 1 : -1);
                if (k >= 0 && k < st.spaces.size()) { switchSpace(k); openDrawer(); }
                return true;
            }
        });
        sv.setOnTouchListener((v, e) -> { gd.onTouchEvent(e); return false; });
        // rola até a aba ativa
        if (s.active >= 2) ui.post(() -> { int row = s.active / 2; sv.scrollTo(0, Math.max(0, row * (thumbH + dp(40)) - dp(60))); });
    }
    void addSpace() {
        String[] cores = {"coral", "lima", "ceu", "rosa", "ambar", "grafite", "noite"};
        Store.Space s = new Store.Space("Espaço " + (st.spaces.size() + 1), cores[st.spaces.size() % cores.length]);
        st.spaces.add(s);
        switchSpace(st.spaces.size() - 1);
        openDrawer();
        renameSpace(st.spaces.size() - 1);
    }
    void spaceMenu(int k) {
        List<Object[]> items = new ArrayList<>();
        items.add(new Object[]{"pencil", "Renomear", (Runnable) () -> renameSpace(k)});
        items.add(new Object[]{"palette", "Trocar a cor", (Runnable) () -> {
            String[] keys = Store.COLORS.keySet().toArray(new String[0]);
            java.util.Arrays.sort(keys);
            Store.Space s = st.spaces.get(k);
            int i = java.util.Arrays.asList(keys).indexOf(s.color);
            s.color = keys[(i + 1) % keys.length];
            paintSpace(); saveSoon(); openDrawer();
        }});
        if (st.spaces.size() > 1) items.add(new Object[]{"trash", "Apagar o espaço (e as abas dele)", (Runnable) () -> {
            st.spaces.remove(k);
            st.cur = Math.max(0, Math.min(st.cur, st.spaces.size() - 1));
            paintSpace(); showCurrent(); saveSoon(); openDrawer();
        }});
        sheet(st.spaces.get(k).name, items);
    }
    void renameSpace(int k) {
        prompt("Nome do espaço", st.spaces.get(k).name, name -> {
            if (!name.trim().isEmpty()) { st.spaces.get(k).name = name.trim(); saveSoon(); }
            openDrawer();
        });
    }

    // ---- busca / endereço
    boolean cmdNewTab;
    void openCommand(boolean newTab) {
        closeOverlay();
        drawerOpen = false;
        cmdNewTab = newTab;
        FrameLayout box = new FrameLayout(this);
        box.setBackgroundColor(0xf709090c);
        box.setClickable(true);
        overlayHost.addView(box, new FrameLayout.LayoutParams(-1, -1));
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.BOTTOM);
        col.setPadding(dp(12), dp(12), dp(12), dp(10));
        box.addView(col, new FrameLayout.LayoutParams(-1, -1));
        ScrollView sv = new ScrollView(this);
        LinearLayout list = new LinearLayout(this);
        list.setOrientation(LinearLayout.VERTICAL);
        list.setGravity(Gravity.BOTTOM);
        sv.addView(list);
        sv.setFillViewport(true);
        col.addView(sv, new LinearLayout.LayoutParams(-1, 0, 1));

        LinearLayout inRow = new LinearLayout(this);
        inRow.setGravity(Gravity.CENTER_VERTICAL);
        inRow.setBackground(round(PILL, dp(26), 0x33ffffff));
        inRow.setPadding(dp(16), 0, dp(6), 0);
        ImageView lupa = new ImageView(this);
        lupa.setImageDrawable(new Ic("search", DIM));
        inRow.addView(lupa, new LinearLayout.LayoutParams(dp(19), dp(19)));
        EditText in = new EditText(this);
        in.setBackground(null);
        in.setTextColor(FG); in.setHintTextColor(FAINT); in.setTextSize(16);
        in.setHint("Buscar ou digitar endereço");
        in.setSingleLine(true);
        in.setImeOptions(EditorInfo.IME_ACTION_GO);
        in.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_URI);
        Store.Tab t = curTab();
        if (!newTab && t != null && !t.url.isEmpty()) { in.setText(t.url); in.selectAll(); }
        in.setPadding(dp(10), 0, dp(4), 0);
        inRow.addView(in, new LinearLayout.LayoutParams(0, dp(52), 1));
        ImageView limpar = icon("close", DIM, 14);
        limpar.setBackground(round(0x1fffffff, dp(13), 0));
        LinearLayout.LayoutParams ll2 = new LinearLayout.LayoutParams(dp(26), dp(26)); ll2.rightMargin = dp(4);
        inRow.addView(limpar, ll2);
        limpar.setOnClickListener(v -> in.setText(""));
        TextView cancel = label("Cancelar", 14, DIM, true);
        cancel.setPadding(dp(12), dp(10), dp(12), dp(10));
        inRow.addView(cancel);
        cancel.setOnClickListener(v -> closeOverlay());
        col.addView(inRow, new LinearLayout.LayoutParams(-1, dp(52)));

        Runnable fill = () -> {
            list.removeAllViews();
            String q = in.getText().toString();
            boolean sel = !newTab && t != null && q.equals(t.url);
            String typed = sel ? "" : q;
            // abas que combinam (trocar para elas)
            if (!typed.trim().isEmpty()) {
                for (int k = 0; k < st.spaces.size(); k++) for (Store.Tab x : st.spaces.get(k).tabs) {
                    String hay = (x.title + " " + x.url).toLowerCase();
                    if (x.url.isEmpty() || !hay.contains(typed.trim().toLowerCase())) continue;
                    final int K = k;
                    list.addView(sugRow("tabjump", host(x.url), x.title.isEmpty() ? host(x.url) : x.title, "Ir para a aba · " + st.spaces.get(k).name, () -> {
                        closeOverlay(); st.cur = K; st.spaces.get(K).active = st.spaces.get(K).tabs.indexOf(x); paintSpace(); showCurrent();
                    }));
                }
            }
            java.util.Set<String> seen = new java.util.HashSet<>();
            if (!typed.trim().isEmpty()) for (Store.Pin p : st.pins) {
                String q2 = typed.trim().toLowerCase();
                if (!(p.name + " " + p.url).toLowerCase().contains(q2)) continue;
                seen.add(host(p.url) + "|" + p.name.toLowerCase());
                list.addView(sugRow("star", host(p.url), p.name, host(p.url), () -> go(p.url)));
            }
            for (String[] h : st.suggest(typed, 30)) {
                String key = host(h[0]) + "|" + (h[1].isEmpty() ? h[0] : h[1]).toLowerCase();
                if (!seen.add(key)) continue;                       // mesmo site e mesmo título: uma vez só
                list.addView(sugRow(null, host(h[0]), h[1].isEmpty() ? host(h[0]) : h[1], host(h[0]), () -> go(h[0])));
                if (seen.size() >= (typed.trim().isEmpty() ? 6 : 9)) break;
            }
            if (!typed.trim().isEmpty()) {
                boolean url = looksLikeUrl(typed.trim());
                list.addView(sugRow(url ? "open" : "search", null, url ? typed.trim() : typed.trim(), url ? "Abrir endereço" : "Pesquisar no Google", () -> go(resolve(typed))));
            }
        };
        in.addTextChangedListener(new TextWatcher() {
            public void beforeTextChanged(CharSequence s, int a, int b, int c) { }
            public void onTextChanged(CharSequence s, int a, int b, int c) { }
            public void afterTextChanged(Editable e) { fill.run(); }
        });
        in.setOnEditorActionListener((v, id, ev) -> {
            if (id == EditorInfo.IME_ACTION_GO || (ev != null && ev.getKeyCode() == KeyEvent.KEYCODE_ENTER)) { go(resolve(in.getText().toString())); return true; }
            return false;
        });
        fill.run();
        in.requestFocus();
        ui.postDelayed(() -> ((InputMethodManager) getSystemService(INPUT_METHOD_SERVICE)).showSoftInput(in, InputMethodManager.SHOW_IMPLICIT), 120);
    }
    /** Sugestão: ícone do site (favHost) ou ícone num círculo; ic à direita quando há ícone do site. */
    View sugRow(String ic, String favHost, String title, String sub, Runnable act) {
        LinearLayout r = new LinearLayout(this);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(dp(12), dp(9), dp(12), dp(9));
        r.setBackground(new android.graphics.drawable.RippleDrawable(android.content.res.ColorStateList.valueOf(0x22ffffff), null, round(0xffffffff, dp(14), 0)));
        if (favHost != null) r.addView(favicon(favHost, title, dp(34)));
        else {
            ImageView g = icon(ic, FG, 18);
            g.setBackground(round(0x16ffffff, dp(17), 0));
            r.addView(g, new LinearLayout.LayoutParams(dp(34), dp(34)));
        }
        LinearLayout t = new LinearLayout(this);
        t.setOrientation(LinearLayout.VERTICAL);
        t.setPadding(dp(14), 0, dp(8), 0);
        t.addView(label(title, 15, FG, false));
        if (sub != null && !sub.isEmpty()) t.addView(label(sub, 12.5f, FAINT, false));
        r.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        if (favHost != null && ic != null) r.addView(icon(ic, FAINT, 16), new LinearLayout.LayoutParams(dp(22), dp(22)));
        r.setOnClickListener(v -> act.run());
        return r;
    }
    void go(String url) {
        if (url == null || url.trim().isEmpty()) return;
        closeOverlay();
        Store.Tab t = curTab();
        if (cmdNewTab || t == null) { openNewTab(url); return; }
        t.url = url;
        WebView v = views.get(t);
        if (v == null) showCurrent(); else { v.loadUrl(url); updateBar(t); }
        if (page.getChildAt(0) != v) showCurrent();
        saveSoon();
    }
    static boolean looksLikeUrl(String s) {
        return !s.contains(" ") && (s.startsWith("http://") || s.startsWith("https://") || s.matches("^[\\w-]+(\\.[\\w-]+)+(:\\d+)?(/.*)?$") || s.startsWith("localhost"));
    }
    static String resolve(String text) {
        if (text == null) return null;
        String s = text.trim();
        if (s.isEmpty()) return null;
        if (s.startsWith("http://") || s.startsWith("https://")) return s;
        if (looksLikeUrl(s)) return "https://" + s;
        return "https://www.google.com/search?q=" + Uri.encode(s);
    }

    // ---- menu ⋯ : atalhos rápidos em blocos + lista
    void openMenu() {
        Store.Tab t = curTab();
        WebView v = curView();
        boolean web = t != null && !t.url.isEmpty();
        List<Object[]> quick = new ArrayList<>();
        List<Object[]> items = new ArrayList<>();
        quick.add(new Object[]{"plus", "Nova aba", (Runnable) () -> openCommand(true)});
        if (web) {
            Store.Pin pin = null;
            for (Store.Pin p : st.pins) if (host(p.url).equals(host(t.url))) pin = p;
            final Store.Pin P = pin;
            quick.add(P == null
                ? new Object[]{"star", "Favoritar", (Runnable) () -> { st.pins.add(new Store.Pin(t.title.isEmpty() ? host(t.url) : shortName(t.title), t.url)); pinsChanged(); toast("Adicionado aos favoritos"); }}
                : new Object[]{"star*", "Favorito", (Runnable) () -> { st.pins.remove(P); pinsChanged(); toast("Tirado dos favoritos"); }});
            quick.add(new Object[]{"share", "Compartilhar", (Runnable) () -> share(t.url)});
            if (v != null && v.canGoForward()) quick.add(new Object[]{"forward", "Avançar", (Runnable) v::goForward});
            else quick.add(new Object[]{"copy", "Copiar link", (Runnable) () -> copy(t.url, "Link copiado")});
        } else {
            quick.add(new Object[]{"grid", "Abas", (Runnable) this::openDrawer});
        }
        if (st.paired()) items.add(new Object[]{"sparkle", web ? "Perguntar à IA sobre esta página" : "Chat com a IA", (Runnable) ex::chat});
        if (st.paired()) items.add(new Object[]{"sun", "Brief de hoje", (Runnable) ex::brief});
        if (web && st.paired()) items.add(new Object[]{"laptop", "Abrir no computador", (Runnable) () -> openOnPc(t.url)});
        items.add(new Object[]{st.desktop ? "phone" : "desktop", st.desktop ? "Versão para celular" : "Versão para computador", (Runnable) () -> {
            st.desktop = !st.desktop;
            for (WebView w : views.values()) w.getSettings().setUserAgentString(st.desktop ? DESKTOP_UA : null);
            WebView c = curView(); if (c != null) c.reload();
            saveSoon();
        }});
        items.add(new Object[]{"shield", st.adblock ? "Bloqueio de anúncios · ligado" : "Bloqueio de anúncios · desligado", (Runnable) () -> {
            st.adblock = !st.adblock; saveSoon(); toast(st.adblock ? "Bloqueio ligado" : "Bloqueio desligado");
            WebView c = curView(); if (c != null) c.reload();
        }, st.adblock ? ad.blocked + " bloqueados" : null});
        items.add(st.paired()
            ? new Object[]{"sync", "Sincronizar com " + st.pcName, (Runnable) () -> syncNow(true)}
            : new Object[]{"sync", "Conectar ao computador", (Runnable) this::connectPc});
        items.add(new Object[]{"sliders", "Tornar o navegador padrão", (Runnable) () -> {
            try { startActivity(new Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS)); } catch (Exception e) { toast("Abra Configurações › Apps padrão"); }
        }});
        sheet(web ? (t.title.isEmpty() ? host(t.url) : t.title) : "Orbe Navegador", web ? host(t.url) : null, quick, items);
    }
    static String shortName(String title) {
        String s = title.split(" [-|·—–] ")[0].trim();
        return s.length() > 14 ? s.substring(0, 14) : s;
    }

    /** Folha de opções que sobe de baixo: items = {ícone, texto, Runnable[, detalhe]}. */
    void sheet(String title, List<Object[]> items) { sheet(title, null, null, items); }
    void sheet(String title, String sub, List<Object[]> quick, List<Object[]> items) {
        closeOverlay();
        FrameLayout dim = dimLayer();
        LinearLayout p = bottomPanel(dim, -2);
        // cabeçalho: ícone do site + título
        LinearLayout head = new LinearLayout(this);
        head.setGravity(Gravity.CENTER_VERTICAL);
        head.setPadding(dp(4), 0, dp(4), dp(12));
        if (sub != null) { head.addView(favicon(sub, title, dp(38))); }
        LinearLayout ht = new LinearLayout(this);
        ht.setOrientation(LinearLayout.VERTICAL);
        ht.setPadding(dp(sub != null ? 12 : 2), 0, 0, 0);
        ht.addView(label(title, sub != null ? 15 : 13.5f, sub != null ? FG : DIM, true));
        if (sub != null) ht.addView(label(sub, 12.5f, FAINT, false));
        head.addView(ht, new LinearLayout.LayoutParams(0, -2, 1));
        p.addView(head);
        if (quick != null && !quick.isEmpty()) {
            LinearLayout q = new LinearLayout(this);
            for (int i = 0; i < quick.size(); i++) {
                Object[] it = quick.get(i);
                String nm = (String) it[0];
                boolean solid = nm.endsWith("*");
                LinearLayout tile = new LinearLayout(this);
                tile.setOrientation(LinearLayout.VERTICAL);
                tile.setGravity(Gravity.CENTER);
                tile.setBackground(new android.graphics.drawable.RippleDrawable(android.content.res.ColorStateList.valueOf(0x22ffffff), round(0xff212129, dp(16), LINE), null));
                ImageView ic = new ImageView(this);
                ic.setImageDrawable(new Ic(solid ? nm.substring(0, nm.length() - 1) : nm, solid ? 0xffffc53d : FG, 1.75f, solid));
                tile.addView(ic, new LinearLayout.LayoutParams(dp(22), dp(22)));
                TextView l = label((String) it[1], 12, DIM, false);
                l.setGravity(Gravity.CENTER);
                LinearLayout.LayoutParams ll = new LinearLayout.LayoutParams(-1, -2); ll.topMargin = dp(7);
                tile.addView(l, ll);
                Runnable act = (Runnable) it[2];
                tile.setOnClickListener(v -> { closeOverlay(); act.run(); });
                LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(0, dp(76), 1);
                if (i > 0) tl.leftMargin = dp(8);
                q.addView(tile, tl);
            }
            LinearLayout.LayoutParams ql = new LinearLayout.LayoutParams(-1, -2); ql.bottomMargin = dp(10);
            p.addView(q, ql);
        }
        LinearLayout box = card();
        box.setBackground(round(0xff1c1c23, dp(18), LINE));
        for (int i = 0; i < items.size(); i++) {
            Object[] it = items.get(i);
            if (i > 0) { View d = divider(); ((LinearLayout.LayoutParams) d.getLayoutParams()).leftMargin = dp(54); box.addView(d); }
            LinearLayout r = new LinearLayout(this);
            r.setGravity(Gravity.CENTER_VERTICAL);
            r.setPadding(dp(16), 0, dp(16), 0);
            r.setBackground(ripple());
            String nm = (String) it[0];
            boolean danger = "trash".equals(nm);
            ImageView g = new ImageView(this);
            g.setImageDrawable(new Ic(nm, danger ? 0xffff6b6b : FG));
            r.addView(g, new LinearLayout.LayoutParams(dp(22), dp(22)));
            TextView l = label((String) it[1], 15, danger ? 0xffff6b6b : FG, false);
            l.setPadding(dp(16), 0, 0, 0);
            r.addView(l, new LinearLayout.LayoutParams(0, -2, 1));
            if (it.length > 3 && it[3] != null) r.addView(label((String) it[3], 12.5f, FAINT, false));
            Runnable act = (Runnable) it[2];
            r.setOnClickListener(v -> { closeOverlay(); act.run(); });
            box.addView(r, new LinearLayout.LayoutParams(-1, dp(52)));
        }
        p.addView(box);
    }
    interface Text { void on(String s); }
    void prompt(String title, String value, Text done) {
        closeOverlay();
        FrameLayout dim = dimLayer();
        LinearLayout p = bottomPanel(dim, -2);
        p.addView(label(title, 13, FAINT, true));
        EditText in = new EditText(this);
        in.setText(value); in.selectAll();
        in.setTextColor(FG); in.setSingleLine(true);
        in.setBackground(round(PILL, dp(14), LINE));
        in.setPadding(dp(14), 0, dp(14), 0);
        LinearLayout.LayoutParams il = new LinearLayout.LayoutParams(-1, dp(50)); il.setMargins(0, dp(10), 0, dp(10));
        p.addView(in, il);
        TextView ok = label("Salvar", 15, 0xff000000, true);
        ok.setGravity(Gravity.CENTER);
        ok.setBackground(round(0xffffffff, dp(14), 0));
        p.addView(ok, new LinearLayout.LayoutParams(-1, dp(48)));
        ok.setOnClickListener(v -> { closeOverlay(); done.on(in.getText().toString()); });
        in.setOnEditorActionListener((v, id, e) -> { closeOverlay(); done.on(in.getText().toString()); return true; });
        in.requestFocus();
        ui.postDelayed(() -> ((InputMethodManager) getSystemService(INPUT_METHOD_SERVICE)).showSoftInput(in, InputMethodManager.SHOW_IMPLICIT), 120);
    }

    // ================================================================ voltar (gesto do sistema)
    @Override public void onBackPressed() { back(); }
    void back() {
        if (fullView != null) { exitFullscreen(); return; }
        if (ex.peekOpen()) {
            if (ex.peekView.canGoBack()) ex.peekView.goBack(); else ex.closePeek();
            return;
        }
        if (overlayOpen()) { drawerOpen = false; closeOverlay(); return; }
        WebView v = curView();
        if (v != null && v.canGoBack()) { v.goBack(); return; }
        Store.Tab t = curTab();
        // aba aberta por outro app (link do WhatsApp…): voltar fecha a aba e volta ao app
        if (t != null && v != null && !v.canGoBack() && st.space().tabs.size() > 1 && t.seen > System.currentTimeMillis() - 10 * 60000 && openedFromIntent.remove(t)) {
            closeTab(st.space(), t); moveTaskToBack(true); return;
        }
        moveTaskToBack(true);
    }
    final java.util.Set<Store.Tab> openedFromIntent = new java.util.HashSet<>();

    // ================================================================ utilidades
    void copy(String s, String msg) {
        ((ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE)).setPrimaryClip(ClipData.newPlainText("link", s));
        toast(msg);
    }
    void share(String url) {
        Intent i = new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, url);
        startActivity(Intent.createChooser(i, "Compartilhar"));
    }
    TextView toastView;
    void toast(String s) {
        if (toastView == null) {
            toastView = label("", 14, FG, true);
            toastView.setGravity(Gravity.CENTER);
            toastView.setPadding(dp(18), dp(10), dp(18), dp(10));
            toastView.setBackground(round(0xf2262630, dp(20), LINE));
            toastView.setTranslationZ(dp(50));
            root.addView(toastView, new FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL));
        }
        ((FrameLayout.LayoutParams) toastView.getLayoutParams()).bottomMargin = insBottom + barH() + dp(12);
        toastView.setText(s);
        toastView.requestLayout();
        toastView.animate().cancel();
        toastView.setAlpha(0); toastView.setTranslationY(dp(10)); toastView.setVisibility(View.VISIBLE);
        toastView.animate().alpha(1).translationY(0).setDuration(160).start();
        ui.removeCallbacks(hideToast);
        ui.postDelayed(hideToast, 1800);
    }
    final Runnable hideToast = () -> { if (toastView != null) toastView.animate().alpha(0).setDuration(200).withEndAction(() -> toastView.setVisibility(View.GONE)).start(); };
    void hideKeyboard() {
        View f = getCurrentFocus();
        if (f != null) ((InputMethodManager) getSystemService(INPUT_METHOD_SERVICE)).hideSoftInputFromWindow(f.getWindowToken(), 0);
    }
    final Runnable saver = () -> st.save();
    void saveSoon() { ui.removeCallbacks(saver); ui.postDelayed(saver, 1500); }

    File iconDir() { File d = new File(getFilesDir(), "icones"); d.mkdirs(); return d; }
    void loadIcons() {
        File[] fs = iconDir().listFiles();
        if (fs == null) return;
        for (File f : fs) {
            Bitmap b = BitmapFactory.decodeFile(f.getPath());
            if (b != null) icons.put(f.getName().replaceFirst("\\.png$", ""), b);
        }
    }
    void saveIcon(String h, Bitmap b) {
        new Thread(() -> {
            try (FileOutputStream o = new FileOutputStream(new File(iconDir(), h + ".png"))) { b.compress(Bitmap.CompressFormat.PNG, 100, o); } catch (Exception ignored) { }
        }).start();
    }
}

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
    static final int BG = 0xff0b0b0f, CARD = 0xff16161c, PILL = 0xff1f1f27, FG = 0xfff2f2f5, DIM = 0xff9a9aa6, FAINT = 0xff6c6c78, LINE = 0x22ffffff, BLUE = 0xff0a84ff;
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
    void buildUi() {
        root = new FrameLayout(this);
        root.setBackgroundColor(BG);
        chrome = new View(this);
        root.addView(chrome, new FrameLayout.LayoutParams(-1, -1));

        // a página: cartão arredondado com margem (flutuando)
        page = new FrameLayout(this);
        page.setBackgroundColor(CARD);
        page.setClipToOutline(true);
        page.setOutlineProvider(new ViewOutlineProvider() {
            @Override public void getOutline(View v, Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), dp(22)); }
        });
        page.setElevation(dp(6));
        root.addView(page, new FrameLayout.LayoutParams(-1, -1));
        progress = new View(this);
        progress.setBackgroundColor(BLUE);
        progress.setVisibility(View.GONE);
        progress.setTranslationZ(dp(8));
        root.addView(progress, new FrameLayout.LayoutParams(0, dp(2)));

        // barra de baixo: [abas] [endereço] [⋯]
        bar = new LinearLayout(this);
        bar.setOrientation(LinearLayout.HORIZONTAL);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setPadding(dp(6), dp(6), dp(6), dp(6));
        bar.setBackground(round(PILL, dp(26), LINE));
        bar.setElevation(dp(10));
        tabsBtn = new TextView(this);
        tabsBtn.setGravity(Gravity.CENTER);
        tabsBtn.setTextColor(FG); tabsBtn.setTextSize(13); tabsBtn.setTypeface(Typeface.DEFAULT_BOLD);
        tabsBtn.setBackground(round(0x00000000, dp(9), 0xaaf2f2f5));
        LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(dp(30), dp(30)); tl.setMargins(dp(8), 0, dp(8), 0);
        bar.addView(tabsBtn, tl);
        tabsBtn.setOnClickListener(v -> openDrawer());
        addr = new TextView(this);
        addr.setTextColor(FG); addr.setTextSize(15); addr.setGravity(Gravity.CENTER);
        addr.setSingleLine(true); addr.setEllipsize(TextUtils.TruncateAt.END);
        addr.setPadding(dp(12), 0, dp(12), 0);
        addr.setBackground(round(0x14ffffff, dp(20), 0));
        bar.addView(addr, new LinearLayout.LayoutParams(0, dp(40), 1));
        TextView more = iconBtn("⋯");
        bar.addView(more, new LinearLayout.LayoutParams(dp(46), dp(40)));
        more.setOnClickListener(v -> openMenu());
        root.addView(bar, new FrameLayout.LayoutParams(-1, dp(52)));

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
        addr.setOnTouchListener((v, e) -> gd.onTouchEvent(e));

        overlayHost = new FrameLayout(this);
        // acima da página (6dp) e da barra (10dp): sem isto a gaveta/busca/menus abriam ATRÁS da página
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
        FrameLayout.LayoutParams bl = (FrameLayout.LayoutParams) bar.getLayoutParams();
        bl.gravity = Gravity.BOTTOM;
        bl.setMargins(dp(10), 0, dp(10), insBottom + dp(8));
        bar.setLayoutParams(bl);
        FrameLayout.LayoutParams pl = (FrameLayout.LayoutParams) page.getLayoutParams();
        pl.setMargins(dp(8), insTop + dp(4), dp(8), insBottom + dp(8) + dp(52) + dp(8));
        page.setLayoutParams(pl);
        FrameLayout.LayoutParams gl = (FrameLayout.LayoutParams) progress.getLayoutParams();
        gl.topMargin = insTop + dp(4); gl.leftMargin = dp(20);
        progress.setLayoutParams(gl);
        for (int i = 0; i < overlayHost.getChildCount(); i++) overlayHost.getChildAt(i).requestLayout();
        overlayHost.setPadding(0, insTop, 0, Math.max(insBottom, insIme));
    }

    /** Fundo com a cor do espaço (degradê suave por cima do preto), igual ao navegador do PC. */
    void paintSpace() {
        int[] c = Store.COLORS.get(st.space().color);
        int a = c == null ? BG : blend(BG, c[0], 0.30f), z = c == null ? BG : blend(BG, c[1], 0.14f);
        GradientDrawable g = new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, new int[]{a, z});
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
    TextView iconBtn(String glyph) {
        TextView t = new TextView(this);
        t.setText(glyph); t.setTextColor(FG); t.setTextSize(20); t.setGravity(Gravity.CENTER);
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
        Store.Tab t = curTab();
        page.removeAllViews();
        progress.setVisibility(View.GONE);
        if (t == null || t.url.isEmpty()) {
            page.addView(startView(), new FrameLayout.LayoutParams(-1, -1));
            addr.setText("Buscar ou digitar endereço");
            addr.setTextColor(DIM);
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
                if (tab != null) { tab.url = url; if (tab == curTab()) { updateBar(tab); progress.setVisibility(View.VISIBLE); } }
            }
            @Override public void onPageCommitVisible(WebView w, String url) { hideAdSlots(w); }
            @Override public void onPageFinished(WebView w, String url) {
                hideAdSlots(w);
                Store.Tab tab = tabOf(w);
                if (tab == null) return;
                tab.url = url;
                if (w.getTitle() != null) tab.title = w.getTitle();
                st.visit(url, tab.title);
                if (tab == curTab()) { updateBar(tab); progress.setVisibility(View.GONE); }
                saveSoon();
            }
        });
        v.setWebChromeClient(new WebChromeClient() {
            @Override public void onProgressChanged(WebView w, int p) {
                if (tabOf(w) != curTab()) return;
                FrameLayout.LayoutParams l = (FrameLayout.LayoutParams) progress.getLayoutParams();
                l.width = (int) ((page.getWidth() - dp(24)) * p / 100f);
                progress.setLayoutParams(l);
                progress.setVisibility(p >= 100 ? View.GONE : View.VISIBLE);
            }
            @Override public void onReceivedTitle(WebView w, String title) { Store.Tab tab = tabOf(w); if (tab != null) tab.title = title; }
            @Override public void onReceivedIcon(WebView w, Bitmap icon) {
                String h = host(w.getUrl());
                if (!h.isEmpty() && icon != null) { icons.put(h, icon); saveIcon(h, icon); }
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
            items.add(new Object[]{"◉", "Espiar (abre por cima)", (Runnable) () -> ex.peek(L)});
            items.add(new Object[]{"＋", "Abrir em nova aba", (Runnable) () -> openBackground(L)});
            items.add(new Object[]{"⧉", "Copiar link", (Runnable) () -> copy(L, "Link copiado")});
            items.add(new Object[]{"↗", "Compartilhar", (Runnable) () -> share(L)});
            sheet(host(L), items);
            return true;
        }
        if (type == WebView.HitTestResult.IMAGE_TYPE) {
            items.add(new Object[]{"＋", "Abrir imagem em nova aba", (Runnable) () -> openBackground(extra)});
            items.add(new Object[]{"↓", "Baixar imagem", (Runnable) () -> download(extra, v.getSettings().getUserAgentString(), null, null)});
            items.add(new Object[]{"⧉", "Copiar endereço da imagem", (Runnable) () -> copy(extra, "Endereço copiado")});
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

    // ================================================================ tela inicial (aba vazia): hora + atalhos
    View startView() {
        ScrollView sv = new ScrollView(this);
        sv.setBackgroundColor(CARD);
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.CENTER_HORIZONTAL);
        col.setPadding(dp(20), dp(56), dp(20), dp(24));
        TextView hora = label(new SimpleDateFormat("HH:mm", Locale.getDefault()).format(new Date()), 56, FG, false);
        Runnable tick = new Runnable() { public void run() {
            if (hora.getParent() == null || !hora.isAttachedToWindow()) return;
            hora.setText(new SimpleDateFormat("HH:mm", Locale.getDefault()).format(new Date()));
            ui.postDelayed(this, 15000);
        } };
        hora.addOnAttachStateChangeListener(new View.OnAttachStateChangeListener() {
            public void onViewAttachedToWindow(View v) { ui.postDelayed(tick, 15000); }
            public void onViewDetachedFromWindow(View v) { ui.removeCallbacks(tick); }
        });
        hora.setTypeface(Typeface.create("sans-serif-light", Typeface.NORMAL));
        hora.setGravity(Gravity.CENTER);
        col.addView(hora);
        TextView dia = label(new SimpleDateFormat("EEEE, d 'de' MMMM", new Locale("pt", "BR")).format(new Date()), 15, DIM, false);
        dia.setGravity(Gravity.CENTER);
        col.addView(dia);
        if (st.paired()) {
            TextView br = label("☀  Brief de hoje", 13, FG, true);
            br.setGravity(Gravity.CENTER);
            br.setPadding(dp(16), 0, dp(16), 0);
            br.setBackground(round(0x14ffffff, dp(16), LINE));
            LinearLayout.LayoutParams brl = new LinearLayout.LayoutParams(-2, dp(34)); brl.topMargin = dp(14); brl.gravity = Gravity.CENTER_HORIZONTAL;
            col.addView(br, brl);
            br.setOnClickListener(v -> ex.brief());
        }
        TextView busca = label("  Buscar ou digitar endereço", 15, DIM, false);
        busca.setBackground(round(PILL, dp(24), LINE));
        busca.setPadding(dp(18), 0, dp(18), 0);
        busca.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(-1, dp(50)); bl.setMargins(0, dp(28), 0, dp(26));
        col.addView(busca, bl);
        busca.setOnClickListener(v -> openCommand(false));
        col.addView(pinGrid(false), new LinearLayout.LayoutParams(-1, -2));
        sv.addView(col);
        return sv;
    }
    GridLayout pinGrid(boolean inDrawer) {
        GridLayout g = new GridLayout(this);
        g.setColumnCount(4);
        for (Store.Pin p : st.pins) {
            LinearLayout cell = new LinearLayout(this);
            cell.setOrientation(LinearLayout.VERTICAL);
            cell.setGravity(Gravity.CENTER_HORIZONTAL);
            cell.setPadding(0, dp(8), 0, dp(8));
            cell.addView(favicon(host(p.url), p.name, dp(50)));
            TextView n = label(p.name, 12, DIM, false);
            n.setGravity(Gravity.CENTER);
            LinearLayout.LayoutParams nl = new LinearLayout.LayoutParams(-1, -2); nl.topMargin = dp(6);
            cell.addView(n, nl);
            GridLayout.LayoutParams gl = new GridLayout.LayoutParams(GridLayout.spec(GridLayout.UNDEFINED), GridLayout.spec(GridLayout.UNDEFINED, 1f));
            gl.width = 0;
            g.addView(cell, gl);
            cell.setOnClickListener(v -> { closeOverlay(); goPin(p); });
            cell.setOnLongClickListener(v -> {
                List<Object[]> items = new ArrayList<>();
                items.add(new Object[]{"＋", "Abrir em nova aba", (Runnable) () -> { closeOverlay(); openNewTab(p.url); }});
                items.add(new Object[]{"✕", "Tirar dos atalhos", (Runnable) () -> { st.pins.remove(p); pinsChanged(); refreshOverlayOrStart(); }});
                sheet(p.name, items);
                return true;
            });
        }
        return g;
    }
    /** Atalho: se a aba atual está vazia, abre nela; senão, numa aba nova (como os atalhos do topo no PC). */
    void goPin(Store.Pin p) {
        Store.Tab t = curTab();
        if (t != null && t.url.isEmpty()) { t.url = p.url; showCurrent(); } else openNewTab(p.url);
    }
    View favicon(String h, String name, int size) {
        FrameLayout f = new FrameLayout(this);
        f.setBackground(round(0xff26262f, size / 3, LINE));
        Bitmap b = icons.get(h);
        if (b != null) {
            ImageView iv = new ImageView(this);
            iv.setImageBitmap(b);
            FrameLayout.LayoutParams l = new FrameLayout.LayoutParams(size / 2, size / 2, Gravity.CENTER);
            f.addView(iv, l);
        } else {
            TextView t = label(name.isEmpty() ? "?" : name.substring(0, 1).toUpperCase(), 12, FG, true);
            t.setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX, size * 0.40f);
            t.setIncludeFontPadding(false);
            t.setGravity(Gravity.CENTER);
            f.addView(t, new FrameLayout.LayoutParams(-1, -1));
        }
        f.setLayoutParams(new LinearLayout.LayoutParams(size, size));
        return f;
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
        dim.setBackgroundColor(0x99000000);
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
        bg.setColor(0xff15151b);
        bg.setCornerRadii(new float[]{dp(28), dp(28), dp(28), dp(28), dp(22), dp(22), dp(22), dp(22)});
        bg.setStroke(1, LINE);
        p.setBackground(bg);
        p.setElevation(dp(16));
        p.setPadding(dp(16), dp(10), dp(16), dp(16));
        View grip = new View(this);
        grip.setBackground(round(0x44ffffff, dp(3), 0));
        LinearLayout.LayoutParams gl = new LinearLayout.LayoutParams(dp(40), dp(5)); gl.gravity = Gravity.CENTER_HORIZONTAL; gl.bottomMargin = dp(10);
        p.addView(grip, gl);
        FrameLayout.LayoutParams l = new FrameLayout.LayoutParams(-1, heightPx, Gravity.BOTTOM);
        l.setMargins(dp(6), 0, dp(6), dp(6));
        dim.addView(p, l);
        p.setTranslationY(dp(60)); p.setAlpha(0);
        p.animate().translationY(0).alpha(1).setDuration(200).setInterpolator(new android.view.animation.DecelerateInterpolator(2f)).start();
        panel = p;
        return p;
    }

    // ---- gaveta: espaços · atalhos · abas (deslizar para os lados troca de espaço)
    boolean drawerOpen = false;
    void openDrawer() {
        closeOverlay();
        drawerOpen = true;
        FrameLayout dim = dimLayer();
        int h = (int) ((root.getHeight() - insTop - insBottom) * 0.82f);
        LinearLayout p = bottomPanel(dim, h);

        HorizontalScrollView hs = new HorizontalScrollView(this);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout chips = new LinearLayout(this);
        for (int k = 0; k < st.spaces.size(); k++) {
            final int K = k;
            Store.Space s = st.spaces.get(k);
            int[] c = Store.COLORS.get(s.color);
            TextView chip = label(s.name, 14, k == st.cur ? 0xff000000 : FG, true);
            chip.setPadding(dp(16), 0, dp(16), 0);
            chip.setGravity(Gravity.CENTER);
            chip.setBackground(round(k == st.cur ? (c != null ? blend(0xffffffff, c[0], 0.25f) : 0xffffffff) : 0x16ffffff, dp(18), 0));
            LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(-2, dp(36)); cl.rightMargin = dp(8);
            chips.addView(chip, cl);
            chip.setOnClickListener(v -> { switchSpace(K); openDrawer(); });
            chip.setOnLongClickListener(v -> { spaceMenu(K); return true; });
        }
        TextView add = label("＋", 16, FG, true);
        add.setGravity(Gravity.CENTER);
        add.setBackground(round(0x16ffffff, dp(18), 0));
        chips.addView(add, new LinearLayout.LayoutParams(dp(44), dp(36)));
        add.setOnClickListener(v -> addSpace());
        hs.addView(chips);
        p.addView(hs);

        ScrollView sv = new ScrollView(this);
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        TextView ph = label("ATALHOS", 11, FAINT, true);
        ph.setLetterSpacing(0.12f);
        LinearLayout.LayoutParams hl = new LinearLayout.LayoutParams(-2, -2); hl.setMargins(dp(4), dp(16), 0, dp(2));
        col.addView(ph, hl);
        col.addView(pinGrid(true), new LinearLayout.LayoutParams(-1, -2));

        LinearLayout tabsHead = new LinearLayout(this);
        tabsHead.setGravity(Gravity.CENTER_VERTICAL);
        TextView th = label("ABAS · " + st.space().tabs.size(), 11, FAINT, true);
        th.setLetterSpacing(0.12f);
        tabsHead.addView(th, new LinearLayout.LayoutParams(0, -2, 1));
        TextView nova = label("＋ Nova aba", 13, BLUE, true);
        nova.setPadding(dp(10), dp(6), dp(4), dp(6));
        tabsHead.addView(nova);
        nova.setOnClickListener(v -> { drawerOpen = false; closeOverlay(); openCommand(true); });
        LinearLayout.LayoutParams thl = new LinearLayout.LayoutParams(-1, -2); thl.setMargins(dp(4), dp(14), 0, dp(6));
        col.addView(tabsHead, thl);

        Store.Space s = st.space();
        for (int i = 0; i < s.tabs.size(); i++) {
            final int I = i;
            Store.Tab t = s.tabs.get(i);
            LinearLayout row = new LinearLayout(this);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(dp(10), 0, dp(4), 0);
            row.setBackground(round(i == s.active ? 0x22ffffff : 0x0affffff, dp(14), 0));
            row.addView(favicon(host(t.url), t.title.isEmpty() ? host(t.url) : t.title, dp(30)));
            LinearLayout txt = new LinearLayout(this);
            txt.setOrientation(LinearLayout.VERTICAL);
            txt.setPadding(dp(12), 0, dp(8), 0);
            txt.addView(label(t.url.isEmpty() ? "Nova aba" : (t.title.isEmpty() ? host(t.url) : t.title), 14, FG, i == s.active));
            if (!t.url.isEmpty()) txt.addView(label(host(t.url), 12, FAINT, false));
            row.addView(txt, new LinearLayout.LayoutParams(0, -2, 1));
            TextView x = iconBtn("✕");
            x.setTextSize(14); x.setTextColor(DIM);
            row.addView(x, new LinearLayout.LayoutParams(dp(40), dp(40)));
            x.setOnClickListener(v -> { closeTab(s, t); openDrawer(); });
            row.setOnClickListener(v -> { s.active = I; drawerOpen = false; closeOverlay(); showCurrent(); });
            LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-1, dp(58)); rl.bottomMargin = dp(6);
            col.addView(row, rl);
        }
        // abertas no computador (espaço com o mesmo nome)
        List<String[]> pc = st.pcTabs.get(s.name.toLowerCase());
        if (st.paired() && pc != null && !pc.isEmpty()) {
            TextView ch = label("NO COMPUTADOR · " + pc.size(), 11, FAINT, true);
            ch.setLetterSpacing(0.12f);
            LinearLayout.LayoutParams chl = new LinearLayout.LayoutParams(-2, -2); chl.setMargins(dp(4), dp(16), 0, dp(6));
            col.addView(ch, chl);
            for (String[] x : pc) {
                LinearLayout row = new LinearLayout(this);
                row.setGravity(Gravity.CENTER_VERTICAL);
                row.setPadding(dp(10), 0, dp(10), 0);
                row.setBackground(round(0x0affffff, dp(14), 0));
                row.addView(favicon(host(x[0]), x[1].isEmpty() ? host(x[0]) : x[1], dp(30)));
                LinearLayout txt = new LinearLayout(this);
                txt.setOrientation(LinearLayout.VERTICAL);
                txt.setPadding(dp(12), 0, dp(8), 0);
                txt.addView(label(x[1].isEmpty() ? host(x[0]) : x[1], 14, FG, false));
                txt.addView(label("▭ " + host(x[0]), 12, FAINT, false));
                row.addView(txt, new LinearLayout.LayoutParams(0, -2, 1));
                row.setOnClickListener(v -> { drawerOpen = false; closeOverlay(); openNewTab(x[0]); });
                LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-1, dp(58)); rl.bottomMargin = dp(6);
                col.addView(row, rl);
            }
        }
        sv.addView(col);
        p.addView(sv, new LinearLayout.LayoutParams(-1, 0, 1));

        GestureDetector gd = new GestureDetector(this, new GestureDetector.SimpleOnGestureListener() {
            @Override public boolean onFling(MotionEvent a, MotionEvent b, float vx, float vy) {
                if (a == null || Math.abs(vx) < Math.abs(vy) * 1.5 || Math.abs(vx) < 900) return false;
                int k = st.cur + (vx < 0 ? 1 : -1);
                if (k >= 0 && k < st.spaces.size()) { switchSpace(k); openDrawer(); }
                return true;
            }
        });
        sv.setOnTouchListener((v, e) -> { gd.onTouchEvent(e); return false; });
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
        items.add(new Object[]{"✎", "Renomear", (Runnable) () -> renameSpace(k)});
        items.add(new Object[]{"◐", "Trocar a cor", (Runnable) () -> {
            String[] keys = Store.COLORS.keySet().toArray(new String[0]);
            java.util.Arrays.sort(keys);
            Store.Space s = st.spaces.get(k);
            int i = java.util.Arrays.asList(keys).indexOf(s.color);
            s.color = keys[(i + 1) % keys.length];
            paintSpace(); saveSoon(); openDrawer();
        }});
        if (st.spaces.size() > 1) items.add(new Object[]{"✕", "Apagar o espaço (e as abas dele)", (Runnable) () -> {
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
        box.setBackgroundColor(0xf20b0b0f);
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
        inRow.setPadding(dp(18), 0, dp(6), 0);
        EditText in = new EditText(this);
        in.setBackground(null);
        in.setTextColor(FG); in.setHintTextColor(FAINT); in.setTextSize(16);
        in.setHint("Buscar ou digitar endereço");
        in.setSingleLine(true);
        in.setImeOptions(EditorInfo.IME_ACTION_GO);
        in.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_URI);
        Store.Tab t = curTab();
        if (!newTab && t != null && !t.url.isEmpty()) { in.setText(t.url); in.selectAll(); }
        inRow.addView(in, new LinearLayout.LayoutParams(0, dp(52), 1));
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
                    list.addView(sugRow("⇥", x.title.isEmpty() ? host(x.url) : x.title, "Ir para a aba · " + st.spaces.get(k).name, () -> {
                        closeOverlay(); st.cur = K; st.spaces.get(K).active = st.spaces.get(K).tabs.indexOf(x); paintSpace(); showCurrent();
                    }));
                }
            }
            java.util.Set<String> seen = new java.util.HashSet<>();
            if (!typed.trim().isEmpty()) for (Store.Pin p : st.pins) {
                String q2 = typed.trim().toLowerCase();
                if (!(p.name + " " + p.url).toLowerCase().contains(q2)) continue;
                seen.add(host(p.url) + "|" + p.name.toLowerCase());
                list.addView(sugRow("★", p.name, host(p.url), () -> go(p.url)));
            }
            for (String[] h : st.suggest(typed, 30)) {
                String key = host(h[0]) + "|" + (h[1].isEmpty() ? h[0] : h[1]).toLowerCase();
                if (!seen.add(key)) continue;                       // mesmo site e mesmo título: uma vez só
                list.addView(sugRow("◷", h[1].isEmpty() ? host(h[0]) : h[1], host(h[0]), () -> go(h[0])));
                if (seen.size() >= (typed.trim().isEmpty() ? 6 : 9)) break;
            }
            if (!typed.trim().isEmpty()) {
                boolean url = looksLikeUrl(typed.trim());
                list.addView(sugRow(url ? "↗" : "⌕", url ? typed.trim() : "Buscar “" + typed.trim() + "”", url ? "Abrir" : "Google", () -> go(resolve(typed))));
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
    View sugRow(String glyph, String title, String sub, Runnable act) {
        LinearLayout r = new LinearLayout(this);
        r.setGravity(Gravity.CENTER_VERTICAL);
        r.setPadding(dp(12), dp(10), dp(12), dp(10));
        r.setBackground(round(0x00000000, dp(14), 0));
        TextView g = label(glyph, 16, DIM, false);
        g.setGravity(Gravity.CENTER);
        r.addView(g, new LinearLayout.LayoutParams(dp(28), -2));
        LinearLayout t = new LinearLayout(this);
        t.setOrientation(LinearLayout.VERTICAL);
        t.setPadding(dp(10), 0, 0, 0);
        t.addView(label(title, 15, FG, false));
        if (sub != null && !sub.isEmpty()) t.addView(label(sub, 12, FAINT, false));
        r.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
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

    // ---- menu ⋯
    void openMenu() {
        Store.Tab t = curTab();
        WebView v = curView();
        boolean web = t != null && !t.url.isEmpty();
        List<Object[]> items = new ArrayList<>();
        if (v != null && v.canGoForward()) items.add(new Object[]{"→", "Avançar", (Runnable) v::goForward});
        if (v != null) items.add(new Object[]{"↻", "Recarregar", (Runnable) v::reload});
        if (web) {
            items.add(new Object[]{"↗", "Compartilhar", (Runnable) () -> share(t.url)});
            items.add(new Object[]{"⧉", "Copiar link", (Runnable) () -> copy(t.url, "Link copiado")});
            Store.Pin pin = null;
            for (Store.Pin p : st.pins) if (host(p.url).equals(host(t.url))) pin = p;
            final Store.Pin P = pin;
            items.add(P == null
                ? new Object[]{"★", "Fixar nos atalhos", (Runnable) () -> { st.pins.add(new Store.Pin(t.title.isEmpty() ? host(t.url) : shortName(t.title), t.url)); pinsChanged(); toast("Fixado nos atalhos"); }}
                : new Object[]{"☆", "Tirar dos atalhos", (Runnable) () -> { st.pins.remove(P); pinsChanged(); toast("Tirado dos atalhos"); }});
        }
        if (st.paired()) items.add(new Object[]{"✦", web ? "Perguntar à IA sobre esta página" : "Chat com a IA", (Runnable) ex::chat});
        if (st.paired()) items.add(new Object[]{"☀", "Brief de hoje", (Runnable) ex::brief});
        if (web && st.paired()) items.add(new Object[]{"▭", "Abrir no computador", (Runnable) () -> openOnPc(t.url)});
        items.add(new Object[]{"＋", "Nova aba", (Runnable) () -> openCommand(true)});
        items.add(new Object[]{st.desktop ? "▣" : "□", st.desktop ? "Versão para celular" : "Versão para computador", (Runnable) () -> {
            st.desktop = !st.desktop;
            for (WebView w : views.values()) w.getSettings().setUserAgentString(st.desktop ? DESKTOP_UA : null);
            WebView c = curView(); if (c != null) c.reload();
            saveSoon();
        }});
        items.add(new Object[]{"⛨", st.adblock ? "Bloqueio de anúncios: ligado (" + ad.blocked + " bloqueados)" : "Bloqueio de anúncios: desligado", (Runnable) () -> {
            st.adblock = !st.adblock; saveSoon(); toast(st.adblock ? "Bloqueio ligado" : "Bloqueio desligado");
            WebView c = curView(); if (c != null) c.reload();
        }});
        items.add(st.paired()
            ? new Object[]{"⇅", "Sincronizar com " + st.pcName + " agora", (Runnable) () -> syncNow(true)}
            : new Object[]{"⇅", "Conectar ao computador", (Runnable) this::connectPc});
        items.add(new Object[]{"⚙", "Tornar o navegador padrão", (Runnable) () -> {
            try { startActivity(new Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS)); } catch (Exception e) { toast("Abra Configurações › Apps padrão"); }
        }});
        sheet(web ? host(t.url) : "Orbe Navegador", items);
    }
    static String shortName(String title) {
        String s = title.split(" [-|·—–] ")[0].trim();
        return s.length() > 14 ? s.substring(0, 14) : s;
    }

    /** Folha de opções que sobe de baixo: items = {glifo, texto, Runnable}. */
    void sheet(String title, List<Object[]> items) {
        closeOverlay();
        FrameLayout dim = dimLayer();
        LinearLayout p = bottomPanel(dim, -2);
        TextView h = label(title, 13, FAINT, true);
        h.setPadding(dp(8), 0, 0, dp(8));
        p.addView(h);
        for (Object[] it : items) {
            LinearLayout r = new LinearLayout(this);
            r.setGravity(Gravity.CENTER_VERTICAL);
            r.setPadding(dp(10), 0, dp(10), 0);
            r.setBackground(round(0x0affffff, dp(14), 0));
            TextView g = label((String) it[0], 17, FG, false);
            g.setGravity(Gravity.CENTER);
            r.addView(g, new LinearLayout.LayoutParams(dp(32), -2));
            TextView l = label((String) it[1], 15, FG, false);
            l.setPadding(dp(10), 0, 0, 0);
            r.addView(l, new LinearLayout.LayoutParams(0, -2, 1));
            Runnable act = (Runnable) it[2];
            r.setOnClickListener(v -> { closeOverlay(); act.run(); });
            LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-1, dp(52)); rl.bottomMargin = dp(6);
            p.addView(r, rl);
        }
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
        ((FrameLayout.LayoutParams) toastView.getLayoutParams()).bottomMargin = insBottom + dp(8) + dp(52) + dp(12);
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

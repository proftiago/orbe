package dev.orbe.modulos;

import android.app.Activity;
import android.content.ContentValues;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Outline;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;
import android.text.Editable;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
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
import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Date;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Orbe Módulos: lista os módulos dos repositórios MMRL (Googlers Magisk Repo e Magisk Modules Alt Repo),
 * mostra para que serve cada um, baixa o zip para Downloads e instala pelo KernelSU (ksud, com root).
 */
public class Main extends Activity {
    static final int BG = 0xFF0B0B0F, CARD = 0xFF16161C, CARD2 = 0xFF1E1E26, LINE = 0x22FFFFFF, FG = 0xFFF4F4F6, DIM = 0xFF9A9AA6, FAINT = 0xFF63636E;
    static final String UA = "OrbeModulos/1.0 (Android)";
    static final String[][] REPOS = {
        {"Googlers Magisk Repo", "https://gr.dergoogler.com/gmr/json/modules.json"},
        {"Magisk Modules Alt Repo", "https://magisk-modules-alt-repo.github.io/json-v2/json/modules.json"},
    };
    /** Tipos: nome, ícone, cor, palavras-chave (em inglês, como vêm as descrições). */
    static final String[][] KINDS = {
        {"Privacidade", "shield", "#5B8DEF", "hide,hiding,root detection,integrity,safetynet,spoof,spoofing,privacy,keystore,detection,denylist,props,fingerprint,keybox"},
        {"Root e KernelSU", "box", "#2BC49A", "metamodule,magic mount,overlayfs,zygisk,lsposed,xposed,kernelsu,ksu,magisk,apatch,systemless,busybox,root"},
        {"Bateria", "battery", "#3FA66B", "battery,drain,charging,charge,doze,thermal,power saving,idle"},
        {"Desempenho", "bolt", "#E0913A", "performance,cpu,gpu,governor,game,games,gaming,fps,boost,ram,zram,tweak,tweaks,lag,smooth,scheduler"},
        {"Áudio", "speaker", "#D94F8A", "audio,sound,dolby,viper,volume,music,speaker,equalizer,dac,bluetooth codec"},
        {"Visual", "palette", "#8E5BE8", "font,fonts,emoji,emojis,theme,themes,icon,icons,boot animation,bootanimation,wallpaper,display,color,colors,navbar,statusbar,twemoji"},
        {"Rede", "wifi", "#1E9BD7", "network,wifi,dns,hosts,adblock,ad block,ads,proxy,ipv6,vpn,tether,hotspot,internet"},
        {"Sistema", "cpu", "#9AA0A6", "system,debloat,debloater,permission,permissions,google,gms,camera,ota,app,apps,sqlite,certificate,certificates,cert,packages"},
    };

    final Handler ui = new Handler(Looper.getMainLooper());
    final ExecutorService pool = Executors.newFixedThreadPool(3);
    SharedPreferences prefs;
    float dens;
    int topInset, bottomInset;
    FrameLayout root;
    LinearLayout list;
    TextView countText;
    EditText search;
    String kind = "Todos", sort = "Atualizados";
    final List<Mod> all = new ArrayList<>();
    final Set<String> installed = new HashSet<>();
    View sheet;
    ScrollView scroller;
    boolean first = true;

    int dp(float v) { return Math.round(v * dens); }

    static final class Mod {
        String id, name, author, version, desc, zip, source, support, repo;
        boolean verified;
        int stars;
        long time, size, versionCode;
        String kind = "Outros";
    }

    // ===================================================================== início
    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        dens = getResources().getDisplayMetrics().density;
        prefs = getSharedPreferences("modulos", MODE_PRIVATE);
        getWindow().setDecorFitsSystemWindows(false);
        root = new FrameLayout(this);
        root.setBackgroundColor(BG);
        setContentView(root);
        final boolean[] built = {false};
        root.setOnApplyWindowInsetsListener((v, ins) -> {
            android.graphics.Insets s = ins.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.ime());
            topInset = ins.getInsets(WindowInsets.Type.systemBars()).top;
            bottomInset = s.bottom;
            if (!built[0] && topInset > 0) { built[0] = true; build(); }
            return ins;
        });
        root.requestApplyInsets();
        ui.postDelayed(() -> { if (!built[0]) { built[0] = true; build(); } }, 400);
        getOnBackInvokedDispatcher().registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::back);
    }

    void back() {
        if (sheet != null) { closeSheet(); return; }
        if (search != null && search.getText().length() > 0) { search.setText(""); return; }
        finish();
    }
    @Override public boolean onKeyDown(int code, KeyEvent e) {
        if (code == KeyEvent.KEYCODE_BACK) { back(); return true; }
        return super.onKeyDown(code, e);
    }

    void build() {
        ScrollView sv = new ScrollView(this);
        scroller = sv;
        sv.setVerticalScrollBarEnabled(false);
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setFocusableInTouchMode(true);   // a busca não rouba o foco (e a rolagem) ao abrir
        col.requestFocus();
        col.setPadding(0, topInset + dp(14), 0, bottomInset + dp(30));
        sv.addView(col);
        root.addView(sv, new FrameLayout.LayoutParams(-1, -1));
        View scrim = new View(this);
        scrim.setBackground(new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, new int[]{0xF50B0B0F, 0xD90B0B0F, 0x000B0B0F}));
        root.addView(scrim, new FrameLayout.LayoutParams(-1, topInset + dp(22)));

        LinearLayout head = new LinearLayout(this);
        head.setGravity(Gravity.CENTER_VERTICAL);
        head.setPadding(dp(20), 0, dp(14), 0);
        LinearLayout ht = new LinearLayout(this); ht.setOrientation(LinearLayout.VERTICAL);
        countText = kicker("KernelSU · carregando…", DIM);
        ht.addView(countText);
        ht.addView(title("Módulos", 30));
        head.addView(ht, new LinearLayout.LayoutParams(0, -2, 1));
        head.addView(iconButton("reload", CARD, FG, 44, v -> load(true)), new LinearLayout.LayoutParams(dp(44), dp(44)));
        col.addView(head);

        // aviso curto
        LinearLayout warn = new LinearLayout(this);
        warn.setGravity(Gravity.CENTER_VERTICAL);
        warn.setPadding(dp(14), dp(12), dp(14), dp(12));
        warn.setBackground(round(0xFF221C12, 16, 0x33E0B04A));
        ImageView wi = new ImageView(this); wi.setImageDrawable(new Ic("shield", 0xFFE8C26A));
        warn.addView(wi, new LinearLayout.LayoutParams(dp(20), dp(20)));
        TextView wt = text("Módulos rodam como root. Instale só o que você entende e confira a fonte antes.", 12.5f, 0xFFE8D7AE, false);
        wt.setPadding(dp(10), 0, 0, 0);
        warn.addView(wt, new LinearLayout.LayoutParams(0, -2, 1));
        col.addView(warn, lin(-1, -2, 16, 16, 16, 0));

        // busca
        LinearLayout box = new LinearLayout(this);
        box.setGravity(Gravity.CENTER_VERTICAL);
        box.setPadding(dp(16), 0, dp(8), 0);
        box.setBackground(round(CARD, 24, LINE));
        ImageView si = new ImageView(this); si.setImageDrawable(new Ic("search", DIM));
        box.addView(si, new LinearLayout.LayoutParams(dp(20), dp(20)));
        search = new EditText(this);
        search.setHint("Buscar módulo…");
        search.setHintTextColor(FAINT); search.setTextColor(FG); search.setTextSize(15.5f);
        search.setBackground(null); search.setSingleLine(true);
        search.setImeOptions(EditorInfo.IME_ACTION_SEARCH);
        search.setPadding(dp(10), 0, dp(4), 0);
        search.addTextChangedListener(new TextWatcher() {
            public void beforeTextChanged(CharSequence s, int a, int b2, int c) {}
            public void onTextChanged(CharSequence s, int a, int b2, int c) {}
            public void afterTextChanged(Editable e) { render(); }
        });
        search.setOnEditorActionListener((v, a, e) -> { hideKb(); return true; });
        box.addView(search, new LinearLayout.LayoutParams(0, dp(50), 1));
        col.addView(box, lin(-1, dp(50), 16, 14, 16, 10));

        // tipos
        HorizontalScrollView hs = new HorizontalScrollView(this);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout chips = new LinearLayout(this);
        chips.setPadding(dp(16), 0, dp(16), 0);
        List<String> names = new ArrayList<>();
        names.add("Todos"); for (String[] k : KINDS) names.add(k[0]); names.add("Outros");
        List<TextView> cs = new ArrayList<>();
        for (String n : names) {
            TextView c = chip(n, n.equals(kind));
            c.setOnClickListener(v -> { kind = n; for (TextView x : cs) styleChip(x, x.getText().toString().equals(n)); render(); });
            cs.add(c);
            chips.addView(c, lin(-2, -2, 0, 0, 8, 0));
        }
        hs.addView(chips);
        col.addView(hs);

        // ordem
        LinearLayout sorts = new LinearLayout(this);
        sorts.setPadding(dp(20), dp(12), dp(16), dp(6));
        sorts.setGravity(Gravity.CENTER_VERTICAL);
        sorts.addView(text("Ordenar:", 12.5f, FAINT, false));
        List<TextView> ss = new ArrayList<>();
        for (String n : new String[]{"Atualizados", "Estrelas", "A–Z"}) {
            TextView t = text(n, 12.5f, n.equals(sort) ? FG : DIM, n.equals(sort));
            t.setPadding(dp(12), dp(4), 0, dp(4));
            t.setOnClickListener(v -> { sort = n; for (TextView x : ss) { boolean on = x.getText().toString().equals(n); x.setTextColor(on ? FG : DIM); x.setTypeface(Typeface.create("sans-serif", on ? Typeface.BOLD : Typeface.NORMAL)); } render(); });
            ss.add(t);
            sorts.addView(t);
        }
        col.addView(sorts);

        list = new LinearLayout(this);
        list.setOrientation(LinearLayout.VERTICAL);
        list.setPadding(dp(16), dp(4), dp(16), 0);
        col.addView(list);
        load(false);
        if (prefs.getBoolean("rootOk", false)) checkInstalled();
    }

    // ===================================================================== dados
    void load(boolean force) {
        list.removeAllViews();
        list.addView(note("Carregando os repositórios…"));
        pool.execute(() -> {
            List<Mod> mods = new ArrayList<>();
            int ok = 0;
            for (String[] r : REPOS) {
                try {
                    JSONObject o = new JSONObject(fetch(r[1], force));
                    JSONArray a = o.getJSONArray("modules");
                    for (int i = 0; i < a.length(); i++) {
                        Mod m = parse(a.getJSONObject(i), r[0]);
                        if (m != null) mods.add(m);
                    }
                    ok++;
                } catch (Exception ignored) {}
            }
            final int okf = ok;
            ui.post(() -> {
                all.clear(); all.addAll(mods);
                countText.setText(("KernelSU · " + all.size() + " módulos · " + okf + " repositórios").toUpperCase(Locale.ROOT));
                if (all.isEmpty()) { list.removeAllViews(); TextView n = note("Sem conexão. Toque para tentar de novo."); n.setOnClickListener(v -> load(true)); list.addView(n); return; }
                render();
            });
        });
    }

    String fetch(String url, boolean force) throws Exception {
        File f = new File(getCacheDir(), "repo-" + Integer.toHexString(url.hashCode()) + ".json");
        if (!force && f.exists() && System.currentTimeMillis() - f.lastModified() < 3600_000L)
            return new String(java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8");
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setRequestProperty("User-Agent", UA);
        c.setConnectTimeout(15000); c.setReadTimeout(30000);
        try (InputStream in = c.getInputStream()) {
            byte[] d = in.readAllBytes();
            java.nio.file.Files.write(f.toPath(), d);
            return new String(d, "UTF-8");
        } catch (Exception e) {
            if (f.exists()) return new String(java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8");
            throw e;
        } finally { c.disconnect(); }
    }

    Mod parse(JSONObject o, String repo) {
        Mod m = new Mod();
        m.id = o.optString("id"); m.name = o.optString("name", m.id); m.author = o.optString("author");
        m.version = o.optString("version"); m.versionCode = o.optLong("versionCode");
        m.desc = o.optString("description").trim(); m.repo = repo;
        m.verified = o.optBoolean("verified"); m.stars = o.optInt("stars");
        m.support = o.optString("support");
        JSONObject tr = o.optJSONObject("track");
        if (tr != null) m.source = tr.optString("source");
        JSONArray v = o.optJSONArray("versions");
        if (v == null || v.length() == 0) return null;
        JSONObject last = v.optJSONObject(v.length() - 1);
        m.zip = last.optString("zipUrl");
        if (TextUtils.isEmpty(m.zip)) return null;
        double ts = o.optDouble("timestamp", last.optDouble("timestamp", 0));
        m.time = ts > 1e12 ? (long) ts : (long) (ts * 1000);
        m.size = o.optLong("size", last.optLong("size", 0));
        String hay = (" " + m.name + " " + m.desc + " " + m.id + " ").toLowerCase(Locale.ROOT);
        outer:
        for (String[] k : KINDS) for (String w : k[3].split(","))
            if (!w.isEmpty() && java.util.regex.Pattern.compile("(?<![a-z0-9])" + java.util.regex.Pattern.quote(w) + "(?![a-z0-9])").matcher(hay).find()) { m.kind = k[0]; break outer; }
        return m;
    }

    // ===================================================================== lista
    void render() {
        if (list == null || all.isEmpty()) return;
        String q = search.getText().toString().trim().toLowerCase(Locale.ROOT);
        List<Mod> l = new ArrayList<>();
        for (Mod m : all) {
            if (!kind.equals("Todos") && !kind.equals(m.kind)) continue;
            if (!q.isEmpty() && !(m.name + " " + m.desc + " " + m.author + " " + m.id).toLowerCase(Locale.ROOT).contains(q)) continue;
            l.add(m);
        }
        if (sort.equals("Estrelas")) Collections.sort(l, (a, b) -> b.stars - a.stars);
        else if (sort.equals("A–Z")) Collections.sort(l, (a, b) -> a.name.compareToIgnoreCase(b.name));
        else Collections.sort(l, (a, b) -> Long.compare(b.time, a.time));
        list.removeAllViews();
        if (l.isEmpty()) { list.addView(note("Nenhum módulo encontrado.")); return; }
        for (Mod m : l) list.addView(card(m), lin(-1, -2, 0, 0, 0, 10));
        if (scroller != null && first) { first = false; scroller.post(() -> scroller.scrollTo(0, 0)); }
    }

    String[] kindOf(String name) {
        for (String[] k : KINDS) if (k[0].equals(name)) return k;
        return new String[]{"Outros", "wrench", "#7C8696", ""};
    }

    View card(Mod m) {
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(dp(16), dp(14), dp(16), dp(14));
        c.setBackground(round(CARD, 20, LINE));

        String[] k = kindOf(m.kind);
        int kc = android.graphics.Color.parseColor(k[2]);
        LinearLayout top = new LinearLayout(this);
        top.setGravity(Gravity.CENTER_VERTICAL);
        FrameLayout ic = new FrameLayout(this);
        ic.setBackground(round((kc & 0x00FFFFFF) | 0x33000000, 12, 0));
        ImageView ii = new ImageView(this); ii.setImageDrawable(new Ic(k[1], kc));
        ic.addView(ii, new FrameLayout.LayoutParams(dp(20), dp(20), Gravity.CENTER));
        top.addView(ic, new LinearLayout.LayoutParams(dp(40), dp(40)));
        LinearLayout nm = new LinearLayout(this); nm.setOrientation(LinearLayout.VERTICAL);
        nm.setPadding(dp(12), 0, dp(8), 0);
        TextView t = title(m.name, 16.5f); t.setMaxLines(2); t.setEllipsize(TextUtils.TruncateAt.END);
        nm.addView(t);
        nm.addView(text((m.author.isEmpty() ? "autor desconhecido" : m.author) + " · " + m.version, 12.5f, DIM, false));
        top.addView(nm, new LinearLayout.LayoutParams(0, -2, 1));
        if (installed.contains(m.id)) top.addView(badge("Instalado", 0xFF2E9E5B));
        else if (m.verified) top.addView(badge("Verificado", 0xFF3A7BD5));
        c.addView(top);

        TextView kt = kicker("Para que serve · " + m.kind, kc);
        kt.setPadding(0, dp(12), 0, dp(4));
        c.addView(kt);
        TextView d = text(m.desc.isEmpty() ? "Sem descrição." : m.desc, 14, 0xFFD6D6DE, false);
        d.setMaxLines(4); d.setEllipsize(TextUtils.TruncateAt.END);
        d.setLineSpacing(0, 1.12f);
        c.addView(d);

        StringBuilder meta = new StringBuilder();
        if (m.time > 0) meta.append("Atualizado ").append(new SimpleDateFormat("dd/MM/yyyy", Locale.ROOT).format(new Date(m.time)));
        if (m.size > 0) meta.append(meta.length() > 0 ? " · " : "").append(size(m.size));
        if (m.stars > 0) meta.append(" · ★ ").append(m.stars);
        TextView mt = text(meta.toString(), 12, FAINT, false);
        mt.setPadding(0, dp(8), 0, 0);
        c.addView(mt);

        LinearLayout acts = new LinearLayout(this);
        acts.setPadding(0, dp(12), 0, 0);
        acts.setGravity(Gravity.CENTER_VERTICAL);
        TextView dl = pill("Baixar", FG, 0xFF111111, "download");
        dl.setOnClickListener(v -> download(m));
        acts.addView(dl, new LinearLayout.LayoutParams(0, dp(42), 1));
        TextView in = pill(installed.contains(m.id) ? "Reinstalar" : "Instalar", CARD2, FG, "box");
        in.setOnClickListener(v -> confirmInstall(m));
        acts.addView(in, lin(0, dp(42), 8, 0, 0, 0));
        ((LinearLayout.LayoutParams) in.getLayoutParams()).weight = 1;
        c.addView(acts);

        c.setOnClickListener(v -> details(m));
        return c;
    }

    String size(long b) { return b > 1024 * 1024 ? String.format(Locale.ROOT, "%.1f MB", b / 1048576.0) : Math.max(1, b / 1024) + " KB"; }

    // ===================================================================== detalhes
    void details(Mod m) {
        LinearLayout s = sheetBase();
        String[] k = kindOf(m.kind);
        s.addView(kicker("Para que serve · " + m.kind, android.graphics.Color.parseColor(k[2])));
        TextView t = title(m.name, 22); t.setPadding(0, dp(4), 0, dp(2));
        s.addView(t);
        s.addView(text("por " + (m.author.isEmpty() ? "?" : m.author) + " · versão " + m.version, 13, DIM, false));
        ScrollView sc = new ScrollView(this);
        TextView d = text(m.desc.isEmpty() ? "Sem descrição." : m.desc, 15, 0xFFE2E2E8, false);
        d.setLineSpacing(0, 1.18f);
        d.setTextIsSelectable(true);
        sc.addView(d);
        s.addView(sc, lin(-1, -2, 0, 14, 0, 0));
        ((LinearLayout.LayoutParams) sc.getLayoutParams()).height = Math.min(dp(260), -2);
        TextView info = text("Repositório: " + m.repo + "\nID: " + m.id + (m.size > 0 ? "\nTamanho: " + size(m.size) : ""), 12.5f, FAINT, false);
        info.setPadding(0, dp(12), 0, 0);
        s.addView(info);
        LinearLayout links = new LinearLayout(this);
        links.setPadding(0, dp(14), 0, 0);
        if (!TextUtils.isEmpty(m.source)) { TextView l = pill("Código-fonte", CARD2, FG, "open"); l.setOnClickListener(v -> open(m.source)); links.addView(l, new LinearLayout.LayoutParams(0, dp(42), 1)); }
        if (!TextUtils.isEmpty(m.support)) { TextView l = pill("Suporte", CARD2, FG, "open"); l.setOnClickListener(v -> open(m.support)); links.addView(l, lin(0, dp(42), links.getChildCount() > 0 ? 8 : 0, 0, 0, 0)); ((LinearLayout.LayoutParams) l.getLayoutParams()).weight = 1; }
        if (links.getChildCount() > 0) s.addView(links);
        LinearLayout acts = new LinearLayout(this);
        acts.setPadding(0, dp(10), 0, 0);
        TextView dl = pill("Baixar", FG, 0xFF111111, "download");
        dl.setOnClickListener(v -> { closeSheet(); download(m); });
        acts.addView(dl, new LinearLayout.LayoutParams(0, dp(48), 1));
        TextView in = pill("Instalar", 0xFF2E9E5B, FG, "box");
        in.setOnClickListener(v -> { closeSheet(); confirmInstall(m); });
        acts.addView(in, lin(0, dp(48), 8, 0, 0, 0));
        ((LinearLayout.LayoutParams) in.getLayoutParams()).weight = 1;
        s.addView(acts);
        showSheet(s);
    }

    void open(String url) {
        try { startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url))); } catch (Exception e) { toast("Não consegui abrir o link"); }
    }

    // ===================================================================== baixar e instalar
    File zipFile(Mod m) {
        File d = new File(getFilesDir(), "zips"); d.mkdirs();
        return new File(d, m.id.replaceAll("[^A-Za-z0-9._-]", "_") + "-" + m.versionCode + ".zip");
    }

    File fetchZip(Mod m) throws Exception {
        File f = zipFile(m);
        if (f.exists() && f.length() > 0) return f;
        File tmp = new File(f.getPath() + ".part");
        HttpURLConnection c = (HttpURLConnection) new URL(m.zip).openConnection();
        c.setRequestProperty("User-Agent", UA);
        c.setConnectTimeout(15000); c.setReadTimeout(60000);
        c.setInstanceFollowRedirects(true);
        try (InputStream in = c.getInputStream(); OutputStream out = new FileOutputStream(tmp)) {
            byte[] buf = new byte[64 * 1024]; int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
        } finally { c.disconnect(); }
        // confere se é zip de verdade (PK)
        try (InputStream in = new FileInputStream(tmp)) {
            byte[] h = new byte[2];
            if (in.read(h) != 2 || h[0] != 'P' || h[1] != 'K') { tmp.delete(); throw new Exception("o arquivo baixado não é um zip"); }
        }
        tmp.renameTo(f);
        return f;
    }

    void download(Mod m) {
        toast("Baixando " + m.name + "…");
        pool.execute(() -> {
            try {
                File f = fetchZip(m);
                ContentValues cv = new ContentValues();
                cv.put(MediaStore.Downloads.DISPLAY_NAME, f.getName());
                cv.put(MediaStore.Downloads.MIME_TYPE, "application/zip");
                cv.put(MediaStore.Downloads.RELATIVE_PATH, "Download/Módulos KernelSU");
                Uri u = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                try (InputStream in = new FileInputStream(f); OutputStream out = getContentResolver().openOutputStream(u)) {
                    byte[] buf = new byte[64 * 1024]; int n;
                    while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                }
                toast("Salvo em Downloads › Módulos KernelSU");
            } catch (Exception e) { toast("Não consegui baixar: " + e.getMessage()); }
        });
    }

    void confirmInstall(Mod m) {
        LinearLayout s = sheetBase();
        s.addView(title("Instalar " + m.name + "?", 20));
        TextView t = text("O módulo vai rodar como root no próximo reinício. O KernelSU pode pedir a sua autorização para este app.\n\nFonte: " + m.repo + (TextUtils.isEmpty(m.source) ? "" : "\n" + m.source), 14, DIM, false);
        t.setPadding(0, dp(8), 0, dp(14));
        s.addView(t);
        LinearLayout acts = new LinearLayout(this);
        TextView no = pill("Cancelar", CARD2, FG, null);
        no.setOnClickListener(v -> closeSheet());
        acts.addView(no, new LinearLayout.LayoutParams(0, dp(48), 1));
        TextView yes = pill("Instalar", 0xFF2E9E5B, FG, "box");
        yes.setOnClickListener(v -> { closeSheet(); install(m); });
        acts.addView(yes, lin(0, dp(48), 8, 0, 0, 0));
        ((LinearLayout.LayoutParams) yes.getLayoutParams()).weight = 1;
        s.addView(acts);
        showSheet(s);
    }

    void install(Mod m) {
        LinearLayout s = sheetBase();
        s.addView(title("Instalando " + m.name, 20));
        TextView log = text("Baixando…\n", 12.5f, 0xFFCFCFD8, false);
        log.setTypeface(Typeface.MONOSPACE);
        ScrollView sc = new ScrollView(this);
        sc.addView(log);
        s.addView(sc, lin(-1, dp(220), 0, 12, 0, 12));
        LinearLayout acts = new LinearLayout(this);
        TextView close = pill("Fechar", CARD2, FG, null);
        close.setOnClickListener(v -> closeSheet());
        acts.addView(close, new LinearLayout.LayoutParams(0, dp(48), 1));
        TextView reboot = pill("Reiniciar agora", FG, 0xFF111111, "reload");
        reboot.setVisibility(View.GONE);
        reboot.setOnClickListener(v -> pool.execute(() -> su("svc power reboot || reboot")));
        acts.addView(reboot, lin(0, dp(48), 8, 0, 0, 0));
        ((LinearLayout.LayoutParams) reboot.getLayoutParams()).weight = 1;
        s.addView(acts);
        showSheet(s);
        pool.execute(() -> {
            try {
                File f = fetchZip(m);
                post(log, sc, "Zip pronto (" + size(f.length()) + "). Pedindo root ao KernelSU…\n");
                String out = su("/data/adb/ksud module install '" + f.getAbsolutePath() + "' 2>&1; echo \"[saida $?]\"");
                post(log, sc, out);
                boolean ok = out.contains("[saida 0]");
                if (out.contains("denied") || out.contains("not found") && !out.contains("[saida")) ok = false;
                final boolean okf = ok;
                ui.post(() -> {
                    if (okf) {
                        prefs.edit().putBoolean("rootOk", true).apply();
                        installed.add(m.id);
                        post(log, sc, "\n✓ Instalado. Reinicie o celular para ativar.\n");
                        reboot.setVisibility(View.VISIBLE);
                        render();
                    } else post(log, sc, "\n✗ Não instalou. Veja a mensagem acima (o root foi liberado para este app no KernelSU?).\n");
                });
            } catch (Exception e) { post(log, sc, "Erro: " + e.getMessage() + "\n"); }
        });
    }

    void post(TextView log, ScrollView sc, String s) { ui.post(() -> { log.append(s); sc.post(() -> sc.fullScroll(View.FOCUS_DOWN)); }); }

    /** Roda um comando como root (su do KernelSU) e devolve a saída. */
    String su(String cmd) {
        try {
            Process p = new ProcessBuilder("su", "-c", cmd).redirectErrorStream(true).start();
            StringBuilder sb = new StringBuilder();
            try (BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String line; while ((line = r.readLine()) != null) sb.append(line).append('\n');
            }
            p.waitFor();
            return sb.toString();
        } catch (Exception e) { return "su indisponível: " + e.getMessage() + "\n"; }
    }

    void checkInstalled() {
        pool.execute(() -> {
            String out = su("ls /data/adb/modules");
            ui.post(() -> {
                installed.clear();
                for (String l : out.split("\n")) if (!l.trim().isEmpty() && !l.contains(" ")) installed.add(l.trim());
                render();
            });
        });
    }

    // ===================================================================== folha de baixo
    LinearLayout sheetBase() {
        LinearLayout s = new LinearLayout(this);
        s.setOrientation(LinearLayout.VERTICAL);
        s.setPadding(dp(20), dp(12), dp(20), bottomInset + dp(20));
        GradientDrawable g = new GradientDrawable();
        g.setColor(0xFF15151B);
        float r = dp(28); g.setCornerRadii(new float[]{r, r, r, r, 0, 0, 0, 0});
        s.setBackground(g);
        View grab = new View(this); grab.setBackground(round(0x44FFFFFF, 3, 0));
        LinearLayout.LayoutParams glp = new LinearLayout.LayoutParams(dp(40), dp(5)); glp.gravity = Gravity.CENTER_HORIZONTAL; glp.bottomMargin = dp(16);
        s.addView(grab, glp);
        s.setOnClickListener(v -> {});
        return s;
    }

    void showSheet(LinearLayout s) {
        if (sheet != null) root.removeView(sheet);
        FrameLayout dim = new FrameLayout(this);
        dim.setBackgroundColor(0x99000000);
        dim.addView(s, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));
        dim.setOnClickListener(v -> closeSheet());
        root.addView(dim, new FrameLayout.LayoutParams(-1, -1));
        sheet = dim;
        s.setTranslationY(dp(400));
        s.animate().translationY(0).setDuration(260).setInterpolator(new android.view.animation.DecelerateInterpolator(2.2f)).start();
    }

    void closeSheet() { if (sheet != null) { root.removeView(sheet); sheet = null; } }

    // ===================================================================== helpers de UI
    TextView text(String s, float sp, int color, boolean bold) {
        TextView t = new TextView(this);
        t.setText(s); t.setTextSize(sp); t.setTextColor(color);
        t.setTypeface(Typeface.create("sans-serif", bold ? Typeface.BOLD : Typeface.NORMAL));
        return t;
    }
    TextView title(String s, float sp) { TextView t = text(s, sp, FG, true); t.setLetterSpacing(-0.02f); return t; }
    TextView kicker(String s, int color) { TextView t = text(s.toUpperCase(Locale.ROOT), 10.5f, color, true); t.setLetterSpacing(0.14f); return t; }
    TextView note(String s) { TextView t = text(s, 14, DIM, false); t.setGravity(Gravity.CENTER); t.setPadding(0, dp(40), 0, dp(40)); return t; }
    TextView badge(String s, int color) {
        TextView b = text(s, 10.5f, FG, true);
        b.setPadding(dp(9), dp(3), dp(9), dp(3));
        b.setBackground(round(color, 10, 0));
        return b;
    }
    TextView chip(String s, boolean on) { TextView c = text(s, 13, FG, true); c.setPadding(dp(14), dp(8), dp(14), dp(8)); styleChip(c, on); return c; }
    void styleChip(TextView c, boolean on) { c.setTextColor(on ? 0xFF111111 : FG); c.setBackground(round(on ? FG : CARD, 18, on ? 0 : LINE)); }
    TextView pill(String s, int bg, int fg, String icon) {
        TextView t = text(s, 14.5f, fg, true);
        t.setGravity(Gravity.CENTER);
        t.setPadding(dp(14), 0, dp(14), 0);
        t.setBackground(round(bg, 21, 0));
        if (icon != null) {
            // ícone desenhado dentro do texto (imagem antes da palavra), assim fica colado e centralizado
            Ic d = new Ic(icon, fg); d.setBounds(0, 0, dp(18), dp(18));
            android.text.SpannableString sp = new android.text.SpannableString("  " + s);
            sp.setSpan(new android.text.style.ImageSpan(d, android.text.style.DynamicDrawableSpan.ALIGN_CENTER), 0, 1, 0);
            t.setText(sp);
        }
        pressable(t);
        return t;
    }
    GradientDrawable round(int color, float r, int stroke) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color); g.setCornerRadius(dp(r));
        if (stroke != 0) g.setStroke(Math.max(1, dp(0.8f)), stroke);
        return g;
    }
    LinearLayout.LayoutParams lin(int w, int h, int l, int t, int r, int b) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(w, h);
        p.setMargins(dp(l), dp(t), dp(r), dp(b));
        return p;
    }
    void pressable(View v) {
        v.setOnTouchListener((vv, e) -> {
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN: vv.animate().scaleX(0.97f).scaleY(0.97f).setDuration(90).start(); break;
                case MotionEvent.ACTION_UP: case MotionEvent.ACTION_CANCEL: vv.animate().scaleX(1f).scaleY(1f).setDuration(140).start(); break;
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
    void hideKb() {
        InputMethodManager im = (InputMethodManager) getSystemService(INPUT_METHOD_SERVICE);
        im.hideSoftInputFromWindow(search.getWindowToken(), 0);
        search.clearFocus();
    }
}

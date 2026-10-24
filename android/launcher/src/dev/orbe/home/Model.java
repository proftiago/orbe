package dev.orbe.home;

import android.app.usage.UsageStats;
import android.app.usage.UsageStatsManager;
import android.content.Context;
import android.content.Intent;
import android.content.pm.LauncherActivityInfo;
import android.content.pm.LauncherApps;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.graphics.drawable.Drawable;
import android.net.Uri;
import android.os.Process;
import android.os.UserHandle;
import android.os.UserManager;
import android.provider.MediaStore;
import android.provider.Telephony;
import android.telecom.TelecomManager;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.text.Collator;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

/** Apps instalados e o que está em cada página, no dock e em Hoje (salvo em layout.json). */
final class Model {
    static int COLS = 4, ROWS = 6;                 // vem dos Ajustes (grade)
    static final int DOCK = 4;
    static boolean free = true;                    // posição livre (Ajustes): cada item guarda a sua célula

    final Context ctx;
    final LauncherApps la;
    final UserManager um;
    final PackageManager pm;
    final int iconPx;
    final Map<String, AppInfo> apps = new HashMap<>();
    final ArrayList<ArrayList<Item>> pages = new ArrayList<>();
    final ArrayList<Item> dock = new ArrayList<>();
    final ArrayList<Item> today = new ArrayList<>();
    boolean addNewToHome = true;
    final java.util.Set<String> hidden = new java.util.HashSet<>();                       // apps ocultos
    final java.util.Set<List<Item>> hiddenPages = java.util.Collections.newSetFromMap(new java.util.IdentityHashMap<>());
    /** Nome fixo de cada página (as Rotinas guardam quais páginas mostrar). */
    private final java.util.IdentityHashMap<List<Item>, String> pageIds = new java.util.IdentityHashMap<>();
    private final File file;
    private final Collator collator = Collator.getInstance(Tr.loc());

    Model(Context c, int iconPx) {
        ctx = c;
        this.iconPx = iconPx;
        la = c.getSystemService(LauncherApps.class);
        um = c.getSystemService(UserManager.class);
        pm = c.getPackageManager();
        file = new File(c.getFilesDir(), "layout.json");
        collator.setStrength(Collator.PRIMARY);
    }

    // ---------- Apps ----------

    String key(android.content.ComponentName cn, UserHandle u) {
        return cn.flattenToShortString() + "#" + um.getSerialNumberForUser(u);
    }

    /** Monta um AppInfo (pode rodar fora da thread principal). */
    AppInfo build(LauncherActivityInfo i) {
        AppInfo a = new AppInfo(key(i.getComponentName(), i.getUser()), i.getComponentName(), i.getUser());
        a.label = String.valueOf(i.getLabel());
        a.installed = i.getFirstInstallTime();
        Drawable d = i.getIcon(0);
        if (!i.getUser().equals(Process.myUserHandle())) d = pm.getUserBadgedIcon(d, i.getUser());
        a.raw = d;
        a.icon = Icons.render(d, iconPx);
        a.category = Categories.of(i.getApplicationInfo(), a.pkg());
        return a;
    }

    List<AppInfo> buildPackage(String pkg, UserHandle u) {
        ArrayList<AppInfo> out = new ArrayList<>();
        try {
            for (LauncherActivityInfo i : la.getActivityList(pkg, u)) out.add(build(i));
        } catch (Exception ignored) {
        }
        return out;
    }

    void loadAll() {
        HashMap<String, AppInfo> fresh = new HashMap<>();
        for (UserHandle u : um.getUserProfiles())
            for (LauncherActivityInfo i : la.getActivityList(null, u)) {
                AppInfo a = build(i);
                fresh.put(a.key, a);
            }
        apps.clear();
        apps.putAll(fresh);
        loadUsage();
    }

    void replacePackage(String pkg, UserHandle u, List<AppInfo> list) {
        apps.values().removeIf(a -> a.pkg().equals(pkg) && a.user.equals(u));
        for (AppInfo a : list) apps.put(a.key, a);
    }

    void loadUsage() {
        try {
            UsageStatsManager usm = ctx.getSystemService(UsageStatsManager.class);
            long now = System.currentTimeMillis();
            Map<String, UsageStats> m = usm.queryAndAggregateUsageStats(now - 14L * 86_400_000L, now);
            for (AppInfo a : apps.values()) {
                UsageStats s = m.get(a.pkg());
                a.usage = s != null ? s.getTotalTimeInForeground() : 0;
            }
        } catch (Exception ignored) {
        }
    }

    AppInfo app(String key) { return key == null ? null : apps.get(key); }

    boolean isHidden(AppInfo a) { return hidden.contains(a.key); }

    /** Apps que aparecem na Biblioteca e na busca (sem os ocultos). */
    List<AppInfo> visibleApps() {
        ArrayList<AppInfo> l = new ArrayList<>(apps.values());
        l.removeIf(this::isHidden);
        return l;
    }

    List<AppInfo> hiddenApps() {
        ArrayList<AppInfo> l = new ArrayList<>(apps.values());
        l.removeIf(a -> !isHidden(a));
        l.sort((a, b) -> collator.compare(a.label, b.label));
        return l;
    }

    String pageId(List<Item> p) {
        String id = pageIds.get(p);
        if (id == null) {
            id = Long.toString(System.nanoTime() ^ System.identityHashCode(p), 36);
            pageIds.put(p, id);
        }
        return id;
    }

    /** Páginas à mostra (as escondidas em "Editar Páginas" ficam de fora). Com uma Rotina ligada, só as dela. */
    List<ArrayList<Item>> visiblePages() {
        ArrayList<ArrayList<Item>> l = new ArrayList<>();
        java.util.Set<String> only = Rotinas.pagesNow();
        if (only != null) {
            for (ArrayList<Item> p : pages) if (only.contains(pageId(p))) l.add(p);
            if (!l.isEmpty()) return l;
        }
        for (ArrayList<Item> p : pages) if (!hiddenPages.contains(p)) l.add(p);
        if (l.isEmpty() && !pages.isEmpty()) { hiddenPages.clear(); l.addAll(pages); }
        return l;
    }

    /** Tira um app de todo lugar da tela de início (páginas, pastas, dock). */
    void removeEverywhere(String key) {
        ArrayList<List<Item>> all = new ArrayList<>(pages);
        all.add(dock);
        for (List<Item> l : all) {
            l.removeIf(i -> i.type == Item.APP && key.equals(i.key));
            for (Item i : l) if (i.type == Item.FOLDER) i.apps.remove(key);
        }
        normalize();
    }

    AppInfo byPackage(String pkg) {
        if (pkg == null) return null;
        for (AppInfo a : apps.values())
            if (a.pkg().equals(pkg) && a.user.equals(Process.myUserHandle())) return a;
        return null;
    }

    List<AppInfo> sorted() {
        ArrayList<AppInfo> l = new ArrayList<>(visibleApps());
        l.sort((a, b) -> collator.compare(a.label, b.label));
        return l;
    }

    List<AppInfo> mostUsed(int n) {
        ArrayList<AppInfo> l = new ArrayList<>(visibleApps());
        l.removeIf(a -> a.usage <= 0);
        l.sort((a, b) -> Long.compare(b.usage, a.usage));
        return l.subList(0, Math.min(n, l.size()));
    }

    List<AppInfo> recent(int n) {
        ArrayList<AppInfo> l = new ArrayList<>(visibleApps());
        l.sort((a, b) -> Long.compare(b.installed, a.installed));
        return l.subList(0, Math.min(n, l.size()));
    }

    /** Categoria → apps (mais usados primeiro), categorias com mais uso primeiro. */
    List<Map.Entry<String, List<AppInfo>>> categories() {
        TreeMap<String, List<AppInfo>> m = new TreeMap<>(collator);
        for (AppInfo a : visibleApps()) m.computeIfAbsent(a.category, k -> new ArrayList<>()).add(a);
        ArrayList<Map.Entry<String, List<AppInfo>>> out = new ArrayList<>(m.entrySet());
        for (Map.Entry<String, List<AppInfo>> e : out)
            e.getValue().sort((a, b) -> a.usage != b.usage ? Long.compare(b.usage, a.usage) : collator.compare(a.label, b.label));
        out.sort((a, b) -> {
            if (a.getKey().equals(Tr.t("Outros"))) return 1;
            if (b.getKey().equals(Tr.t("Outros"))) return -1;
            return Long.compare(total(b.getValue()), total(a.getValue()));
        });
        return out;
    }

    private static long total(List<AppInfo> l) {
        long t = 0;
        for (AppInfo a : l) t += a.usage;
        return t;
    }

    int compareLabels(String a, String b) { return collator.compare(a, b); }

    // ---------- Tela de início ----------

    boolean load() {
        try {
            if (!file.exists()) return false;
            JSONObject o = new JSONObject(new String(Files.readAllBytes(file.toPath()), StandardCharsets.UTF_8));
            pages.clear();
            dock.clear();
            today.clear();
            JSONArray ps = o.getJSONArray("pages");
            for (int p = 0; p < ps.length(); p++) {
                ArrayList<Item> page = new ArrayList<>();
                JSONArray a = ps.getJSONArray(p);
                for (int k = 0; k < a.length(); k++) page.add(Item.fromJson(a.getJSONObject(k)));
                pages.add(page);
            }
            readList(o.optJSONArray("dock"), dock);
            readList(o.optJSONArray("today"), today);
            addNewToHome = o.optBoolean("addNew", true);
            hidden.clear();
            JSONArray hd = o.optJSONArray("hidden");
            if (hd != null) for (int k = 0; k < hd.length(); k++) hidden.add(hd.optString(k));
            hiddenPages.clear();
            JSONArray hp = o.optJSONArray("hiddenPages");
            if (hp != null) for (int k = 0; k < hp.length(); k++) {
                int i = hp.optInt(k, -1);
                if (i >= 0 && i < pages.size()) hiddenPages.add(pages.get(i));
            }
            pageIds.clear();
            JSONArray pi = o.optJSONArray("pageIds");
            if (pi != null) for (int k = 0; k < pi.length() && k < pages.size(); k++)
                if (!pi.optString(k).isEmpty()) pageIds.put(pages.get(k), pi.optString(k));
            if (pages.isEmpty()) pages.add(new ArrayList<>());
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    private static void readList(JSONArray a, List<Item> out) {
        if (a == null) return;
        for (int k = 0; k < a.length(); k++) {
            JSONObject j = a.optJSONObject(k);
            if (j != null) out.add(Item.fromJson(j));
        }
    }

    void save() {
        try {
            JSONObject o = new JSONObject();
            JSONArray ps = new JSONArray();
            for (List<Item> p : pages) ps.put(toJson(p));
            o.put("pages", ps);
            o.put("dock", toJson(dock));
            o.put("today", toJson(today));
            o.put("addNew", addNewToHome);
            o.put("hidden", new JSONArray(hidden));
            JSONArray hp = new JSONArray();
            for (int i = 0; i < pages.size(); i++) if (hiddenPages.contains(pages.get(i))) hp.put(i);
            o.put("hiddenPages", hp);
            JSONArray pi = new JSONArray();
            for (List<Item> p : pages) pi.put(pageId(p));
            o.put("pageIds", pi);
            File tmp = new File(file.getPath() + ".tmp");
            try (FileOutputStream f = new FileOutputStream(tmp)) {
                f.write(o.toString(1).getBytes(StandardCharsets.UTF_8));
            }
            tmp.renameTo(file);
        } catch (Exception ignored) {
        }
    }

    private static JSONArray toJson(List<Item> l) throws org.json.JSONException {
        JSONArray a = new JSONArray();
        for (Item i : l) if (i.type != Item.GHOST) a.put(i.toJson());
        return a;
    }

    /** Primeira vez: dock com telefone, mensagens, navegador e câmera; página 1 com os mais usados;
     *  página 2 com o resto em pastas por categoria. */
    void firstRun() {
        pages.clear();
        dock.clear();
        LinkedHashSet<String> used = new LinkedHashSet<>();
        for (String pkg : defaultDock()) {
            AppInfo a = byPackage(pkg);
            if (a != null && dock.size() < DOCK && used.add(a.key)) dock.add(Item.app(a.key));
        }
        ArrayList<Item> p1 = new ArrayList<>();
        for (AppInfo a : mostUsed(60)) {
            if (p1.size() >= COLS * (ROWS - 1)) break;
            if (used.add(a.key)) p1.add(Item.app(a.key));
        }
        for (String pkg : Arrays.asList("com.android.settings", "com.google.android.apps.photos", "com.google.android.calendar",
                "com.google.android.gm", "com.google.android.apps.maps", "com.android.vending", "com.whatsapp")) {
            if (p1.size() >= 16) break;
            AppInfo a = byPackage(pkg);
            if (a != null && used.add(a.key)) p1.add(Item.app(a.key));
        }
        pages.add(p1);
        TreeMap<String, ArrayList<String>> cats = new TreeMap<>(collator);
        for (AppInfo a : sorted())
            if (!used.contains(a.key)) cats.computeIfAbsent(a.category, k -> new ArrayList<>()).add(a.key);
        ArrayList<Item> p2 = new ArrayList<>();
        for (Map.Entry<String, ArrayList<String>> e : cats.entrySet())
            p2.add(e.getValue().size() == 1 ? Item.app(e.getValue().get(0)) : Item.folder(e.getKey(), e.getValue()));
        if (!p2.isEmpty()) pages.add(p2);
        normalize();
        save();
    }

    private List<String> defaultDock() {
        ArrayList<String> l = new ArrayList<>();
        try { l.add(ctx.getSystemService(TelecomManager.class).getDefaultDialerPackage()); } catch (Exception ignored) { }
        try { l.add(Telephony.Sms.getDefaultSmsPackage(ctx)); } catch (Exception ignored) { }
        l.add(resolvePkg(new Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com"))));
        l.add(resolvePkg(new Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA)));
        return l;
    }

    private String resolvePkg(Intent i) {
        ResolveInfo r = pm.resolveActivity(i, PackageManager.MATCH_DEFAULT_ONLY);
        if (r == null || r.activityInfo == null || r.activityInfo.packageName.equals("android")) return null;
        return r.activityInfo.packageName;
    }

    boolean onHome(String key) {
        for (List<Item> p : pages) if (contains(p, key)) return true;
        return contains(dock, key);
    }

    private static boolean contains(List<Item> l, String key) {
        for (Item i : l) {
            if (i.type == Item.APP && key.equals(i.key)) return true;
            if (i.type == Item.FOLDER && i.apps.contains(key)) return true;
        }
        return false;
    }

    void addToHome(String key) {
        if (pages.isEmpty()) pages.add(new ArrayList<>());
        pages.get(pages.size() - 1).add(Item.app(key));
        normalize();
    }

    /** Lista (página ou dock) onde o item está. */
    List<Item> listOf(Item it) {
        for (List<Item> p : pages) if (p.contains(it)) return p;
        if (dock.contains(it)) return dock;
        if (today.contains(it)) return today;
        return null;
    }

    /** Arruma a tela depois de mudanças nos apps:
     *  - app que trocou a atividade de abertura (ex.: trocou o ícone) segue com a nova;
     *  - só some da tela o app que foi DESINSTALADO de verdade (atualização some só por um instante);
     *  - pasta vazia some e pasta com um app vira o app. */
    void purge() {
        ArrayList<List<Item>> all = new ArrayList<>(pages);
        all.add(dock);
        for (List<Item> l : all)
            for (Item i : l) {
                if (i.type == Item.APP) i.key = remap(i.key);
                else if (i.type == Item.FOLDER) i.apps.replaceAll(this::remap);
            }
        for (List<Item> p : pages) fixFolders(p, true);
        fixFolders(dock, true);
    }

    /** Chave nova se o app ainda existe com outra atividade de abertura. */
    String remap(String key) {
        if (key == null || apps.containsKey(key)) return key;
        String pkg = pkgOf(key), serial = key.substring(key.lastIndexOf('#') + 1);
        for (AppInfo a : apps.values())
            if (a.pkg().equals(pkg) && key(a.cn, a.user).endsWith("#" + serial)) return a.key;
        return key;
    }

    static String pkgOf(String key) {
        int s = key.indexOf('/');
        return s > 0 ? key.substring(0, s) : key;
    }

    /** O pacote ainda está instalado (mesmo que agora sem ícone, no meio de uma atualização)? */
    boolean installed(String key) {
        try {
            pm.getPackageInfo(pkgOf(key), PackageManager.MATCH_UNINSTALLED_PACKAGES);
            return (pm.getApplicationInfo(pkgOf(key), 0).flags & android.content.pm.ApplicationInfo.FLAG_INSTALLED) != 0;
        } catch (Exception e) {
            return false;
        }
    }

    private void fixFolders(List<Item> l, boolean dropMissing) {
        for (int i = l.size() - 1; i >= 0; i--) {
            Item it = l.get(i);
            if (it.type == Item.APP && dropMissing && app(it.key) == null && !installed(it.key)) { l.remove(i); continue; }
            if (it.type != Item.FOLDER) continue;
            if (dropMissing) it.apps.removeIf(k -> app(k) == null && !installed(k));
            if (it.apps.isEmpty()) l.remove(i);
            else if (it.apps.size() == 1) l.set(i, Item.app(it.apps.get(0)));
        }
    }

    /** Encaixa tudo: o que não cabe numa página vai para o começo da próxima; páginas vazias somem. */
    void normalize() {
        if (pages.isEmpty()) pages.add(new ArrayList<>());
        for (int p = 0; p < pages.size(); p++) {
            ArrayList<Item> page = pages.get(p);
            page.removeIf(i -> i.type == Item.GHOST);
            fixFolders(page, false);
            ArrayList<Item> over = new ArrayList<>();
            pack(page, over);
            if (!over.isEmpty()) {
                page.removeAll(over);
                for (Item o : over) { o.x = -1; o.y = -1; }
                if (p + 1 >= pages.size()) pages.add(new ArrayList<>());
                pages.get(p + 1).addAll(0, over);
            }
        }
        for (int p = pages.size() - 1; p >= 0 && pages.size() > 1; p--)
            if (pages.get(p).isEmpty()) hiddenPages.remove(pages.remove(p));
        dock.removeIf(i -> i.type == Item.GHOST || i.widgetLike());
        for (Item i : dock) { i.w = 1; i.h = 1; }
        fixFolders(dock, false);
        while (dock.size() > DOCK) pages.get(0).add(0, dock.remove(dock.size() - 1));
    }

    /** Posição (coluna, linha) de cada item.
     *  Em ordem: preenche da esquerda para a direita e de cima para baixo (iPhone antigo).
     *  Livre: quem tem lugar marcado fica nele; os outros vão para o primeiro espaço vago e ficam lá.
     *  Widgets de 2 colunas ficam na coluna 0 ou 2 no modo em ordem. */
    static int[][] pack(List<Item> items, List<Item> overflow) {
        boolean[][] occ = new boolean[ROWS][COLS];
        int[][] pos = new int[items.size()][];
        if (free) for (int i = 0; i < items.size(); i++) {
            Item it = items.get(i);
            int w = Math.min(it.w, COLS), h = Math.min(it.h, ROWS);
            if (it.x < 0 || it.y < 0 || it.x + w > COLS || it.y + h > ROWS || !fits(occ, it.y, it.x, w, h)) continue;
            for (int y = it.y; y < it.y + h; y++) for (int x = it.x; x < it.x + w; x++) occ[y][x] = true;
            pos[i] = new int[]{it.x, it.y};
        }
        for (int i = 0; i < items.size(); i++) {
            if (pos[i] != null) continue;
            Item it = items.get(i);
            int w = Math.min(it.w, COLS), h = Math.min(it.h, ROWS);
            boolean placed = false;
            for (int r = 0; r + h <= ROWS && !placed; r++)
                for (int c = 0; c + w <= COLS && !placed; c++) {
                    if (w == 2 && c % 2 != 0) continue;     // na arrumação automática, 2 colunas ficam na 0 ou 2
                    if (fits(occ, r, c, w, h)) {
                        for (int y = r; y < r + h; y++) for (int x = c; x < c + w; x++) occ[y][x] = true;
                        pos[i] = new int[]{c, r};
                        if (free && it.type != Item.GHOST) { it.x = c; it.y = r; }
                        placed = true;
                    }
                }
            if (!placed && overflow != null) overflow.add(it);
        }
        return pos;
    }

    private static boolean fits(boolean[][] occ, int r, int c, int w, int h) {
        for (int y = r; y < r + h; y++) for (int x = c; x < c + w; x++) if (occ[y][x]) return false;
        return true;
    }

    /** Ícone em alta resolução para apps grandes (guardado depois da primeira vez). */
    android.graphics.Bitmap bigIcon(AppInfo a, int px) {
        if (a.bigIcon == null || a.bigIcon.getWidth() != px) a.bigIcon = a.raw != null ? Icons.render(a.raw, px) : a.icon;
        return a.bigIcon;
    }

    /** Página em que o item está (-1 se não está numa página). */
    int pageOf(Item it) {
        for (int p = 0; p < pages.size(); p++) if (pages.get(p).contains(it)) return p;
        return -1;
    }

    /** Cópia do layout em texto (para "Desfazer"). */
    String snapshot() {
        save();
        try { return new String(Files.readAllBytes(file.toPath()), StandardCharsets.UTF_8); } catch (Exception e) { return null; }
    }

    void restore(String json) {
        if (json == null) return;
        try (FileOutputStream f = new FileOutputStream(file)) {
            f.write(json.getBytes(StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        load();
    }

    static List<Item> unmodifiable(List<Item> l) { return Collections.unmodifiableList(l); }
}

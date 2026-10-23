package dev.orbe.ratio;

import android.app.usage.UsageStats;
import android.app.usage.UsageStatsManager;
import android.content.ComponentName;
import android.content.Context;
import android.content.SharedPreferences;
import android.content.pm.LauncherActivityInfo;
import android.content.pm.LauncherApps;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.ColorMatrix;
import android.graphics.ColorMatrixColorFilter;
import android.graphics.Paint;
import android.graphics.drawable.AdaptiveIconDrawable;
import android.graphics.drawable.Drawable;
import android.os.UserHandle;
import android.os.UserManager;

import java.text.Collator;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

/** Apps instalados, com ícone em preto e branco, categoria (automática ou escolhida) e trava. */
final class Apps {
    static final class App {
        String key, label, category = "Outros";
        ComponentName cn;
        UserHandle user;
        Bitmap icon;
        Drawable raw;
        boolean glyph;              // tem desenho monocromático (dá para pintar de qualquer cor)
        long usage, installed;
        String pkg() { return cn.getPackageName(); }
    }

    final Context ctx;
    final LauncherApps la;
    final UserManager um;
    final int iconPx;
    final Map<String, App> all = new HashMap<>();
    final SharedPreferences sp;
    final Set<String> locked = new HashSet<>();               // apps trancados (abrem com a digital)
    final Set<String> lockedGroups = new HashSet<>();
    final Map<String, String> moved = new HashMap<>();        // drawer escolhido pelo usuário
    final Map<String, String> names = new HashMap<>();        // nome trocado na página do app
    final Set<String> colored = new HashSet<>();              // apps que ficam coloridos
    final Set<String> hidden = new HashSet<>();               // apps escondidos (ficam no drawer "Escondidos")
    final ArrayList<String> order = new ArrayList<>();        // ordem dos drawers
    final Set<String> extraDrawers = new HashSet<>();         // drawers criados (mesmo vazios)
    final Map<String, Long> today = new HashMap<>();          // uso de hoje por pacote (ms)
    private final Collator col = Collator.getInstance(new Locale("pt", "BR"));

    Apps(Context c, int iconPx) {
        ctx = c;
        this.iconPx = iconPx;
        la = c.getSystemService(LauncherApps.class);
        um = c.getSystemService(UserManager.class);
        sp = c.getSharedPreferences("apps", Context.MODE_PRIVATE);
        col.setStrength(Collator.PRIMARY);
        locked.addAll(sp.getStringSet("trancados", new HashSet<>()));
        lockedGroups.addAll(sp.getStringSet("gruposTrancados", new HashSet<>()));
        for (String s : sp.getStringSet("categorias", new HashSet<>())) {
            int i = s.indexOf('\n');
            if (i > 0) moved.put(s.substring(0, i), s.substring(i + 1));
        }
        for (String s : sp.getStringSet("nomes", new HashSet<>())) {
            int i = s.indexOf('\n');
            if (i > 0) names.put(s.substring(0, i), s.substring(i + 1));
        }
        colored.addAll(sp.getStringSet("coloridos", new HashSet<>()));
        hidden.addAll(sp.getStringSet("escondidos", new HashSet<>()));
        extraDrawers.addAll(sp.getStringSet("drawers", new HashSet<>()));
        String o = sp.getString("ordem", "");
        if (!o.isEmpty()) order.addAll(java.util.Arrays.asList(o.split("\n")));
    }

    void save() {
        HashSet<String> cats = new HashSet<>();
        for (Map.Entry<String, String> e : moved.entrySet()) cats.add(e.getKey() + "\n" + e.getValue());
        HashSet<String> nm = new HashSet<>();
        for (Map.Entry<String, String> e : names.entrySet()) nm.add(e.getKey() + "\n" + e.getValue());
        sp.edit().putStringSet("trancados", new HashSet<>(locked)).putStringSet("gruposTrancados", new HashSet<>(lockedGroups))
            .putStringSet("categorias", cats).putStringSet("nomes", nm).putStringSet("coloridos", new HashSet<>(colored))
            .putStringSet("escondidos", new HashSet<>(hidden)).putStringSet("drawers", new HashSet<>(extraDrawers))
            .putString("ordem", String.join("\n", order)).apply();
    }

    String key(ComponentName cn, UserHandle u) { return cn.flattenToShortString() + "#" + um.getSerialNumberForUser(u); }

    App build(LauncherActivityInfo i) {
        App a = new App();
        a.cn = i.getComponentName();
        a.user = i.getUser();
        a.key = key(a.cn, a.user);
        a.label = names.getOrDefault(a.key, String.valueOf(i.getLabel()));
        a.installed = i.getFirstInstallTime();
        a.raw = i.getIcon(0);
        a.glyph = a.raw instanceof AdaptiveIconDrawable && ((AdaptiveIconDrawable) a.raw).getMonochrome() != null;
        a.icon = colored.contains(a.key) ? color(a.raw, iconPx) : mono(a.raw, iconPx);
        String auto = Categories.of(i.getApplicationInfo(), a.pkg());
        a.category = moved.getOrDefault(a.key, auto);
        return a;
    }

    void load() {
        HashMap<String, App> fresh = new HashMap<>();
        for (UserHandle u : um.getUserProfiles())
            for (LauncherActivityInfo i : la.getActivityList(null, u)) {
                if (i.getComponentName().getPackageName().equals(ctx.getPackageName())) continue;
                App a = build(i);
                fresh.put(a.key, a);
            }
        all.clear();
        all.putAll(fresh);
        loadUsage();
    }

    void loadUsage() {
        try {
            UsageStatsManager usm = ctx.getSystemService(UsageStatsManager.class);
            long now = System.currentTimeMillis();
            java.util.Calendar c0 = java.util.Calendar.getInstance();
            c0.set(java.util.Calendar.HOUR_OF_DAY, 0);
            c0.set(java.util.Calendar.MINUTE, 0);
            Map<String, UsageStats> td = usm.queryAndAggregateUsageStats(c0.getTimeInMillis(), now);
            today.clear();
            for (Map.Entry<String, UsageStats> e : td.entrySet()) today.put(e.getKey(), e.getValue().getTotalTimeInForeground());
            Map<String, UsageStats> m = usm.queryAndAggregateUsageStats(now - 14L * 86_400_000L, now);
            for (App a : all.values()) {
                UsageStats s = m.get(a.pkg());
                a.usage = s != null ? s.getTotalTimeInForeground() : 0;
            }
        } catch (Exception ignored) {
        }
    }

    boolean isLocked(App a) { return locked.contains(a.key) || lockedGroups.contains(a.category); }

    List<App> sorted() {
        ArrayList<App> l = new ArrayList<>(all.values());
        l.sort((x, y) -> col.compare(x.label, y.label));
        return l;
    }

    /** Os drawers na ordem escolhida (os novos entram pelo uso), cada um com seus apps.
     *  Apps escondidos ficam num drawer próprio, no fim. */
    LinkedHashMap<String, List<App>> groups() {
        HashMap<String, List<App>> cats = new HashMap<>();
        ArrayList<App> hid = new ArrayList<>();
        for (App a : all.values()) {
            if (hidden.contains(a.key)) { hid.add(a); continue; }
            cats.computeIfAbsent(a.category, k -> new ArrayList<>()).add(a);
        }
        for (String d : extraDrawers) cats.computeIfAbsent(d, k -> new ArrayList<>());
        ArrayList<String> names = new ArrayList<>(cats.keySet());
        names.sort((x, y) -> {
            int ix = order.indexOf(x), iy = order.indexOf(y);
            if (ix >= 0 && iy >= 0) return Integer.compare(ix, iy);
            if (ix >= 0) return -1;
            if (iy >= 0) return 1;
            if (x.equals("Outros")) return 1;
            if (y.equals("Outros")) return -1;
            return Long.compare(total(cats.get(y)), total(cats.get(x)));
        });
        LinkedHashMap<String, List<App>> out = new LinkedHashMap<>();
        for (String n : names) {
            List<App> l = cats.get(n);
            l.sort((x, y) -> col.compare(x.label, y.label));
            out.put(n, l);
        }
        if (!hid.isEmpty()) {
            hid.sort((x, y) -> col.compare(x.label, y.label));
            out.put(HIDDEN, hid);
        }
        return out;
    }

    static final String HIDDEN = "Escondidos";

    /** Uso de hoje (ms) somando os apps de um drawer. */
    long todayOf(List<App> l) {
        long t = 0;
        for (App a : l) t += today.getOrDefault(a.pkg(), 0L);
        return t;
    }

    long todayOf(App a) { return today.getOrDefault(a.pkg(), 0L); }

    /** Fixa a ordem atual dos drawers (para mover para cima/baixo). */
    void freezeOrder() {
        order.clear();
        for (String n : groups().keySet()) if (!n.equals(HIDDEN)) order.add(n);
    }

    void redraw(App a) { a.icon = colored.contains(a.key) ? color(a.raw, iconPx) : mono(a.raw, iconPx); }

    /** Ícone colorido (apps escolhidos na página do app): o ícone normal num círculo. */
    static Bitmap color(Drawable d, int s) {
        Bitmap full = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888);
        Canvas fc = new Canvas(full);
        if (d instanceof AdaptiveIconDrawable) {
            int o = Math.round(s * 0.25f);
            Drawable bgd = ((AdaptiveIconDrawable) d).getBackground(), fgd = ((AdaptiveIconDrawable) d).getForeground();
            if (bgd != null) { bgd.setBounds(-o, -o, s + o, s + o); bgd.draw(fc); }
            if (fgd != null) { fgd.setBounds(-o, -o, s + o, s + o); fgd.draw(fc); }
        } else if (d != null) {
            d.setBounds(0, 0, s, s);
            d.draw(fc);
        }
        Bitmap b = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888);
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        p.setShader(new android.graphics.BitmapShader(full, android.graphics.Shader.TileMode.CLAMP, android.graphics.Shader.TileMode.CLAMP));
        new Canvas(b).drawCircle(s / 2f, s / 2f, s / 2f, p);
        full.recycle();
        return b;
    }

    List<String> categoryNames() {
        ArrayList<String> l = new ArrayList<>(extraDrawers);
        for (App a : all.values()) if (!l.contains(a.category)) l.add(a.category);
        l.sort(col::compare);
        return l;
    }

    private static long total(List<App> l) {
        long t = 0;
        for (App a : l) t += a.usage;
        return t;
    }

    App byPackage(String pkg) {
        for (App a : all.values()) if (a.pkg().equals(pkg)) return a;
        return null;
    }

    /** Ícone em preto e branco: o desenho monocromático do app (se tiver) na cor do texto;
     *  senão, o ícone em tons de cinza num círculo. */
    static Bitmap mono(Drawable d, int s) {
        Bitmap b = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(b);
        Drawable m = d instanceof AdaptiveIconDrawable ? ((AdaptiveIconDrawable) d).getMonochrome() : null;
        if (m != null) {
            int o = Math.round(s * 0.25f);
            m = m.mutate();
            m.setTint(Ui.fg);
            m.setBounds(-o, -o, s + o, s + o);
            m.draw(c);
            return b;
        }
        Bitmap full = Bitmap.createBitmap(s, s, Bitmap.Config.ARGB_8888);
        Canvas fc = new Canvas(full);
        if (d instanceof AdaptiveIconDrawable) {
            int o = Math.round(s * 0.25f);
            Drawable bgd = ((AdaptiveIconDrawable) d).getBackground(), fgd = ((AdaptiveIconDrawable) d).getForeground();
            if (bgd != null) { bgd.setBounds(-o, -o, s + o, s + o); bgd.draw(fc); }
            if (fgd != null) { fgd.setBounds(-o, -o, s + o, s + o); fgd.draw(fc); }
        } else if (d != null) {
            d.setBounds(0, 0, s, s);
            d.draw(fc);
        }
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        ColorMatrix cm = new ColorMatrix();
        cm.setSaturation(0);
        p.setColorFilter(new ColorMatrixColorFilter(cm));
        p.setShader(new android.graphics.BitmapShader(full, android.graphics.Shader.TileMode.CLAMP, android.graphics.Shader.TileMode.CLAMP));
        c.drawCircle(s / 2f, s / 2f, s / 2f, p);
        full.recycle();
        return b;
    }
}

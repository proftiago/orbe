package dev.orbe.navegador;

import android.content.Context;
import org.json.JSONArray;
import org.json.JSONObject;
import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** Espaços, abas, atalhos e histórico, guardados em files/estado.json (como a sessão do navegador do PC). */
final class Store {
    static final class Tab {
        String url, title;
        long seen;
        Tab(String url, String title) { this.url = url; this.title = title; this.seen = System.currentTimeMillis(); }
    }
    static final class Space {
        String name, color;
        final List<Tab> tabs = new ArrayList<>();
        int active = 0;
        Space(String name, String color) { this.name = name; this.color = color; }
        Tab current() { return tabs.isEmpty() ? null : tabs.get(Math.max(0, Math.min(active, tabs.size() - 1))); }
    }
    static final class Pin {
        String name, url;
        Pin(String name, String url) { this.name = name; this.url = url; }
    }
    static final class Visit { String title; long t; int n; }

    final List<Space> spaces = new ArrayList<>();
    final List<Pin> pins = new ArrayList<>();
    final Map<String, Visit> history = new HashMap<>();
    int cur = 0;
    boolean adblock = true, desktop = false;
    // sincronização com o PC
    String pcHost = "", pcToken = "", pcName = "";
    long pinsUpdated = 0;
    final Map<String, List<String[]>> pcTabs = new HashMap<>();   // espaço → [url, título] abertas no PC
    final List<String[]> pcHistory = new ArrayList<>();          // [url, título, n]
    boolean paired() { return pcToken != null && !pcToken.isEmpty(); }
    private final File file;

    // mesmas cores dos espaços do navegador do PC
    static final Map<String, int[]> COLORS = new HashMap<>();
    static {
        COLORS.put("coral", new int[]{0xffff6b6b, 0xffffa36c});
        COLORS.put("ambar", new int[]{0xfffc4a1a, 0xfff7b733});
        COLORS.put("lima", new int[]{0xff56ab2f, 0xffa8e063});
        COLORS.put("mar", new int[]{0xff43cea2, 0xff185a9d});
        COLORS.put("ceu", new int[]{0xff56ccf2, 0xff2f80ed});
        COLORS.put("indigo", new int[]{0xff8e9efc, 0xff5b5ce6});
        COLORS.put("uva", new int[]{0xffc471f5, 0xfffa71cd});
        COLORS.put("rosa", new int[]{0xffff758c, 0xffff7eb3});
        COLORS.put("noite", new int[]{0xff3a1c71, 0xffd76d77});
        COLORS.put("grafite", new int[]{0xff8e9eab, 0xff4b5563});
    }

    Store(Context c) {
        file = new File(c.getFilesDir(), "estado.json");
        load();
        if (spaces.isEmpty()) {
            spaces.add(new Space("Fast Fluent", "indigo"));
            spaces.add(new Space("Pessoal", "mar"));
            spaces.add(new Space("Estudos", "uva"));
        }
        if (pins.isEmpty()) {
            pins.add(new Pin("Gmail", "https://mail.google.com/"));
            pins.add(new Pin("Agenda", "https://calendar.google.com/"));
            pins.add(new Pin("YouTube", "https://m.youtube.com/"));
            pins.add(new Pin("Drive", "https://drive.google.com/"));
            pins.add(new Pin("Caderno", "https://caderno-tiago.netlify.app/"));
            pins.add(new Pin("Gestão", "https://gestao.fastfluent.com.br/"));
            pins.add(new Pin("Portal", "https://tasks.fastfluent.com.br/"));
            pins.add(new Pin("Site", "https://fastfluent.com.br/"));
        }
        cur = Math.max(0, Math.min(cur, spaces.size() - 1));
    }

    Space space() { return spaces.get(cur); }

    void visit(String url, String title) {
        if (url == null || !url.startsWith("http")) return;
        String k = url.split("#")[0];
        Visit v = history.get(k);
        if (v == null) { v = new Visit(); history.put(k, v); }
        v.n++; v.t = System.currentTimeMillis();
        if (title != null && !title.isEmpty()) v.title = title;
        if (history.size() > 3000) {
            List<Map.Entry<String, Visit>> l = new ArrayList<>(history.entrySet());
            l.sort((a, b) -> Long.compare(a.getValue().t, b.getValue().t));
            for (int i = 0; i < 500; i++) history.remove(l.get(i).getKey());
        }
    }

    /** Sugestões para a busca: histórico que combina com o texto, os mais usados primeiro. */
    List<String[]> suggest(String q, int max) {
        String s = q.trim().toLowerCase();
        List<Map.Entry<String, Visit>> l = new ArrayList<>();
        for (Map.Entry<String, Visit> e : history.entrySet()) {
            // páginas de login/redirecionamento não servem como sugestão
            if (e.getKey().matches("^https?://(accounts\\.google\\.[^/]+|[^/]*/(signin|login|ServiceLogin|oauth)).*")) continue;
            String t = e.getValue().title == null ? "" : e.getValue().title.toLowerCase();
            if (s.isEmpty() || e.getKey().toLowerCase().contains(s) || t.contains(s)) l.add(e);
        }
        l.sort((a, b) -> {
            int c = Integer.compare(b.getValue().n, a.getValue().n);
            return c != 0 ? c : Long.compare(b.getValue().t, a.getValue().t);
        });
        List<String[]> out = new ArrayList<>();
        java.util.Set<String> have = new java.util.HashSet<>();
        for (int i = 0; i < Math.min(max, l.size()); i++) {
            Map.Entry<String, Visit> e = l.get(i);
            out.add(new String[]{e.getKey(), e.getValue().title == null ? "" : e.getValue().title});
            have.add(e.getKey());
        }
        // completa com o histórico do PC (o que você visitou lá também aparece aqui)
        for (String[] h : pcHistory) {
            if (out.size() >= max) break;
            if (have.contains(h[0]) || h[0].matches("^https?://(accounts\\.google\\.[^/]+|[^/]*/(signin|login|ServiceLogin|oauth)).*")) continue;
            String t = h[1].toLowerCase();
            if (s.isEmpty() || h[0].toLowerCase().contains(s) || t.contains(s)) { out.add(new String[]{h[0], h[1]}); have.add(h[0]); }
        }
        return out;
    }

    void load() {
        try {
            if (!file.exists()) return;
            JSONObject o = new JSONObject(new String(Files.readAllBytes(file.toPath()), StandardCharsets.UTF_8));
            cur = o.optInt("cur", 0);
            pcHost = o.optString("pcHost", ""); pcToken = o.optString("pcToken", ""); pcName = o.optString("pcName", "");
            pinsUpdated = o.optLong("pinsUpdated", 0);
            adblock = o.optBoolean("adblock", true);
            desktop = o.optBoolean("desktop", false);
            JSONArray sp = o.optJSONArray("spaces");
            for (int i = 0; sp != null && i < sp.length(); i++) {
                JSONObject s = sp.getJSONObject(i);
                Space x = new Space(s.optString("name", "Espaço"), s.optString("color", ""));
                x.active = s.optInt("active", 0);
                JSONArray tb = s.optJSONArray("tabs");
                for (int j = 0; tb != null && j < tb.length(); j++) {
                    JSONObject t = tb.getJSONObject(j);
                    Tab tab = new Tab(t.optString("url"), t.optString("title"));
                    tab.seen = t.optLong("seen", tab.seen);
                    x.tabs.add(tab);
                }
                spaces.add(x);
            }
            JSONArray pn = o.optJSONArray("pins");
            for (int i = 0; pn != null && i < pn.length(); i++) {
                JSONObject p = pn.getJSONObject(i);
                pins.add(new Pin(p.optString("name"), p.optString("url")));
            }
            JSONObject h = o.optJSONObject("history");
            if (h != null) {
                for (java.util.Iterator<String> it = h.keys(); it.hasNext(); ) {
                    String k = it.next();
                    JSONObject v = h.getJSONObject(k);
                    Visit vi = new Visit(); vi.title = v.optString("title"); vi.t = v.optLong("t"); vi.n = v.optInt("n");
                    history.put(k, vi);
                }
            }
        } catch (Exception e) {
            android.util.Log.w("Orbe", "estado.json ilegível", e);
        }
    }

    void save() {
        try {
            JSONObject o = new JSONObject();
            o.put("cur", cur); o.put("adblock", adblock); o.put("desktop", desktop);
            o.put("pcHost", pcHost); o.put("pcToken", pcToken); o.put("pcName", pcName); o.put("pinsUpdated", pinsUpdated);
            JSONArray sp = new JSONArray();
            for (Space s : spaces) {
                JSONObject x = new JSONObject();
                x.put("name", s.name); x.put("color", s.color); x.put("active", s.active);
                JSONArray tb = new JSONArray();
                for (Tab t : s.tabs) {
                    JSONObject j = new JSONObject();
                    j.put("url", t.url); j.put("title", t.title); j.put("seen", t.seen);
                    tb.put(j);
                }
                x.put("tabs", tb);
                sp.put(x);
            }
            o.put("spaces", sp);
            JSONArray pn = new JSONArray();
            for (Pin p : pins) { JSONObject j = new JSONObject(); j.put("name", p.name); j.put("url", p.url); pn.put(j); }
            o.put("pins", pn);
            JSONObject h = new JSONObject();
            for (Map.Entry<String, Visit> e : history.entrySet()) {
                JSONObject v = new JSONObject();
                v.put("title", e.getValue().title); v.put("t", e.getValue().t); v.put("n", e.getValue().n);
                h.put(e.getKey(), v);
            }
            o.put("history", h);
            File tmp = new File(file.getPath() + ".tmp");
            try (FileOutputStream f = new FileOutputStream(tmp)) { f.write(o.toString().getBytes(StandardCharsets.UTF_8)); }
            tmp.renameTo(file);
        } catch (Exception e) {
            android.util.Log.w("Orbe", "não salvou o estado", e);
        }
    }
}

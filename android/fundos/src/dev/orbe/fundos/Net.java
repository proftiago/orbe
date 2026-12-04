package dev.orbe.fundos;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.util.LruCache;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.List;
import org.json.JSONArray;
import org.json.JSONObject;

/** Rede e imagens: API do Wallhaven (só SFW), cache em disco e em memória. */
final class Net {
    static final String UA = "OrbeFundos/1.0 (Android)";
    static final String API = "https://wallhaven.cc/api/v1/search?purity=100&ratios=portrait&atleast=1080x1920";

    /** Um wallpaper. */
    static final class W {
        String id, thumb, full, res, category;
        int w, h, favs, views;
        int[] colors = new int[0];
        int color() { return colors.length > 0 ? colors[0] : 0xFF222228; }
        float ratio() { return w > 0 && h > 0 ? (float) h / w : 1.6f; }

        JSONObject json() {
            JSONObject o = new JSONObject();
            try {
                o.put("id", id); o.put("thumb", thumb); o.put("full", full); o.put("res", res);
                o.put("category", category); o.put("w", w); o.put("h", h); o.put("favs", favs); o.put("views", views);
                JSONArray c = new JSONArray(); for (int x : colors) c.put(String.format("#%06X", x & 0xFFFFFF)); o.put("colors", c);
            } catch (Exception ignored) {}
            return o;
        }
        static W of(JSONObject o) {
            W w = new W();
            w.id = o.optString("id"); w.res = o.optString("resolution", o.optString("res"));
            w.full = o.optString("path", o.optString("full"));
            JSONObject th = o.optJSONObject("thumbs");
            w.thumb = th != null ? th.optString("original") : o.optString("thumb");
            w.category = o.optString("category");
            w.w = o.optInt("dimension_x", o.optInt("w")); w.h = o.optInt("dimension_y", o.optInt("h"));
            w.favs = o.optInt("favorites", o.optInt("favs")); w.views = o.optInt("views");
            JSONArray c = o.optJSONArray("colors");
            if (c != null) {
                w.colors = new int[c.length()];
                for (int i = 0; i < c.length(); i++) {
                    try { w.colors[i] = 0xFF000000 | Integer.parseInt(c.getString(i).replace("#", ""), 16); } catch (Exception e) { w.colors[i] = 0xFF333333; }
                }
            }
            return w;
        }
    }

    static final Object gate = new Object();
    static long lastCall = 0;

    /** API do Wallhaven: resposta guardada por 30 min; chamadas em fila (limite de 45/min) e nova tentativa no 429. */
    static String get(String url) throws Exception {
        File cf = dir != null ? new File(dir, "api-" + hash(url)) : null;
        if (cf != null && cf.exists() && System.currentTimeMillis() - cf.lastModified() < 30 * 60 * 1000L)
            return new String(java.nio.file.Files.readAllBytes(cf.toPath()), "UTF-8");
        for (int attempt = 0; ; attempt++) {
            synchronized (gate) {
                long wait = lastCall + 1400 - System.currentTimeMillis();
                if (wait > 0) Thread.sleep(wait);
                lastCall = System.currentTimeMillis();
            }
            HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
            c.setRequestProperty("User-Agent", UA);
            c.setConnectTimeout(12000); c.setReadTimeout(20000);
            try {
                int code = c.getResponseCode();
                if (code == 429 && attempt < 4) { Thread.sleep(4000L * (attempt + 1)); continue; }
                try (InputStream in = c.getInputStream()) {
                    String body = new String(in.readAllBytes(), "UTF-8");
                    if (cf != null) java.nio.file.Files.write(cf.toPath(), body.getBytes("UTF-8"));
                    return body;
                }
            } finally { c.disconnect(); }
        }
    }

    /** Busca na API. extra = parâmetros já codificados (q=, sorting=, topRange=, page=, colors=, categories=). */
    static List<W> search(String extra) throws Exception {
        String u = API + (extra.contains("categories=") ? "" : "&categories=100") + "&" + extra;
        JSONObject o = new JSONObject(get(u));
        JSONArray a = o.getJSONArray("data");
        List<W> out = new ArrayList<>();
        for (int i = 0; i < a.length(); i++) out.add(W.of(a.getJSONObject(i)));
        return out;
    }

    /** Tem gente/personagem? (para capas e destaques ficarem com "cara de wallpaper"). */
    static boolean hasPeople(String id) {
        try {
            JSONObject o = new JSONObject(get("https://wallhaven.cc/api/v1/w/" + id)).getJSONObject("data");
            JSONArray t = o.optJSONArray("tags");
            if (t == null) return false;
            for (int i = 0; i < t.length(); i++) {
                String n = t.getJSONObject(i).optString("name").toLowerCase(java.util.Locale.ROOT);
                for (String bad : new String[]{"women", "girl", "anime", "men", "model", "cosplay", "actress", "boobs", "character", "waifu", "lingerie", "bikini", "people"})
                    if (n.contains(bad)) return true;
            }
        } catch (Exception ignored) {}
        return false;
    }

    static String enc(String s) { try { return java.net.URLEncoder.encode(s, "UTF-8"); } catch (Exception e) { return s; } }

    // ---------------- imagens ----------------
    static LruCache<String, Bitmap> mem;
    static File dir;

    static void init(Context ctx) {
        int kb = (int) (Runtime.getRuntime().maxMemory() / 1024 / 5);
        mem = new LruCache<String, Bitmap>(kb) { @Override protected int sizeOf(String k, Bitmap b) { return b.getAllocationByteCount() / 1024; } };
        dir = new File(ctx.getCacheDir(), "img"); dir.mkdirs();
    }

    static String hash(String s) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-1");
            StringBuilder sb = new StringBuilder();
            for (byte b : md.digest(s.getBytes())) sb.append(String.format("%02x", b));
            return sb.toString();
        } catch (Exception e) { return String.valueOf(s.hashCode()); }
    }

    /** Baixa para o cache em disco (uma vez) e devolve o arquivo. */
    static File file(String url) throws Exception {
        File f = new File(dir, hash(url));
        if (f.exists() && f.length() > 0) return f;
        File tmp = new File(dir, f.getName() + ".part");
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setRequestProperty("User-Agent", UA);
        c.setConnectTimeout(12000); c.setReadTimeout(60000);
        try (InputStream in = c.getInputStream(); OutputStream out = new FileOutputStream(tmp)) {
            byte[] buf = new byte[64 * 1024]; int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
        } finally { c.disconnect(); }
        tmp.renameTo(f);
        return f;
    }

    /** Decodifica reduzindo até a largura alvo (px). */
    static Bitmap bitmap(String url, int targetW) throws Exception {
        String key = url + "@" + targetW;
        Bitmap b = mem.get(key);
        if (b != null) return b;
        File f = file(url);
        BitmapFactory.Options o = new BitmapFactory.Options();
        o.inJustDecodeBounds = true;
        BitmapFactory.decodeFile(f.getPath(), o);
        int s = 1;
        while (o.outWidth / (s * 2) >= targetW) s *= 2;
        o.inJustDecodeBounds = false; o.inSampleSize = s;
        o.inPreferredConfig = Bitmap.Config.ARGB_8888;
        b = BitmapFactory.decodeFile(f.getPath(), o);
        if (b != null) mem.put(key, b);
        return b;
    }

    static void trim() {
        File[] fs = dir.listFiles();
        if (fs == null) return;
        long total = 0;
        java.util.Arrays.sort(fs, (a, b) -> Long.compare(b.lastModified(), a.lastModified()));
        for (File f : fs) { total += f.length(); if (total > 400L * 1024 * 1024) f.delete(); }
    }
}

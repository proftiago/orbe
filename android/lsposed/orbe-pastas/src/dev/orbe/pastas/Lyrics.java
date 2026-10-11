package dev.orbe.pastas;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffXfermode;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.os.Handler;
import android.os.Looper;
import android.text.Layout;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.util.TypedValue;
import android.view.MotionEvent;
import android.view.View;
import android.view.animation.PathInterpolator;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Letra da música (sincronizada quando existe) vinda do LRCLIB (lrclib.net, aberto
 * e sem chave). Guarda no cache do app para não buscar de novo a mesma música.
 */
final class Lyrics {
    static final class Line {
        final long t; final String text;
        Line(long t, String text) { this.t = t; this.text = text; }
    }

    /** Resultado: linhas com tempo (synced) ou só texto (plain); null = não achou. */
    static final class Result {
        final List<Line> lines; final boolean synced;
        Result(List<Line> l, boolean s) { lines = l; synced = s; }
    }

    interface Done { void done(Result r); }

    private static final Handler UI = new Handler(Looper.getMainLooper());

    static void find(Context c, String title, String artist, long durationMs, Done done) {
        new Thread(() -> {
            Result r = null;
            try { r = load(c, title, artist, durationMs); } catch (Throwable ignored) { }
            final Result fr = r;
            UI.post(() -> done.done(fr));
        }, "orbe-letra").start();
    }

    private static Result load(Context c, String title, String artist, long durationMs) throws Exception {
        String key = Integer.toHexString((artist + "|" + title).toLowerCase().hashCode());
        File dir = new File(c.getCacheDir(), "letras");
        dir.mkdirs();
        File f = new File(dir, key + ".json");
        String body = null;
        if (f.exists()) {
            body = new String(java.nio.file.Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8);
            // "sem letra" vale 3 dias (a letra pode ser adicionada ao LRCLIB depois)
            if ("{}".equals(body) && System.currentTimeMillis() - f.lastModified() > 3L * 86400000L) body = null;
        }
        if (body == null) {
            body = fetch(title, artist, durationMs);
            try (FileOutputStream o = new FileOutputStream(f)) { o.write((body == null ? "{}" : body).getBytes(StandardCharsets.UTF_8)); }
        }
        if (body == null) return null;
        JSONObject j = new JSONObject(body);
        String synced = j.optString("syncedLyrics", "");
        if (!synced.isEmpty() && !"null".equals(synced)) {
            List<Line> l = parseLrc(synced);
            if (!l.isEmpty()) return new Result(l, true);
        }
        String plain = j.optString("plainLyrics", "");
        if (!plain.isEmpty() && !"null".equals(plain)) {
            List<Line> l = new ArrayList<>();
            for (String s : plain.split("\n")) l.add(new Line(-1, s.trim()));
            return new Result(l, false);
        }
        return null;
    }

    /** Tenta o "get" exato (com a duração); senão, a busca, preferindo letra sincronizada. */
    private static String fetch(String title, String artist, long durationMs) throws Exception {
        String t = clean(title), a = artist == null ? "" : artist.trim();
        String q = "track_name=" + enc(t) + "&artist_name=" + enc(a);
        if (durationMs > 0) {
            String got = http("https://lrclib.net/api/get?" + q + "&duration=" + Math.round(durationMs / 1000.0));
            if (got != null) return got;
        }
        String found = http("https://lrclib.net/api/search?" + q);
        if (found == null) found = http("https://lrclib.net/api/search?q=" + enc(t + " " + a));
        if (found == null) return null;
        JSONArray arr = new JSONArray(found);
        JSONObject best = null;
        for (int i = 0; i < arr.length(); i++) {
            JSONObject o = arr.getJSONObject(i);
            boolean hasSync = !o.optString("syncedLyrics", "").isEmpty() && !o.isNull("syncedLyrics");
            if (best == null) best = o;
            if (hasSync) {
                double d = o.optDouble("duration", 0) * 1000;
                if (durationMs <= 0 || Math.abs(d - durationMs) < 6000) { best = o; break; }
            }
        }
        return best == null ? null : best.toString();
    }

    /** Tira "(Official Video)", "[From …]", "feat." etc. para achar a música. */
    static String clean(String s) {
        if (s == null) return "";
        s = s.replaceAll("\\s*[\\(\\[][^\\)\\]]*(official|video|lyric|audio|from|remaster|ver\\.|version|feat|ft\\.)[^\\)\\]]*[\\)\\]]", "");
        s = s.replaceAll("(?i)\\s+(feat\\.?|ft\\.)\\s.*$", "");
        return s.trim();
    }

    private static String enc(String s) throws Exception { return URLEncoder.encode(s, "UTF-8"); }

    private static String http(String url) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setConnectTimeout(6000);
        c.setReadTimeout(8000);
        c.setRequestProperty("User-Agent", "Orbe Configuration (player com letra)");
        try {
            if (c.getResponseCode() != 200) return null;
            try (InputStream in = c.getInputStream()) {
                return new String(in.readAllBytes(), StandardCharsets.UTF_8);
            }
        } finally { c.disconnect(); }
    }

    private static final Pattern TAG = Pattern.compile("\\[(\\d+):(\\d+)(?:[.:](\\d+))?\\]");

    static List<Line> parseLrc(String lrc) {
        List<Line> out = new ArrayList<>();
        for (String raw : lrc.split("\n")) {
            Matcher m = TAG.matcher(raw);
            List<Long> times = new ArrayList<>();
            int end = 0;
            while (m.find() && m.start() == end) {
                long ms = Long.parseLong(m.group(1)) * 60000 + Long.parseLong(m.group(2)) * 1000;
                if (m.group(3) != null) {
                    String frac = m.group(3);
                    ms += frac.length() == 2 ? Long.parseLong(frac) * 10 : frac.length() == 3 ? Long.parseLong(frac) : 0;
                }
                times.add(ms);
                end = m.end();
            }
            String text = raw.substring(end).trim();
            for (long t : times) out.add(new Line(t, text));
        }
        out.sort((x, y) -> Long.compare(x.t, y.t));
        return out;
    }

    // ===================================================================
    /** A letra rolando, estilo Apple Music: linha atual forte, as outras apagadas. */
    static final class View2 extends View {
        interface Seek { void to(long ms); }
        private Result res;
        private String message = "Procurando a letra…";
        private final TextPaint on = new TextPaint(Paint.ANTI_ALIAS_FLAG), off = new TextPaint(Paint.ANTI_ALIAS_FLAG),
                msg = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final Paint fade = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final List<StaticLayout> layOn = new ArrayList<>(), layOff = new ArrayList<>();
        private final List<Float> tops = new ArrayList<>();
        private int laidW = -1, current = -1;
        private float scroll, gap;
        private ValueAnimator anim;
        private float fraction;             // letra sem tempo: rola pela posição da música
        private final Seek seek;
        private float downX, downY;

        View2(Context c, Seek seek) {
            super(c);
            this.seek = seek;
            float sp = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 1, c.getResources().getDisplayMetrics());
            Typeface bold = Typeface.create(Typeface.DEFAULT, 700, false);
            on.setTextSize(23 * sp); on.setTypeface(bold); on.setColor(Color.WHITE);
            off.setTextSize(23 * sp); off.setTypeface(bold); off.setColor(0x59FFFFFF);
            msg.setTextSize(15 * sp); msg.setColor(0x99FFFFFF); msg.setTextAlign(Paint.Align.CENTER);
            gap = 16 * c.getResources().getDisplayMetrics().density;
            setLayerType(LAYER_TYPE_HARDWARE, null);
        }

        void setResult(Result r, String message) {
            res = r;
            this.message = message;
            laidW = -1;
            current = -1;
            invalidate();
        }

        boolean ready() { return res != null; }

        private void layout(int w) {
            layOn.clear(); layOff.clear(); tops.clear();
            float y = 0;
            for (Line l : res.lines) {
                String t = l.text.isEmpty() ? "♪" : l.text;
                StaticLayout a = StaticLayout.Builder.obtain(t, 0, t.length(), on, w).setLineSpacing(0, 1.05f).build();
                StaticLayout b = StaticLayout.Builder.obtain(t, 0, t.length(), off, w).setLineSpacing(0, 1.05f).build();
                layOn.add(a); layOff.add(b); tops.add(y);
                y += a.getHeight() + gap;
            }
            laidW = w;
        }

        /** Posição da música (ms): escolhe a linha atual e rola até ela com suavidade. */
        void setPosition(long ms, long durationMs) {
            if (res == null || res.lines.isEmpty()) return;
            if (laidW != getWidth() && getWidth() > 0) layout(getWidth());
            if (tops.isEmpty()) return;
            if (!res.synced) {
                fraction = durationMs > 0 ? Math.min(1f, (float) ms / durationMs) : 0;
                float total = tops.get(tops.size() - 1);
                go(Math.max(0, total * fraction - getHeight() * 0.3f));
                return;
            }
            int idx = -1;
            for (int i = 0; i < res.lines.size(); i++) { if (res.lines.get(i).t <= ms + 250) idx = i; else break; }
            if (idx == current) return;
            current = idx;
            float target = idx < 0 ? 0 : tops.get(idx) - getHeight() * 0.28f;
            go(Math.max(0, target));
        }

        private void go(float target) {
            if (anim != null) anim.cancel();
            anim = ValueAnimator.ofFloat(scroll, target);
            anim.setDuration(620);
            anim.setInterpolator(new PathInterpolator(0.25f, 1.08f, 0.35f, 1f));     // mola suave
            anim.addUpdateListener(a -> { scroll = (float) a.getAnimatedValue(); invalidate(); });
            anim.start();
        }

        @Override protected void onDraw(Canvas c) {
            int w = getWidth(), h = getHeight();
            if (res == null) {
                c.drawText(message, w / 2f, h / 2f, msg);
                return;
            }
            if (laidW != w) layout(w);
            int save = c.saveLayer(0, 0, w, h, null);
            for (int i = 0; i < layOn.size(); i++) {
                float top = tops.get(i) - scroll;
                StaticLayout l = (!res.synced || i == current) ? layOn.get(i) : layOff.get(i);
                if (top + l.getHeight() < 0 || top > h) continue;
                c.save();
                c.translate(0, top);
                l.draw(c);
                c.restore();
            }
            // bordas esmaecendo (em cima e embaixo)
            fade.setXfermode(new PorterDuffXfermode(PorterDuff.Mode.DST_IN));
            fade.setShader(new LinearGradient(0, 0, 0, h, new int[]{0x00000000, 0xFF000000, 0xFF000000, 0x00000000},
                    new float[]{0f, 0.12f, 0.82f, 1f}, Shader.TileMode.CLAMP));
            c.drawRect(0, 0, w, h, fade);
            c.restoreToCount(save);
        }

        // tocar numa linha: vai para aquele trecho
        @Override public boolean onTouchEvent(MotionEvent e) {
            if (res == null || !res.synced) return false;
            if (e.getActionMasked() == MotionEvent.ACTION_DOWN) { downX = e.getX(); downY = e.getY(); return true; }
            if (e.getActionMasked() == MotionEvent.ACTION_UP && Math.abs(e.getY() - downY) < 20 && Math.abs(e.getX() - downX) < 20) {
                float y = e.getY() + scroll;
                for (int i = tops.size() - 1; i >= 0; i--) {
                    if (y >= tops.get(i)) { seek.to(res.lines.get(i).t); current = -1; break; }
                }
                return true;
            }
            return true;
        }
    }
}

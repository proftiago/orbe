package dev.orbe.home;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.PointF;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;

/** Desenhos que abrem apps: reconhecedor "$1" (compara a forma, não importa tamanho nem posição). */
final class Strokes {
    static final class Template {
        String app;                    // chave do app
        String name;                   // como a pessoa chamou (ex.: "C")
        List<PointF> pts;              // já normalizado
    }

    static final int N = 64;
    static final float SIZE = 250f;
    private static final float HALF_DIAG = 0.5f * (float) Math.sqrt(2 * SIZE * SIZE);
    static final ArrayList<Template> all = new ArrayList<>();
    private static SharedPreferences sp;

    static void load(Context c) {
        sp = c.getSharedPreferences("desenhos", Context.MODE_PRIVATE);
        all.clear();
        try {
            JSONArray a = new JSONArray(sp.getString("lista", "[]"));
            for (int i = 0; i < a.length(); i++) {
                JSONObject o = a.getJSONObject(i);
                Template t = new Template();
                t.app = o.getString("app");
                t.name = o.optString("nome", "");
                t.pts = new ArrayList<>();
                JSONArray p = o.getJSONArray("p");
                for (int k = 0; k + 1 < p.length(); k += 2) t.pts.add(new PointF((float) p.getDouble(k), (float) p.getDouble(k + 1)));
                all.add(t);
            }
        } catch (Exception ignored) {
        }
    }

    static void save() {
        try {
            JSONArray a = new JSONArray();
            for (Template t : all) {
                JSONArray p = new JSONArray();
                for (PointF q : t.pts) { p.put(Math.round(q.x * 10) / 10.0); p.put(Math.round(q.y * 10) / 10.0); }
                a.put(new JSONObject().put("app", t.app).put("nome", t.name).put("p", p));
            }
            sp.edit().putString("lista", a.toString()).apply();
        } catch (Exception ignored) {
        }
    }

    static void add(String app, String name, List<PointF> raw) {
        Template t = new Template();
        t.app = app;
        t.name = name;
        t.pts = normalize(raw);
        all.add(t);
        save();
    }

    /** Melhor desenho parecido (ou null se nenhum passa de 78% de semelhança). */
    static Template recognize(List<PointF> raw) {
        if (raw.size() < 8 || all.isEmpty()) return null;
        List<PointF> p = normalize(raw);
        Template best = null;
        float bestD = Float.MAX_VALUE;
        for (Template t : all) {
            float d = distanceAtBestAngle(p, t.pts, (float) Math.toRadians(-45), (float) Math.toRadians(45), (float) Math.toRadians(2));
            if (d < bestD) { bestD = d; best = t; }
        }
        float score = 1f - bestD / HALF_DIAG;
        return score >= 0.78f ? best : null;
    }

    // ---------- $1 (Wobbrock, Wilson e Li, 2007) ----------

    static List<PointF> normalize(List<PointF> raw) {
        List<PointF> p = resample(raw, N);
        float a = (float) Math.atan2(centroid(p).y - p.get(0).y, centroid(p).x - p.get(0).x);
        p = rotate(p, -a);
        p = scale(p);
        return translate(p);
    }

    private static List<PointF> resample(List<PointF> pts, int n) {
        float len = 0;
        for (int i = 1; i < pts.size(); i++) len += dist(pts.get(i - 1), pts.get(i));
        float I = len / (n - 1), D = 0;
        ArrayList<PointF> src = new ArrayList<>(pts), out = new ArrayList<>();
        out.add(new PointF(src.get(0).x, src.get(0).y));
        for (int i = 1; i < src.size(); i++) {
            float d = dist(src.get(i - 1), src.get(i));
            if (D + d >= I && d > 0) {
                float t = (I - D) / d;
                PointF q = new PointF(src.get(i - 1).x + t * (src.get(i).x - src.get(i - 1).x),
                    src.get(i - 1).y + t * (src.get(i).y - src.get(i - 1).y));
                out.add(q);
                src.add(i, q);
                D = 0;
            } else D += d;
        }
        while (out.size() < n) out.add(new PointF(src.get(src.size() - 1).x, src.get(src.size() - 1).y));
        return out.subList(0, n);
    }

    private static PointF centroid(List<PointF> p) {
        float x = 0, y = 0;
        for (PointF q : p) { x += q.x; y += q.y; }
        return new PointF(x / p.size(), y / p.size());
    }

    private static List<PointF> rotate(List<PointF> p, float a) {
        PointF c = centroid(p);
        float cos = (float) Math.cos(a), sin = (float) Math.sin(a);
        ArrayList<PointF> out = new ArrayList<>();
        for (PointF q : p) out.add(new PointF((q.x - c.x) * cos - (q.y - c.y) * sin + c.x, (q.x - c.x) * sin + (q.y - c.y) * cos + c.y));
        return out;
    }

    private static List<PointF> scale(List<PointF> p) {
        float minX = Float.MAX_VALUE, minY = Float.MAX_VALUE, maxX = -Float.MAX_VALUE, maxY = -Float.MAX_VALUE;
        for (PointF q : p) { minX = Math.min(minX, q.x); minY = Math.min(minY, q.y); maxX = Math.max(maxX, q.x); maxY = Math.max(maxY, q.y); }
        float w = Math.max(1, maxX - minX), h = Math.max(1, maxY - minY);
        ArrayList<PointF> out = new ArrayList<>();
        for (PointF q : p) out.add(new PointF(q.x * SIZE / w, q.y * SIZE / h));
        return out;
    }

    private static List<PointF> translate(List<PointF> p) {
        PointF c = centroid(p);
        ArrayList<PointF> out = new ArrayList<>();
        for (PointF q : p) out.add(new PointF(q.x - c.x, q.y - c.y));
        return out;
    }

    private static float distanceAtBestAngle(List<PointF> p, List<PointF> t, float a, float b, float th) {
        float phi = 0.5f * (-1 + (float) Math.sqrt(5));
        float x1 = phi * a + (1 - phi) * b, f1 = pathDistance(rotate(p, x1), t);
        float x2 = (1 - phi) * a + phi * b, f2 = pathDistance(rotate(p, x2), t);
        while (Math.abs(b - a) > th) {
            if (f1 < f2) { b = x2; x2 = x1; f2 = f1; x1 = phi * a + (1 - phi) * b; f1 = pathDistance(rotate(p, x1), t); }
            else { a = x1; x1 = x2; f1 = f2; x2 = (1 - phi) * a + phi * b; f2 = pathDistance(rotate(p, x2), t); }
        }
        return Math.min(f1, f2);
    }

    private static float pathDistance(List<PointF> a, List<PointF> b) {
        float d = 0;
        int n = Math.min(a.size(), b.size());
        for (int i = 0; i < n; i++) d += dist(a.get(i), b.get(i));
        return d / n;
    }

    private static float dist(PointF a, PointF b) { return (float) Math.hypot(b.x - a.x, b.y - a.y); }
}

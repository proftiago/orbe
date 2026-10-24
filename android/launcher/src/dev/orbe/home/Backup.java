package dev.orbe.home;

import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;
import java.util.zip.ZipOutputStream;

/** Cópia de segurança: tela de início, ajustes, rotinas e desenhos num .zip em Documentos/Orbe Início
 *  (sobrevive à troca de ROM se a pasta for copiada). As mensagens das Conversas não entram. */
final class Backup {
    static final String[] PREFS = {"ajustes", "rotinas", "desenhos", "clima"};
    private static final int KEEP = 7;

    static File dir(Context c) {
        File d = new File(android.os.Environment.getExternalStoragePublicDirectory(android.os.Environment.DIRECTORY_DOCUMENTS), "Orbe Início");
        if (!d.isDirectory() && !d.mkdirs()) d = new File(c.getExternalFilesDir(null), "copias");
        d.mkdirs();
        return d;
    }

    /** Cópias guardadas, a mais nova primeiro. */
    static List<File> list(Context c) {
        File[] f = dir(c).listFiles((d, n) -> n.startsWith("orbe-inicio-") && n.endsWith(".zip"));
        ArrayList<File> l = new ArrayList<>();
        if (f != null) l.addAll(Arrays.asList(f));
        l.sort((a, b) -> Long.compare(b.lastModified(), a.lastModified()));
        return l;
    }

    /** Uma por dia, no máximo (chamada ao abrir a tela de início). */
    static void daily(Context c) {
        SharedPreferences sp = c.getSharedPreferences("ajustes", Context.MODE_PRIVATE);
        if (System.currentTimeMillis() - sp.getLong("copiaEm", 0) < 24 * 3600_000L) return;
        if (save(c) != null) sp.edit().putLong("copiaEm", System.currentTimeMillis()).apply();
    }

    static synchronized File save(Context c) {
        try {
            String day = new java.text.SimpleDateFormat("yyyy-MM-dd_HHmm", java.util.Locale.ROOT).format(new java.util.Date());
            File out = new File(dir(c), "orbe-inicio-" + day + ".zip");
            try (ZipOutputStream z = new ZipOutputStream(new FileOutputStream(out))) {
                File layout = new File(c.getFilesDir(), "layout.json");
                if (layout.exists()) put(z, "layout.json", read(new FileInputStream(layout)));
                for (String p : PREFS) put(z, "prefs/" + p + ".json", prefs(c, p).toString(1).getBytes(StandardCharsets.UTF_8));
                File[] walls = c.getFilesDir().listFiles((d, n) -> n.startsWith("rotina_") && n.endsWith(".jpg"));
                if (walls != null) for (File w : walls) put(z, "files/" + w.getName(), read(new FileInputStream(w)));
                JSONObject info = new JSONObject().put("versao", 1).put("feita", System.currentTimeMillis())
                    .put("aparelho", android.os.Build.MODEL).put("rom", android.os.Build.DISPLAY);
                put(z, "info.json", info.toString(1).getBytes(StandardCharsets.UTF_8));
            }
            List<File> l = list(c);
            for (int i = KEEP; i < l.size(); i++) l.get(i).delete();
            return out;
        } catch (Exception e) {
            return null;
        }
    }

    /** Volta tudo como estava na cópia. Depois disso o processo precisa reiniciar. */
    static boolean restore(Context c, File zip) {
        try (ZipInputStream z = new ZipInputStream(new FileInputStream(zip))) {
            ZipEntry e;
            boolean any = false;
            while ((e = z.getNextEntry()) != null) {
                String n = e.getName();
                byte[] data = read(z);
                if (n.equals("layout.json")) { write(new File(c.getFilesDir(), "layout.json"), data); any = true; }
                else if (n.startsWith("prefs/") && n.endsWith(".json")) {
                    String p = n.substring(6, n.length() - 5);
                    if (Arrays.asList(PREFS).contains(p)) { restorePrefs(c, p, new JSONObject(new String(data, StandardCharsets.UTF_8))); any = true; }
                } else if (n.startsWith("files/rotina_") && !n.contains("..")) write(new File(c.getFilesDir(), n.substring(6)), data);
            }
            // A cópia do papel de parede (vidro, profundidade) é refeita do zero
            new File(c.getFilesDir(), "wall.jpg").delete();
            return any;
        } catch (Exception ex) {
            return false;
        }
    }

    // ---------- SharedPreferences ⇄ JSON (com o tipo de cada valor) ----------

    private static JSONObject prefs(Context c, String name) throws Exception {
        JSONObject o = new JSONObject();
        for (Map.Entry<String, ?> e : c.getSharedPreferences(name, Context.MODE_PRIVATE).getAll().entrySet()) {
            Object v = e.getValue();
            String t = v instanceof Boolean ? "b" : v instanceof Integer ? "i" : v instanceof Long ? "l" : v instanceof Float ? "f"
                : v instanceof java.util.Set ? "s" : "t";
            Object val = v instanceof java.util.Set ? new JSONArray((java.util.Set<?>) v) : v;
            o.put(e.getKey(), new JSONArray().put(t).put(val));
        }
        return o;
    }

    private static void restorePrefs(Context c, String name, JSONObject o) throws Exception {
        SharedPreferences.Editor ed = c.getSharedPreferences(name, Context.MODE_PRIVATE).edit().clear();
        for (java.util.Iterator<String> it = o.keys(); it.hasNext(); ) {
            String k = it.next();
            JSONArray a = o.getJSONArray(k);
            switch (a.getString(0)) {
                case "b": ed.putBoolean(k, a.getBoolean(1)); break;
                case "i": ed.putInt(k, a.getInt(1)); break;
                case "l": ed.putLong(k, a.getLong(1)); break;
                case "f": ed.putFloat(k, (float) a.getDouble(1)); break;
                case "s": {
                    java.util.HashSet<String> s = new java.util.HashSet<>();
                    JSONArray v = a.getJSONArray(1);
                    for (int i = 0; i < v.length(); i++) s.add(v.getString(i));
                    ed.putStringSet(k, s);
                    break;
                }
                default: ed.putString(k, a.getString(1));
            }
        }
        ed.commit();
    }

    private static void put(ZipOutputStream z, String name, byte[] data) throws Exception {
        z.putNextEntry(new ZipEntry(name));
        z.write(data);
        z.closeEntry();
    }

    private static byte[] read(InputStream in) throws Exception {
        ByteArrayOutputStream b = new ByteArrayOutputStream();
        byte[] buf = new byte[16384];
        int n;
        while ((n = in.read(buf)) > 0) b.write(buf, 0, n);
        if (!(in instanceof ZipInputStream)) in.close();
        return b.toByteArray();
    }

    private static void write(File f, byte[] data) throws Exception {
        File tmp = new File(f.getPath() + ".tmp");
        try (FileOutputStream o = new FileOutputStream(tmp)) { o.write(data); }
        tmp.renameTo(f);
    }
}

package dev.orbe.navegador;

import android.content.Context;
import android.webkit.WebResourceResponse;
import java.io.BufferedReader;
import java.io.ByteArrayInputStream;
import java.io.InputStreamReader;
import java.util.HashSet;
import java.util.Set;

/** Bloqueio de anúncios e rastreadores: a mesma lista de domínios do navegador do PC (EasyList + EasyPrivacy).
 *  Só bloqueia pedidos de terceiros (um site nunca é bloqueado dentro dele mesmo). */
final class AdBlock {
    private volatile Set<String> hosts = new HashSet<>();
    volatile int blocked = 0;

    void load(Context c) {
        new Thread(() -> {
            Set<String> s = new HashSet<>(100000);
            try (BufferedReader r = new BufferedReader(new InputStreamReader(c.getAssets().open("bloqueio.txt")))) {
                String line;
                while ((line = r.readLine()) != null) {
                    line = line.trim();
                    if (!line.isEmpty() && line.charAt(0) != '#') s.add(line);
                }
            } catch (Exception ignored) { }
            hosts = s;
        }, "orbe-bloqueio").start();
    }

    /** "a.b.exemplo.com.br" → "exemplo.com.br" (aproximado, bom o bastante para "é do mesmo site?"). */
    static String site(String host) {
        if (host == null) return "";
        String[] p = host.split("\\.");
        if (p.length <= 2) return host;
        String last2 = p[p.length - 2] + "." + p[p.length - 1];
        boolean dupla = p[p.length - 1].length() == 2 && (p[p.length - 2].length() <= 3);   // com.br, co.uk…
        return dupla && p.length >= 3 ? p[p.length - 3] + "." + last2 : last2;
    }

    boolean shouldBlock(String host, String pageHost) {
        if (host == null || hosts.isEmpty()) return false;
        if (pageHost != null && site(host).equals(site(pageHost))) return false;
        String h = host;
        while (true) {
            if (hosts.contains(h)) return true;
            int i = h.indexOf('.');
            if (i < 0 || h.indexOf('.', i + 1) < 0) return false;
            h = h.substring(i + 1);
        }
    }

    static WebResourceResponse empty() {
        return new WebResourceResponse("text/plain", "utf-8", new ByteArrayInputStream(new byte[0]));
    }
}

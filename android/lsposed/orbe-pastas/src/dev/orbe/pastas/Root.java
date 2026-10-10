package dev.orbe.pastas;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.util.concurrent.TimeUnit;

/** Comandos como root (KernelSU), para os módulos: bateria, apps em segundo plano. */
final class Root {
    /** Roda e devolve a saída; null se não houver root liberado para o app. */
    static String run(String cmd) {
        try {
            Process p = new ProcessBuilder("su", "-c", cmd).redirectErrorStream(false).start();
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            InputStream in = p.getInputStream();
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
            if (!p.waitFor(8, TimeUnit.SECONDS)) { p.destroy(); return null; }
            return p.exitValue() == 0 ? out.toString("UTF-8") : null;
        } catch (Exception e) {
            return null;
        }
    }
}

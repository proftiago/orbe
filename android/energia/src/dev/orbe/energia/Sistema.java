package dev.orbe.energia;

import android.os.IBinder;
import android.os.ParcelFileDescriptor;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.util.concurrent.TimeUnit;

// Comandos do sistema. O dumpsys roda direto (permissão DUMP dada pelo adb);
// o que precisa de root passa pelo su do KernelSU (o app pede na 1ª vez).
class Sistema {
    static String rodar(String... cmd) {
        try {
            Process p = new ProcessBuilder(cmd).redirectErrorStream(true).start();
            StringBuilder b = new StringBuilder(1 << 20);
            try (BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                char[] buf = new char[65536];
                int n;
                while ((n = r.read(buf)) > 0) b.append(buf, 0, n);
            }
            p.waitFor(60, TimeUnit.SECONDS);
            return b.toString();
        } catch (Exception e) {
            return "";
        }
    }

    // Pede o dump direto ao serviço (IBinder.dumpAsync): o app tem a
    // permissão DUMP, mas o SELinux não deixa ele rodar o binário dumpsys.
    static String dumpBinder(String servico, String... args) {
        try {
            IBinder b = (IBinder) Class.forName("android.os.ServiceManager")
                .getMethod("getService", String.class).invoke(null, servico);
            if (b == null) return "";
            ParcelFileDescriptor[] cano = ParcelFileDescriptor.createPipe();
            b.dumpAsync(cano[1].getFileDescriptor(), args);
            cano[1].close();
            StringBuilder s = new StringBuilder(1 << 20);
            try (BufferedReader r = new BufferedReader(new InputStreamReader(new ParcelFileDescriptor.AutoCloseInputStream(cano[0])))) {
                char[] buf = new char[65536];
                int n;
                while ((n = r.read(buf)) > 0) s.append(buf, 0, n);
            }
            return s.toString();
        } catch (Throwable e) {
            android.util.Log.w("Energia", "dumpBinder: " + e);
            return "";
        }
    }

    static String dumpsys(String... args) {
        String direto = dumpBinder(args[0], java.util.Arrays.copyOfRange(args, 1, args.length));
        if (direto.length() > 1000 && !direto.contains("Permission Denial")) return direto;
        String[] c = new String[args.length + 1];
        c[0] = "dumpsys";
        System.arraycopy(args, 0, c, 1, args.length);
        String s = rodar(c);
        if (s.contains("Permission Denial") || s.trim().isEmpty()) {
            s = root("dumpsys " + String.join(" ", args));
        }
        return s;
    }

    static String root(String comando) {
        try {
            Process p = new ProcessBuilder("su").redirectErrorStream(true).start();
            try (OutputStream o = p.getOutputStream()) {
                o.write((comando + "\nexit 0\n").getBytes());   // quem chama confere a saída, não o código
            }
            StringBuilder b = new StringBuilder();
            try (BufferedReader r = new BufferedReader(new InputStreamReader(p.getInputStream()))) {
                String l;
                while ((l = r.readLine()) != null) b.append(l).append('\n');
            }
            p.waitFor(60, TimeUnit.SECONDS);
            return p.exitValue() == 0 ? b.toString() : "";
        } catch (Exception e) {
            return "";
        }
    }

    static boolean temRoot() {
        return root("id").contains("uid=0");
    }
}

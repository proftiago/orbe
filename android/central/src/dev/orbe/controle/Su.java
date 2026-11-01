package dev.orbe.controle;

import android.os.Handler;
import android.os.Looper;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.function.Consumer;

/** Comandos com root (KernelSU), um de cada vez, fora da thread principal. */
final class Su {
    private static final ExecutorService q = Executors.newSingleThreadExecutor();
    private static final Handler ui = new Handler(Looper.getMainLooper());

    static void run(String cmd, Runnable done) {
        q.execute(() -> {
            exec(cmd);
            if (done != null) ui.post(done);
        });
    }

    /** Roda e devolve a saída na thread principal. */
    static void read(String cmd, Consumer<String> out) {
        q.execute(() -> {
            String s = exec(cmd);
            ui.post(() -> out.accept(s));
        });
    }

    // Terminal com root sempre aberto: para o que precisa ser instantâneo (o gesto)
    private static java.io.OutputStream shell;

    /** Manda o comando para o terminal aberto, sem esperar (milissegundos em vez de ~100 ms). */
    static synchronized void fast(String cmd) {
        try {
            if (shell == null) {
                Process p = new ProcessBuilder("su").redirectErrorStream(true).start();
                shell = p.getOutputStream();
                // Esvazia a saída para o terminal nunca travar
                new Thread(() -> { try { p.getInputStream().transferTo(java.io.OutputStream.nullOutputStream()); } catch (Exception ignored) { } }).start();
            }
            shell.write((cmd + "\n").getBytes());
            shell.flush();
        } catch (Exception e) {
            shell = null;
            run(cmd, null);
        }
    }

    private static String exec(String cmd) {
        try {
            Process p = Runtime.getRuntime().exec(new String[]{"su", "-c", cmd});
            String s = new String(p.getInputStream().readAllBytes());
            p.waitFor();
            return s;
        } catch (Exception e) {
            return "";
        }
    }
}

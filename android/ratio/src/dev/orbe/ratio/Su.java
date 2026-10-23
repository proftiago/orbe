package dev.orbe.ratio;

/** Comandos com root (ReSukiSU). Na primeira vez o gerenciador pergunta se pode. */
final class Su {
    static void run(String cmd) {
        new Thread(() -> {
            try {
                Process p = Runtime.getRuntime().exec(new String[]{"su", "-c", cmd});
                p.waitFor();
            } catch (Exception ignored) {
            }
        }).start();
    }

    /** Lê um arquivo protegido (usado para o papel de parede). Roda fora da thread principal. */
    static byte[] read(String path) {
        try {
            Process p = Runtime.getRuntime().exec(new String[]{"su", "-c", "cat '" + path + "'"});
            byte[] b = p.getInputStream().readAllBytes();
            p.waitFor();
            return b.length > 0 ? b : null;
        } catch (Exception e) {
            return null;
        }
    }
}

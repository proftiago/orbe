package dev.orbe.ponte;

import android.content.Context;
import android.content.SharedPreferences;

import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

// Configuração (chave e onde está o PC) e envio para o PC.
class Rede {
    static final int PORTA_ANUNCIO = 47131, PORTA_CELULAR = 47132;
    static final ExecutorService fila = Executors.newSingleThreadExecutor();

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences("ponte", Context.MODE_PRIVATE);
    }

    static String chave(Context c) { return prefs(c).getString("chave", ""); }

    static String pc(Context c) {
        String ip = prefs(c).getString("pc_ip", "");
        return ip.isEmpty() ? null : ip + ":" + prefs(c).getInt("pc_porta", 47130);
    }

    interface Fim { void pronto(boolean ok, String erro); }

    // POST para o PC numa fila (uma coisa por vez, fora da tela).
    static void enviar(Context c, String rota, byte[] corpo, String nome, Fim fim) {
        Context app = c.getApplicationContext();
        fila.execute(() -> {
            String erro = null;
            try {
                enviarAgora(app, rota, corpo, nome);
            } catch (Exception e) {
                erro = e.getMessage();
            }
            if (fim != null) fim.pronto(erro == null, erro);
        });
    }

    static void enviarAgora(Context c, String rota, byte[] corpo, String nome) throws Exception {
        String pc = pc(c);
        if (pc == null) throw new Exception("PC não encontrado (Wi-Fi de casa?)");
        if (chave(c).isEmpty()) throw new Exception("sem chave: rode 'orbe-ponte parear' no PC");
        String u = "http://" + pc + rota + (nome != null ? "?nome=" + URLEncoder.encode(nome, "UTF-8") : "");
        HttpURLConnection h = (HttpURLConnection) new URL(u).openConnection();
        h.setConnectTimeout(4000);
        h.setReadTimeout(60000);
        h.setDoOutput(true);
        h.setRequestMethod("POST");
        h.setRequestProperty("X-Orbe-Chave", chave(c));
        h.setFixedLengthStreamingMode(corpo.length);
        try (OutputStream o = h.getOutputStream()) { o.write(corpo); }
        int cod = h.getResponseCode();
        h.disconnect();
        if (cod != 200) throw new Exception("PC respondeu " + cod);
    }

    static byte[] ler(InputStream in) throws Exception {
        java.io.ByteArrayOutputStream b = new java.io.ByteArrayOutputStream();
        byte[] buf = new byte[65536];
        int n;
        while ((n = in.read(buf)) > 0) b.write(buf, 0, n);
        return b.toByteArray();
    }
}

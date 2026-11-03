package dev.orbe.ponte;

import android.content.Context;
import android.content.SharedPreferences;

import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.InterfaceAddress;
import java.net.NetworkInterface;
import java.net.Socket;
import java.net.URL;
import java.net.URLEncoder;
import java.util.concurrent.ExecutorService;
import java.util.Collections;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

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

    // Tenta no endereço conhecido; se não responder (rede nova), procura o PC
    // na rede atual e tenta de novo.
    static void enviarAgora(Context c, String rota, byte[] corpo, String nome) throws Exception {
        if (chave(c).isEmpty()) throw new Exception("sem chave: rode 'orbe-ponte parear' no PC");
        String pc = pc(c);
        if (pc != null) {
            try {
                postar(c, pc, rota, corpo, nome);
                return;
            } catch (java.io.IOException e) {
                // PC não está nesse endereço: procura abaixo
            }
        }
        pc = procurarPc(c);
        if (pc == null) throw new Exception("PC não encontrado nesta rede Wi-Fi (PC ligado e na mesma rede?)");
        postar(c, pc, rota, corpo, nome);
    }

    // Varre a rede local (/24 do Wi-Fi) atrás do PC: porta 47130 aberta e /ola
    // aceito com a nossa chave. Guarda o endereço achado.
    static synchronized String procurarPc(Context c) {
        String[] base = redeLocal();
        if (base == null || chave(c).isEmpty()) return null;
        int porta = prefs(c).getInt("pc_porta", 47130);
        AtomicReference<String> achou = new AtomicReference<>();
        ExecutorService p = Executors.newFixedThreadPool(48);
        for (int i = 1; i < 255; i++) {
            String ip = base[0] + i;
            if (ip.equals(base[1])) continue;
            p.execute(() -> {
                if (achou.get() != null) return;
                try (Socket s = new Socket()) {
                    s.connect(new InetSocketAddress(ip, porta), 500);
                } catch (Exception e) {
                    return;
                }
                try {
                    postar(c, ip + ":" + porta, "/ola", new byte[0], null);
                    achou.compareAndSet(null, ip);
                } catch (Exception ignorado) { }
            });
        }
        p.shutdown();
        try { p.awaitTermination(20, TimeUnit.SECONDS); } catch (InterruptedException ignorado) { }
        p.shutdownNow();
        String ip = achou.get();
        if (ip == null) return null;
        prefs(c).edit().putString("pc_ip", ip).apply();
        return ip + ":" + porta;
    }

    // {"192.168.1.", "192.168.1.22"} do Wi-Fi atual, ou null.
    static String[] redeLocal() {
        try {
            for (NetworkInterface n : Collections.list(NetworkInterface.getNetworkInterfaces())) {
                if (!n.isUp() || n.isLoopback() || !n.getName().startsWith("wlan")) continue;
                for (InterfaceAddress a : n.getInterfaceAddresses()) {
                    InetAddress ad = a.getAddress();
                    if (!(ad instanceof Inet4Address) || !ad.isSiteLocalAddress()) continue;
                    String ip = ad.getHostAddress();
                    return new String[]{ip.substring(0, ip.lastIndexOf('.') + 1), ip};
                }
            }
        } catch (Exception ignorado) { }
        return null;
    }

    static void postar(Context c, String pc, String rota, byte[] corpo, String nome) throws Exception {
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

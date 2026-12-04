package dev.orbe.navegador;

import org.json.JSONArray;
import org.json.JSONObject;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.HttpURLConnection;
import java.net.InetAddress;
import java.net.URL;
import java.nio.charset.StandardCharsets;

/** Conversa com o navegador do PC pela rede de casa (celular.py do lado do PC).
 *  Descoberta por UDP broadcast, HTTP com o token do pareamento. Tudo bloqueante: chamar fora da linha da interface. */
final class Sync {
    static final int PORT = 47321;
    static final String DEVICE = android.os.Build.MODEL;

    static final class Erro extends Exception { Erro(String m) { super(m); } }

    /** Acha o PC: tenta o endereço conhecido e manda "ORBE-NAVEGADOR?" para a rede toda. */
    static String discover(String known) {
        try (DatagramSocket s = new DatagramSocket()) {
            s.setBroadcast(true);
            s.setSoTimeout(1200);
            byte[] q = "ORBE-NAVEGADOR?".getBytes(StandardCharsets.UTF_8);
            if (known != null && !known.isEmpty()) s.send(new DatagramPacket(q, q.length, InetAddress.getByName(known), PORT));
            s.send(new DatagramPacket(q, q.length, InetAddress.getByName("255.255.255.255"), PORT));
            byte[] buf = new byte[512];
            for (int i = 0; i < 3; i++) {
                DatagramPacket p = new DatagramPacket(buf, buf.length);
                s.receive(p);
                String a = new String(p.getData(), 0, p.getLength(), StandardCharsets.UTF_8);
                if (a.startsWith("ORBE-NAVEGADOR!")) return p.getAddress().getHostAddress();
            }
        } catch (Exception ignored) { }
        return null;
    }

    static JSONObject call(String host, String token, String path, JSONObject body) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL("http://" + host + ":" + PORT + path).openConnection();
        c.setConnectTimeout(2500);
        c.setReadTimeout(8000);
        c.setRequestProperty("X-Orbe-Device", DEVICE);
        if (token != null) c.setRequestProperty("X-Orbe-Token", token);
        if (body != null) {
            c.setRequestMethod("POST");
            c.setDoOutput(true);
            c.setRequestProperty("Content-Type", "application/json");
            try (OutputStream o = c.getOutputStream()) { o.write(body.toString().getBytes(StandardCharsets.UTF_8)); }
        }
        int code = c.getResponseCode();
        InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
        ByteArrayOutputStream b = new ByteArrayOutputStream();
        if (in != null) { byte[] buf = new byte[16384]; int n; while ((n = in.read(buf)) > 0) b.write(buf, 0, n); in.close(); }
        JSONObject r = b.size() > 0 ? new JSONObject(b.toString("UTF-8")) : new JSONObject();
        if (code == 401) throw new Erro("desconectado");
        if (code >= 400) throw new Erro(r.optString("erro", "erro " + code));
        return r;
    }

    /** Pareamento: devolve {host, token, name}. */
    static String[] pair(String known, String code) throws Exception {
        String host = discover(known);
        if (host == null) throw new Erro("Não achei o computador na rede. Ele está ligado, com o Orbe Navegador aberto e no mesmo Wi-Fi?");
        JSONObject r = call(host, null, "/parear", new JSONObject().put("code", code.replaceAll("\\D", "")).put("device", DEVICE));
        return new String[]{host, r.getString("token"), r.optString("name", "computador")};
    }

    static JSONArray tabsJson(Store st) throws Exception {
        JSONArray a = new JSONArray();
        for (Store.Space s : st.spaces) for (Store.Tab t : s.tabs) {
            if (t.url == null || !t.url.startsWith("http")) continue;
            a.put(new JSONObject().put("url", t.url).put("title", t.title).put("space", s.name));
        }
        return a;
    }
}

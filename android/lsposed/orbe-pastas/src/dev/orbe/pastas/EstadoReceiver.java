package dev.orbe.pastas;

import android.app.WallpaperManager;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.util.Log;

import org.json.JSONObject;

import java.io.InputStream;
import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.HttpURLConnection;
import java.net.InetAddress;
import java.net.URL;
import java.nio.charset.StandardCharsets;

/**
 * Ponte com o notebook (Orbe). O módulo Orbe Bateria chama este receiver a cada
 * minuto (am broadcast) com o estado da bateria e a chave combinada. Mandamos o
 * estado por UDP na rede de casa; o notebook responde com a versão do papel de
 * parede, e se mudou baixamos o recorte e aplicamos (tela inicial e bloqueio).
 */
public class EstadoReceiver extends BroadcastReceiver {
    private static final String TAG = "OrbeCelular";
    private static final int UDP_PORT = 47123;

    @Override
    public void onReceive(Context ctx, Intent intent) {
        String json = intent.getStringExtra("j");
        String key = intent.getStringExtra("k");
        if (json == null || key == null) return;
        PendingResult pr = goAsync();
        new Thread(() -> {
            try {
                send(ctx.getApplicationContext(), json, key);
            } catch (Throwable t) {
                Log.w(TAG, "ponte: " + t);
            } finally {
                pr.finish();
            }
        }).start();
    }

    private static SharedPreferences prefs(Context c) {
        try {
            return c.getSharedPreferences(Prefs.FILE, Context.MODE_WORLD_READABLE);
        } catch (SecurityException e) {
            return c.getSharedPreferences(Prefs.FILE, Context.MODE_PRIVATE);
        }
    }

    private static void send(Context ctx, String json, String key) throws Exception {
        SharedPreferences p = prefs(ctx);
        JSONObject msg = new JSONObject(json);
        msg.put("k", key);
        String name = android.provider.Settings.Global.getString(ctx.getContentResolver(), "device_name");
        msg.put("model", name != null && !name.isEmpty() ? name : android.os.Build.MODEL);
        byte[] data = msg.toString().getBytes(StandardCharsets.UTF_8);

        try (DatagramSocket s = new DatagramSocket()) {
            s.setBroadcast(true);
            s.setSoTimeout(2500);
            // último IP conhecido do notebook + broadcast da rede
            String last = p.getString("pc_ip", "");
            if (!last.isEmpty()) s.send(new DatagramPacket(data, data.length, InetAddress.getByName(last), UDP_PORT));
            s.send(new DatagramPacket(data, data.length, InetAddress.getByName("255.255.255.255"), UDP_PORT));

            byte[] buf = new byte[1024];
            DatagramPacket reply = new DatagramPacket(buf, buf.length);
            s.receive(reply);
            String ip = reply.getAddress().getHostAddress();
            JSONObject r = new JSONObject(new String(buf, 0, reply.getLength(), StandardCharsets.UTF_8));
            p.edit().putString("pc_ip", ip).putLong("pc_seen", System.currentTimeMillis()).apply();

            String wall = r.optString("wall", "");
            if (!wall.isEmpty() && p.getBoolean(Prefs.WALL_SYNC, Prefs.D_WALL_SYNC)
                    && !wall.equals(p.getString("wall_ver", ""))) {
                URL u = new URL("http://" + ip + ":" + r.optInt("port", 47124) + "/wall?k=" + key);
                HttpURLConnection c = (HttpURLConnection) u.openConnection();
                c.setConnectTimeout(4000);
                c.setReadTimeout(15000);
                if (c.getResponseCode() == 200) {
                    try (InputStream in = c.getInputStream()) {
                        WallpaperManager.getInstance(ctx).setStream(in, null, true,
                                WallpaperManager.FLAG_SYSTEM | WallpaperManager.FLAG_LOCK);
                    }
                    p.edit().putString("wall_ver", wall).apply();
                    Log.i(TAG, "papel de parede do notebook aplicado (" + wall + ")");
                }
                c.disconnect();
            }
        }
    }
}

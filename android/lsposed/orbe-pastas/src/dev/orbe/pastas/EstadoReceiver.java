package dev.orbe.pastas;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.util.Log;

import org.json.JSONObject;

import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.InetAddress;
import java.nio.charset.StandardCharsets;

/**
 * Ponte com o notebook (Orbe). O módulo Orbe Bateria chama este receiver a cada
 * minuto (am broadcast) com o estado da bateria e a chave combinada. Mandamos o
 * estado por UDP na rede de casa (o widget do Orbe no notebook mostra).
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
            p.edit().putString("pc_ip", ip).putLong("pc_seen", System.currentTimeMillis()).apply();

        }
    }
}

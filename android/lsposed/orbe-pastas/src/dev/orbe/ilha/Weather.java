package dev.orbe.ilha;

import android.Manifest;
import android.content.Context;
import android.content.pm.PackageManager;
import android.location.Location;
import android.location.LocationManager;
import android.os.Handler;
import android.os.Looper;

import org.json.JSONObject;

import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Locale;

/**
 * Clima para os widgets da tela de bloqueio: a cada 30 min pega a localização
 * aproximada do celular e consulta o Open-Meteo (gratuito, sem conta). Grava em
 * wx_temp / wx_code / wx_day / wx_time nos ajustes do Orbe; a interface do sistema lê.
 */
final class Weather {
    private static final long EVERY = 30 * 60 * 1000L;
    private final Context ctx;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final Runnable tick = this::refresh;

    Weather(Context ctx) { this.ctx = ctx; }

    void start() { ui.postDelayed(tick, 4000); }
    void stop() { ui.removeCallbacks(tick); }

    /** Chamado ao acender a tela: atualiza se já passou da hora. */
    void maybe() {
        long last = Cfg.prefs(ctx).getLong("wx_time", 0);
        if (System.currentTimeMillis() - last > EVERY) { ui.removeCallbacks(tick); ui.post(tick); }
    }

    private void refresh() {
        ui.removeCallbacks(tick);
        ui.postDelayed(tick, EVERY);
        if (!Cfg.on(ctx, "ls_widgets")) return;
        Location loc = location();
        if (loc == null) return;
        final double lat = loc.getLatitude(), lon = loc.getLongitude();
        new Thread(() -> {
            try {
                String url = String.format(Locale.US,
                        "https://api.open-meteo.com/v1/forecast?latitude=%.3f&longitude=%.3f&current=temperature_2m,weather_code,is_day",
                        lat, lon);
                HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
                c.setConnectTimeout(8000);
                c.setReadTimeout(8000);
                String body;
                try (InputStream in = c.getInputStream()) { body = new String(in.readAllBytes(), StandardCharsets.UTF_8); }
                finally { c.disconnect(); }
                JSONObject cur = new JSONObject(body).getJSONObject("current");
                Cfg.prefs(ctx).edit()
                        .putInt("wx_temp", (int) Math.round(cur.getDouble("temperature_2m")))
                        .putInt("wx_code", cur.getInt("weather_code"))
                        .putBoolean("wx_day", cur.optInt("is_day", 1) == 1)
                        .putLong("wx_time", System.currentTimeMillis())
                        .apply();
            } catch (Throwable t) {
                android.util.Log.w("OrbeClima", "sem clima: " + t);
            }
        }, "orbe-clima").start();
    }

    /** Última localização conhecida (rede/GPS), sem ligar o GPS. */
    private Location location() {
        if (ctx.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) != PackageManager.PERMISSION_GRANTED) return null;
        LocationManager lm = ctx.getSystemService(LocationManager.class);
        Location best = null;
        for (String p : new String[]{LocationManager.FUSED_PROVIDER, LocationManager.NETWORK_PROVIDER, LocationManager.GPS_PROVIDER, LocationManager.PASSIVE_PROVIDER}) {
            try {
                Location l = lm.getLastKnownLocation(p);
                if (l != null && (best == null || l.getTime() > best.getTime())) best = l;
            } catch (Exception ignored) { }
        }
        if (best == null) {                               // nenhuma guardada: pede uma (rede, rápida)
            try {
                lm.getCurrentLocation(LocationManager.NETWORK_PROVIDER, null, ctx.getMainExecutor(), l -> {
                    if (l != null) ui.post(tick);
                });
            } catch (Exception ignored) { }
        }
        return best;
    }
}

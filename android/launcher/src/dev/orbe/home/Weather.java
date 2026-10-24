package dev.orbe.home;

import android.Manifest;
import android.content.Context;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.location.Address;
import android.location.Geocoder;
import android.location.Location;
import android.location.LocationManager;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;
import java.util.Locale;

/** Clima pelo Open-Meteo (sem conta), na localização aproximada do celular. Guarda por 30 min. */
final class Weather {
    static final class Hour { String time; int code; int temp; boolean day; }
    static final class Day { String name; int code; int hi, lo; }

    static String city = "";
    static int temp, code, hi, lo;
    static boolean day = true, ok, needPermission;
    static final List<Hour> hours = new ArrayList<>();
    static final List<Day> days = new ArrayList<>();
    private static long fetchedAt, triedAt;
    private static boolean busy;

    /** Busca de novo se passou meia hora (ou se force). Chama done na thread principal. */
    static void refresh(Home h, boolean force, Runnable done) {
        if (busy) return;
        long now = System.currentTimeMillis();
        if (!force && ok && now - fetchedAt < 30 * 60_000L) return;
        if (!force && !ok && now - triedAt < 60_000L) return;     // deu erro: tenta de novo em 1 min
        triedAt = now;
        needPermission = h.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) != PackageManager.PERMISSION_GRANTED;
        busy = true;
        h.bg.execute(() -> {
            try { fetch(h); } catch (Exception e) { android.util.Log.w("OrbeClima", "falhou: " + e + " @ " + (e.getStackTrace().length > 0 ? e.getStackTrace()[0] : "")); }
            busy = false;
            h.ui.post(done);
        });
    }

    private static void fetch(Context c) throws Exception {
        SharedPreferences sp = c.getSharedPreferences("clima", Context.MODE_PRIVATE);
        double lat = Double.longBitsToDouble(sp.getLong("lat", Double.doubleToLongBits(Double.NaN)));
        double lon = Double.longBitsToDouble(sp.getLong("lon", Double.doubleToLongBits(Double.NaN)));
        city = sp.getString("cidade", "");
        if (c.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) {
            LocationManager lm = c.getSystemService(LocationManager.class);
            Location best = null;
            for (String p : lm.getProviders(true)) {
                try {
                    Location l = lm.getLastKnownLocation(p);
                    if (l != null && (best == null || l.getTime() > best.getTime())) best = l;
                } catch (SecurityException ignored) {
                }
            }
            if (best != null) {
                lat = best.getLatitude();
                lon = best.getLongitude();
                try {
                    List<Address> a = new Geocoder(c, Tr.loc()).getFromLocation(lat, lon, 1);
                    if (a != null && !a.isEmpty()) {
                        String n = a.get(0).getSubAdminArea() != null ? a.get(0).getSubAdminArea() : a.get(0).getLocality();
                        if (n != null) city = n;
                    }
                } catch (Exception ignored) {
                }
                sp.edit().putLong("lat", Double.doubleToLongBits(lat)).putLong("lon", Double.doubleToLongBits(lon))
                    .putString("cidade", city).apply();
            }
        }
        if (Double.isNaN(lat)) return;
        String url = String.format(Locale.ROOT, "https://api.open-meteo.com/v1/forecast?latitude=%.3f&longitude=%.3f"
            + "&current=temperature_2m,weather_code,is_day&hourly=temperature_2m,weather_code,is_day"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=6", lat, lon);
        HttpURLConnection con = (HttpURLConnection) new URL(url).openConnection();
        con.setConnectTimeout(8000);
        con.setReadTimeout(8000);
        String body;
        try (InputStream in = con.getInputStream()) { body = new String(in.readAllBytes(), StandardCharsets.UTF_8); }
        JSONObject o = new JSONObject(body);
        JSONObject cur = o.getJSONObject("current");
        temp = (int) Math.round(cur.getDouble("temperature_2m"));
        code = cur.getInt("weather_code");
        day = cur.optInt("is_day", 1) == 1;
        JSONObject d = o.getJSONObject("daily");
        hi = (int) Math.round(d.getJSONArray("temperature_2m_max").getDouble(0));
        lo = (int) Math.round(d.getJSONArray("temperature_2m_min").getDouble(0));
        days.clear();
        JSONArray dt = d.getJSONArray("time");
        SimpleDateFormat in = new SimpleDateFormat("yyyy-MM-dd", Locale.ROOT), out = new SimpleDateFormat("EEE", Tr.loc());
        for (int i = 1; i < dt.length(); i++) {
            Day x = new Day();
            Date dd = in.parse(dt.getString(i));
            String n = out.format(dd).replace(".", "");
            x.name = n.substring(0, 1).toUpperCase() + n.substring(1);
            x.code = d.getJSONArray("weather_code").getInt(i);
            x.hi = (int) Math.round(d.getJSONArray("temperature_2m_max").getDouble(i));
            x.lo = (int) Math.round(d.getJSONArray("temperature_2m_min").getDouble(i));
            days.add(x);
        }
        JSONObject hr = o.getJSONObject("hourly");
        JSONArray ht = hr.getJSONArray("time");
        String nowH = new SimpleDateFormat("yyyy-MM-dd'T'HH", Locale.ROOT).format(new Date());
        hours.clear();
        for (int i = 0; i < ht.length() && hours.size() < 6; i++) {
            String t = ht.getString(i);
            if (t.compareTo(nowH) < 0) continue;
            Hour x = new Hour();
            x.time = hours.isEmpty() ? Tr.t("Agora") : t.substring(11, 13) + "h";
            x.code = hr.getJSONArray("weather_code").getInt(i);
            x.temp = (int) Math.round(hr.getJSONArray("temperature_2m").getDouble(i));
            x.day = hr.getJSONArray("is_day").getInt(i) == 1;
            hours.add(x);
        }
        ok = true;
        fetchedAt = System.currentTimeMillis();
    }

    static String icon(int c, boolean day) {
        if (c == 0) return day ? "☀️" : "🌙";
        if (c == 1) return day ? "🌤️" : "🌙";
        if (c == 2) return day ? "⛅" : "☁️";
        if (c == 3) return "☁️";
        if (c == 45 || c == 48) return "🌫️";
        if (c >= 51 && c <= 57) return "🌦️";
        if (c >= 61 && c <= 67) return "🌧️";
        if (c >= 71 && c <= 77) return "❄️";
        if (c >= 80 && c <= 82) return "🌦️";
        if (c >= 95) return "⛈️";
        return "☁️";
    }

    static String text(int c) {
        if (c == 0) return Tr.t("Céu limpo");
        if (c == 1) return Tr.t("Poucas nuvens");
        if (c == 2) return Tr.t("Parcialmente nublado");
        if (c == 3) return Tr.t("Nublado");
        if (c == 45 || c == 48) return Tr.t("Neblina");
        if (c >= 51 && c <= 57) return Tr.t("Garoa");
        if (c >= 61 && c <= 67) return Tr.t("Chuva");
        if (c >= 71 && c <= 77) return Tr.t("Neve");
        if (c >= 80 && c <= 82) return Tr.t("Pancadas de chuva");
        if (c >= 95) return Tr.t("Tempestade");
        return Tr.t("Nublado");
    }
}

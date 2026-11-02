package dev.orbe.health;

import android.content.Context;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.location.Location;
import android.location.LocationManager;

import org.json.JSONObject;

import java.net.HttpURLConnection;
import java.net.URL;
import java.util.Locale;

// Clima atual para a pílula do Hoje (como o "72°F · New York" do Bevel).
// Localização aproximada do celular → Open-Meteo (gratuito, sem chave) e o
// nome da cidade pelo Geocoder do Android. Guarda por 30 min em prefs "clima".
final class Clima {
    static boolean temPermissao(Context c) {
        return c.checkSelfPermission(android.Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED;
    }

    static SharedPreferences p(Context c) { return c.getSharedPreferences("clima", Context.MODE_PRIVATE); }

    // {temperatura °C, código WMO, é dia (1/0), cidade} ou null se ainda não tem
    static Object[] atual(Context c) {
        SharedPreferences p = p(c);
        if (!p.contains("temp")) return null;
        return new Object[]{p.getFloat("temp", 0), p.getInt("cod", 0), p.getInt("dia", 1), p.getString("cidade", "")};
    }

    static boolean velho(Context c) { return System.currentTimeMillis() - p(c).getLong("quando", 0) > 30 * 60000L; }

    // Roda fora da tela principal. Devolve true se atualizou.
    static boolean atualizar(Context c) {
        if (!temPermissao(c)) return false;
        try {
            Location l = localizacao(c);
            if (l == null) return false;
            String url = String.format(Locale.ROOT, "https://api.open-meteo.com/v1/forecast?latitude=%.3f&longitude=%.3f&current=temperature_2m,weather_code,is_day&timezone=auto",
                l.getLatitude(), l.getLongitude());
            HttpURLConnection h = (HttpURLConnection) new URL(url).openConnection();
            h.setConnectTimeout(10000);
            h.setReadTimeout(15000);
            h.setRequestProperty("User-Agent", Comida.AGENTE);
            if (h.getResponseCode() != 200) return false;
            JSONObject o = new JSONObject(IA.ler(h.getInputStream())).getJSONObject("current");
            String cidade = cidade(c, l);
            p(c).edit().putFloat("temp", (float) o.getDouble("temperature_2m")).putInt("cod", o.getInt("weather_code"))
                .putInt("dia", o.optInt("is_day", 1)).putString("cidade", cidade).putLong("quando", System.currentTimeMillis()).apply();
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    @SuppressWarnings("MissingPermission")
    static Location localizacao(Context c) throws Exception {
        LocationManager lm = c.getSystemService(LocationManager.class);
        Location melhor = null;
        for (String prov : new String[]{LocationManager.FUSED_PROVIDER, LocationManager.NETWORK_PROVIDER, LocationManager.PASSIVE_PROVIDER, LocationManager.GPS_PROVIDER}) {
            try {
                Location l = lm.getLastKnownLocation(prov);
                if (l != null && (melhor == null || l.getTime() > melhor.getTime())) melhor = l;
            } catch (Exception ignored) {
            }
        }
        if (melhor != null && System.currentTimeMillis() - melhor.getTime() < 6 * 3600_000L) return melhor;
        // pede uma posição nova (aproximada) e espera até 12 s
        java.util.concurrent.CountDownLatch fim = new java.util.concurrent.CountDownLatch(1);
        Location[] nova = new Location[1];
        String prov = lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER) ? LocationManager.NETWORK_PROVIDER
            : lm.hasProvider(LocationManager.FUSED_PROVIDER) ? LocationManager.FUSED_PROVIDER : LocationManager.GPS_PROVIDER;
        try {
            lm.getCurrentLocation(prov, null, c.getMainExecutor(), l -> { nova[0] = l; fim.countDown(); });
            fim.await(12, java.util.concurrent.TimeUnit.SECONDS);
        } catch (Exception ignored) {
        }
        return nova[0] != null ? nova[0] : melhor;
    }

    static String cidade(Context c, Location l) {
        try {
            if (!android.location.Geocoder.isPresent()) return "";
            java.util.List<android.location.Address> a = new android.location.Geocoder(c, I18n.local).getFromLocation(l.getLatitude(), l.getLongitude(), 1);
            if (a == null || a.isEmpty()) return "";
            android.location.Address x = a.get(0);
            String cid = x.getLocality() != null ? x.getLocality() : x.getSubAdminArea() != null ? x.getSubAdminArea() : "";
            String uf = x.getAdminArea() != null ? sigla(x.getAdminArea()) : "";
            return cid.isEmpty() ? uf : uf.isEmpty() ? cid : cid + ", " + uf;
        } catch (Exception e) {
            return "";
        }
    }

    // "Rio de Janeiro" (estado) → "RJ"; outros ficam como vieram
    static String sigla(String estado) {
        String[][] m = {{"Rio de Janeiro", "RJ"}, {"São Paulo", "SP"}, {"Minas Gerais", "MG"}, {"Espírito Santo", "ES"}, {"Bahia", "BA"},
            {"Paraná", "PR"}, {"Santa Catarina", "SC"}, {"Rio Grande do Sul", "RS"}, {"Pernambuco", "PE"}, {"Ceará", "CE"}, {"Distrito Federal", "DF"},
            {"State of Rio de Janeiro", "RJ"}, {"State of São Paulo", "SP"}};
        for (String[] x : m) if (x[0].equalsIgnoreCase(estado)) return x[1];
        return estado;
    }

    // Ícone pelo código WMO
    static String icone(int cod, boolean dia) {
        if (cod == 0) return dia ? "☀️" : "🌙";
        if (cod <= 2) return dia ? "🌤" : "☁️";
        if (cod == 3) return "☁️";
        if (cod == 45 || cod == 48) return "🌫";
        if (cod >= 51 && cod <= 67) return "🌧";
        if (cod >= 71 && cod <= 77) return "❄️";
        if (cod >= 80 && cod <= 82) return dia ? "🌦" : "🌧";
        if (cod >= 85 && cod <= 86) return "🌨";
        if (cod >= 95) return "⛈";
        return "🌡";
    }
}

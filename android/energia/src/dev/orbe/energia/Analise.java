package dev.orbe.energia;

import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;

import java.util.ArrayList;
import java.util.Calendar;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

// Lê o histórico de bateria do Android (dumpsys batterystats) e transforma em
// explicações: quando esquentou e por quê, quando gastou rápido e por quê,
// quanto gasta com a tela desligada e quem acorda o celular, e quais apps
// gastam mais (separando o uso na tela do gasto escondido).
class Analise {
    // Um instante do histórico com o estado completo naquele momento.
    static class Ponto {
        long t;
        int nivel, temp;            // %, décimos de °C
        boolean tela, tomada, antenaForte, camera, video, wifi;
        String app = "", rede = "", brilho = "", sinal = "";
    }

    static class Achado {
        String titulo, texto, gravidade;   // "quente", "gasto", "ok", "dica"
        String pacote;                      // app a restringir (ou null)
        Achado(String g, String t, String x) { gravidade = g; titulo = t; texto = x; }
    }

    static class App {
        String pacote, nome;
        int uid;
        double total, frente, fundo, servico, cache;
        long tFrente, tFundo, tServico;
        int acordou;
    }

    final Context ctx;
    final PackageManager pm;
    final List<Ponto> pontos = new ArrayList<>();
    final List<App> apps = new ArrayList<>();
    final Map<String, Integer> acordadas = new HashMap<>();   // pacote/uid -> vezes com tela desligada
    final Map<String, String> pacoteDoUid = new HashMap<>();
    int capacidade = 0;

    Analise(Context c) {
        ctx = c;
        pm = c.getPackageManager();
    }

    static final Pattern LINHA = Pattern.compile("^\\s+(\\d\\d)-(\\d\\d) (\\d\\d):(\\d\\d):(\\d\\d)\\.\\d+ (\\d{3}) (.*)$");
    static final Pattern UID_APP = Pattern.compile("^\\s+UID (u\\d+a\\d+|\\d+): ([0-9.]+)(.*)$");
    static final Pattern PARTE = Pattern.compile("(fg|bg|fgs|cached): ([0-9.]+) \\(([^)]*)\\)");

    void carregar() {
        long t0 = System.currentTimeMillis();
        String bs = Sistema.dumpsys("batterystats");
        android.util.Log.i("Energia", "dump " + bs.length() + " chars em " + (System.currentTimeMillis() - t0) + " ms");
        Ponto at = new Ponto();
        Calendar cal = Calendar.getInstance();
        int anoAgora = cal.get(Calendar.YEAR), mesAgora = cal.get(Calendar.MONTH) + 1;
        for (String l : bs.split("\n")) {
            Matcher m = LINHA.matcher(l);
            if (m.matches()) {
                int mes = Integer.parseInt(m.group(1));
                cal.set(mes > mesAgora ? anoAgora - 1 : anoAgora, mes - 1, Integer.parseInt(m.group(2)),
                    Integer.parseInt(m.group(3)), Integer.parseInt(m.group(4)), Integer.parseInt(m.group(5)));
                Ponto p = copiar(at);
                p.t = cal.getTimeInMillis();
                p.nivel = Integer.parseInt(m.group(6));
                eventos(p, m.group(7));
                pontos.add(p);
                at = p;
                continue;
            }
            Matcher u = UID_APP.matcher(l);
            if (u.matches()) app(u.group(1), Double.parseDouble(u.group(2)), u.group(3));
            if (l.contains("Capacity: ") && capacidade == 0) {
                Matcher c = Pattern.compile("Capacity: (\\d+)").matcher(l);
                if (c.find()) capacidade = Integer.parseInt(c.group(1));
            }
        }
        for (App a : apps) {
            Integer n = acordadas.get(a.pacote);
            a.acordou = n == null ? 0 : n;
        }
        Collections.sort(apps, (a, b) -> Double.compare(b.total, a.total));
    }

    static Ponto copiar(Ponto o) {
        Ponto p = new Ponto();
        p.temp = o.temp; p.tela = o.tela; p.tomada = o.tomada; p.antenaForte = o.antenaForte;
        p.camera = o.camera; p.video = o.video; p.wifi = o.wifi; p.app = o.app; p.rede = o.rede;
        p.brilho = o.brilho; p.sinal = o.sinal;
        return p;
    }

    void eventos(Ponto p, String ev) {
        for (String e : ev.split(" (?=[+-]?[a-z_]+[=:]?)")) {
            if (e.startsWith("temp=")) p.temp = num(e.substring(5));
            else if (e.equals("+screen")) p.tela = true;
            else if (e.equals("-screen")) p.tela = false;
            else if (e.startsWith("plug=")) p.tomada = !e.equals("plug=none");
            else if (e.equals("+cellular_high_tx_power")) p.antenaForte = true;
            else if (e.equals("-cellular_high_tx_power")) p.antenaForte = false;
            else if (e.equals("+camera")) p.camera = true;
            else if (e.equals("-camera")) p.camera = false;
            else if (e.startsWith("+video")) p.video = true;
            else if (e.startsWith("-video")) p.video = false;
            else if (e.startsWith("+wifi_radio")) p.wifi = true;
            else if (e.startsWith("-wifi_radio")) p.wifi = false;
            else if (e.startsWith("data_conn=")) p.rede = e.substring(10);
            else if (e.startsWith("brightness=")) p.brilho = e.substring(11);
            else if (e.startsWith("phone_signal_strength=")) p.sinal = e.substring(22);
            else if (e.startsWith("+top=")) p.app = pacoteDe(e);
            else if (e.startsWith("-top=")) p.app = "";
            else if ((e.startsWith("+wake_lock=") || e.startsWith("+job=") || e.startsWith("+alarm="))
                && !p.tela && !p.tomada) {
                String k = dono(e);
                if (k != null) acordadas.merge(k, 1, Integer::sum);
            }
        }
    }

    static int num(String s) {
        try { return Integer.parseInt(s.replaceAll("[^0-9-].*", "")); } catch (Exception e) { return 0; }
    }

    static String pacoteDe(String e) {
        int a = e.indexOf('"'), b = e.lastIndexOf('"');
        return a >= 0 && b > a ? e.substring(a + 1, b) : "";
    }

    // "+job=u0a414:"com.whatsapp/.X"" -> pacote dono (pelo uid)
    String dono(String e) {
        int eq = e.indexOf('='), dp = e.indexOf(':');
        if (eq < 0 || dp < eq) return null;
        String uid = e.substring(eq + 1, dp);
        if (!uid.contains("a")) return null;          // uids do sistema (1000, 1001…)
        return pacoteDoUid(uid);
    }

    String pacoteDoUid(String uid) {
        String p = pacoteDoUid.get(uid);
        if (p != null) return p;
        try {
            int ap = Integer.parseInt(uid.substring(uid.indexOf('a') + 1));
            String[] ps = pm.getPackagesForUid(10000 + ap);
            p = ps != null && ps.length > 0 ? ps[0] : uid;
        } catch (Exception e) {
            p = uid;
        }
        pacoteDoUid.put(uid, p);
        return p;
    }

    String nome(String pacote) {
        try {
            ApplicationInfo ai = pm.getApplicationInfo(pacote, 0);
            return pm.getApplicationLabel(ai).toString();
        } catch (Exception e) {
            return pacote;
        }
    }

    void app(String uid, double total, String resto) {
        if (!uid.contains("a")) return;
        App a = new App();
        a.pacote = pacoteDoUid(uid);
        a.nome = nome(a.pacote);
        a.total = total;
        Matcher m = PARTE.matcher(resto);
        while (m.find()) {
            double v = Double.parseDouble(m.group(2));
            long d = duracao(m.group(3));
            switch (m.group(1)) {
                case "fg": a.frente = v; a.tFrente = d; break;
                case "bg": a.fundo = v; a.tFundo = d; break;
                case "fgs": a.servico = v; a.tServico = d; break;
                case "cached": a.cache = v; break;
            }
        }
        apps.add(a);
    }

    static long duracao(String s) {
        long ms = 0;
        Matcher m = Pattern.compile("(\\d+)(h|ms|m|s)").matcher(s);
        while (m.find()) {
            long v = Long.parseLong(m.group(1));
            switch (m.group(2)) {
                case "h": ms += v * 3600_000; break;
                case "m": ms += v * 60_000; break;
                case "s": ms += v * 1000; break;
                default: ms += v;
            }
        }
        return ms;
    }

    // ---- explicações ----

    List<Achado> achados() {
        List<Achado> r = new ArrayList<>();
        if (pontos.size() < 10) {
            r.add(new Achado("dica", "Pouco histórico ainda", "O Android zera o histórico ao carregar até o fim. Volte depois de usar o celular um pouco."));
            return r;
        }
        quentes(r);
        gastosRapidos(r);
        telaDesligada(r);
        escondidos(r);
        if (r.isEmpty()) r.add(new Achado("ok", "Tudo tranquilo", "Nenhum aquecimento forte nem gasto fora do normal desde a última carga completa."));
        return r;
    }

    // Episódios com a bateria a 42 °C ou mais.
    void quentes(List<Achado> r) {
        int n = 0;
        for (int i = 0; i < pontos.size() && n < 3; i++) {
            if (pontos.get(i).temp < 420) continue;
            int fim = i, max = i;
            while (fim + 1 < pontos.size() && pontos.get(fim + 1).temp >= 400) {
                fim++;
                if (pontos.get(fim).temp > pontos.get(max).temp) max = fim;
            }
            int ini = i;
            while (ini > 0 && pontos.get(ini - 1).temp >= 370 && pontos.get(i).t - pontos.get(ini - 1).t < 45 * 60_000) ini--;
            Ponto pm = pontos.get(max);
            String causas = causas(ini, fim, true);
            r.add(new Achado("quente",
                String.format(Locale.ROOT, "Esquentou até %s °C · %s–%s", graus(pm.temp), hora(pontos.get(ini).t), hora(pontos.get(fim).t)),
                causas));
            n++;
            i = fim;
        }
    }

    // Janelas de 30 min que perderam 8% ou mais longe da tomada.
    void gastosRapidos(List<Achado> r) {
        int n = 0;
        for (int i = 0, j = 0; i < pontos.size() && n < 3; i++) {
            if (pontos.get(i).tomada) continue;
            while (j < pontos.size() && pontos.get(j).t - pontos.get(i).t <= 30 * 60_000) j++;
            int k = j - 1;
            if (k <= i || pontos.get(k).tomada) continue;
            int perda = pontos.get(i).nivel - pontos.get(k).nivel;
            if (perda < 8) continue;
            // estica até parar de gastar rápido
            int fim = k;
            while (fim + 1 < pontos.size() && !pontos.get(fim + 1).tomada
                && pontos.get(fim + 1).t - pontos.get(fim).t < 10 * 60_000) fim++;
            perda = pontos.get(i).nivel - pontos.get(fim).nivel;
            double horas = Math.max(0.25, (pontos.get(fim).t - pontos.get(i).t) / 3600_000.0);
            if (perda / horas < 12) { i = k; continue; }
            r.add(new Achado("gasto",
                String.format(Locale.ROOT, "Gastou %d%% em %s · %s–%s", perda, tempo(pontos.get(fim).t - pontos.get(i).t),
                    hora(pontos.get(i).t), hora(pontos.get(fim).t)),
                causas(i, fim, false)));
            n++;
            i = fim;
            j = fim;
        }
    }

    // Monta o "por quê" de um trecho: apps na tela, antena no máximo, 5G vs
    // Wi-Fi, brilho, câmera/vídeo, tomada.
    String causas(int ini, int fim, boolean calor) {
        Map<String, Long> tApp = new HashMap<>();
        long total = 0, antena = 0, g5 = 0, movel = 0, wifi = 0, brilhoAlto = 0, camera = 0, video = 0, tomada = 0, sinalRuim = 0;
        for (int i = ini; i < fim; i++) {
            Ponto p = pontos.get(i);
            long d = pontos.get(i + 1).t - p.t;
            if (d <= 0 || d > 30 * 60_000) continue;
            total += d;
            if (p.tela && !p.app.isEmpty()) tApp.merge(p.app, d, Long::sum);
            if (p.antenaForte) antena += d;
            if (p.wifi) wifi += d;
            else if (!p.rede.isEmpty() && !p.rede.equals("oos") && !p.rede.equals("none")) movel += d;
            if (p.rede.equals("nr") && !p.wifi) g5 += d;
            if (p.brilho.equals("bright") || p.brilho.equals("light")) brilhoAlto += d;
            if (p.camera) camera += d;
            if (p.video) video += d;
            if (p.tomada) tomada += d;
            if (p.sinal.equals("poor") || p.sinal.equals("none")) sinalRuim += d;
        }
        if (total == 0) return "Sem detalhes suficientes nesse trecho.";
        StringBuilder b = new StringBuilder();
        String topo = null;
        long tTopo = 0;
        for (Map.Entry<String, Long> e : tApp.entrySet()) if (e.getValue() > tTopo) { tTopo = e.getValue(); topo = e.getKey(); }
        if (topo != null && tTopo > total / 4) {
            b.append("Em uso: ").append(nome(topo)).append(" (").append(tempo(tTopo)).append(")");
            if (camera > total / 4) b.append(" com a câmera ligada");
            b.append(".\n");
        }
        List<String> por = new ArrayList<>();
        if (antena > total / 5) por.add(String.format(Locale.ROOT, "antena do celular no máximo %d%% do tempo (sinal fraco)", pct(antena, total)));
        if (g5 > total / 3) por.add("no 5G em vez do Wi-Fi");
        else if (movel > total / 2) por.add("nos dados móveis em vez do Wi-Fi");
        if (sinalRuim > total / 4) por.add("sinal ruim ou sem sinal boa parte do tempo");
        if (brilhoAlto > total / 3) por.add("brilho alto");
        if (camera > total / 4 && (topo == null || tTopo <= total / 4)) por.add("câmera ligada");
        if (video > total / 3) por.add("vídeo tocando");
        if (calor && tomada > total / 3) por.add("carregando ao mesmo tempo");
        if (!por.isEmpty()) b.append("Por quê: ").append(String.join(", ", por)).append(".");
        if (calor && g5 > total / 3) b.append("\nDica: no Wi-Fi, ou no 4G, o modem esquenta bem menos.");
        else if (!calor && antena > total / 5) b.append("\nDica: com sinal fraco, o Wi-Fi gasta bem menos que os dados.");
        return b.length() == 0 ? "Uso pesado contínuo, sem uma causa única." : b.toString().trim();
    }

    // Tela desligada: % por hora e quem acordou o celular.
    void telaDesligada(List<Achado> r) {
        long tempoOff = 0;
        int perda = 0;
        for (int i = 0; i + 1 < pontos.size(); i++) {
            Ponto p = pontos.get(i), q = pontos.get(i + 1);
            if (p.tela || p.tomada || q.tomada) continue;
            long d = q.t - p.t;
            if (d <= 0 || d > 6 * 3600_000) continue;
            tempoOff += d;
            perda += Math.max(0, p.nivel - q.nivel);
        }
        if (tempoOff < 30 * 60_000) return;
        double porHora = perda / (tempoOff / 3600_000.0);
        List<Map.Entry<String, Integer>> l = new ArrayList<>(acordadas.entrySet());
        Collections.sort(l, (a, b) -> b.getValue() - a.getValue());
        StringBuilder b = new StringBuilder(String.format(Locale.ROOT, "%s com a tela desligada, %d%% gastos (%.1f%%/h). ",
            tempo(tempoOff), perda, porHora));
        b.append(porHora <= 1 ? "Ótimo: o celular está dormindo direito." : porHora <= 2.5 ? "Normal." : "Alto: algo não deixa o celular dormir.");
        if (!l.isEmpty()) {
            b.append("\nQuem mais acordou o celular: ");
            List<String> nomes = new ArrayList<>();
            for (int i = 0; i < Math.min(3, l.size()); i++) nomes.add(nome(l.get(i).getKey()) + " (" + l.get(i).getValue() + "x)");
            b.append(String.join(", ", nomes)).append(".");
        }
        Achado a = new Achado(porHora > 2.5 ? "gasto" : "ok", "Tela desligada", b.toString());
        if (porHora > 2.5 && !l.isEmpty() && !protegido(l.get(0).getKey())) a.pacote = l.get(0).getKey();
        r.add(a);
    }

    // Apps do sistema e essenciais não entram em "restringir": travar o
    // Google Play Services ou o teclado quebra notificações e o celular.
    boolean protegido(String pacote) {
        if (pacote == null || !pacote.contains(".")) return true;
        if (pacote.startsWith("com.google.android.gms") || pacote.startsWith("com.google.android.gsf")
            || pacote.startsWith("com.android.") || pacote.startsWith("android") || pacote.startsWith("dev.orbe.")
            || pacote.equals("com.rifsxd.ksunext") || pacote.startsWith("com.google.android.inputmethod")
            || pacote.startsWith("com.qualcomm") || pacote.startsWith("vendor.")) return true;
        try {
            return (pm.getApplicationInfo(pacote, 0).flags & ApplicationInfo.FLAG_SYSTEM) != 0;
        } catch (Exception e) {
            return true;
        }
    }

    // Apps que gastam mais escondidos do que na tela.
    void escondidos(List<Achado> r) {
        int n = 0;
        for (App a : apps) {
            double esc = a.fundo + a.servico;
            if (esc < 5 || esc < a.frente || n >= 3 || protegido(a.pacote)) continue;
            Achado x = new Achado("dica", a.nome + " gasta escondido",
                String.format(Locale.ROOT, "%.0f mAh em segundo plano (%s) contra %.0f mAh com você usando. Restringir faz ele só rodar quando aberto.",
                    esc, tempo(a.tFundo + a.tServico), a.frente));
            x.pacote = a.pacote;
            r.add(x);
            n++;
        }
    }

    static int pct(long a, long b) { return (int) Math.round(100.0 * a / b); }

    static String graus(int dec) { return String.format(Locale.ROOT, "%d,%d", dec / 10, Math.abs(dec % 10)); }

    static String hora(long t) {
        Calendar c = Calendar.getInstance();
        c.setTimeInMillis(t);
        return String.format(Locale.ROOT, "%02d:%02d", c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE));
    }

    static String tempo(long ms) {
        long min = ms / 60_000;
        if (min < 60) return min + " min";
        return (min / 60) + "h" + String.format(Locale.ROOT, "%02d", min % 60);
    }
}

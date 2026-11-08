package dev.orbe.health;

import android.content.Context;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

// A perspectiva do dia: de manhã, a IA lê o corpo (sistema nervoso, sono, estresse e carga) e diz
// o que fazer hoje. Uma por dia, guardada em files/perspectivas.json (os últimos 14 dias).
class Perspectiva {
    static final int MANTER_DIAS = 14;
    static final String ARQUIVO = "perspectivas.json";

    static JSONObject todas(Context c) {
        try {
            File f = new File(c.getFilesDir(), ARQUIVO);
            if (f.exists()) return new JSONObject(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONObject();
    }

    // A de hoje, no idioma atual do celular (null se ainda não houver)
    static JSONObject deHoje(Context c) {
        JSONObject o = todas(c).optJSONObject(LocalDate.now(Dia.FUSO).toString());
        return o != null && o.optBoolean("ingles") == I18n.ingles ? o : null;
    }

    // Só faz sentido depois que o sono de hoje chegou
    static boolean pronta(Dia d) {
        return d != null && d.temSono && Dia.dia(d.levantou).equals(LocalDate.now(Dia.FUSO));
    }

    static synchronized void guardar(Context c, JSONObject p) throws Exception {
        JSONObject t = todas(c);
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        t.put(hoje.toString(), p);
        List<String> velhas = new ArrayList<>();
        for (Iterator<String> it = t.keys(); it.hasNext(); ) {
            String k = it.next();
            if (LocalDate.parse(k).isBefore(hoje.minusDays(MANTER_DIAS))) velhas.add(k);
        }
        for (String k : velhas) t.remove(k);
        Files.write(new File(c.getFilesDir(), ARQUIVO).toPath(), t.toString().getBytes(StandardCharsets.UTF_8));
    }

    // Chama a IA e guarda. Roda fora da linha principal; pode lançar erro de rede.
    static JSONObject gerar(Context c, IA ia, Dia d, TreeMap<LocalDate, JSONObject> hist) throws Exception {
        JSONObject r = d.resumo();
        Diario.complementar(c, r);
        r.put("ultimos_14_dias", compacto(hist));
        JSONArray sug = new JSONArray();
        for (MeuDia.Sugestao s : MeuDia.sugestoes(c, d))
            sug.put(new JSONObject().put("atividade", s.nome).put("minutos", s.minutos).put("esforco_ao_terminar_0_a_21", Dia.e21(s.esforcoFinal)).put("chega_a_meta", s.chega));
        r.put("atividades_sugeridas", sug);
        JSONArray ef = new JSONArray();
        for (Diario.Efeito e : Diario.efeitos(c, hist))
            if (e.pronto) ef.put(new JSONObject().put("habito", e.nome).put("diferenca_recuperacao_dia_seguinte", Math.round(e.rec)));
        if (ef.length() > 0) r.put("efeitos_do_diario", ef);
        JSONObject p = ia.perspectiva(r);
        p.put("ingles", I18n.ingles);
        guardar(c, p);
        return p;
    }

    static JSONArray compacto(TreeMap<LocalDate, JSONObject> hist) {
        JSONArray a = new JSONArray();
        if (hist == null) return a;
        LocalDate hoje = LocalDate.now(Dia.FUSO), ini = hoje.minusDays(14);
        for (Map.Entry<LocalDate, JSONObject> e : hist.subMap(ini, true, hoje, false).entrySet()) {
            JSONObject o = e.getValue(), n = new JSONObject();
            try {
                n.put("dia", e.getKey().toString());
                if (o.optInt("rec", -1) >= 0) n.put("rec", o.optInt("rec"));
                if (o.optInt("sono", -1) >= 0) n.put("sono", o.optInt("sono"));
                if (o.optInt("esf", -1) >= 0) n.put("esforco_0_a_21", Dia.e21(o.optInt("esf")));
                if (o.has("hrv")) n.put("hrv", Math.round(o.optDouble("hrv")));
                if (o.has("rep")) n.put("fc_repouso", Math.round(o.optDouble("rep")));
                if (o.has("dorm")) n.put("dormiu_min", o.optLong("dorm"));
                if (o.has("deitou")) n.put("deitou", o.optString("deitou"));
                if (o.optInt("est", -1) >= 0) n.put("estresse_0_a_3", Math.round(o.optInt("est") * 3 / 10.0) / 10.0);
                n.put("passos", o.optLong("passos"));
                a.put(n);
            } catch (Exception ignored) {
            }
        }
        return a;
    }

    // Texto da notificação: o foco e a primeira coisa a fazer
    static String paraAviso(JSONObject p) {
        String s = p.optString("foco");
        JSONArray r = p.optJSONArray("recomendacoes");
        if (r != null && r.length() > 0) s += "\n\n" + I18n.t("Para hoje: ") + r.optJSONObject(0).optString("titulo") + ".";
        return s;
    }
}

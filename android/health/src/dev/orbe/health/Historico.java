package dev.orbe.health;

import android.content.Context;

import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.LocalDate;
import java.util.Iterator;
import java.util.TreeMap;

// As notas de cada dia guardadas no app (files/historico.json). Assim os
// gráficos continuam mesmo quando o Health Connect apaga os dados antigos.
// Recalcula os dias que ainda têm dados no Health Connect e mantém o resto.
class Historico {
    static TreeMap<LocalDate, JSONObject> atualizar(Context c, Dia.Fonte f, Dia hoje) {
        TreeMap<LocalDate, JSONObject> m = ler(c);
        LocalDate d0 = f.primeiroDia(), h = LocalDate.now(Dia.FUSO);
        if (d0.isBefore(h.minusDays(Dia.DIAS_BASE))) d0 = h.minusDays(Dia.DIAS_BASE);
        for (LocalDate d = d0; d.isBefore(h); d = d.plusDays(1)) {
            Dia dd = new Dia(c, f, d).calcular();
            Cardio.guardar(c, dd.treinos);
            JSONObject o = dd.paraHistorico();
            if (o.optInt("rec", -1) >= 0 || o.optInt("sono", -1) >= 0 || o.optLong("passos") > 0) m.put(d, o);
        }
        m.put(h, hoje.paraHistorico());
        Cardio.guardar(c, hoje.treinos);
        salvar(c, m);
        return m;
    }

    static TreeMap<LocalDate, JSONObject> ler(Context c) {
        TreeMap<LocalDate, JSONObject> m = new TreeMap<>();
        try {
            File f = new File(c.getFilesDir(), "historico.json");
            if (!f.exists()) return m;
            JSONObject o = new JSONObject(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
            for (Iterator<String> it = o.keys(); it.hasNext(); ) {
                String k = it.next();
                m.put(LocalDate.parse(k), o.getJSONObject(k));
            }
        } catch (Exception ignored) {
        }
        return m;
    }

    static void salvar(Context c, TreeMap<LocalDate, JSONObject> m) {
        try {
            JSONObject o = new JSONObject();
            for (java.util.Map.Entry<LocalDate, JSONObject> e : m.entrySet()) o.put(e.getKey().toString(), e.getValue());
            Files.write(new File(c.getFilesDir(), "historico.json").toPath(), o.toString().getBytes(StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
    }
}

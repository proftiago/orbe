package dev.orbe.health;

import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.time.Instant;
import java.time.format.DateTimeFormatter;
import java.util.Locale;

// Relatório de um treino de força: abre sozinho ao concluir e pelo cartão "Treinos feitos".
// Duração, séries, repetições, volume (kg × reps), a melhor série de cada exercício, o 1RM
// estimado e os recordes batidos (contra os treinos anteriores).
class RelatorioTreino {
    static void abrir(Health h, JSONObject sessao) {
        int d = h.d;
        Tela t = new Tela(h, I18n.t("Relatório do treino"));
        LinearLayout c = t.c;
        long ini = sessao.optLong("id"), fim = sessao.optLong("fim");
        JSONArray ex = sessao.optJSONArray("exercicios");
        if (ex == null) ex = new JSONArray();
        int series = 0, reps = 0;
        double volume = 0;
        for (int i = 0; i < ex.length(); i++) {
            JSONArray ss = ex.optJSONObject(i).optJSONArray("series");
            if (ss == null) continue;
            for (int j = 0; j < ss.length(); j++) {
                JSONObject s = ss.optJSONObject(j);
                series++;
                reps += s.optInt("reps");
                volume += s.optDouble("kg") * s.optInt("reps");
            }
        }
        TextView nome = h.texto(sessao.optString("nome"), 22, Tema.texto);
        nome.setTypeface(Tema.fSemi);
        nome.setGravity(Gravity.CENTER);
        c.addView(nome, h.margem(6));
        String quando = Instant.ofEpochMilli(ini).atZone(Dia.FUSO).format(DateTimeFormatter.ofPattern(I18n.ingles ? "EEE, MMM d · HH:mm" : "EEE, d 'de' MMM · HH:mm", I18n.local));
        TextView q = h.texto(quando, 13, Tema.texto3);
        q.setGravity(Gravity.CENTER);
        c.addView(q);

        // números grandes
        LinearLayout nums = new LinearLayout(h);
        long min = Math.max(1, (fim - ini) / 60000);
        nums.addView(numero(h, Health.horas(min), I18n.t("duração")), new LinearLayout.LayoutParams(0, -2, 1));
        nums.addView(numero(h, String.valueOf(series), I18n.t("séries")), new LinearLayout.LayoutParams(0, -2, 1));
        nums.addView(numero(h, String.valueOf(reps), I18n.t("repetições")), new LinearLayout.LayoutParams(0, -2, 1));
        nums.addView(numero(h, Math.round(volume) + " kg", I18n.t("volume")), new LinearLayout.LayoutParams(0, -2, 1));
        LinearLayout kn = h.cartao();
        kn.addView(nums);
        c.addView(kn, h.margem(16));

        // por exercício
        LinearLayout k = h.cartao();
        k.addView(h.tituloCartao(I18n.t("Exercícios")));
        int recordes = 0;
        for (int i = 0; i < ex.length(); i++) {
            JSONObject e = ex.optJSONObject(i);
            JSONArray ss = e.optJSONArray("series");
            if (ss == null || ss.length() == 0) continue;
            String n = e.optString("nome");
            double melhorKg = 0, melhorRm = 0, vol = 0;
            int melhorReps = 0;
            StringBuilder sb = new StringBuilder();
            for (int j = 0; j < ss.length(); j++) {
                JSONObject s = ss.optJSONObject(j);
                double kg = s.optDouble("kg");
                int r = s.optInt("reps");
                vol += kg * r;
                sb.append(j > 0 ? "  " : "").append(Health.num(kg)).append("×").append(r);
                double rm = Musculacao.e1rm(kg, r);
                if (rm > melhorRm) { melhorRm = rm; melhorKg = kg; melhorReps = r; }
            }
            double antes = melhorAntes(h, n, ini);
            boolean recorde = melhorRm > 0 && antes > 0 && melhorRm > antes + 0.01 && !Exercicios.semCarga(n);
            if (recorde) recordes++;
            LinearLayout l = new LinearLayout(h);
            l.setOrientation(LinearLayout.VERTICAL);
            l.setPadding(0, 12 * d, 0, 0);
            LinearLayout cab = new LinearLayout(h);
            cab.setGravity(Gravity.CENTER_VERTICAL);
            TextView tn = h.texto(n, 15, Tema.texto);
            tn.setTypeface(Tema.fMedio);
            cab.addView(tn, new LinearLayout.LayoutParams(0, -2, 1));
            if (recorde) {
                TextView rc = h.texto(I18n.t("Recorde"), 11, Tema.textoBotao);
                rc.setTypeface(Tema.fSemi);
                rc.setPadding(8 * d, 3 * d, 8 * d, 3 * d);
                rc.setBackground(h.fundoCor(Tema.ENERGIA, 10));
                cab.addView(rc);
            }
            l.addView(cab);
            l.addView(h.texto(sb.toString(), 13, Tema.texto2));
            String info = Math.round(vol) + I18n.t(" kg de volume");
            if (melhorRm > 0 && !Exercicios.semCarga(n))
                info += I18n.t(" · melhor série ") + Health.num(melhorKg) + "×" + melhorReps + I18n.t(" · 1RM estimado ") + Math.round(melhorRm) + " kg"
                    + (antes > 0 ? " (" + (melhorRm >= antes ? "+" : "") + Math.round(melhorRm - antes) + ")" : "");
            l.addView(h.texto(info, 12, Tema.texto3));
            k.addView(l);
        }
        c.addView(k, h.margem(12));
        if (recordes > 0) {
            c.addView(Tela.explicacao(h, recordes == 1 ? I18n.t("Você bateu 1 recorde de força neste treino.") : I18n.t("Você bateu ") + recordes + I18n.t(" recordes de força neste treino."), null, null), h.margem(12));
        }
    }

    static View numero(Health h, String v, String rotulo) {
        LinearLayout l = new LinearLayout(h);
        l.setOrientation(LinearLayout.VERTICAL);
        l.setGravity(Gravity.CENTER);
        TextView a = h.texto(v, 20, Tema.texto);
        a.setTypeface(Tema.fNumero);
        a.setGravity(Gravity.CENTER);
        a.setMaxLines(1);
        a.setAutoSizeTextTypeUniformWithConfiguration(12, 20, 1, android.util.TypedValue.COMPLEX_UNIT_SP);
        l.addView(a, new LinearLayout.LayoutParams(-1, -2));
        TextView b = h.texto(rotulo, 11, Tema.texto3);
        b.setGravity(Gravity.CENTER);
        l.addView(b);
        return l;
    }

    // Melhor 1RM estimado do exercício nos treinos ANTES deste
    static double melhorAntes(Health h, String exercicio, long antesDe) {
        JSONArray s = Musculacao.sessoes(h);
        double m = 0;
        for (int i = 0; i < s.length(); i++) {
            JSONObject o = s.optJSONObject(i);
            if (o.optLong("id") >= antesDe) continue;
            JSONArray ex = o.optJSONArray("exercicios");
            if (ex == null) continue;
            for (int j = 0; j < ex.length(); j++) {
                JSONObject e = ex.optJSONObject(j);
                if (!e.optString("nome").equals(exercicio)) continue;
                JSONArray ss = e.optJSONArray("series");
                if (ss != null) for (int k = 0; k < ss.length(); k++) m = Math.max(m, Musculacao.e1rm(ss.optJSONObject(k).optDouble("kg"), ss.optJSONObject(k).optInt("reps")));
            }
        }
        return m;
    }

    // Cartão "Treinos feitos" (tela de Força): os 8 mais recentes, toque abre o relatório
    static View cartao(Health h) {
        int d = h.d;
        LinearLayout k = h.cartao();
        k.addView(h.tituloCartao(I18n.t("Treinos feitos")));
        JSONArray s = Musculacao.sessoes(h);
        if (s.length() == 0) {
            k.addView(h.texto(I18n.t("Quando você concluir um treino, o relatório aparece aqui."), 13, Tema.texto3));
            return k;
        }
        for (int i = s.length() - 1, n = 0; i >= 0 && n < 8; i--, n++) {
            JSONObject o = s.optJSONObject(i);
            LinearLayout l = new LinearLayout(h);
            l.setGravity(Gravity.CENTER_VERTICAL);
            l.setPadding(0, 11 * d, 0, 0);
            LinearLayout tx = new LinearLayout(h);
            tx.setOrientation(LinearLayout.VERTICAL);
            TextView tn = h.texto(o.optString("nome"), 15, Tema.texto);
            tn.setTypeface(Tema.fMedio);
            tx.addView(tn);
            int series = 0;
            JSONArray ex = o.optJSONArray("exercicios");
            if (ex != null) for (int j = 0; j < ex.length(); j++) { JSONArray ss = ex.optJSONObject(j).optJSONArray("series"); if (ss != null) series += ss.length(); }
            String q = Instant.ofEpochMilli(o.optLong("id")).atZone(Dia.FUSO).format(DateTimeFormatter.ofPattern(I18n.ingles ? "MMM d" : "d 'de' MMM", I18n.local));
            tx.addView(h.texto(q + " · " + Health.horas(Math.max(1, (o.optLong("fim") - o.optLong("id")) / 60000)) + " · " + series + I18n.t(" séries"), 12, Tema.texto3));
            l.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
            l.addView(h.texto("›", 20, Tema.texto3));
            l.setOnClickListener(v -> abrir(h, o));
            k.addView(l);
        }
        return k;
    }
}

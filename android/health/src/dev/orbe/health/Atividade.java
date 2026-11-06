package dev.orbe.health;

import android.view.Gravity;
import android.view.View;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.time.Instant;
import java.time.LocalDate;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

// Detalhe de um treino, no estilo do Bevel: números principais, curva dos
// batimentos com as zonas, recuperação da FC depois do fim, divisão da carga
// por grupo muscular (musculação registrada) e as medalhas que o treino ganhou.
// O Fitbit Air não grava percurso, cadência nem potência: esses ficam de fora.
class Atividade {
    final Health h;
    final int d;
    ScrollView rol;
    Runnable anterior;

    Atividade(Health h) { this.h = h; d = h.d; }

    void abrir(long id) {
        JSONObject t = Cardio.ler(h).optJSONObject(String.valueOf(id));
        JSONObject sessao = sessaoForca(id, t == null ? 0 : t.optLong("min"));
        if (t == null && sessao == null) return;
        anterior = h.telaAberta;
        rol = new ScrollView(h);
        rol.setVerticalScrollBarEnabled(false);
        rol.setClipToPadding(false);
        rol.setBackground(Fundo.drawable(h));
        rol.setPadding(18 * d, h.topoInset + 8 * d, 18 * d, h.baixoInset + 28 * d);
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        rol.addView(c);
        String nome = t != null ? t.optString("nome", "Treino") : sessao.optString("nome", "Musculação");
        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        android.widget.ImageView voltar = h.botaoIcone(R.drawable.ic_voltar);
        voltar.setContentDescription(I18n.t("Voltar"));
        voltar.setOnClickListener(v -> fechar());
        topo.addView(voltar, new LinearLayout.LayoutParams(44 * d, 44 * d));
        TextView tt = h.tituloCartao(nome);
        tt.setTypeface(Tema.fSemi);
        tt.setPadding(14 * d, 0, 0, 0);
        tt.setSingleLine(true);
        tt.setEllipsize(android.text.TextUtils.TruncateAt.END);
        topo.addView(tt, new LinearLayout.LayoutParams(0, -2, 1));
        c.addView(topo);

        Instant ini = Instant.ofEpochMilli(id);
        LocalDate dia = Dia.dia(ini);
        String[] dn = {I18n.t("segunda"), I18n.t("terça"), I18n.t("quarta"), I18n.t("quinta"), I18n.t("sexta"), I18n.t("sábado"), I18n.t("domingo")};
        boolean forca = (t != null && t.optBoolean("forca")) || (t == null && sessao != null);
        int cor = forca ? Tema.AZUL : Tema.ESFORCO;

        // ---- resumo ----
        LinearLayout k = h.cartao();
        k.addView(h.texto(Fitness.cap(dn[dia.getDayOfWeek().getValue() - 1]) + ", " + dia.getDayOfMonth() + "/" + dia.getMonthValue() + " · " + Dia.hora(ini)
            + (forca ? I18n.t(" · força") : I18n.t(" · cardio")), 12, Tema.texto3));
        long min = t != null ? t.optLong("min") : Math.max(1, (sessao.optLong("fim") - id) / 60000);
        TextView dur = h.texto(Health.horas(min), 32, Tema.texto);
        dur.setTypeface(Tema.fSemi);
        k.addView(dur);
        List<String> medalhas = Recordes.doTreino(h, id);
        if (!medalhas.isEmpty()) {
            LinearLayout ml = new LinearLayout(h);
            ml.setOrientation(LinearLayout.VERTICAL);
            ml.setPadding(0, 6 * d, 0, 0);
            for (String m : medalhas) {
                TextView ch = h.texto(m, 12, Tema.tinta(Tema.ENERGIA));
                ch.setTypeface(h.medio);
                ch.setSingleLine(true);
                ch.setPadding(10 * d, 4 * d, 10 * d, 4 * d);
                ch.setBackground(h.fundoCor(Tema.comAlfa(Tema.ENERGIA, 0x22), 12));
                LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-2, -2);
                p.bottomMargin = 5 * d;
                ml.addView(ch, p);
            }
            k.addView(ml);
        }
        if (t != null) {
            String[][] nums = {
                {"Distância", t.optDouble("dist", 0) >= 100 ? Cardio.km(t.optDouble("dist")) : "—"},
                {I18n.t("Ritmo"), Cardio.ritmoTexto(Cardio.ritmo(t))},
                {"Passos", t.optLong("passos") > 0 ? String.format(Dados.BR, "%,d", t.optLong("passos")) : "—"},
                {"FC média", t.optInt("fcm") > 0 ? t.optInt("fcm") + " bpm" : "—"},
                {"FC máxima", t.optInt("fcx") > 0 ? t.optInt("fcx") + " bpm" : "—"},
                {"Esforço", Dia.e21(t.optInt("esf"))},
            };
            for (int r = 0; r < 2; r++) {
                LinearLayout lin = new LinearLayout(h);
                for (int q = 0; q < 3; q++) {
                    String[] n = nums[r * 3 + q];
                    LinearLayout col = new LinearLayout(h);
                    col.setOrientation(LinearLayout.VERTICAL);
                    col.addView(h.texto(n[0], 12, Tema.texto3));
                    TextView v = h.texto(n[1], 16, Tema.texto);
                    v.setTypeface(h.medio);
                    col.addView(v);
                    lin.addView(col, new LinearLayout.LayoutParams(0, -2, 1));
                }
                k.addView(lin, h.margem(12));
            }
        }
        int perc = Diario.percebido(h, id);
        if (perc > 0) k.addView(h.texto(I18n.t("Como você sentiu: ") + Diario.PERCEBIDO[perc - 1].toLowerCase(Locale.ROOT), 13, Tema.texto2), h.margem(10));
        c.addView(k, h.margem(14));
        View meta = cartaoMeta(t, id, min);
        if (meta != null) c.addView(meta, h.margem(12));
        View kms = cartaoParciais(t);
        if (kms != null) c.addView(kms, h.margem(12));

        // ---- batimentos ----
        JSONArray fc = t == null ? null : t.optJSONArray("fc");
        boolean temFc = false;
        if (fc != null) for (int i = 0; i < fc.length(); i++) if (fc.optInt(i) > 0) { temFc = true; break; }
        if (temFc) {
            LinearLayout b = h.cartao();
            TextView bt = h.texto(I18n.t("Batimentos"), 15, Tema.texto);
            bt.setTypeface(Tema.fSemi);
            b.addView(bt);
            b.addView(h.texto("média " + t.optInt("fcm") + " · máxima " + t.optInt("fcx") + " bpm", 12, Tema.texto3));
            double[] v = new double[fc.length()];
            String[] rot = new String[fc.length()];
            for (int i = 0; i < v.length; i++) { v[i] = fc.optInt(i) > 0 ? fc.optInt(i) : Double.NaN; rot[i] = i + " min"; }
            FitGrafico.Grafico g = new FitGrafico.Grafico(h, Tema.VERMELHO, false, "bpm");
            g.definir(v, rot, null, null);
            LinearLayout.LayoutParams gp = new LinearLayout.LayoutParams(-1, 180 * d);
            gp.topMargin = 10 * d;
            b.addView(g, gp);
            // zonas
            JSONArray z = t.optJSONArray("z");
            if (z != null) {
                double tot = 0;
                for (int i = 0; i < z.length(); i++) tot += z.optDouble(i);
                TextView zt = h.texto(I18n.t("Tempo em cada zona"), 13, Tema.texto2);
                zt.setPadding(0, 12 * d, 0, 0);
                b.addView(zt);
                for (int i = 0; i < z.length(); i++) b.addView(linhaZona(i + 1, z.optDouble(i), tot), h.margem(6));
            }
            c.addView(b, h.margem(12));
        }

        // ---- recuperação da FC ----
        int q1 = t == null ? -1 : t.optInt("q1", -1), q2 = t == null ? -1 : t.optInt("q2", -1);
        if (q1 >= 0 || q2 >= 0) {
            LinearLayout r = h.cartao();
            TextView rt = h.texto(I18n.t("Recuperação da FC"), 15, Tema.texto);
            rt.setTypeface(Tema.fSemi);
            r.addView(rt);
            LinearLayout lin = new LinearLayout(h);
            for (int[] x : new int[][]{{1, q1}, {2, q2}}) {
                LinearLayout col = new LinearLayout(h);
                col.setOrientation(LinearLayout.VERTICAL);
                col.addView(h.texto(x[0] + I18n.t(" min depois"), 12, Tema.texto3));
                TextView v = h.texto(x[1] < 0 ? "—" : "−" + x[1] + I18n.t(" bpm"), 22, Tema.texto);
                v.setTypeface(Tema.fSemi);
                col.addView(v);
                lin.addView(col, new LinearLayout.LayoutParams(0, -2, 1));
            }
            r.addView(lin, h.margem(8));
            String av = q1 < 0 ? "" : q1 >= 25 ? I18n.t("Queda forte no primeiro minuto: sinal de bom condicionamento.")
                : q1 >= 12 ? I18n.t("Queda normal no primeiro minuto.")
                : I18n.t("Queda pequena. Em treinos leves isso é esperado (o coração já estava baixo); em treinos fortes, pode indicar cansaço.");
            TextView a = h.texto(av + I18n.t(" Quanto mais o batimento cai logo depois de parar, melhor a recuperação do coração."), 13, Tema.texto2);
            a.setLineSpacing(0, 1.15f);
            a.setPadding(0, 8 * d, 0, 0);
            r.addView(a);
            c.addView(r, h.margem(12));
        }

        // ---- músculos (musculação registrada no app) ----
        if (sessao != null) c.addView(cartaoMusculos(sessao), h.margem(12));

        TextView obs = h.texto(I18n.t("As parciais vêm da distância medida pelo relógio, sem GPS. O Fitbit Air não grava mapa, cadência nem potência."), 12, Tema.texto3);
        obs.setPadding(4 * d, 12 * d, 4 * d, 0);
        c.addView(obs);

        h.raiz.addView(rol, new FrameLayout.LayoutParams(-1, -1));
        h.faixa.bringToFront();
        rol.setTranslationX(h.raiz.getWidth());
        rol.animate().translationX(0).setDuration(280).setInterpolator(new DecelerateInterpolator(2f)).start();
        h.telaAberta = this::fechar;
    }

    void fechar() {
        h.telaAberta = anterior;
        View r = rol;
        r.animate().translationX(h.raiz.getWidth()).setDuration(220).withEndAction(() -> h.raiz.removeView(r)).start();
    }

    // Tempo em movimento e resultado contra a meta (se o treino foi acompanhado no app)
    View cartaoMeta(JSONObject t, long id, long min) {
        JSONObject ac = Treinar.coincide(h, id, min);
        long mov = ac != null ? ac.optLong("mov_min") : t == null ? 0 : t.optLong("mov");
        if (ac == null && mov <= 0) return null;
        LinearLayout k = h.cartao();
        k.setPadding(16 * d, 12 * d, 14 * d, 4 * d);
        k.addView(h.tituloCartao(I18n.t("Tempo e meta")));
        k.addView(Tela.indicador(h, "Em movimento", Health.horas(mov), 0, true));
        k.addView(h.separador());
        k.addView(Tela.indicador(h, "Tempo total", Health.horas(ac != null ? Math.max(1, (ac.optLong("fim") - ac.optLong("ini")) / 60000) : min), 0, true));
        if (ac != null && ac.optInt("alvo") > 0) {
            int alvo = ac.optInt("alvo");
            k.addView(h.separador());
            k.addView(Tela.indicador(h, "Meta de tempo", Health.horas(alvo) + " · " + Math.round(100.0 * mov / alvo) + "%", 0, true));
        }
        return k;
    }

    View cartaoParciais(JSONObject t) {
        JSONArray km = t == null ? null : t.optJSONArray("km");
        if (km == null || km.length() == 0) return null;
        LinearLayout k = h.cartao();
        k.setPadding(16 * d, 12 * d, 14 * d, 4 * d);
        k.addView(h.tituloCartao(I18n.t("Parciais por km")));
        for (int i = 0; i < km.length(); i++) {
            if (i > 0) k.addView(h.separador());
            k.addView(Tela.indicador(h, I18n.t("Km ") + (i + 1), Treinar.relogio(km.optLong(i) * 1000), 0, true));
        }
        return k;
    }

    // Sessão de musculação que coincide com o treino (ou a própria, se o id for dela)
    JSONObject sessaoForca(long id, long minutos) {
        JSONArray s = Musculacao.sessoes(h);
        long fim = id + Math.max(1, minutos) * 60000;
        for (int i = 0; i < s.length(); i++) {
            JSONObject se = s.optJSONObject(i);
            long a = se.optLong("id"), b = se.optLong("fim", a);
            if (a == id || (minutos > 0 && a < fim && b > id)) return se;
        }
        return null;
    }

    View linhaZona(int z, double min, double tot) {
        LinearLayout l = new LinearLayout(h);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.addView(h.texto("Z" + z, 12, Tema.texto2), new LinearLayout.LayoutParams(30 * d, -2));
        FrameLayout tr = new FrameLayout(h);
        tr.setBackground(h.fundoCor(Tema.trilho, 4));
        View b = new View(h);
        b.setBackground(h.fundoCor(Cardio.CORES_ZONA[z], 4));
        tr.addView(b, new FrameLayout.LayoutParams(0, -1));
        float f = tot <= 0 ? 0 : (float) (min / tot);
        tr.post(() -> { b.getLayoutParams().width = Math.round(tr.getWidth() * f); b.requestLayout(); });
        l.addView(tr, new LinearLayout.LayoutParams(0, 8 * d, 1));
        TextView v = h.texto(Math.round(min) + I18n.t(" min"), 12, Tema.texto3);
        v.setGravity(Gravity.END);
        l.addView(v, new LinearLayout.LayoutParams(56 * d, -2));
        return l;
    }

    // Divisão da carga por grupo (séries de cada grupo / total) e os exercícios feitos
    View cartaoMusculos(JSONObject se) {
        LinearLayout k = h.cartao();
        TextView t = h.texto(I18n.t("Músculos"), 15, Tema.texto);
        t.setTypeface(Tema.fSemi);
        k.addView(t);
        Map<String, Integer> grupos = new LinkedHashMap<>();
        int total = 0;
        double volume = 0;
        JSONArray ex = se.optJSONArray("exercicios");
        StringBuilder lista = new StringBuilder();
        if (ex != null) for (int j = 0; j < ex.length(); j++) {
            JSONObject e = ex.optJSONObject(j);
            JSONArray ss = e.optJSONArray("series");
            int n = ss == null ? 0 : ss.length();
            if (n == 0) continue;
            grupos.merge(Exercicios.grupoDe(e.optString("nome")), n, Integer::sum);
            total += n;
            double melhor = 0;
            for (int q = 0; q < n; q++) {
                double kg = ss.optJSONObject(q).optDouble("kg", 0);
                int r = ss.optJSONObject(q).optInt("reps", 0);
                volume += kg * r;
                melhor = Math.max(melhor, kg);
            }
            lista.append("• ").append(e.optString("nome")).append(" · ").append(n).append(n == 1 ? " série" : " séries")
                .append(melhor > 0 ? I18n.t(" · até ") + Health.num(melhor) + I18n.t(" kg") : "");
            double rmEx = Musculacao.melhor1rm(h, e.optString("nome"));
            if (melhor > 0 && rmEx > 0) lista.append(I18n.t(" · ")).append(Math.round(100 * melhor / rmEx)).append("% 1RM");
            lista.append('\n');
        }
        k.addView(h.texto(total + I18n.t(" séries · volume ") + Math.round(volume) + I18n.t(" kg"), 12, Tema.texto3));
        java.util.List<Map.Entry<String, Integer>> ord = new java.util.ArrayList<>(grupos.entrySet());
        ord.sort((a, b) -> b.getValue() - a.getValue());
        for (Map.Entry<String, Integer> g : ord) {
            LinearLayout l = new LinearLayout(h);
            l.setGravity(Gravity.CENTER_VERTICAL);
            l.addView(h.texto(g.getKey(), 13, Tema.texto2), new LinearLayout.LayoutParams(72 * d, -2));
            FrameLayout tr = new FrameLayout(h);
            tr.setBackground(h.fundoCor(Tema.trilho, 4));
            View b = new View(h);
            b.setBackground(h.fundoCor(Tema.AZUL, 4));
            tr.addView(b, new FrameLayout.LayoutParams(0, -1));
            float f = total == 0 ? 0 : (float) g.getValue() / total;
            tr.post(() -> { b.getLayoutParams().width = Math.round(tr.getWidth() * f); b.requestLayout(); });
            l.addView(tr, new LinearLayout.LayoutParams(0, 8 * d, 1));
            TextView v = h.texto(Math.round(100 * f) + "%", 12, Tema.texto3);
            v.setGravity(Gravity.END);
            l.addView(v, new LinearLayout.LayoutParams(44 * d, -2));
            k.addView(l, h.margem(8));
        }
        if (lista.length() > 0) {
            TextView li = h.texto(lista.toString().trim(), 13, Tema.texto2);
            li.setLineSpacing(0, 1.25f);
            li.setPadding(0, 12 * d, 0, 0);
            k.addView(li);
        }
        return k;
    }
}

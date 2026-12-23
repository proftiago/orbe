package dev.orbe.health;

import android.app.AlertDialog;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.time.LocalDate;

// Cartão "Alimentação de hoje" na Hoje: quanto falta (ou passou) de calorias, as macros que
// faltam, as refeições do dia (segurar = apagar ou favoritar) e o botão "Anotar o que comi",
// que manda o texto para a IA estimar.
class Alimentacao {
    static View cartao(Health h) {
        int d = h.d;
        LinearLayout c = h.cartao();
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        JSONArray r = Diario.ler(h, "refeicoes.json").get(hoje);
        double[] tot = Diario.totais(r);
        double[] meta = Comida.metas(h, h.dia != null ? h.dia.peso : Double.NaN);
        c.addView(h.tituloCartao(I18n.t("Alimentação de hoje")));

        // Faltam / Passou
        long dif = Math.round(meta[0] - tot[0]);
        LinearLayout grande = new LinearLayout(h);
        grande.setGravity(Gravity.BOTTOM);
        TextView rot = h.texto(dif >= 0 ? I18n.t("Faltam") : I18n.t("Passou"), 15, Tema.texto2);
        rot.setPadding(0, 0, 8 * d, 5 * d);
        grande.addView(rot);
        TextView num = h.texto(String.format(I18n.local, "%,d", Math.abs(dif)), 40, dif >= 0 ? Tema.texto : Tema.VERMELHO);
        num.setTypeface(Tema.fNumero);
        grande.addView(num);
        TextView kc = h.texto(" kcal", 15, Tema.texto2);
        kc.setPadding(0, 0, 0, 5 * d);
        grande.addView(kc);
        c.addView(grande, h.margem(4));
        c.addView(h.texto(String.format(I18n.local, I18n.t("%,d de %,d kcal"), Math.round(tot[0]), Math.round(meta[0]))
            + (h.dia != null && !Double.isNaN(h.dia.kcalGasto) ? String.format(I18n.local, I18n.t(" · gastou %,d até agora"), Math.round(h.dia.kcalGasto)) : ""), 12, Tema.texto3));
        LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-1, 6 * d);
        bp.topMargin = 10 * d;
        c.addView(h.barraProgresso(dif >= 0 ? Tema.ENERGIA : Tema.VERMELHO, tot[0] / Math.max(1, meta[0])), bp);

        // macros que faltam
        String[] nomes = {"Proteína", "Carbo", "Gordura"};
        int[] cores = {0xFFE5739B, Tema.AZUL, Tema.ESFORCO};
        StringBuilder falta = new StringBuilder();
        for (int i = 0; i < 3; i++) {
            c.addView(h.linhaMacro(I18n.t(nomes[i]), cores[i], tot[i + 1], meta[i + 1], I18n.t(" g"), i == 2 && tot[3] > meta[3] * 1.15), h.margem(i == 0 ? 14 : 9));
            long f = Math.round(meta[i + 1] - tot[i + 1]);
            if (f > 0) falta.append(falta.length() > 0 ? " · " : "").append(f).append(" g ").append(I18n.t(nomes[i]).toLowerCase(I18n.local));
        }
        if (falta.length() > 0) {
            TextView ft = h.texto(I18n.t("Ainda faltam: ") + falta, 13, Tema.texto2);
            ft.setPadding(0, 10 * d, 0, 0);
            c.addView(ft);
        }

        // refeições de hoje
        if (r != null && r.length() > 0) {
            c.addView(h.separador(), h.margem(12));
            for (int i = 0; i < r.length(); i++) {
                JSONObject o = r.optJSONObject(i);
                if (o == null) continue;
                final int idx = i;
                LinearLayout l = new LinearLayout(h);
                l.setGravity(Gravity.CENTER_VERTICAL);
                l.setPadding(0, 9 * d, 0, 0);
                TextView hr = h.texto(o.optString("hora", ""), 12, Tema.texto3);
                l.addView(hr, new LinearLayout.LayoutParams(44 * d, -2));
                TextView pr = h.texto(o.optString("prato"), 14, Tema.texto);
                pr.setMaxLines(1);
                pr.setEllipsize(android.text.TextUtils.TruncateAt.END);
                l.addView(pr, new LinearLayout.LayoutParams(0, -2, 1));
                TextView k = h.texto(Math.round(o.optDouble("kcal")) + " kcal", 13, Tema.texto2);
                k.setTypeface(Tema.fNumeroM);
                l.addView(k);
                l.setOnLongClickListener(v -> {
                    new AlertDialog.Builder(h).setTitle(o.optString("prato"))
                        .setItems(new String[]{I18n.t("Favoritar"), I18n.t("Apagar")}, (dl, w) -> {
                            if (w == 0) { Comida.favoritar(h, o); Toast.makeText(h, I18n.t("Nos favoritos"), Toast.LENGTH_SHORT).show(); }
                            else { Diario.apagarRefeicao(h, hoje, idx); h.mostrarHoje(); h.diario.mostrarDia(); }
                        }).show();
                    return true;
                });
                c.addView(l);
            }
            TextView dica = h.texto(I18n.t("Segure uma refeição para apagar ou favoritar."), 11, Tema.texto3);
            dica.setPadding(0, 8 * d, 0, 0);
            c.addView(dica);
        }

        // Refeições prontas do plano para esta hora: um toque anota
        java.util.List<JSONObject> prontas = Emagrecer.prontasAgora(h);
        if (!prontas.isEmpty()) {
            TextView t = Tela.nomeForte(h, "Refeições prontas");
            c.addView(t, h.margem(14));
            android.widget.HorizontalScrollView hs = new android.widget.HorizontalScrollView(h);
            hs.setHorizontalScrollBarEnabled(false);
            LinearLayout fila = new LinearLayout(h);
            for (JSONObject o : prontas) {
                LinearLayout ch = new LinearLayout(h);
                ch.setOrientation(LinearLayout.VERTICAL);
                ch.setPadding(12 * d, 10 * d, 12 * d, 10 * d);
                ch.setBackground(h.fundoCor(Tema.trilho, 14));
                String nome = o.optString("prato");
                int dois = nome.indexOf(':');
                TextView a1 = h.texto(dois > 0 ? nome.substring(dois + 1).trim() : nome, 13, Tema.texto);
                a1.setMaxLines(2);
                a1.setEllipsize(android.text.TextUtils.TruncateAt.END);
                ch.addView(a1, new LinearLayout.LayoutParams(170 * d, -2));
                ch.addView(h.texto(Math.round(o.optDouble("kcal")) + " kcal · " + Math.round(o.optDouble("proteina_g")) + I18n.t(" g prot."), 11, Tema.texto3));
                ch.setOnClickListener(v -> {
                    try {
                        JSONObject x = new JSONObject(o.toString());
                        Diario.limparAlvo();
                        new Comida(h).registrar(x);
                    } catch (Exception ignored) {
                    }
                });
                LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
                lp.rightMargin = 8 * d;
                fila.addView(ch, lp);
            }
            hs.addView(fila);
            c.addView(hs, h.margem(8));
        }

        // Para fechar o dia (depois das 17h, se ainda falta bastante)
        if (java.time.LocalTime.now().getHour() >= 17) {
            double[] faltam = {meta[0] - tot[0], meta[1] - tot[1], meta[2] - tot[2], meta[3] - tot[3]};
            java.util.List<String> por = Emagrecer.fecharDia(faltam);
            if (!por.isEmpty()) {
                c.addView(Tela.nomeForte(h, "Para fechar o dia"), h.margem(14));
                for (String x : por) {
                    TextView t = h.texto("•  " + x, 13, Tema.texto2);
                    t.setPadding(0, 4 * d, 0, 0);
                    c.addView(t);
                }
            }
        }

        TextView anotar = h.botao(I18n.t("Anotar o que comi"));
        anotar.setOnClickListener(v -> { Diario.limparAlvo(); new Comida(h).porTexto(); });
        c.addView(anotar, h.margem(14));
        return c;
    }
}

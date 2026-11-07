package dev.orbe.health;

import android.print.PrintAttributes;
import android.print.PrintManager;
import android.view.Gravity;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONObject;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.TreeMap;

// Monitor de saúde: os sinais vitais contra a sua faixa pessoal, o alerta de VFC muito baixa
// e um relatório para imprimir ou salvar em PDF. É uma comparação com você mesmo, não um exame.
class Saude {
    static final int DIAS_ALERTA = 7;
    final Health h;
    final Dia dia;
    final int d;
    static WebView impressao;     // precisa continuar viva enquanto a página carrega

    Saude(Health h, Dia dia) { this.h = h; this.dia = dia; d = h.d; }

    // Quanto o sinal pode piorar sem sair da faixa. i: 0 VFC, 1 repouso, 2 respiração, 3 pele
    static double margem(int i, Dia.Sinal s) {
        if (i == 3) return Math.max(0.5, Double.isNaN(s.desvio) ? 0 : s.desvio * 1.5);
        return Double.isNaN(s.desvio) ? Math.abs(s.base) * 0.15 : Math.max(s.desvio * 1.5, Math.abs(s.base) * 0.05);
    }

    // Só o lado ruim tira da faixa: VFC baixa; repouso, respiração ou pele altos
    static boolean dentro(int i, Dia.Sinal s) {
        return (i == 0 ? s.base - s.hoje : s.hoje - s.base) <= margem(i, s);
    }

    static Dia.Sinal[] sinais(Dia dia) { return new Dia.Sinal[]{dia.hrv, dia.repouso, dia.respiracao, dia.pele}; }

    // {dentro da faixa, com dado}
    static int[] contar(Dia dia) {
        int ok = 0, total = 0;
        Dia.Sinal[] l = sinais(dia);
        for (int i = 0; i < l.length; i++) {
            if (!l[i].tem() || Double.isNaN(l[i].base)) continue;
            total++;
            if (dentro(i, l[i])) ok++;
        }
        return new int[]{ok, total};
    }

    // Queda grande: mais que o dobro da variação normal e pelo menos 20% abaixo da mediana
    static boolean vfcBaixa(Dia dia) {
        Dia.Sinal s = dia.hrv;
        if (!s.tem() || Double.isNaN(s.base) || s.dias < DIAS_ALERTA) return false;
        double queda = Math.max(Double.isNaN(s.desvio) ? 0 : s.desvio * 2, s.base * 0.2);
        return s.hoje < s.base - queda;
    }

    static String textoAlerta(Dia dia) {
        Dia.Sinal s = dia.hrv;
        double folga = Double.isNaN(s.desvio) ? s.base * 0.15 : s.desvio;
        return I18n.t("Sua VFC está em ") + Math.round(s.hoje) + I18n.t(" ms, e o seu normal é ") + Math.round(s.base - folga) + "–" + Math.round(s.base + folga)
            + I18n.t(" ms. Pode ser fadiga física, mental ou emocional, desidratação, estresse, pouco sono ou o início de uma doença. Vale pegar mais leve e acompanhar nos próximos dias.");
    }

    void abrir() {
        Tela t = new Tela(h, I18n.t("Monitor de saúde"));
        LinearLayout c = t.c;
        if (vfcBaixa(dia)) c.addView(Tela.explicacao(h, textoAlerta(dia), "Perguntar ao Coach",
            () -> new Chat(h, null).abrir(I18n.t("Minha VFC caiu bastante. O que pode ser e o que devo fazer hoje?"))), h.margem(14));

        LinearLayout k = h.cartao();
        k.setPadding(16 * d, 4 * d, 16 * d, 4 * d);
        boolean primeiro = true;
        if (dia.ehHoje && dia.fcAgora > 0) {
            k.addView(linha("Frequência cardíaca", dia.fcAgora + " bpm", I18n.t("última medida"), Tema.texto3));
            primeiro = false;
        }
        String[] nomes = {"VFC", "FC em repouso", "Respiração", "Temperatura da pele"};
        String[] unid = {" ms", " bpm", " rpm", " °C"};
        Dia.Sinal[] l = sinais(dia);
        for (int i = 0; i < l.length; i++) {
            if (!primeiro) k.addView(h.separador());
            primeiro = false;
            Dia.Sinal s = l[i];
            if (!s.tem()) { k.addView(linha(nomes[i], "—", I18n.t("sem dado"), Tema.texto3)); continue; }
            String valor = (i == 2 || i == 3 ? String.format(I18n.local, i == 3 ? "%+.1f" : "%.1f", s.hoje) : String.valueOf(Math.round(s.hoje))) + unid[i];
            if (Double.isNaN(s.base)) { k.addView(linha(nomes[i], valor, I18n.t("sem histórico ainda"), Tema.texto3)); continue; }
            double lim = i == 0 ? s.base - margem(i, s) : s.base + margem(i, s);
            String faixa = (i == 0 ? "≥ " : "≤ ") + (i >= 2 ? String.format(I18n.local, i == 3 ? "%+.1f" : "%.1f", lim) : String.valueOf(Math.round(lim))) + unid[i];
            boolean ok = dentro(i, s);
            k.addView(linha(nomes[i], valor, I18n.t(ok ? "na faixa · " : "fora da faixa · ") + faixa, ok ? Tela.BOM : Tela.RUIM));
        }
        c.addView(k, h.margem(14));

        TextView ex = h.texto(I18n.t("A faixa vem dos seus últimos 30 dias. Oxigênio no sangue não aparece porque o app Health não envia esse dado."), 12, Tema.texto3);
        ex.setLineSpacing(0, 1.2f);
        ex.setPadding(4 * d, 12 * d, 4 * d, 0);
        c.addView(ex);

        TextView rel = h.botao(I18n.t("Relatório para imprimir ou salvar em PDF"));
        rel.setOnClickListener(v -> imprimir());
        c.addView(rel, h.margem(14));
        TextView av = h.texto(I18n.t("Isto não é um dispositivo médico e não faz diagnóstico. Se algo preocupar, procure um profissional de saúde."), 12, Tema.texto3);
        av.setLineSpacing(0, 1.2f);
        av.setPadding(4 * d, 10 * d, 4 * d, 0);
        c.addView(av);
    }

    LinearLayout linha(String nome, String valor, String sub, int corSub) {
        LinearLayout l = new LinearLayout(h);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(0, 11 * d, 0, 11 * d);
        LinearLayout tx = new LinearLayout(h);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.addView(Tela.nomeForte(h, nome));
        tx.addView(h.texto(sub, 12, corSub));
        l.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        TextView v = h.texto(valor, 18, Tema.texto);
        v.setTypeface(Tema.fNumeroM);
        l.addView(v);
        return l;
    }

    // ---- relatório ----

    void imprimir() {
        String html = relatorio(h.historico);
        WebView w = new WebView(h);
        impressao = w;
        w.setWebViewClient(new WebViewClient() {
            @Override public void onPageFinished(WebView v, String url) {
                try {
                    String nome = "Orbe Health - " + LocalDate.now(Dia.FUSO);
                    h.getSystemService(PrintManager.class).print(nome, v.createPrintDocumentAdapter(nome),
                        new PrintAttributes.Builder().setMediaSize(PrintAttributes.MediaSize.ISO_A4).build());
                } catch (Exception e) {
                    Toast.makeText(h, I18n.t("Não consegui abrir a impressão."), Toast.LENGTH_LONG).show();
                }
            }
        });
        w.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null);
    }

    // {chave no histórico, nome, unidade}
    static final String[][] METRICAS = {
        {"hrv", "VFC", "ms"}, {"rep", "FC em repouso", "bpm"}, {"resp", "Respiração", "rpm"}, {"pele", "Temperatura da pele", "°C"},
        {"dorm", "Sono", "min"}, {"rec", "Recuperação", "%"}, {"passos", "Passos", ""},
    };

    static String relatorio(TreeMap<LocalDate, JSONObject> hist) {
        LocalDate hoje = LocalDate.now(Dia.FUSO), ini = hoje.minusDays(29);
        TreeMap<LocalDate, JSONObject> m = hist == null ? new TreeMap<>() : new TreeMap<>(hist.subMap(ini, true, hoje, true));
        StringBuilder s = new StringBuilder("<!doctype html><meta charset=utf-8><style>body{font:12px sans-serif;color:#111}h1{font-size:20px;margin:0}"
            + "p{color:#555;margin:4px 0 16px}table{border-collapse:collapse;width:100%;margin-bottom:18px}th,td{border-bottom:1px solid #ddd;padding:4px 6px;text-align:right}"
            + "th:first-child,td:first-child{text-align:left}th{background:#f2f2f2}</style>");
        s.append("<h1>").append(I18n.t("Relatório de saúde")).append("</h1><p>").append(ini).append(" – ").append(hoje).append("</p>");
        s.append("<table><tr><th>").append(I18n.t("Sinal")).append("</th><th>").append(I18n.t("Mediana")).append("</th><th>")
            .append(I18n.t("Mínimo")).append("</th><th>").append(I18n.t("Máximo")).append("</th><th>").append(I18n.t("Dias")).append("</th></tr>");
        for (String[] x : METRICAS) {
            List<Double> v = new ArrayList<>();
            for (JSONObject o : m.values()) {
                double a = o.optDouble(x[0], Double.NaN);
                if (!Double.isNaN(a) && (a >= 0 || x[0].equals("pele")) && !(x[0].equals("passos") && a == 0)) v.add(a);
            }
            if (v.isEmpty()) continue;
            String u = x[2].isEmpty() ? "" : " " + x[2];
            s.append("<tr><td>").append(I18n.t(x[1])).append("</td><td>").append(num(Dia.mediana(v))).append(u).append("</td><td>")
                .append(num(Collections.min(v))).append("</td><td>").append(num(Collections.max(v))).append("</td><td>").append(v.size()).append("</td></tr>");
        }
        s.append("</table><table><tr><th>").append(I18n.t("Data")).append("</th>");
        for (String[] x : METRICAS) s.append("<th>").append(I18n.t(x[1])).append("</th>");
        s.append("</tr>");
        for (java.util.Map.Entry<LocalDate, JSONObject> e : m.descendingMap().entrySet()) {
            s.append("<tr><td>").append(e.getKey()).append("</td>");
            for (String[] x : METRICAS) {
                double a = e.getValue().optDouble(x[0], Double.NaN);
                boolean vazio = Double.isNaN(a) || (a < 0 && !x[0].equals("pele"));
                s.append("<td>").append(vazio ? "—" : num(a)).append("</td>");
            }
            s.append("</tr>");
        }
        s.append("</table><p>").append(I18n.t("Gerado pelo Orbe Health a partir de um monitor de pulso. Não é um exame nem um diagnóstico.")).append("</p>");
        return s.toString();
    }

    static String num(double v) {
        return v == Math.rint(v) ? String.valueOf((long) v) : String.format(Locale.ROOT, "%.1f", v);
    }
}

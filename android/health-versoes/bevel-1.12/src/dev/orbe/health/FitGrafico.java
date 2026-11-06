package dev.orbe.health;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Typeface;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

// Detalhe de um gráfico da aba Fitness: períodos 7D/30D/3M/1A, arrastar o
// dedo para ver cada ponto, comparação com o período anterior, faixa ideal nas
// cargas e uma análise curta da IA (só quando a pessoa pede, para gastar pouco).
class FitGrafico {
    static final int[] PERIODOS = {7, 30, 91, 365};
    static final String[] NOMES = {"7D", "30D", "3M", "1A"};

    final Health h;
    final int d;
    final String id;
    final Object[] inf;
    int periodo = 30;
    ScrollView rol;
    LinearLayout corpo;
    final List<TextView> chips = new ArrayList<>();

    FitGrafico(Health h, String id) {
        this.h = h;
        d = h.d;
        this.id = id;
        Object[] i = Fitness.info(id);
        if (i == null && (id.equals("carga") || id.equals("musc"))) i = Fitness.info(id);
        inf = i;
    }

    boolean ehCarga() { return id.equals("carga") || id.equals("musc"); }

    void abrir() {
        if (inf == null) return;
        rol = new ScrollView(h);
        rol.setVerticalScrollBarEnabled(false);
        rol.setClipToPadding(false);
        rol.setBackground(Fundo.drawable(h));
        rol.setPadding(18 * d, h.topoInset + 8 * d, 18 * d, h.baixoInset + 28 * d);
        LinearLayout c = new LinearLayout(h);
        c.setOrientation(LinearLayout.VERTICAL);
        rol.addView(c);
        LinearLayout topo = new LinearLayout(h);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        android.widget.ImageView voltar = h.botaoIcone(R.drawable.ic_voltar);
        voltar.setContentDescription(I18n.t("Voltar"));
        voltar.setOnClickListener(v -> fechar());
        topo.addView(voltar, new LinearLayout.LayoutParams(44 * d, 44 * d));
        TextView t = h.texto((String) inf[1], 17, Tema.texto);
        t.setTypeface(Tema.fSemi);
        t.setPadding(14 * d, 0, 8 * d, 0);
        t.setSingleLine(true);
        t.setEllipsize(android.text.TextUtils.TruncateAt.END);
        topo.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView fix = h.texto("", 12, Tema.texto2);
        fix.setTypeface(h.medio);
        fix.setPadding(12 * d, 6 * d, 12 * d, 6 * d);
        Runnable pintarFix = () -> {
            boolean f = Fitness.fixados(h).contains(id);
            fix.setText(f ? I18n.t("Fixado ✓") : I18n.t("Fixar"));
            fix.setTextColor(f ? Tema.textoBotao : Tema.texto2);
            fix.setBackground(h.fundoCor(f ? Tema.botao : Tema.trilho, 14));
        };
        pintarFix.run();
        fix.setOnClickListener(v -> {
            List<String> l = Fitness.fixados(h);
            if (l.contains(id)) l.remove(id); else l.add(id);
            Fitness.salvarFixados(h, l);
            pintarFix.run();
            h.recarregarFitness();
        });
        if (!ehCarga()) topo.addView(fix);
        c.addView(topo);

        LinearLayout lin = new LinearLayout(h);
        lin.setPadding(0, 14 * d, 0, 0);
        for (int i = 0; i < PERIODOS.length; i++) {
            final int n = PERIODOS[i];
            TextView ch = h.texto(NOMES[i], 13, Tema.texto2);
            ch.setTypeface(h.medio);
            ch.setGravity(Gravity.CENTER);
            ch.setPadding(0, 7 * d, 0, 7 * d);
            ch.setOnClickListener(v -> { periodo = n; preencher(); });
            chips.add(ch);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, -2, 1);
            if (i > 0) lp.leftMargin = 6 * d;
            lin.addView(ch, lp);
        }
        c.addView(lin);
        corpo = new LinearLayout(h);
        corpo.setOrientation(LinearLayout.VERTICAL);
        c.addView(corpo);
        preencher();

        h.raiz.addView(rol, new FrameLayout.LayoutParams(-1, -1));
        h.faixa.bringToFront();
        rol.setTranslationX(h.raiz.getWidth());
        rol.animate().translationX(0).setDuration(280).setInterpolator(new DecelerateInterpolator(2f)).start();
        h.telaAberta = this::fechar;
    }

    void fechar() {
        h.telaAberta = null;
        View r = rol;
        r.animate().translationX(h.raiz.getWidth()).setDuration(220).withEndAction(() -> h.raiz.removeView(r)).start();
    }

    void preencher() {
        for (int i = 0; i < chips.size(); i++) {
            boolean sel = PERIODOS[i] == periodo;
            chips.get(i).setTextColor(sel ? Tema.textoBotao : Tema.texto2);
            chips.get(i).setBackground(h.fundoCor(sel ? Tema.botao : Tema.trilho, 14));
        }
        corpo.removeAllViews();
        LocalDate hoje = LocalDate.now(Dia.FUSO), ini = hoje.minusDays(periodo - 1);
        String tipo = (String) inf[3], unidade = (String) inf[2];
        int cor = (Integer) inf[4];
        LinearLayout k = h.cartao();
        StringBuilder dados = new StringBuilder();

        if (tipo.equals("foco")) {
            double[] z = Fitness.zonas(h, ini, periodo);
            double baixo = z[1] + z[2], alto = z[3], ana = z[4] + z[5], tot = baixo + alto + ana;
            TextView v = h.texto(tot <= 0 ? "—" : Math.round(100 * baixo / tot) + "% leve", 30, Tema.texto);
            v.setTypeface(h.negrito);
            k.addView(v);
            k.addView(h.texto(tot <= 0 ? I18n.t("Nenhum minuto de treino neste período.") : Health.horas(Math.round(tot)) + I18n.t(" em treino · zonas 1–2 são o aeróbico leve, a base do condicionamento"), 12, Tema.texto3));
            Fitness.Foco f = new Fitness.Foco(h);
            f.legenda = true;
            f.definir(baixo, alto, ana);
            k.addView(f, new LinearLayout.LayoutParams(-1, 40 * d));
            if (periodo >= 30) {
                int semanas = Math.min(13, Math.max(4, periodo / 7));
                if (periodo == 365) semanas = 13;
                double[][] zz = new double[semanas][6];
                String[] rot = new String[semanas];
                LocalDate seg = hoje.minusDays(hoje.getDayOfWeek().getValue() - 1);
                for (int s = 0; s < semanas; s++) {
                    LocalDate a = seg.minusWeeks(semanas - 1 - s);
                    rot[s] = a.format(DateTimeFormatter.ofPattern("dd/MM"));
                    double[] w = Fitness.zonas(h, a, 7);
                    for (int q = 1; q < 6; q++) zz[s][q] = w[q];
                }
                Cardio.Empilhadas g = new Cardio.Empilhadas(h);
                g.definir(zz, rot);
                LinearLayout.LayoutParams gp = new LinearLayout.LayoutParams(-1, 170 * d);
                gp.topMargin = 12 * d;
                k.addView(g, gp);
                k.addView(h.texto(I18n.t("Minutos por zona em cada semana"), 11, Tema.texto3));
            }
            dados.append(String.format(Locale.ROOT, I18n.t("Foco cardio, últimos %d dias: zonas 1-2 %.0f min, zona 3 %.0f min, zonas 4-5 %.0f min."), periodo, baixo, alto, ana));
            corpo.addView(k, h.margem(12));
            corpo.addView(cartaoIA(dados.toString()), h.margem(12));
            return;
        }

        double[] s = Fitness.serie(h, id, ini, periodo);
        double[] ant = Fitness.serie(h, id, ini.minusDays(periodo), periodo);
        String tipoRes = tipo.equals("max") ? "max" : tipo;
        double atual = Fitness.resumir(s, tipoRes), antes = Fitness.resumir(ant, tipoRes);

        if (ehCarga()) {
            // carga dos 7 dias corridos, dia a dia, com a faixa ideal (0,8–1,3 × média semanal das 4 semanas anteriores)
            int n = periodo;
            double[] diaria = Fitness.serie(h, id, ini.minusDays(34), n + 34);
            double[] rol7 = new double[n], lo = new double[n], hi = new double[n];
            int[] contagem = new int[5];     // calibrando, destreinando, na medida, subindo, exagero
            for (int i = 0; i < n; i++) {
                int j = i + 34;
                double s7 = 0, s28 = 0;
                int dias = 0;
                for (int q = 0; q < 28; q++) {
                    double x = diaria[j - q];
                    if (Double.isNaN(x)) continue;
                    if (q < 7) s7 += x;
                    s28 += x;
                    dias++;
                }
                boolean temHoje = !Double.isNaN(diaria[j]);
                rol7[i] = dias == 0 ? Double.NaN : s7;
                double media = s28 / Math.max(1, Math.min(4, dias / 7.0));
                if (dias < 14) { lo[i] = hi[i] = Double.NaN; if (temHoje) contagem[0]++; continue; }
                lo[i] = media * 0.8;
                hi[i] = media * 1.3;
                if (!temHoje) continue;
                double r = media <= 0 ? 0 : s7 / media;
                contagem[r < 0.8 ? 1 : r <= 1.3 ? 2 : r <= 1.5 ? 3 : 4]++;
            }
            Forca.Carga c = Forca.carga(h.historico, id);
            TextView v = h.texto(Math.round(c.semana) + I18n.t(" pts"), 30, Tema.texto);
            v.setTypeface(h.negrito);
            k.addView(v);
            int ce = Fitness.corEstado(c.estado);
            TextView e = h.texto(c.estado + " · " + c.explica, 13, Tema.tinta(ce));
            k.addView(e);
            Grafico g = new Grafico(h, cor, false, "pts");
            g.definir(rol7, rotulos(ini, n, 1), lo, hi);
            LinearLayout.LayoutParams gp = new LinearLayout.LayoutParams(-1, 200 * d);
            gp.topMargin = 12 * d;
            k.addView(g, gp);
            k.addView(h.texto(I18n.t("Linha: carga somada dos 7 dias até cada data. Faixa clara: o ideal para você naquele momento."), 11, Tema.texto3));
            corpo.addView(k, h.margem(12));
            // quanto tempo em cada estado
            LinearLayout q = h.cartao();
            TextView qt = h.texto(I18n.t("Dias em cada estado"), 15, Tema.texto);
            qt.setTypeface(h.medio);
            q.addView(qt);
            String[] est = {"Calibrando", "Destreinando", "Na medida", "Subindo rápido", "Risco de exagero"};
            int tot = 0;
            for (int x : contagem) tot += x;
            for (int i = 0; i < est.length; i++) {
                if (contagem[i] == 0 && i == 0) continue;
                q.addView(linhaEstado(est[i], contagem[i], tot), h.margem(8));
            }
            if (tot == 0) q.addView(h.texto(I18n.t("Ainda sem dias com dados neste período."), 13, Tema.texto3));
            corpo.addView(q, h.margem(12));
            dados.append(String.format(Locale.ROOT, "%s: soma dos últimos 7 dias = %.0f pontos; média semanal das últimas 4 semanas = %.0f; estado = %s. ",
                inf[1], c.semana, c.mediaSemanal, c.estado));
            dados.append(I18n.t("Dias em cada estado no período de ")).append(periodo).append(I18n.t(" dias: "));
            for (int i = 0; i < est.length; i++) dados.append(est[i]).append(' ').append(contagem[i]).append("; ");
            dados.append(I18n.t("Carga de 7 dias, por data: ")).append(lista(rol7, ini, 1));
            corpo.addView(cartaoIA(dados.toString()), h.margem(12));
            return;
        }

        // agrupa por semana nos períodos longos
        int passo = periodo >= 91 ? 7 : 1;
        double[] pontos = passo == 1 ? s : agrupar(s, 7, tipoRes);
        boolean barras = tipo.equals("soma");
        TextView v = h.texto(Fitness.valorTexto(atual, unidade), 30, Tema.texto);
        v.setTypeface(h.negrito);
        k.addView(v);
        String como = tipo.equals("soma") ? I18n.t("total no período") : tipo.equals("max") ? I18n.t("melhor marca no período") : I18n.t("média no período");
        String comp = "";
        if (!Double.isNaN(atual) && !Double.isNaN(antes) && Math.abs(antes) > 1e-9) {
            double pc = 100 * (atual - antes) / Math.abs(antes);
            comp = String.format(Dados.BR, I18n.t(" · %s%.0f%% vs. período anterior"), pc >= 0 ? "+" : "", pc);
        }
        k.addView(h.texto(como + comp, 12, Tema.texto3));
        Grafico g = new Grafico(h, cor, barras, unidade);
        g.definir(pontos, rotulos(passo == 1 ? ini : ini.plusDays(s.length - pontos.length * 7L), pontos.length, passo), null, null);
        LinearLayout.LayoutParams gp = new LinearLayout.LayoutParams(-1, 200 * d);
        gp.topMargin = 12 * d;
        k.addView(g, gp);
        k.addView(h.texto((passo == 7 ? (barras ? I18n.t("Cada barra é uma semana.") : I18n.t("Cada ponto é a média de uma semana.")) : (barras ? I18n.t("Cada barra é um dia.") : I18n.t("Cada ponto é um dia.")))
            + I18n.t(" Arraste o dedo sobre o gráfico para ver os valores."), 11, Tema.texto3));
        corpo.addView(k, h.margem(12));
        dados.append(String.format(Locale.ROOT, I18n.t("Métrica: %s (%s). Período: %d dias. Resumo (%s): %s. Período anterior: %s. "),
            inf[1], unidade.isEmpty() ? I18n.t("sem unidade") : unidade, periodo, como, Fitness.valorTexto(atual, unidade), Fitness.valorTexto(antes, unidade)));
        dados.append(passo == 7 ? I18n.t("Valores por semana: ") : I18n.t("Valores por dia: ")).append(lista(pontos, passo == 1 ? ini : ini.plusDays(s.length - pontos.length * 7L), passo));
        corpo.addView(cartaoIA(dados.toString()), h.margem(12));
    }

    View linhaEstado(String nome, int n, int tot) {
        LinearLayout l = new LinearLayout(h);
        l.setGravity(Gravity.CENTER_VERTICAL);
        int cor = Fitness.corEstado(nome);
        TextView t = h.texto(nome, 13, Tema.texto2);
        l.addView(t, new LinearLayout.LayoutParams(0, -2, 1.1f));
        FrameLayout tr = new FrameLayout(h);
        tr.setBackground(h.fundoCor(Tema.trilho, 4));
        View b = new View(h);
        b.setBackground(h.fundoCor(cor, 4));
        float f = tot == 0 ? 0 : (float) n / tot;
        tr.addView(b, new FrameLayout.LayoutParams(0, -1));
        tr.post(() -> { b.getLayoutParams().width = Math.round(tr.getWidth() * f); b.requestLayout(); });
        l.addView(tr, new LinearLayout.LayoutParams(0, 8 * d, 1.4f));
        TextView p = h.texto(tot == 0 ? "—" : Math.round(100f * f) + "%", 12, Tema.texto3);
        p.setGravity(Gravity.END);
        l.addView(p, new LinearLayout.LayoutParams(44 * d, -2));
        return l;
    }

    static double[] agrupar(double[] v, int k, String tipo) {
        int n = v.length / k;
        double[] r = new double[n];
        int ini = v.length - n * k;          // a última semana termina hoje
        for (int i = 0; i < n; i++) {
            double[] w = java.util.Arrays.copyOfRange(v, ini + i * k, ini + (i + 1) * k);
            r[i] = Fitness.resumir(w, tipo);
        }
        return r;
    }

    static String[] rotulos(LocalDate ini, int n, int passo) {
        String[] r = new String[n];
        DateTimeFormatter f = DateTimeFormatter.ofPattern("dd/MM");
        for (int i = 0; i < n; i++) {
            LocalDate a = ini.plusDays((long) i * passo);
            r[i] = passo == 1 ? a.format(f) : a.format(f) + "–" + a.plusDays(passo - 1).format(f);
        }
        return r;
    }

    static String lista(double[] v, LocalDate ini, int passo) {
        StringBuilder b = new StringBuilder();
        for (int i = 0; i < v.length; i++) {
            if (Double.isNaN(v[i])) continue;
            b.append(ini.plusDays((long) i * passo)).append('=').append(Health.num(v[i])).append("; ");
        }
        return b.length() == 0 ? I18n.t("(sem dados)") : b.toString();
    }

    // ---- análise da IA ----

    View cartaoIA(String dados) {
        LinearLayout k = h.cartao();
        TextView t = h.texto(I18n.t("Orbe Intelligence"), 13, Tema.texto3);
        t.setTypeface(h.medio);
        k.addView(t);
        SharedPreferences p = h.getSharedPreferences("insights", Context.MODE_PRIVATE);
        String chave = id + "|" + periodo + "|" + LocalDate.now(Dia.FUSO);
        String salvo = p.getString(chave, null);
        TextView corpoIA = h.texto(salvo != null ? salvo : I18n.t("Peça uma leitura deste gráfico: o que mudou, como você está e uma sugestão prática."), 14, salvo != null ? Tema.texto : Tema.texto2);
        corpoIA.setLineSpacing(0, 1.15f);
        corpoIA.setPadding(0, 6 * d, 0, 0);
        k.addView(corpoIA);
        if (salvo == null) {
            TextView b = h.texto(I18n.t("Analisar com a IA"), 13, Tema.textoBotao);
            b.setTypeface(h.medio);
            b.setGravity(Gravity.CENTER);
            b.setPadding(16 * d, 9 * d, 16 * d, 9 * d);
            b.setBackground(h.fundoCor(Tema.botao, 16));
            LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-2, -2);
            bp.topMargin = 10 * d;
            k.addView(b, bp);
            b.setOnClickListener(v -> {
                if (h.ia == null || h.ia.chave() == null) {
                    corpoIA.setText(I18n.t("A IA está desligada ou sem chave (veja em Ajustes)."));
                    return;
                }
                b.setEnabled(false);
                b.setText(I18n.t("Analisando…"));
                final int per = periodo;
                new Thread(() -> {
                    String r;
                    try {
                        JSONArray msgs = new JSONArray().put(IA.msg("user", dados
                            + I18n.t("\n\nEm 2 ou 3 frases curtas (no máximo 60 palavras), explique para a pessoa o que este gráfico mostra: a tendência, a comparação ")
                            + I18n.t("com o período anterior quando houver, e uma sugestão prática. Cite números dos dados. Não invente nada que não esteja nos dados. ")
                            + I18n.t("Sem títulos, sem listas, sem markdown.")));
                        r = Health.limparMarkdown(IA.texto(h.ia.chamar(h.ia.conversa(), h.ia.sistema(), msgs, 400, null)));
                        if (!r.isEmpty()) p.edit().putString(id + "|" + per + "|" + LocalDate.now(Dia.FUSO), r).apply();
                    } catch (Exception e) {
                        r = null;
                    }
                    final String fr = r;
                    h.principal.post(() -> {
                        if (fr == null || fr.isEmpty()) {
                            corpoIA.setText(I18n.t("Não consegui falar com a IA agora. Confira a internet e tente de novo."));
                            b.setEnabled(true);
                            b.setText(I18n.t("Tentar de novo"));
                        } else {
                            corpoIA.setText(fr);
                            corpoIA.setTextColor(Tema.texto);
                            b.setVisibility(View.GONE);
                        }
                    });
                }).start();
            });
        }
        return k;
    }

    // ---- gráfico com toque ----

    // Linha ou barras, com eixo, média tracejada, faixa opcional (lo/hi) e o
    // ponto escolhido pelo dedo (linha vertical + balão com data e valor).
    static class Grafico extends View {
        double[] v = new double[0], lo, hi;
        String[] rot = new String[0];
        final int cor;
        final boolean barras;
        final String unidade;
        int sel = -1;
        final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        final Path linha = new Path(), banda = new Path();

        Grafico(Context c, int cor, boolean barras, String unidade) {
            super(c);
            this.cor = cor;
            this.barras = barras;
            this.unidade = unidade;
        }

        void definir(double[] v, String[] rot, double[] lo, double[] hi) {
            this.v = v; this.rot = rot; this.lo = lo; this.hi = hi;
            sel = -1;
            invalidate();
        }

        float esq, dir, topo, base;
        double min, max;

        float xDe(int i) {
            int n = v.length;
            if (barras) { float passo = (dir - esq) / n; return esq + passo * i + passo / 2; }
            return n == 1 ? (esq + dir) / 2 : esq + (dir - esq) * i / (n - 1f);
        }

        float yDe(double x) { return (float) (base - (base - topo) * (x - min) / Math.max(1e-9, max - min)); }

        @Override
        public boolean onTouchEvent(MotionEvent e) {
            if (v.length == 0) return false;
            if (e.getAction() == MotionEvent.ACTION_DOWN) getParent().requestDisallowInterceptTouchEvent(true);
            if (e.getAction() == MotionEvent.ACTION_DOWN || e.getAction() == MotionEvent.ACTION_MOVE) {
                int melhor = -1;
                float dist = Float.MAX_VALUE;
                for (int i = 0; i < v.length; i++) {
                    if (Double.isNaN(v[i])) continue;
                    float dd = Math.abs(xDe(i) - e.getX());
                    if (dd < dist) { dist = dd; melhor = i; }
                }
                if (melhor != sel) {
                    sel = melhor;
                    performHapticFeedback(android.view.HapticFeedbackConstants.CLOCK_TICK);
                    invalidate();
                }
                return true;
            }
            if (e.getAction() == MotionEvent.ACTION_UP || e.getAction() == MotionEvent.ACTION_CANCEL) {
                getParent().requestDisallowInterceptTouchEvent(false);
                return true;
            }
            return true;
        }

        @Override
        protected void onDraw(Canvas c) {
            float d = getResources().getDisplayMetrics().density;
            float w = getWidth(), h = getHeight();
            esq = 2 * d; dir = w - 40 * d; topo = 34 * d; base = h - 20 * d;
            min = Double.MAX_VALUE; max = -Double.MAX_VALUE;
            double soma = 0;
            int n = 0;
            for (double x : v) if (!Double.isNaN(x)) { min = Math.min(min, x); max = Math.max(max, x); soma += x; n++; }
            if (lo != null) for (int i = 0; i < v.length; i++) {
                if (!Double.isNaN(lo[i])) min = Math.min(min, lo[i]);
                if (!Double.isNaN(hi[i])) max = Math.max(max, hi[i]);
            }
            p.setTypeface(Tema.fNormal);
            p.setTextSize(10 * d);
            p.setColor(Tema.texto3);
            if (rot.length > 0) {
                p.setTextAlign(Paint.Align.LEFT);
                c.drawText(rot[0].split("–")[0], esq, h - 4 * d, p);
                p.setTextAlign(Paint.Align.RIGHT);
                String ult = rot[rot.length - 1];
                c.drawText(ult.contains("–") ? ult.split("–")[1] : ult, dir, h - 4 * d, p);
            }
            if (n == 0) {
                p.setTextAlign(Paint.Align.CENTER);
                p.setTextSize(13 * d);
                c.drawText(I18n.t("sem dados neste período"), w / 2, h / 2, p);
                return;
            }
            if (barras) min = 0;
            else {
                double folga = Math.max((max - min) * 0.15, Math.abs(max) * 0.02 + 0.5);
                boolean positivo = min >= 0;
                min -= folga;
                max += folga;
                if (positivo) min = Math.max(0, min);
            }
            if (max <= min) max = min + 1;
            // eixo: máximo e mínimo à direita
            p.setTextAlign(Paint.Align.LEFT);
            p.setColor(Tema.texto3);
            c.drawText(Health.num(max), dir + 6 * d, topo + 4 * d, p);
            c.drawText(Health.num(min), dir + 6 * d, base, p);
            p.setColor(Tema.linha);
            p.setStrokeWidth(Math.max(1, d / 2));
            c.drawLine(esq, base, dir, base, p);
            c.drawLine(esq, topo, dir, topo, p);
            // faixa ideal
            if (lo != null) {
                banda.reset();
                boolean aberto = false;
                int inicioSeg = -1;
                for (int i = 0; i <= v.length; i++) {
                    boolean ok = i < v.length && !Double.isNaN(lo[i]);
                    if (ok && !aberto) { inicioSeg = i; aberto = true; }
                    if (!ok && aberto) {
                        banda.moveTo(xDe(inicioSeg), yDe(hi[inicioSeg]));
                        for (int j = inicioSeg + 1; j < i; j++) banda.lineTo(xDe(j), yDe(hi[j]));
                        for (int j = i - 1; j >= inicioSeg; j--) banda.lineTo(xDe(j), yDe(lo[j]));
                        banda.close();
                        aberto = false;
                    }
                }
                p.setStyle(Paint.Style.FILL);
                p.setColor(Tema.comAlfa(Tema.RECUPERACAO, 0x2E));
                c.drawPath(banda, p);
            }
            // média tracejada
            if (!barras || lo == null) {
                double media = soma / n;
                float ym = yDe(media);
                p.setStyle(Paint.Style.STROKE);
                p.setColor(Tema.texto3);
                p.setStrokeWidth(d);
                p.setPathEffect(new android.graphics.DashPathEffect(new float[]{4 * d, 4 * d}, 0));
                c.drawLine(esq, ym, dir, ym, p);
                p.setPathEffect(null);
                p.setStyle(Paint.Style.FILL);
                c.drawText(Health.num(media), dir + 6 * d, ym - 3 * d < topo + 14 * d ? ym + 12 * d : ym - 3 * d, p);
            }
            p.setStyle(Paint.Style.FILL);
            if (barras) {
                float passo = (dir - esq) / v.length, larg = Math.max(2 * d, Math.min(passo * 0.62f, 22 * d));
                for (int i = 0; i < v.length; i++) {
                    double x = v[i];
                    float cx = xDe(i);
                    if (Double.isNaN(x) || x <= 0) {
                        p.setColor(Tema.trilho);
                        c.drawRoundRect(cx - larg / 2, base - 3 * d, cx + larg / 2, base, d, d, p);
                        continue;
                    }
                    p.setColor(sel < 0 || sel == i ? cor : Tema.comAlfa(cor, 0x70));
                    float y = Math.min(base - 3 * d, yDe(x));
                    c.drawRoundRect(cx - larg / 2, y, cx + larg / 2, base, Math.min(5 * d, larg / 2), Math.min(5 * d, larg / 2), p);
                }
            } else {
                linha.reset();
                boolean prim = true;
                for (int i = 0; i < v.length; i++) {
                    if (Double.isNaN(v[i])) continue;
                    if (prim) { linha.moveTo(xDe(i), yDe(v[i])); prim = false; } else linha.lineTo(xDe(i), yDe(v[i]));
                }
                p.setStyle(Paint.Style.STROKE);
                p.setStrokeWidth(2.4f * d);
                p.setStrokeJoin(Paint.Join.ROUND);
                p.setStrokeCap(Paint.Cap.ROUND);
                p.setColor(cor);
                c.drawPath(linha, p);
                p.setStyle(Paint.Style.FILL);
                if (v.length <= 31) for (int i = 0; i < v.length; i++) {
                    if (Double.isNaN(v[i])) continue;
                    p.setColor(Tema.cartao);
                    c.drawCircle(xDe(i), yDe(v[i]), 3.2f * d, p);
                    p.setColor(cor);
                    c.drawCircle(xDe(i), yDe(v[i]), 2f * d, p);
                }
            }
            // ponto escolhido
            if (sel >= 0 && sel < v.length && !Double.isNaN(v[sel])) {
                float x = xDe(sel), y = yDe(v[sel]);
                p.setColor(Tema.texto3);
                p.setStrokeWidth(d);
                c.drawLine(x, topo - 4 * d, x, base, p);
                if (!barras) {
                    p.setColor(Tema.cartao);
                    c.drawCircle(x, y, 6 * d, p);
                    p.setColor(cor);
                    c.drawCircle(x, y, 4 * d, p);
                }
                String txt = Fitness.valorTexto(v[sel], unidade) + "  ·  " + rot[sel];
                p.setTextSize(12 * d);
                p.setTypeface(Tema.fMedio);
                float tw = p.measureText(txt) + 16 * d;
                float bx = Math.max(0, Math.min(w - tw, x - tw / 2));
                p.setColor(Tema.botao);
                c.drawRoundRect(bx, 2 * d, bx + tw, 26 * d, 12 * d, 12 * d, p);
                p.setColor(Tema.textoBotao);
                p.setTextAlign(Paint.Align.LEFT);
                c.drawText(txt, bx + 8 * d, 18 * d, p);
            }
        }
    }
}

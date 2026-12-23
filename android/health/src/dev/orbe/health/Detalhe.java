package dev.orbe.health;

import android.graphics.Color;
import android.view.Gravity;
import android.view.View;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONObject;

import java.time.LocalDate;
import java.util.Locale;
import java.util.TreeMap;

// Tela cheia de uma nota (Recuperação, Sono, Esforço ou Energia): o anel
// grande, o histórico de 7/30 dias, o que influenciou e a explicação.
class Detalhe {
    final Health h;
    final int d;
    Dia dia;
    LinearLayout conteudo;
    boolean mudouDia;
    ScrollView rol;
    String tipo;

    Detalhe(Health h) {
        this.h = h;
        d = h.d;
        dia = h.diaTela();
    }

    void abrir(String tipo) {
        this.tipo = tipo;
        rol = new ScrollView(h);
        rol.setVerticalScrollBarEnabled(false);
        rol.setClipToPadding(false);
        rol.setBackground(Fundo.drawable(h));
        rol.setPadding(18 * d, h.topoInset + 8 * d, 18 * d, h.baixoInset + 28 * d);
        conteudo = new LinearLayout(h);
        conteudo.setOrientation(LinearLayout.VERTICAL);
        rol.addView(conteudo);
        preencher();

        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(-1, -1);
        h.raiz.addView(rol, lp);
        h.faixa.bringToFront();
        rol.setTranslationX(h.raiz.getWidth());
        rol.animate().translationX(0).setDuration(280).setInterpolator(new DecelerateInterpolator(2f)).start();
        h.detalheAberto = this;
    }

    void preencher() {
        LinearLayout c = conteudo;
        c.removeAllViews();
        FrameLayout topo = new FrameLayout(h);
        topo.addView(h.seletorDia(() -> { dia = h.diaTela(); mudouDia = true; preencher(); rol.scrollTo(0, 0); }), new FrameLayout.LayoutParams(-1, 44 * d));
        android.widget.ImageView voltar = h.botaoIcone(R.drawable.ic_voltar);
        voltar.setBackground(null);
        voltar.setContentDescription(I18n.t("Voltar"));
        voltar.setOnClickListener(v -> fechar());
        topo.addView(voltar, new FrameLayout.LayoutParams(44 * d, 44 * d));
        c.addView(topo);

        int cor = cor(), valor = valor();
        // a esfera do Pulsr no lugar do anel, com o número no meio
        Esfera a = new Esfera(h, tipo, valor);
        a.legenda = titulo().toUpperCase(I18n.local);
        a.numero = valor < 0 ? "—" : tipo.equals("esforco") ? Dia.e21(valor) : valor + "%";
        a.setContentDescription(titulo() + " " + a.numero);
        LinearLayout.LayoutParams ap = new LinearLayout.LayoutParams(300 * d, 300 * d);
        ap.gravity = Gravity.CENTER_HORIZONTAL;
        ap.topMargin = -20 * d;
        ap.bottomMargin = -40 * d;
        c.addView(a, ap);
        TextView frase = h.texto(frase(), 16, Tema.texto);
        frase.setTypeface(h.medio);
        frase.setGravity(Gravity.CENTER);
        frase.setPadding(10 * d, 14 * d, 10 * d, 0);
        c.addView(frase);
        TextView sub = h.texto(subtitulo(), 13, Tema.texto3);
        sub.setGravity(Gravity.CENTER);
        sub.setPadding(10 * d, 4 * d, 10 * d, 0);
        c.addView(sub);

        View ind = indicadores();
        if (ind != null) c.addView(ind, h.margem(16));
        c.addView(Tela.explicacao(h, orientacao(), "Perguntar ao Coach", () -> new Chat(h, null).abrir(perguntaCoach())), h.margem(12));
        c.addView(cartaoHistorico(), h.margem(12));
        switch (tipo) {
            case "recuperacao": recuperacao(c); break;
            case "sono": sono(c); break;
            case "esforco": esforco(c); break;
            default: energia(c);
        }
        c.addView(explicacao(), h.margem(12));
    }

    void fechar() {
        h.detalheAberto = null;
        if (mudouDia) h.mostrarHoje();
        View r = rol;
        r.animate().translationX(h.raiz.getWidth()).setDuration(220).withEndAction(() -> h.raiz.removeView(r)).start();
    }

    String titulo() {
        switch (tipo) {
            case "recuperacao": return I18n.t("Recuperação");
            case "sono": return I18n.t("Sono");
            case "esforco": return I18n.t("Esforço");
            default: return I18n.t("Energia e estresse");
        }
    }

    int cor() {
        switch (tipo) {
            case "recuperacao": return Tema.corRecuperacao(dia.recuperacao);
            case "sono": return Tema.SONO;
            case "esforco": return Tema.ESFORCO;
            default: return Tema.ENERGIA;
        }
    }

    int valor() {
        switch (tipo) {
            case "recuperacao": return dia.recuperacao;
            case "sono": return dia.sono;
            case "esforco": return dia.esforco;
            default: return dia.energia;
        }
    }

    String chave() {
        switch (tipo) {
            case "recuperacao": return "rec";
            case "sono": return "sono";
            case "esforco": return "esf";
            default: return "ene";
        }
    }

    String frase() {
        int v = valor();
        if (v < 0) return I18n.t("Sem dados suficientes hoje");
        switch (tipo) {
            case "recuperacao": return v >= 67 ? I18n.t("Corpo pronto para puxar") : v >= 34 ? I18n.t("Recuperação moderada") : I18n.t("Dia de pegar leve");
            case "sono": return v >= 85 ? I18n.t("Noite excelente") : v >= 70 ? I18n.t("Boa noite de sono") : v >= 50 ? I18n.t("Sono abaixo do ideal") : I18n.t("Noite ruim");
            case "esforco": return v < dia.alvoMin ? I18n.t("Abaixo do ideal para hoje") : v <= dia.alvoMax ? I18n.t("Na faixa ideal") : I18n.t("Acima do ideal para hoje");
            default: return v >= 70 ? I18n.t("Bateria cheia") : v >= 40 ? I18n.t("No meio do tanque") : v >= 20 ? I18n.t("Guardando energia") : I18n.t("Na reserva");
        }
    }

    String subtitulo() {
        switch (tipo) {
            case "recuperacao": return dia.diasDeDados < Dia.DIAS_CALIBRAR ? I18n.t("Aprendendo você: ") + Math.min(dia.diasDeDados + 1, Dia.DIAS_CALIBRAR) + I18n.t(" de ") + Dia.DIAS_CALIBRAR + I18n.t(" dias de histórico") : I18n.t("Comparada com os seus últimos 30 dias");
            case "sono": return dia.temSono ? Health.horas(dia.minDormindo) + I18n.t(" dormindo · ") + Dia.hora(dia.deitou) + " – " + Dia.hora(dia.levantou) : "";
            case "esforco": return I18n.t("Meta de esforço: ") + Dia.e21(dia.alvoMin) + " – " + Dia.e21(dia.alvoMax) + I18n.t(" (pela sua recuperação)");
            default: return dia.estresse >= 0 ? I18n.t("Estresse médio hoje: ") + Tela.dec(dia.estresse * 3 / 100.0) + " · " + Monitor.nivel(dia.estresse * 3 / 100.0) : I18n.t("Estresse: poucos dados em repouso ainda");
        }
    }

    // ---- indicadores do dia contra os 30 dias anteriores ----

    double media(String k) {
        if (h.historico == null) return Double.NaN;
        double s = 0;
        int n = 0;
        for (var e : h.historico.subMap(dia.alvo.minusDays(30), true, dia.alvo, false).entrySet()) {
            double v = e.getValue().optDouble(k, -1);
            if (v >= 0) { s += v; n++; }
        }
        return n == 0 ? Double.NaN : s / n;
    }

    double mediaSoma(String... ks) {
        double t = 0;
        for (String k : ks) { double v = media(k); if (Double.isNaN(v)) return v; t += v; }
        return t;
    }

    static int seta(double hoje, double base) {
        if (Double.isNaN(hoje) || Double.isNaN(base) || Math.abs(hoje - base) < 0.01) return 0;
        return hoje > base ? 1 : -1;
    }

    View indicadores() {
        LinearLayout k = h.cartao();
        k.setPadding(16 * d, 4 * d, 12 * d, 8 * d);
        switch (tipo) {
            case "recuperacao": {
                int sh = seta(dia.hrv.hoje, dia.hrv.base), sr = seta(dia.repouso.hoje, dia.repouso.base), sp = seta(dia.respiracao.hoje, dia.respiracao.base), ss = seta(dia.sono, media("sono"));
                k.addView(Tela.indicador(h, "Variabilidade (HRV)", dia.hrv.tem() ? Math.round(dia.hrv.hoje) + " ms" : "—", sh, sh > 0));
                k.addView(h.separador());
                k.addView(Tela.indicador(h, "Batimentos em repouso", dia.repouso.tem() ? Math.round(dia.repouso.hoje) + " bpm" : "—", sr, sr < 0));
                k.addView(h.separador());
                k.addView(Tela.indicador(h, "Frequência respiratória", dia.respiracao.tem() ? Tela.dec(dia.respiracao.hoje) + " rpm" : "—", sp, sp < 0));
                k.addView(h.separador());
                k.addView(Tela.indicador(h, "Nota de sono", dia.sono < 0 ? "—" : dia.sono + "%", ss, ss > 0));
                if (dia.pele.tem()) {
                    int sg = seta(dia.pele.hoje, dia.pele.base);
                    k.addView(h.separador());
                    k.addView(Tela.indicador(h, "Temperatura da pele", String.format(Locale.ROOT, "%+.1f °C", dia.pele.hoje), sg, sg < 0));
                }
                k.addView(legenda());
                return k;
            }
            case "sono":
                k.addView(fator("Horas vs. necessárias", dia.fatorHoras(), false));
                k.addView(h.separador());
                k.addView(fator("Regularidade do sono", dia.fatorRegularidade(), false));
                k.addView(h.separador());
                k.addView(fator("Eficiência do sono", dia.fatorEficiencia(), false));
                k.addView(h.separador());
                k.addView(fator("Estresse alto no sono", dia.fatorEstresseSono(), true));
                LinearLayout lg = new LinearLayout(h);
                lg.setPadding(0, 8 * d, 0, 4 * d);
                lg.setGravity(Gravity.CENTER);
                lg.addView(h.texto("▬ " + I18n.t("Ruim") + "    ", 11, Tela.RUIM));
                lg.addView(h.texto("▬ " + I18n.t("Suficiente") + "    ", 11, Tema.texto2));
                lg.addView(h.texto("▬ " + I18n.t("Ótimo"), 11, Tela.BOM));
                k.addView(lg);
                return k;
            case "esforco": {
                double z13 = dia.minZona[1] + dia.minZona[2] + dia.minZona[3], z45 = dia.minZona[4] + dia.minZona[5];
                long forca = 0;
                for (Dia.Treino tr : dia.treinos) if (tr.forca) forca += tr.minutos;
                int s1 = seta(z13, mediaSoma("z1", "z2", "z3")), s2 = seta(z45, mediaSoma("z4", "z5")), s4 = seta(dia.passos, media("passos"));
                k.addView(Tela.indicador(h, "Zonas 1 a 3", Health.horas(Math.round(z13)), s1, s1 > 0));
                k.addView(h.separador());
                k.addView(Tela.indicador(h, "Zonas 4 e 5", Health.horas(Math.round(z45)), s2, s2 > 0));
                k.addView(h.separador());
                k.addView(Tela.indicador(h, "Tempo de força", Health.horas(forca), 0, true));
                k.addView(h.separador());
                k.addView(Tela.indicador(h, "Passos", String.valueOf(dia.passos), s4, s4 > 0));
                k.addView(legenda());
                return k;
            }
            default:
                return null;
        }
    }

    View legenda() {
        TextView t = h.texto("▲▼  " + I18n.t(dia.ehHoje ? "Hoje vs. 30 dias anteriores" : "Este dia vs. 30 dias anteriores"), 11, Tema.texto3);
        t.setGravity(Gravity.CENTER);
        t.setPadding(0, 8 * d, 0, 4 * d);
        return t;
    }

    View fator(String nome, int v, boolean menorMelhor) {
        LinearLayout l = new LinearLayout(h);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(0, 12 * d, 4 * d, 12 * d);
        l.addView(Tela.nomeForte(h, nome), new LinearLayout.LayoutParams(0, -2, 1));
        int nivel = v < 0 ? -1 : menorMelhor ? (v <= 10 ? 2 : v <= 30 ? 1 : 0) : (v >= 85 ? 2 : v >= 70 ? 1 : 0);
        int[] cores = {Tela.RUIM, Tema.texto2, Tela.BOM};
        for (int i = 0; i < 3; i++) {
            View b = new View(h);
            b.setBackground(h.fundoCor(nivel == i ? cores[i] : Tema.trilho, 2));
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(16 * d, 3 * d);
            p.leftMargin = 2 * d;
            l.addView(b, p);
        }
        TextView x = h.texto(v < 0 ? "—" : v + "%", 15, Tema.texto);
        x.setTypeface(Tema.fSemi);
        x.setGravity(Gravity.END);
        l.addView(x, new LinearLayout.LayoutParams(50 * d, -2));
        return l;
    }

    String orientacao() {
        switch (tipo) {
            case "recuperacao":
                if (dia.recuperacao < 0) return I18n.t("Ainda sem dados suficientes para a recuperação de hoje.");
                return I18n.t(dia.recuperacao >= 67 ? "Você está no verde: o corpo aguenta um dia puxado." : dia.recuperacao >= 34 ? "Você está no amarelo: dá para treinar, com controle." : "Você está no vermelho: priorize descanso hoje.")
                    + " " + I18n.t(dia.ehHoje ? "Sua meta de esforço é " : "A meta de esforço foi ") + Dia.e21(dia.alvoMin) + " – " + Dia.e21(dia.alvoMax) + ".";
            case "sono": {
                if (!dia.temSono) return I18n.t("Sem sono registrado nesta noite.");
                int[] v = {dia.fatorHoras(), dia.fatorRegularidade(), dia.fatorEficiencia()};
                String[] n = {"as horas de sono", "a regularidade", "a eficiência"};
                int pior = -1;
                for (int i = 0; i < 3; i++) if (v[i] >= 0 && (pior < 0 || v[i] < v[pior])) pior = i;
                return I18n.t(dia.sono >= 85 ? "Sua noite foi ótima." : dia.sono >= 70 ? "Sua noite foi suficiente." : "Sua noite ficou abaixo do ideal.")
                    + (pior < 0 ? "" : " " + I18n.t("O que mais pode melhorar: ") + I18n.t(n[pior]) + ".")
                    + (dia.ehHoje ? " " + I18n.t("Esta noite, deite às ") + Planejador.deitar(dia) + "." : "");
            }
            case "esforco":
                if (!dia.ehHoje) return Dia.e21(dia.esforco) + I18n.t(" de 21. ") + I18n.t(dia.esforco < dia.alvoMin ? "Ficou abaixo da meta do dia." : dia.esforco <= dia.alvoMax ? "Ficou dentro da meta do dia." : "Passou da meta do dia.");
                return I18n.t("Hoje você está em ") + Dia.e21(dia.esforco) + I18n.t(" de 21. ")
                    + I18n.t(dia.esforco < dia.alvoMin ? "Ainda falta para a meta." : dia.esforco <= dia.alvoMax ? "Você está dentro da meta." : "Você passou da meta de hoje.");
            default:
                return I18n.t("A energia cai com o esforço e com o tempo em estresse.");
        }
    }

    String perguntaCoach() {
        switch (tipo) {
            case "recuperacao": return I18n.t("Explique a minha recuperação de hoje com os meus números.");
            case "sono": return I18n.t("Como foi o meu sono e o que devo mudar esta noite?");
            case "esforco": return I18n.t("Como devo atingir a minha meta de esforço hoje?");
            default: return I18n.t("Como está a minha energia hoje?");
        }
    }

    // ---- histórico 7 / 30 dias ----

    View cartaoHistorico() {
        LinearLayout c = h.cartao();
        LinearLayout cab = new LinearLayout(h);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = h.tituloCartao(I18n.t("Histórico"));
        t.setTypeface(h.medio);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        TextView sete = chip(I18n.t("7 dias")), trinta = chip(I18n.t("30 dias"));
        cab.addView(sete);
        LinearLayout.LayoutParams tp = new LinearLayout.LayoutParams(-2, -2);
        tp.leftMargin = 6 * d;
        cab.addView(trinta, tp);
        c.addView(cab);
        Barras b = new Barras(h, cor());
        if (tipo.equals("recuperacao")) b.corValor = x -> Tema.corRecuperacao((int) Math.round(x));
        c.addView(b, new LinearLayout.LayoutParams(-1, 150 * d));
        TextView media = h.texto("", 12, Tema.texto3);
        c.addView(media);
        Runnable[] mostrar = new Runnable[2];
        for (int k = 0; k < 2; k++) {
            int dias = k == 0 ? 7 : 30;
            mostrar[k] = () -> {
                double[] v = new double[dias];
                String[] rot = new String[dias];
                LocalDate hoje = LocalDate.now(Dia.FUSO);
                String[] sem = {"S", "T", "Q", "Q", "S", "S", "D"};
                double soma = 0;
                int n = 0;
                TreeMap<LocalDate, JSONObject> hist = h.historico;
                for (int i = 0; i < dias; i++) {
                    LocalDate dd = hoje.minusDays(dias - 1 - i);
                    JSONObject o = hist == null ? null : hist.get(dd);
                    int x = o == null ? -1 : o.optInt(chave(), -1);
                    double esc = tipo.equals("esforco") ? 0.21 : 1;
                    v[i] = x < 0 ? Double.NaN : x * esc;
                    if (x >= 0) { soma += x * esc; n++; }
                    rot[i] = dias == 7 ? sem[dd.getDayOfWeek().getValue() - 1] : String.valueOf(dd.getDayOfMonth());
                }
                b.definir(v, rot, tipo.equals("esforco") ? 21 : 100);
                media.setText(n == 0 ? I18n.t("Ainda sem dias anteriores") : tipo.equals("esforco") ? String.format(Locale.ROOT, I18n.t("Média de %d dias com dado: %.1f"), n, soma / n) : String.format(Locale.ROOT, I18n.t("Média de %d dias com dado: %.0f%%"), n, soma / n));
                pintarChip(sete, dias == 7);
                pintarChip(trinta, dias == 30);
            };
        }
        sete.setOnClickListener(v -> mostrar[0].run());
        trinta.setOnClickListener(v -> mostrar[1].run());
        mostrar[0].run();
        return c;
    }

    TextView chip(String s) {
        TextView t = h.texto(s, 12, Tema.texto2);
        t.setTypeface(h.medio);
        t.setPadding(12 * d, 6 * d, 12 * d, 6 * d);
        return t;
    }

    void pintarChip(TextView t, boolean sel) {
        t.setTextColor(sel ? Tema.textoBotao : Tema.texto2);
        t.setBackground(h.fundoCor(sel ? Tema.botao : Tema.trilho, 14));
    }

    // ---- recuperação ----

    void recuperacao(LinearLayout c) {
        LinearLayout k = h.cartao();
        TextView t = h.tituloCartao(I18n.t("O que influenciou"));
        t.setTypeface(h.medio);
        k.addView(t);
        k.addView(h.texto(I18n.t("Pontos acima ou abaixo de 55 (o ponto de partida)"), 12, Tema.texto3));
        k.addView(contrib(I18n.t("Variabilidade (HRV)"), valorSinal(dia.hrv, "ms"), dia.contribHrv), h.margem(14));
        k.addView(contrib(I18n.t("Frequência de repouso"), valorSinal(dia.repouso, "bpm"), dia.contribRepouso), h.margem(12));
        k.addView(contrib(I18n.t("Respiração"), valorSinal(dia.respiracao, "rpm"), dia.contribResp), h.margem(12));
        k.addView(contrib(I18n.t("Sono"), dia.sono >= 0 ? dia.sono + "%" : "—", dia.contribSono), h.margem(12));
        c.addView(k, h.margem(12));
        if (dia.ehHoje) c.addView(h.cartaoVitais(), h.margem(12));
    }

    static String valorSinal(Dia.Sinal s, String u) {
        if (!s.tem()) return "—";
        String v = Health.num(s.hoje) + " " + u;
        return Double.isNaN(s.base) ? v : v + I18n.t(" (média ") + Health.num(s.base) + ")";
    }

    // Barra que cresce do centro: verde para a direita (ajudou), vermelha para a esquerda (atrapalhou)
    View contrib(String nome, String valor, double pts) {
        LinearLayout l = new LinearLayout(h);
        l.setOrientation(LinearLayout.VERTICAL);
        LinearLayout lin = new LinearLayout(h);
        lin.addView(h.texto(nome, 14, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
        TextView p = h.texto(String.format(Locale.ROOT, "%+.0f", pts), 14, pts >= 0.5 ? Tema.RECUPERACAO : pts <= -0.5 ? Tema.VERMELHO : Tema.texto3);
        p.setTypeface(h.medio);
        lin.addView(p);
        l.addView(lin);
        l.addView(h.texto(valor, 12, Tema.texto3));
        FrameLayout trilho = new FrameLayout(h);
        trilho.setBackground(h.fundoCor(Tema.trilho, 4));
        View meio = new View(h);
        meio.setBackgroundColor(Tema.texto3);
        trilho.addView(meio, new FrameLayout.LayoutParams(Math.max(1, d), -1, Gravity.CENTER_HORIZONTAL));
        View barra = new View(h);
        barra.setBackground(h.fundoCor(pts >= 0 ? Tema.RECUPERACAO : Tema.VERMELHO, 4));
        trilho.addView(barra, new FrameLayout.LayoutParams(0, -1));
        trilho.post(() -> {
            int metade = trilho.getWidth() / 2;
            int w = (int) Math.round(metade * Math.min(1, Math.abs(pts) / 25.0));
            FrameLayout.LayoutParams bp = (FrameLayout.LayoutParams) barra.getLayoutParams();
            bp.width = w;
            bp.leftMargin = pts >= 0 ? metade : metade - w;
            barra.requestLayout();
        });
        LinearLayout.LayoutParams tp = new LinearLayout.LayoutParams(-1, 8 * d);
        tp.topMargin = 6 * d;
        l.addView(trilho, tp);
        return l;
    }

    // ---- sono ----

    void sono(LinearLayout c) {
        // esta noite
        if (dia.ehHoje) {
        LinearLayout k = h.cartao();
        TextView t = h.tituloCartao(I18n.t("Esta noite"));
        t.setTypeface(h.medio);
        k.addView(t);
        LinearLayout lin = new LinearLayout(h);
        lin.addView(h.numero(I18n.t("Precisa dormir"), Health.horas(dia.necessidadeSonoMin)), new LinearLayout.LayoutParams(0, -2, 1));
        lin.addView(h.numero(I18n.t("Deite às"), Planejador.deitar(dia)), new LinearLayout.LayoutParams(0, -2, 1));
        lin.addView(h.numero(I18n.t("Para acordar"), dia.horaAcordarRef), new LinearLayout.LayoutParams(0, -2, 1));
        k.addView(lin, h.margem(10));
        String porque = I18n.t("Base de 8h");
        if (dia.esforco >= 40) porque += I18n.t(", mais um pouco pelo esforço de hoje");
        if (dia.temSono && dia.minDormindo < 420) porque += I18n.t(", e parte do sono que ficou faltando ontem");
        TextView x = h.texto(porque + I18n.t(". Inclui 15 min para pegar no sono."), 12, Tema.texto3);
        x.setPadding(0, 10 * d, 0, 0);
        k.addView(x);
        k.setOnClickListener(v -> { if (h.telaAberta == null) { fechar(); new Planejador(h).abrir(); } });
        TextView abrePl = h.texto(I18n.t("Abrir o planejador") + "  →", 11, Tela.AZUL_LINK);
        abrePl.setPadding(0, 8 * d, 0, 0);
        k.addView(abrePl);
        c.addView(k, h.margem(12));
        }
        if (!dia.temSono) return;

        // pontos da nota
        LinearLayout p = h.cartao();
        TextView pt = h.tituloCartao(I18n.t("Como a nota foi formada"));
        pt.setTypeface(h.medio);
        p.addView(pt);
        p.addView(parte(I18n.t("Duração"), dia.ptsDuracao, 50, Health.horas(dia.minDormindo) + I18n.t(" de 8h")), h.margem(14));
        p.addView(parte(I18n.t("Eficiência"), dia.ptsEficiencia, 20,
            String.format(Locale.ROOT, "%.0f%% do tempo na cama dormindo", 100.0 * dia.minDormindo / Math.max(1, dia.minNaCama))), h.margem(12));
        p.addView(parte(I18n.t("Sono restaurador"), dia.ptsRestaurador, 20,
            String.format(Locale.ROOT, "%.0f%% em profundo + REM (ideal: 40%%+)", 100.0 * (dia.minProfundo + dia.minRem) / Math.max(1, dia.minDormindo))), h.margem(12));
        p.addView(parte(I18n.t("Despertares"), dia.ptsDespertares, 10, dia.despertares + (dia.despertares == 1 ? I18n.t(" vez acordado 5+ min") : I18n.t(" vezes acordado 5+ min"))), h.margem(12));
        c.addView(p, h.margem(12));

        // fases em %
        if (!dia.fases.isEmpty()) {
            LinearLayout f = h.cartao();
            TextView ft = h.tituloCartao(I18n.t("Fases"));
            ft.setTypeface(h.medio);
            f.addView(ft);
            Hipnograma hg = new Hipnograma(h);
            hg.definir(dia.fases, dia.deitou, dia.levantou);
            f.addView(hg, new LinearLayout.LayoutParams(-1, 110 * d));
            long tot = Math.max(1, dia.minDormindo + dia.minAcordado);
            f.addView(fase("REM", dia.minRem, tot, Tema.REM, I18n.t("ideal 20–25%")), h.margem(8));
            f.addView(fase(I18n.t("Leve"), dia.minLeve, tot, Tema.LEVE, I18n.t("ideal 45–55%")), h.margem(10));
            f.addView(fase(I18n.t("Profundo"), dia.minProfundo, tot, Tema.PROFUNDO, I18n.t("ideal 13–23%")), h.margem(10));
            f.addView(fase(I18n.t("Acordado"), dia.minAcordado, tot, Tema.ACORDADO, I18n.t("ideal até 5%")), h.margem(10));
            c.addView(f, h.margem(12));
        }

        // regularidade
        LinearLayout r = h.cartao();
        TextView rt = h.tituloCartao(I18n.t("Regularidade"));
        rt.setTypeface(h.medio);
        r.addView(rt);
        String reg = Double.isNaN(dia.regularidadeMin) ? I18n.t("Preciso de mais noites para medir o quanto o seu horário de deitar varia.")
            : I18n.t("Seu horário de deitar varia ±") + Math.round(dia.regularidadeMin) + I18n.t(" min nas últimas ") + dia.noitesRegularidade + I18n.t(" noites. ")
            + (dia.regularidadeMin <= 30 ? I18n.t("Ótimo: horários parecidos ajudam o corpo a recuperar.") : I18n.t("Tentar deitar sempre perto do mesmo horário melhora a recuperação."));
        TextView rx = h.texto(reg, 14, Tema.texto2);
        rx.setLineSpacing(0, 1.2f);
        rx.setPadding(0, 8 * d, 0, 0);
        r.addView(rx);
        c.addView(r, h.margem(12));
    }

    View parte(String nome, double pts, int max, String detalhe) {
        LinearLayout l = new LinearLayout(h);
        l.setOrientation(LinearLayout.VERTICAL);
        LinearLayout lin = new LinearLayout(h);
        lin.addView(h.texto(nome, 14, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
        TextView v = h.texto(Math.round(pts) + I18n.t(" de ") + max, 14, Tema.texto2);
        v.setTypeface(h.medio);
        lin.addView(v);
        l.addView(lin);
        l.addView(h.texto(detalhe, 12, Tema.texto3));
        l.addView(barraSimples(pts / max, Tema.SONO), barraParams());
        return l;
    }

    View fase(String nome, long min, long tot, int cor, String ideal) {
        LinearLayout l = new LinearLayout(h);
        l.setOrientation(LinearLayout.VERTICAL);
        LinearLayout lin = new LinearLayout(h);
        lin.addView(h.texto(nome, 14, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
        TextView v = h.texto(Health.horas(min) + " · " + Math.round(100.0 * min / tot) + "%", 14, Tema.texto2);
        v.setTypeface(h.medio);
        lin.addView(v);
        l.addView(lin);
        l.addView(h.texto(ideal, 12, Tema.texto3));
        l.addView(barraSimples(min / (double) tot, cor), barraParams());
        return l;
    }

    View barraSimples(double frac, int cor) {
        FrameLayout trilho = new FrameLayout(h);
        trilho.setBackground(h.fundoCor(Tema.trilho, 4));
        View b = new View(h);
        b.setBackground(h.fundoCor(cor, 4));
        trilho.addView(b, new FrameLayout.LayoutParams(0, -1));
        trilho.post(() -> {
            b.getLayoutParams().width = (int) Math.round(trilho.getWidth() * Math.max(0, Math.min(1, frac)));
            b.requestLayout();
        });
        return trilho;
    }

    LinearLayout.LayoutParams barraParams() {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, 8 * d);
        p.topMargin = 6 * d;
        return p;
    }

    // ---- esforço ----

    void esforco(LinearLayout c) {
        LinearLayout k = h.cartao();
        TextView t = h.tituloCartao(I18n.t("Batimentos hoje"));
        t.setTypeface(h.medio);
        k.addView(t);
        k.addView(h.texto(I18n.t("Média a cada 15 min · máx ") + (dia.fcMax > 0 ? dia.fcMax + I18n.t(" bpm") : "—") + I18n.t(" · repouso ") + Math.round(dia.repousoRef()) + I18n.t(" bpm"), 12, Tema.texto3));
        Curva cv = new Curva(h, Tema.ESFORCO);
        cv.definir(dia.fcBloco, Math.max(30, dia.repousoRef() - 15), dia.fcMaxIdade, dia.ehHoje ? dia.bloco(java.time.Instant.now()) : -1);
        LinearLayout.LayoutParams cp = new LinearLayout.LayoutParams(-1, 150 * d);
        cp.topMargin = 10 * d;
        k.addView(cv, cp);
        c.addView(k, h.margem(12));

        LinearLayout z = h.cartao();
        TextView zt = h.tituloCartao(I18n.t("Tempo em cada zona"));
        zt.setTypeface(h.medio);
        z.addView(zt);
        z.addView(h.texto(I18n.t("Pela reserva de batimentos (máx estimada ") + Math.round(dia.fcMaxIdade) + I18n.t(" bpm para ") + dia.idade + I18n.t(" anos)"), 12, Tema.texto3));
        String[] nomes = {"", I18n.t("Zona 1 · leve"), I18n.t("Zona 2 · moderada"), I18n.t("Zona 3 · aeróbica"), I18n.t("Zona 4 · forte"), I18n.t("Zona 5 · máxima")};
        int[] cores = {0, 0xFF9AD0FF, 0xFF5BC8A0, 0xFFF5C344, 0xFFFF8A3D, 0xFFFF5A5F};
        double maior = 1;
        for (int i = 1; i < 6; i++) maior = Math.max(maior, dia.minZona[i]);
        for (int i = 5; i >= 1; i--) {
            LinearLayout l = new LinearLayout(h);
            l.setOrientation(LinearLayout.VERTICAL);
            LinearLayout lin = new LinearLayout(h);
            lin.addView(h.texto(nomes[i], 14, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
            TextView v = h.texto(Health.horas(Math.round(dia.minZona[i])), 14, Tema.texto2);
            v.setTypeface(h.medio);
            lin.addView(v);
            l.addView(lin);
            l.addView(barraSimples(dia.minZona[i] / maior, cores[i]), barraParams());
            z.addView(l, h.margem(i == 5 ? 14 : 10));
        }
        c.addView(z, h.margem(12));
        if (!dia.ehHoje) return;
        c.addView(Forca.cartaoCargas(h, h.historico), h.margem(12));
        if (h.fonte != null) {
            // o cartão dos músculos se redesenha no lugar depois de marcar ou registrar um treino
            FrameLayout musculos = new FrameLayout(h);
            Runnable[] montar = new Runnable[1];
            montar[0] = () -> {
                musculos.removeAllViews();
                musculos.addView(Forca.cartaoMusculos(h, h.fonte, () -> { montar[0].run(); h.carregar(false); }));
            };
            montar[0].run();
            c.addView(musculos, h.margem(12));
        }
        c.addView(h.cartaoAtividade(), h.margem(12));
    }

    // ---- energia e estresse ----

    void energia(LinearLayout c) {
        int agora = dia.ehHoje ? dia.bloco(java.time.Instant.now()) : -1;
        LinearLayout k = h.cartao();
        TextView t = h.tituloCartao(I18n.t("Energia ao longo do dia"));
        t.setTypeface(h.medio);
        k.addView(t);
        k.addView(h.texto(I18n.t("Começou em ") + (dia.energiaInicio >= 0 ? dia.energiaInicio + "%" : "—") + I18n.t(" ao acordar"), 12, Tema.texto3));
        Curva cv = new Curva(h, Tema.ENERGIA);
        cv.definir(dia.energiaBloco, 0, 100, agora);
        LinearLayout.LayoutParams cp = new LinearLayout.LayoutParams(-1, 140 * d);
        cp.topMargin = 10 * d;
        k.addView(cv, cp);
        c.addView(k, h.margem(12));

        LinearLayout e = h.cartao();
        TextView et = h.tituloCartao(I18n.t("Estresse"));
        et.setTypeface(h.medio);
        e.addView(et);
        e.addView(h.texto(I18n.t("Batimento acima do seu repouso enquanto parado (sem exercício nem caminhada)"), 12, Tema.texto3));
        Curva ce = new Curva(h, Tema.VERMELHO);
        ce.definir(dia.estresseBloco, 0, 100, agora);
        LinearLayout.LayoutParams ep = new LinearLayout.LayoutParams(-1, 140 * d);
        ep.topMargin = 10 * d;
        e.addView(ce, ep);
        LinearLayout lin = new LinearLayout(h);
        lin.addView(h.numero(I18n.t("Média"), dia.estresse >= 0 ? dia.estresse + "%" : "—"), new LinearLayout.LayoutParams(0, -2, 1));
        lin.addView(h.numero(I18n.t("Estresse alto"), Health.horas(dia.minEstresseAlto)), new LinearLayout.LayoutParams(0, -2, 1));
        e.addView(lin, h.margem(10));
        c.addView(e, h.margem(12));
    }

    // ---- como é calculado ----

    View explicacao() {
        String s;
        switch (tipo) {
            case "recuperacao":
                s = I18n.t("Parte de 55 e soma ou tira pontos comparando a noite com a sua média dos últimos 30 dias: HRV acima da média soma, ")
                    + I18n.t("frequência de repouso e respiração acima da média tiram, e o sono da noite entra junto. Na primeira semana a comparação ")
                    + I18n.t("mistura valores de referência para a sua idade e vale menos, para não exagerar."); break;
            case "sono":
                s = I18n.t("Até 50 pontos pela duração (8h = cheio), 20 pela eficiência (tempo dormindo dentro do tempo na cama), ")
                    + I18n.t("20 pelo sono restaurador (profundo + REM, ideal 40% ou mais) e 10 por dormir sem acordar."); break;
            case "esforco":
                s = I18n.t("Cada minuto conta pontos pela zona de batimento (zona 1 = 1 ponto … zona 5 = 5 pontos), mais 2 pontos a cada mil passos. ")
                    + I18n.t("A nota vai de 0 a 21, sobe rápido no começo e devagar no fim, como o cansaço de verdade. A meta muda com a recuperação."); break;
            default:
                s = I18n.t("A energia começa o dia pela recuperação e pelo sono e vai baixando com o esforço e com o tempo em estresse. ")
                    + I18n.t("O estresse olha só os momentos parado: batimento bem acima do seu repouso sem estar se exercitando.");
        }
        LinearLayout k = h.cartao();
        TextView t = h.texto(I18n.t("Como é calculado"), 15, Tema.texto);
        t.setTypeface(h.medio);
        k.addView(t);
        TextView x = h.texto(s, 13, Tema.texto2);
        x.setLineSpacing(0, 1.25f);
        x.setPadding(0, 6 * d, 0, 0);
        k.addView(x);
        return k;
    }
}

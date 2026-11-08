package dev.orbe.health;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.view.Gravity;
import android.view.View;
import android.view.animation.DecelerateInterpolator;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;

import org.json.JSONArray;

import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

// As telas do Diário no formato de perguntas: sim ou não para cada hábito escolhido,
// a análise de impacto na recuperação (barras "atrapalha / ajuda") e a escolha dos hábitos.
class Journal {
    static final int AJUDA = 0xFF16DF97, ATRAPALHA = 0xFFFFA726;
    static final int NEUTRO = 2;      // abaixo disso (em %) a barra fica cinza

    final Health h;
    final Diario diario;
    final int d;

    Journal(Health h, Diario diario) { this.h = h; this.diario = diario; d = h.d; }

    // ---- a página ----

    void pagina(LinearLayout c) {
        LocalDate hoje = LocalDate.now(Dia.FUSO);
        LinearLayout nav = new LinearLayout(h);
        nav.setGravity(Gravity.CENTER_VERTICAL);
        nav.addView(seta("‹", diario.dia.isAfter(hoje.minusDays(30)), () -> { diario.dia = diario.dia.minusDays(1); h.diario.mostrar(c); }), new LinearLayout.LayoutParams(48 * d, 48 * d));
        LinearLayout meio = new LinearLayout(h);
        meio.setOrientation(LinearLayout.VERTICAL);
        meio.setGravity(Gravity.CENTER_HORIZONTAL);
        TextView nomeDia = h.texto(nomeDoDia(hoje), 24, Tema.texto);
        nomeDia.setTypeface(Tema.fSemi);
        nomeDia.setGravity(Gravity.CENTER);
        meio.addView(nomeDia);
        TextView progresso = h.texto("", 14, Tema.texto3);
        progresso.setGravity(Gravity.CENTER);
        meio.addView(progresso);
        nav.addView(meio, new LinearLayout.LayoutParams(0, -2, 1));
        nav.addView(seta("›", diario.dia.isBefore(hoje), () -> { diario.dia = diario.dia.plusDays(1); h.diario.mostrar(c); }), new LinearLayout.LayoutParams(48 * d, 48 * d));
        c.addView(nav, h.margem(12));

        List<String[]> perguntas = Diario.perguntas(h);
        diario.journal = this;
        if (!perguntas.isEmpty()) c.addView(cartaoRelato(c), h.margem(10));
        Map<String, List<String[]>> grupos = new LinkedHashMap<>();
        for (String[] x : perguntas) grupos.computeIfAbsent(x[4], k -> new ArrayList<>()).add(x);
        JSONArray respostas = Diario.ler(h, "diario.json").get(diario.dia);
        Runnable contar = () -> {
            JSONArray a = Diario.ler(h, "diario.json").get(diario.dia);
            int n = 0;
            for (String[] x : perguntas) if (Diario.resposta(a, x[0]) != 0) n++;
            progresso.setText(n + I18n.t(" de ") + perguntas.size() + I18n.t(" respondidas"));
        };
        contar.run();

        if (perguntas.isEmpty()) {
            LinearLayout k = h.cartao();
            k.addView(h.texto(I18n.t("Escolha os hábitos que você quer acompanhar."), 14, Tema.texto2));
            c.addView(k, h.margem(12));
        }
        for (Map.Entry<String, List<String[]>> g : grupos.entrySet()) {
            TextView rot = h.rotulo(g.getKey().toUpperCase(Locale.ROOT));
            rot.setPadding(6 * d, 16 * d, 0, 8 * d);
            c.addView(rot);
            LinearLayout k = h.cartao();
            k.setPadding(16 * d, 4 * d, 12 * d, 4 * d);
            for (String[] x : g.getValue()) {
                if (k.getChildCount() > 0) k.addView(h.separador());
                k.addView(linhaPergunta(x, Diario.resposta(respostas, x[0]), contar));
                if (Diario.detalheDe(x[0]) != null) k.addView(linhaDetalhe(x[0], respostas));
            }
            c.addView(k);
        }

        c.addView(cartaoHumor(c, respostas), h.margem(16));
        TextView gerenciar = h.texto(I18n.t("Escolher hábitos"), 14, Tema.texto);
        gerenciar.setTypeface(h.medio);
        gerenciar.setGravity(Gravity.CENTER);
        gerenciar.setPadding(0, 13 * d, 0, 13 * d);
        gerenciar.setBackground(h.fundoCor(Tema.trilho, 16));
        gerenciar.setOnClickListener(v -> { if (h.telaAberta == null) abrirEscolha(c); });
        c.addView(gerenciar, h.margem(12));
        c.addView(cartaoImpacto(), h.margem(12));
    }

    // ---- registrar contando ----

    LinearLayout paginaAtual;

    View cartaoRelato(LinearLayout c) {
        paginaAtual = c;
        LinearLayout k = h.cartao();
        k.setOrientation(LinearLayout.HORIZONTAL);
        k.setGravity(Gravity.CENTER_VERTICAL);
        k.setPadding(14 * d, 10 * d, 10 * d, 10 * d);
        k.addView(h.texto(I18n.t("Conte como foi o dia"), 14, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
        TextView falar = pilula(I18n.t("Falar")), escrever = pilula(I18n.t("Escrever"));
        pintarPilula(falar, false);
        pintarPilula(escrever, false);
        falar.setOnClickListener(v -> {
            android.content.Intent i = new android.content.Intent(android.speech.RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(android.speech.RecognizerIntent.EXTRA_LANGUAGE_MODEL, android.speech.RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                .putExtra(android.speech.RecognizerIntent.EXTRA_LANGUAGE, "pt-BR");
            try { h.startActivityForResult(i, Health.VOZ); }
            catch (Exception e) { android.widget.Toast.makeText(h, I18n.t("Este celular não tem reconhecimento de voz."), android.widget.Toast.LENGTH_LONG).show(); }
        });
        escrever.setOnClickListener(v -> {
            EditText campo = new EditText(h);
            campo.setHint(I18n.t("Ex.: tomei café às 16h e não bebi"));
            FrameLayout caixa = new FrameLayout(h);
            caixa.setPadding(22 * d, 8 * d, 22 * d, 0);
            caixa.addView(campo);
            new AlertDialog.Builder(h).setTitle(I18n.t("Conte como foi o dia")).setView(caixa)
                .setPositiveButton(I18n.t("Continuar"), (dl, w) -> interpretar(campo.getText().toString().trim()))
                .setNegativeButton(I18n.t("Cancelar"), null).show();
        });
        LinearLayout.LayoutParams p1 = new LinearLayout.LayoutParams(-2, 34 * d);
        p1.leftMargin = 8 * d;
        falar.setPadding(12 * d, 0, 12 * d, 0);
        escrever.setPadding(12 * d, 0, 12 * d, 0);
        k.addView(falar, p1);
        LinearLayout.LayoutParams p2 = new LinearLayout.LayoutParams(-2, 34 * d);
        p2.leftMargin = 6 * d;
        k.addView(escrever, p2);
        return k;
    }

    void interpretar(String relato) {
        if (relato.isEmpty()) return;
        if (h.ia.chave() == null) { android.widget.Toast.makeText(h, I18n.t("A IA ainda não tem a chave"), android.widget.Toast.LENGTH_LONG).show(); return; }
        android.widget.Toast.makeText(h, I18n.t("Lendo o que você contou…"), android.widget.Toast.LENGTH_SHORT).show();
        List<String[]> perguntas = Diario.perguntas(h);
        StringBuilder sb = new StringBuilder();
        for (String[] x : perguntas) sb.append(x[0]).append(" = ").append(x[3]).append('\n');
        LocalDate alvo = diario.dia;
        h.rede.execute(() -> {
            try {
                JSONArray r = h.ia.diarioTexto(relato, sb.toString()).getJSONArray("respostas");
                h.principal.post(() -> confirmar(perguntas, r, alvo));
            } catch (Exception e) {
                h.principal.post(() -> android.widget.Toast.makeText(h, I18n.t("Não consegui ler agora. Tente de novo."), android.widget.Toast.LENGTH_LONG).show());
            }
        });
    }

    // Nada é gravado antes de a pessoa confirmar o que a IA entendeu
    void confirmar(List<String[]> perguntas, JSONArray r, LocalDate alvo) {
        StringBuilder sb = new StringBuilder();
        List<Object[]> validas = new ArrayList<>();
        for (int i = 0; i < r.length(); i++) {
            org.json.JSONObject o = r.optJSONObject(i);
            for (String[] x : perguntas) if (o != null && x[0].equals(o.optString("id"))) {
                boolean sim = "sim".equals(o.optString("resposta"));
                validas.add(new Object[]{x[0], sim ? 1 : -1});
                sb.append(sim ? "✓  " : "✕  ").append(x[2]).append('\n');
            }
        }
        if (validas.isEmpty()) {
            android.widget.Toast.makeText(h, I18n.t("Não encontrei nenhum dos seus hábitos no que você contou."), android.widget.Toast.LENGTH_LONG).show();
            return;
        }
        new AlertDialog.Builder(h).setTitle(I18n.t("Entendi isto. Salvar?")).setMessage(sb.toString().trim())
            .setPositiveButton(I18n.t("Salvar"), (dl, w) -> {
                for (Object[] v : validas) Diario.definirResposta(h, alvo, (String) v[0], (Integer) v[1]);
                diario.modo = 0;
                diario.mostrar(h.paginas[3]);
            })
            .setNegativeButton(I18n.t("Cancelar"), null).show();
    }

    String nomeDoDia(LocalDate hoje) {
        if (diario.dia.equals(hoje)) return I18n.t("Hoje");
        if (diario.dia.equals(hoje.minusDays(1))) return I18n.t("Ontem");
        return Fitness.cap(diario.dia.format(DateTimeFormatter.ofPattern(I18n.ingles ? "EEE, MMM d" : "EEE, d 'de' MMM", I18n.local)));
    }

    TextView seta(String s, boolean ativa, Runnable ao) {
        TextView t = h.texto(s, 30, ativa ? Tema.texto : Tema.trilho);
        t.setGravity(Gravity.CENTER);
        t.setIncludeFontPadding(false);
        if (ativa) {
            t.setBackground(h.fundoCor(Tema.trilho, 24));
            t.setOnClickListener(v -> ao.run());
        }
        return t;
    }

    View linhaPergunta(String[] x, int valor, Runnable contar) {
        LinearLayout l = new LinearLayout(h);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(0, 10 * d, 0, 10 * d);
        TextView q = h.texto(x[3], 14, Tema.texto);
        l.addView(q, new LinearLayout.LayoutParams(0, -2, 1));
        TextView nao = pilula(I18n.t("Não")), sim = pilula(I18n.t("Sim"));
        int[] atual = {valor};
        Runnable pintar = () -> {
            pintarPilula(nao, atual[0] == -1);
            pintarPilula(sim, atual[0] == 1);
        };
        pintar.run();
        View.OnClickListener ao = v -> {
            int novo = v == sim ? 1 : -1;
            v.performHapticFeedback(android.view.HapticFeedbackConstants.KEYBOARD_TAP);
            Diario.responder(h, diario.dia, x[0], novo);
            atual[0] = atual[0] == novo ? 0 : novo;
            pintar.run();
            contar.run();
            if (Diario.detalheDe(x[0]) != null) {
                View dt = ((View) l.getParent()).findViewWithTag("det:" + x[0]);
                if (dt instanceof TextView) { dt.setVisibility(View.GONE); ((TextView) dt).setText(""); }
                if (atual[0] == 1) perguntarDetalhe(x[0], dt instanceof TextView ? (TextView) dt : null);
            }
        };
        nao.setOnClickListener(ao);
        sim.setOnClickListener(ao);
        LinearLayout.LayoutParams pn = new LinearLayout.LayoutParams(52 * d, 36 * d);
        pn.leftMargin = 10 * d;
        l.addView(nao, pn);
        LinearLayout.LayoutParams ps = new LinearLayout.LayoutParams(52 * d, 36 * d);
        ps.leftMargin = 6 * d;
        l.addView(sim, ps);
        return l;
    }

    // Linha "4 porções · Última porção: 16:00" embaixo da pergunta; tocar edita
    View linhaDetalhe(String id, JSONArray respostas) {
        String v = Diario.lerDetalhe(respostas, id);
        TextView t = h.texto(v == null ? "" : Diario.textoDetalhe(id, v), 12, Tela.AZUL_LINK);
        t.setTag("det:" + id);
        t.setPadding(0, 0, 0, 10 * d);
        t.setVisibility(v == null ? View.GONE : View.VISIBLE);
        t.setOnClickListener(x -> perguntarDetalhe(id, t));
        return t;
    }

    // Uma janela só, com a régua da quantidade (se houver) e a do horário
    void perguntarDetalhe(String id, TextView linha) {
        String[] x = Diario.detalheDe(id);
        boolean meias = "videogame".equals(id);        // horas de meia em meia
        String atual = Diario.lerDetalhe(Diario.ler(h, "diario.json").get(diario.dia), id);
        String[] partes = atual == null ? new String[]{"", ""} : atual.split("\\|", -1);
        int qtd = 1;
        try { if (!partes[0].isEmpty()) qtd = (int) Math.round(Double.parseDouble(partes[0]) * (meias ? 2 : 1)); else if (meias) qtd = 2; } catch (Exception ignored) { }
        int hora = Regua.minutos(java.time.LocalTime.now());
        try { if (partes.length > 1 && !partes[1].isEmpty()) hora = Regua.minutos(java.time.LocalTime.parse(partes[1])); } catch (Exception ignored) { }
        if (atual == null && "cafe_tarde".equals(id) && hora < 14 * 60) hora = 14 * 60;    // a pergunta é sobre depois das 14h
        Regua rh = Regua.horario(h, hora, 15);
        Regua rq = x[1] == null ? null : new Regua(h, 1, meias ? 16 : 10, 1, qtd, v -> quantidade(v, meias) + (meias ? "h" : ""));
        Regua[] reguas = rq == null ? new Regua[]{rh} : new Regua[]{rq, rh};
        String[] rotulos = rq == null ? new String[]{I18n.t(x[3])} : new String[]{I18n.t(x[1]), I18n.t(x[3])};
        Regua.dialogo(h, Diario.nomeDe(h, id), rotulos, reguas, () -> {
            String valor = (rq == null ? "" : quantidade(rq.valor, meias)) + "|" + Regua.hhmm(rh.valor);
            Diario.salvarDetalhe(h, diario.dia, id, valor);
            if (linha != null) { linha.setText(Diario.textoDetalhe(id, valor)); linha.setVisibility(View.VISIBLE); }
        });
    }

    static String quantidade(int v, boolean meias) {
        return !meias ? String.valueOf(v) : v % 2 == 0 ? String.valueOf(v / 2) : String.format(Locale.ROOT, "%.1f", v / 2.0);
    }

    TextView pilula(String s) {
        TextView t = h.texto(s, 13, Tema.texto2);
        t.setTypeface(h.medio);
        t.setGravity(Gravity.CENTER);
        return t;
    }

    void pintarPilula(TextView t, boolean marcada) {
        t.setTextColor(marcada ? Tema.textoBotao : Tema.texto2);
        t.setBackground(h.fundoCor(marcada ? Tema.botao : Tema.trilho, 14));
    }

    View cartaoHumor(LinearLayout c, JSONArray respostas) {
        LinearLayout k = h.cartao();
        LinearLayout hum = new LinearLayout(h);
        hum.setGravity(Gravity.CENTER_VERTICAL);
        hum.addView(h.texto(I18n.t("Humor"), 14, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
        int atual = Diario.humor(respostas);
        for (int i = 1; i <= 5; i++) {
            final int n = i;
            TextView r = h.texto(Diario.ROSTOS[i - 1], 20, Tema.texto);
            r.setGravity(Gravity.CENTER);
            r.setBackground(h.fundoCor(atual == i ? Tema.comAlfa(Tema.ENERGIA, 0x55) : Tema.trilho, 19));
            r.setAlpha(atual == 0 || atual == i ? 1f : 0.45f);
            r.setOnClickListener(v -> {
                v.performHapticFeedback(android.view.HapticFeedbackConstants.KEYBOARD_TAP);
                Diario.definirHumor(h, diario.dia, n);
                diario.mostrar(c);
            });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(38 * d, 38 * d);
            p.leftMargin = 5 * d;
            hum.addView(r, p);
        }
        k.addView(hum);
        return k;
    }

    // Prévia: os maiores impactos, ou quanto falta para o primeiro
    View cartaoImpacto() {
        LinearLayout k = h.cartao();
        LinearLayout cab = new LinearLayout(h);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = h.texto(I18n.t("Impacto na recuperação"), 16, Tema.texto);
        t.setTypeface(Tema.fSemi);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        cab.addView(h.texto(I18n.t("Ver tudo") + "  ›", 13, Tema.texto2));
        k.addView(cab);
        List<Diario.Efeito> l = efeitos();
        List<Diario.Efeito> prontos = prontos(l);
        double maior = maiorImpacto(prontos);
        if (prontos.isEmpty()) {
            TextView x = h.texto(I18n.t("Responda por alguns dias. Com ") + Diario.MINIMO + I18n.t(" respostas sim e ") + Diario.MINIMO
                + I18n.t(" não em um hábito, aparece aqui se ele ajuda ou atrapalha a sua recuperação."), 13, Tema.texto2);
            x.setLineSpacing(0, 1.2f);
            x.setPadding(0, 8 * d, 0, 0);
            k.addView(x);
        } else {
            for (int i = 0; i < Math.min(3, prontos.size()); i++) {
                // os extremos primeiro: o que mais ajuda e o que mais atrapalha
                Diario.Efeito e = i == 1 && prontos.size() > 1 ? prontos.get(prontos.size() - 1) : i == 2 ? prontos.get(1) : prontos.get(0);
                k.addView(linhaImpacto(e, maior, false), h.margem(10));
            }
        }
        k.setOnClickListener(v -> { if (h.telaAberta == null) abrirInsights(); });
        return k;
    }

    List<Diario.Efeito> efeitos() {
        return Diario.efeitos(h, h.historico != null ? h.historico : Health.historicoSalvo(h));
    }

    static List<Diario.Efeito> prontos(List<Diario.Efeito> l) {
        List<Diario.Efeito> p = new ArrayList<>();
        for (Diario.Efeito e : l) if (e.pronto) p.add(e);
        return p;
    }

    static double maiorImpacto(List<Diario.Efeito> l) {
        double m = 10;
        for (Diario.Efeito e : l) m = Math.max(m, Math.abs(e.impacto));
        return m;
    }

    View linhaImpacto(Diario.Efeito e, double maior, boolean novo) {
        LinearLayout l = new LinearLayout(h);
        l.setOrientation(LinearLayout.VERTICAL);
        LinearLayout cima = new LinearLayout(h);
        cima.setGravity(Gravity.CENTER_VERTICAL);
        if (novo) {
            TextView n = h.texto(I18n.t("NOVO"), 10, Tema.AZUL);
            n.setTypeface(Tema.fSemi);
            n.setLetterSpacing(0.08f);
            n.setPadding(7 * d, 3 * d, 7 * d, 3 * d);
            n.setBackground(h.fundoCor(Tema.comAlfa(Tema.AZUL, 0x2A), 6));
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-2, -2);
            p.rightMargin = 8 * d;
            cima.addView(n, p);
        }
        TextView nome = h.texto(e.nome.toUpperCase(Locale.ROOT), 12, Tema.texto);
        nome.setTypeface(Tema.fSemi);
        nome.setLetterSpacing(0.07f);
        nome.setSingleLine(true);
        nome.setEllipsize(android.text.TextUtils.TruncateAt.END);
        cima.addView(nome, new LinearLayout.LayoutParams(0, -2, 1));
        long pct = Math.round(e.impacto);
        int cor = Math.abs(e.impacto) < NEUTRO ? Tema.texto3 : Tema.tinta(e.impacto > 0 ? AJUDA : ATRAPALHA);
        TextView v = h.texto(String.format(Locale.ROOT, "%+d%%", pct), 15, cor);
        v.setTypeface(Tema.fSemi);
        cima.addView(v);
        l.addView(cima);
        LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-1, 18 * d);
        bp.topMargin = 6 * d;
        l.addView(new Barra(h, e.impacto / maior, Math.abs(e.impacto) < NEUTRO), bp);
        return l;
    }

    // Trilho hachurado com um ponto no meio; a barra sai para a esquerda (atrapalha) ou para a direita (ajuda)
    static final class Barra extends View {
        final double frac;
        final boolean neutra;
        final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        final Path clip = new Path();
        final RectF r = new RectF();

        Barra(Context c, double frac, boolean neutra) {
            super(c);
            this.frac = Math.max(-1, Math.min(1, frac));
            this.neutra = neutra;
        }

        @Override protected void onDraw(Canvas g) {
            float dp = getResources().getDisplayMetrics().density, w = getWidth(), cy = getHeight() / 2f, alt = 8 * dp;
            r.set(0, cy - alt / 2, w, cy + alt / 2);
            clip.reset();
            clip.addRoundRect(r, alt / 2, alt / 2, Path.Direction.CW);
            g.save();
            g.clipPath(clip);
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeWidth(1.5f * dp);
            p.setColor(Tema.trilho);
            for (float x = -alt; x < w + alt; x += 5 * dp) g.drawLine(x, cy + alt / 2, x + alt, cy - alt / 2, p);
            g.restore();
            float meio = w / 2, ponto = 7 * dp, fim = meio + (frac < 0 ? -1 : 1) * (ponto + 3 * dp + (float) Math.abs(frac) * (w / 2 - ponto - 3 * dp));
            p.setStyle(Paint.Style.FILL);
            p.setColor(neutra ? Tema.texto3 : frac > 0 ? AJUDA : ATRAPALHA);
            r.set(Math.min(meio, fim), cy - alt / 2, Math.max(meio, fim), cy + alt / 2);
            g.drawRoundRect(r, 2 * dp, 2 * dp, p);
            p.setColor(Tema.escuro ? 0xFF0B0B0D : 0xFF16161A);
            g.drawCircle(meio, cy, 7 * dp, p);
            p.setColor(0xFFFFFFFF);
            g.drawCircle(meio, cy, 2.5f * dp, p);
        }
    }

    // ---- telas cheias ----

    LinearLayout abrirTela(String titulo, ScrollView[] guarda) {
        ScrollView rol = new ScrollView(h);
        guarda[0] = rol;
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
        voltar.setOnClickListener(v -> h.telaAberta.run());
        topo.addView(voltar, new LinearLayout.LayoutParams(44 * d, 44 * d));
        TextView t = h.tituloTopo(titulo);
        t.setPadding(14 * d, 0, 0, 0);
        topo.addView(t);
        c.addView(topo);
        h.raiz.addView(rol, new FrameLayout.LayoutParams(-1, -1));
        h.faixa.bringToFront();
        rol.setTranslationX(h.raiz.getWidth());
        rol.animate().translationX(0).setDuration(280).setInterpolator(new DecelerateInterpolator(2f)).start();
        return c;
    }

    void fecharTela(View rol, Runnable depois) {
        h.telaAberta = null;
        rol.animate().translationX(h.raiz.getWidth()).setDuration(220).withEndAction(() -> h.raiz.removeView(rol)).start();
        if (depois != null) depois.run();
    }

    void abrirInsights() {
        ScrollView[] rol = new ScrollView[1];
        LinearLayout c = abrirTela(I18n.t("Insights do diário"), rol);
        h.telaAberta = () -> fecharTela(rol[0], null);
        TextView at = h.rotulo(I18n.t("ATUALIZADO TODO DIA"));
        at.setPadding(2 * d, 18 * d, 0, 0);
        c.addView(at);
        TextView tt = h.texto(I18n.t("Impacto na recuperação"), 21, Tema.texto);
        tt.setTypeface(Tema.fSemi);
        tt.setPadding(2 * d, 6 * d, 0, 4 * d);
        c.addView(tt);
        TextView sub = h.texto(I18n.t("Como cada hábito se relacionou com a sua recuperação do dia seguinte nos últimos 90 dias. Toque em um hábito para ver os detalhes."), 13, Tema.texto2);
        sub.setLineSpacing(0, 1.2f);
        sub.setPadding(2 * d, 0, 0, 0);
        c.addView(sub);

        List<Diario.Efeito> todos = efeitos(), prontos = prontos(todos);
        double maior = maiorImpacto(prontos);
        if (!prontos.isEmpty()) {
            LinearLayout esc = new LinearLayout(h);
            esc.setGravity(Gravity.CENTER_VERTICAL);
            esc.setPadding(2 * d, 18 * d, 2 * d, 0);
            TextView a = h.texto("▼  " + I18n.t("ATRAPALHA"), 11, Tema.tinta(ATRAPALHA));
            a.setTypeface(Tema.fSemi);
            a.setLetterSpacing(0.1f);
            esc.addView(a, new LinearLayout.LayoutParams(0, -2, 1));
            TextView m = h.texto(I18n.t("% IMPACTO"), 11, Tema.texto);
            m.setTypeface(Tema.fSemi);
            m.setLetterSpacing(0.1f);
            m.setGravity(Gravity.CENTER);
            esc.addView(m, new LinearLayout.LayoutParams(0, -2, 1));
            TextView b = h.texto(I18n.t("AJUDA") + "  ▲", 11, Tema.tinta(AJUDA));
            b.setTypeface(Tema.fSemi);
            b.setLetterSpacing(0.1f);
            b.setGravity(Gravity.END);
            esc.addView(b, new LinearLayout.LayoutParams(0, -2, 1));
            c.addView(esc);
            Set<String> vistos = new HashSet<>(Diario.prefs(h).getStringSet("journal_vistos", new HashSet<>()));
            boolean primeiraVez = vistos.isEmpty();
            for (Diario.Efeito e : prontos) {
                LinearLayout k = h.cartao();
                k.setPadding(14 * d, 12 * d, 14 * d, 10 * d);
                k.addView(linhaImpacto(e, maior, !primeiraVez && !vistos.contains(e.id)));
                k.setOnClickListener(v -> detalhes(e));
                c.addView(k, h.margem(8));
                vistos.add(e.id);
            }
            Diario.prefs(h).edit().putStringSet("journal_vistos", vistos).apply();
        }

        List<Diario.Efeito> faltando = new ArrayList<>(todos);
        faltando.removeAll(prontos);
        if (!faltando.isEmpty() || prontos.isEmpty()) {
            TextView r = h.rotulo(I18n.t("AINDA COLETANDO"));
            r.setPadding(6 * d, 20 * d, 0, 8 * d);
            c.addView(r);
            LinearLayout k = h.cartao();
            if (faltando.isEmpty()) k.addView(h.texto(I18n.t("Responda as perguntas de hoje para começar."), 14, Tema.texto2));
            for (Diario.Efeito e : faltando) {
                if (k.getChildCount() > 0) k.addView(h.separador());
                LinearLayout l = new LinearLayout(h);
                l.setGravity(Gravity.CENTER_VERTICAL);
                l.setPadding(0, 10 * d, 0, 10 * d);
                l.addView(h.texto(e.nome, 14, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
                l.addView(h.texto(I18n.t("faltam ") + Math.max(0, Diario.MINIMO - e.com) + I18n.t(" sim · ") + Math.max(0, Diario.MINIMO - e.sem) + I18n.t(" não"), 12, Tema.texto3));
                k.addView(l);
            }
            c.addView(k);
        }
        TextView nota = h.texto(I18n.t("Mostra associações, não causas: outras coisas podem ter acontecido nos mesmos dias."), 12, Tema.texto3);
        nota.setLineSpacing(0, 1.2f);
        nota.setPadding(4 * d, 14 * d, 4 * d, 0);
        c.addView(nota);
    }

    void detalhes(Diario.Efeito e) {
        String m = String.format(Locale.ROOT, "%s: %.0f%%  (%d %s)\n%s: %.0f%%  (%d %s)\n\n%s: %+.0f %s",
            I18n.t("Recuperação com o hábito"), e.recCom, e.com, I18n.t("dias"),
            I18n.t("Recuperação sem o hábito"), e.recSem, e.sem, I18n.t("dias"),
            I18n.t("Nota de sono"), e.sono, I18n.t("pontos"));
        new AlertDialog.Builder(h).setTitle(e.nome).setMessage(m).setPositiveButton(I18n.t("Fechar"), null).show();
    }

    void abrirEscolha(LinearLayout pagina) {
        ScrollView[] rol = new ScrollView[1];
        LinearLayout c = abrirTela(I18n.t("Escolher hábitos"), rol);
        h.telaAberta = () -> fecharTela(rol[0], () -> diario.mostrar(pagina));
        TextView sub = h.texto(I18n.t("Acompanhar até uns 10 hábitos por vez deixa os resultados mais claros e o diário mais rápido. Para apagar um hábito seu, toque nele e segure."), 13, Tema.texto2);
        sub.setLineSpacing(0, 1.2f);
        sub.setPadding(2 * d, 14 * d, 0, 0);
        c.addView(sub);
        LinearLayout lista = new LinearLayout(h);
        lista.setOrientation(LinearLayout.VERTICAL);
        c.addView(lista);
        preencherEscolha(lista);
    }

    void preencherEscolha(LinearLayout c) {
        c.removeAllViews();
        Set<String> ativos = Diario.ativos(h);
        Map<String, List<String[]>> grupos = new LinkedHashMap<>();
        List<String[]> meus = Diario.meus(h);
        if (!meus.isEmpty()) grupos.put(I18n.t("Meus hábitos"), meus);
        for (String[] x : Diario.HABITOS) grupos.computeIfAbsent(x[4], k -> new ArrayList<>()).add(x);
        TextView novo = h.botao(I18n.t("Criar meu hábito"));
        novo.setOnClickListener(v -> criarHabito(c));
        c.addView(novo, h.margem(14));
        for (Map.Entry<String, List<String[]>> g : grupos.entrySet()) {
            TextView r = h.rotulo(g.getKey().toUpperCase(Locale.ROOT));
            r.setPadding(6 * d, 18 * d, 0, 8 * d);
            c.addView(r);
            LinearLayout k = h.cartao();
            k.setPadding(16 * d, 2 * d, 14 * d, 2 * d);
            for (String[] x : g.getValue()) {
                if (k.getChildCount() > 0) k.addView(h.separador());
                LinearLayout l = new LinearLayout(h);
                l.setGravity(Gravity.CENTER_VERTICAL);
                l.setPadding(0, 8 * d, 0, 8 * d);
                l.addView(h.texto(x[2], 14, Tema.texto), new LinearLayout.LayoutParams(0, -2, 1));
                Switch sw = new Switch(h);
                sw.setChecked(ativos.contains(x[0]));
                sw.setThumbTintList(new android.content.res.ColorStateList(new int[][]{{android.R.attr.state_checked}, {}}, new int[]{0xFFFFFFFF, 0xFFB0B0B8}));
                sw.setTrackTintList(new android.content.res.ColorStateList(new int[][]{{android.R.attr.state_checked}, {}}, new int[]{Tema.RECUPERACAO, Tema.trilho}));
                sw.setOnCheckedChangeListener((b, on) -> Diario.definirAtivo(h, x[0], on));
                l.addView(sw);
                l.setOnClickListener(v -> sw.toggle());
                if (x[0].startsWith("meu_")) l.setOnLongClickListener(v -> { apagarHabito(c, x); return true; });
                k.addView(l);
            }
            c.addView(k);
        }
    }

    // As respostas antigas ficam no diário, mas o hábito some das perguntas e dos insights
    void apagarHabito(LinearLayout lista, String[] x) {
        new AlertDialog.Builder(h).setTitle(x[2]).setMessage(I18n.t("Apagar este hábito?"))
            .setPositiveButton(I18n.t("Apagar"), (dl, w) -> { Diario.apagarMeu(h, x[0]); preencherEscolha(lista); })
            .setNegativeButton(I18n.t("Cancelar"), null).show();
    }

    void criarHabito(LinearLayout lista) {
        EditText campo = new EditText(h);
        campo.setSingleLine(true);
        campo.setHint(I18n.t("Ex.: Estudou inglês à noite"));
        FrameLayout caixa = new FrameLayout(h);
        caixa.setPadding(22 * d, 8 * d, 22 * d, 0);
        caixa.addView(campo);
        new AlertDialog.Builder(h).setTitle(I18n.t("Criar meu hábito")).setView(caixa)
            .setPositiveButton(I18n.t("Salvar"), (dl, w) -> {
                String n = campo.getText().toString().trim();
                if (n.isEmpty()) return;
                Diario.criarMeu(h, n);
                preencherEscolha(lista);
            })
            .setNegativeButton(I18n.t("Cancelar"), null).show();
    }
}

package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.os.Handler;
import android.os.Looper;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.Instant;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;
import java.util.Locale;
import java.util.TreeMap;

// Cardio: minutos em cada zona semana a semana, recordes dos treinos (guardados
// em files/treinos.json para não sumirem com o Health Connect), rotinas guiadas
// com cronômetro e o plano de cardio da IA.
class Cardio {
    static final int[] CORES_ZONA = {0, 0xFF9AD0FF, 0xFF5BC8A0, 0xFFF5C344, 0xFFFF8A3D, 0xFFFF5A5F};
    static final String[] NOMES_ZONA = {"", I18n.t("Zona 1"), I18n.t("Zona 2"), I18n.t("Zona 3"), I18n.t("Zona 4"), I18n.t("Zona 5")};

    // ---- treinos guardados ----

    static JSONObject ler(Context c) {
        try {
            File f = new File(c.getFilesDir(), "treinos.json");
            if (f.exists()) return new JSONObject(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
        return new JSONObject();
    }

    static void guardar(Context c, List<Dia.Treino> l) {
        if (l.isEmpty()) return;
        JSONObject o = ler(c);
        try {
            for (Dia.Treino t : l) {
                o.put(String.valueOf(t.id), new JSONObject().put("nome", t.nome).put("min", t.minutos).put("dist", Math.round(t.distanciaM))
                    .put("passos", t.passos).put("fcm", t.fcMedia).put("fcx", t.fcMax).put("esf", t.esforco).put("forca", t.forca)
                    .put("z", new JSONArray().put(Math.round(t.minZona[1])).put(Math.round(t.minZona[2])).put(Math.round(t.minZona[3]))
                        .put(Math.round(t.minZona[4])).put(Math.round(t.minZona[5])))
                    .put("q1", t.queda1).put("q2", t.queda2).put("fc", fcCompacta(t.fcMinuto))
                    .put("mov", t.minMovimento).put("km", new JSONArray(t.parciaisSeg)));
            }
            Files.write(new File(c.getFilesDir(), "treinos.json").toPath(), o.toString().getBytes(StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
    }

    // Batimentos por minuto do treino (0 = sem medida), para o detalhe continuar depois que o Health Connect apagar
    static JSONArray fcCompacta(double[] v) {
        JSONArray a = new JSONArray();
        if (v != null) for (double x : v) a.put(Double.isNaN(x) ? 0 : (int) Math.round(x));
        return a;
    }

    // Lista do mais novo para o mais antigo: {início ms, objeto}
    static List<Object[]> treinos(Context c) {
        JSONObject o = ler(c);
        List<Object[]> l = new ArrayList<>();
        for (Iterator<String> it = o.keys(); it.hasNext(); ) {
            String k = it.next();
            l.add(new Object[]{Long.parseLong(k), o.optJSONObject(k)});
        }
        l.sort((a, b) -> Long.compare((Long) b[0], (Long) a[0]));
        return l;
    }

    // min/km (só para treinos com 800 m ou mais)
    static double ritmo(JSONObject t) {
        double km = t.optDouble("dist", 0) / 1000;
        return km >= 0.8 ? t.optDouble("min") / km : Double.NaN;
    }

    static String ritmoTexto(double r) {
        if (Double.isNaN(r)) return "—";
        int m = (int) r, s = (int) Math.round((r - m) * 60);
        if (s == 60) { m++; s = 0; }
        return m + ":" + String.format(Locale.ROOT, "%02d", s) + I18n.t(" /km");
    }

    static String km(double metros) {
        return metros >= 1000 ? String.format(Dados.BR, "%.2f km", metros / 1000) : Math.round(metros) + I18n.t(" m");
    }

    // ---- rotinas guiadas: {nome, descrição, etapas "nome|minutos|zona;…"} ----

    static final String[][] ROTINAS = {
        {I18n.t("Zona 2 · 40 min"), I18n.t("Base aeróbica: conversa fluida o tempo todo. A que mais melhora o coração a longo prazo."),
            "Aquecimento|5|1;Zona 2 contínua|30|2;Desaquecimento|5|1"},
        {I18n.t("Caminhada rápida · 30 min"), I18n.t("Passo firme, respirando mais forte mas ainda dá para falar frases curtas."),
            "Aquecimento|5|1;Caminhada rápida|20|3;Desaquecimento|5|1"},
        {I18n.t("Intervalado 4×4"), I18n.t("4 blocos de 4 min fortes (subida ou passo bem rápido) com 3 min leves. Melhora o VO₂ máx."),
            "Aquecimento|8|1;Forte|4|4;Leve|3|2;Forte|4|4;Leve|3|2;Forte|4|4;Leve|3|2;Forte|4|4;Desaquecimento|5|1"},
        {I18n.t("Pirâmide · 25 min"), I18n.t("Sobe e desce a intensidade a cada poucos minutos. Bom para quebrar a rotina."),
            "Aquecimento|5|1;Moderado|3|2;Firme|3|3;Forte|2|4;Firme|3|3;Moderado|3|2;Desaquecimento|6|1"},
        {I18n.t("Recuperação · 20 min"), I18n.t("Para dias de recuperação baixa: só movimento leve para soltar o corpo."),
            "Caminhada leve|20|1"},
    };

    // ---- a tela ----

    final Health h;
    final int d;
    ScrollView rol;

    Cardio(Health h) { this.h = h; d = h.d; }

    void abrir() {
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
        TextView t = h.tituloCartao(I18n.t("Cardio"));
        t.setTypeface(Tema.fSemi);
        t.setPadding(14 * d, 0, 0, 0);
        topo.addView(t);
        c.addView(topo);

        c.addView(cartaoZonas(), h.margem(16));
        c.addView(cartaoRecordes(), h.margem(12));
        c.addView(cartaoRotinas(), h.margem(12));
        c.addView(cartaoTreinos(), h.margem(12));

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

    // Minutos por zona das últimas 8 semanas (segunda a domingo), barras empilhadas
    View cartaoZonas() {
        LinearLayout k = h.cartao();
        TextView t = h.tituloCartao(I18n.t("Zonas por semana"));
        t.setTypeface(h.medio);
        k.addView(t);
        LocalDate hoje = LocalDate.now(Dia.FUSO), seg = hoje.minusDays(hoje.getDayOfWeek().getValue() - 1);
        double[][] z = new double[8][6];
        String[] rot = new String[8];
        TreeMap<LocalDate, JSONObject> hist = h.historico;
        for (int s = 0; s < 8; s++) {
            LocalDate ini = seg.minusWeeks(7 - s);
            rot[s] = ini.format(DateTimeFormatter.ofPattern("dd/MM"));
            for (int i = 0; i < 7; i++) {
                JSONObject o = hist == null ? null : hist.get(ini.plusDays(i));
                if (o != null) for (int zz = 1; zz < 6; zz++) z[s][zz] += o.optDouble("z" + zz, 0);
            }
        }
        double semana2 = z[7][2] + z[7][3] + z[7][4] + z[7][5];
        int meta = Ajustes.cardioMetaMin(h);
        k.addView(h.texto(String.format(Locale.ROOT, I18n.t("Esta semana: %.0f de %d min em zona 2 ou acima"), semana2, meta), 12, Tema.texto3));
        Empilhadas g = new Empilhadas(h);
        g.definir(z, rot);
        LinearLayout.LayoutParams gp = new LinearLayout.LayoutParams(-1, 170 * d);
        gp.topMargin = 12 * d;
        k.addView(g, gp);
        LinearLayout leg = new LinearLayout(h);
        for (int zz = 1; zz < 6; zz++) {
            LinearLayout l = new LinearLayout(h);
            l.setGravity(Gravity.CENTER_VERTICAL);
            View p = new View(h);
            p.setBackground(h.fundoCor(CORES_ZONA[zz], 3));
            l.addView(p, new LinearLayout.LayoutParams(8 * d, 8 * d));
            l.addView(h.texto(I18n.t(" Z") + zz, 11, Tema.texto3));
            leg.addView(l, new LinearLayout.LayoutParams(0, -2, 1));
        }
        k.addView(leg, h.margem(8));
        // barra de progresso da meta de 150 min
        FrameLayout trilho = new FrameLayout(h);
        trilho.setBackground(h.fundoCor(Tema.trilho, 5));
        View b = new View(h);
        b.setBackground(h.fundoCor(Tema.RECUPERACAO, 5));
        trilho.addView(b, new FrameLayout.LayoutParams(0, -1));
        double frac = Math.min(1, semana2 / meta);
        trilho.post(() -> { b.getLayoutParams().width = (int) Math.round(trilho.getWidth() * frac); b.requestLayout(); });
        LinearLayout.LayoutParams tp = new LinearLayout.LayoutParams(-1, 10 * d);
        tp.topMargin = 12 * d;
        k.addView(trilho, tp);
        return k;
    }

    View cartaoRecordes() {
        LinearLayout k = h.cartao();
        TextView t = h.tituloCartao(I18n.t("Recordes"));
        t.setTypeface(h.medio);
        k.addView(t);
        List<Object[]> l = treinos(h);
        Object[] dist = null, longo = null, rapido = null, esforco = null;
        for (Object[] x : l) {
            JSONObject o = (JSONObject) x[1];
            if (o.optBoolean("forca")) continue;
            if (dist == null || o.optDouble("dist") > ((JSONObject) dist[1]).optDouble("dist")) dist = x;
            if (longo == null || o.optDouble("min") > ((JSONObject) longo[1]).optDouble("min")) longo = x;
            double r = ritmo(o);
            if (!Double.isNaN(r) && (rapido == null || r < ritmo((JSONObject) rapido[1]))) rapido = x;
            if (esforco == null || o.optInt("esf") > ((JSONObject) esforco[1]).optInt("esf")) esforco = x;
        }
        if (l.isEmpty()) {
            k.addView(h.texto(I18n.t("Os recordes aparecem conforme os treinos chegam do app Health."), 13, Tema.texto3), h.margem(6));
            return k;
        }
        LinearLayout a = new LinearLayout(h), b = new LinearLayout(h);
        a.addView(recorde("Maior distância", dist == null || ((JSONObject) dist[1]).optDouble("dist") <= 0 ? "—" : km(((JSONObject) dist[1]).optDouble("dist")), dist), new LinearLayout.LayoutParams(0, -2, 1));
        a.addView(recorde("Mais longo", longo == null ? "—" : Health.horas(((JSONObject) longo[1]).optLong("min")), longo), new LinearLayout.LayoutParams(0, -2, 1));
        b.addView(recorde(I18n.t("Ritmo mais rápido"), rapido == null ? "—" : ritmoTexto(ritmo((JSONObject) rapido[1])), rapido), new LinearLayout.LayoutParams(0, -2, 1));
        b.addView(recorde("Maior esforço", esforco == null ? "—" : Dia.e21(((JSONObject) esforco[1]).optInt("esf")), esforco), new LinearLayout.LayoutParams(0, -2, 1));
        k.addView(a, h.margem(12));
        k.addView(b, h.margem(12));
        return k;
    }

    View recorde(String nome, String valor, Object[] x) {
        LinearLayout l = new LinearLayout(h);
        l.setOrientation(LinearLayout.VERTICAL);
        l.addView(h.texto(nome, 12, Tema.texto3));
        TextView v = h.texto(valor, 20, Tema.texto);
        v.setTypeface(h.medio);
        l.addView(v);
        if (x != null) {
            Instant ini = Instant.ofEpochMilli((Long) x[0]);
            l.addView(h.texto(((JSONObject) x[1]).optString("nome") + " · " + Dia.dia(ini).format(DateTimeFormatter.ofPattern("dd/MM")), 11, Tema.texto3));
        }
        return l;
    }

    View cartaoRotinas() {
        LinearLayout k = h.cartao();
        TextView t = h.tituloCartao(I18n.t("Rotinas guiadas"));
        t.setTypeface(h.medio);
        k.addView(t);
        k.addView(h.texto(I18n.t("Cronômetro com as etapas e vibração quando muda. Use com o Fitbit no pulso."), 12, Tema.texto3));
        for (String[] r : ROTINAS) {
            LinearLayout l = new LinearLayout(h);
            l.setGravity(Gravity.CENTER_VERTICAL);
            l.setPadding(0, 12 * d, 0, 0);
            LinearLayout e = new LinearLayout(h);
            e.setOrientation(LinearLayout.VERTICAL);
            TextView n = h.texto(r[0], 15, Tema.texto);
            n.setTypeface(h.medio);
            e.addView(n);
            TextView ds = h.texto(r[1], 12, Tema.texto3);
            ds.setLineSpacing(0, 1.15f);
            e.addView(ds);
            l.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
            TextView ir = h.texto(I18n.t("Começar"), 13, Tema.textoBotao);
            ir.setTypeface(h.medio);
            ir.setPadding(14 * d, 8 * d, 14 * d, 8 * d);
            ir.setBackground(h.fundoCor(Tema.botao, 16));
            ir.setOnClickListener(v -> new Rotina(r).iniciar());
            LinearLayout.LayoutParams ip = new LinearLayout.LayoutParams(-2, -2);
            ip.leftMargin = 10 * d;
            l.addView(ir, ip);
            k.addView(l);
        }
        TextView plano = h.botao(I18n.t("Plano de cardio da semana (IA)"));
        plano.setOnClickListener(v -> { fechar(); h.intel.pedirPlano("cardio"); });
        k.addView(plano, h.margem(16));
        return k;
    }

    View cartaoTreinos() {
        LinearLayout k = h.cartao();
        TextView t = h.tituloCartao(I18n.t("Últimos treinos"));
        t.setTypeface(h.medio);
        k.addView(t);
        List<Object[]> l = treinos(h);
        int n = 0;
        for (Object[] x : l) {
            if (n++ >= 15) break;
            JSONObject o = (JSONObject) x[1];
            Instant ini = Instant.ofEpochMilli((Long) x[0]);
            LinearLayout lin = new LinearLayout(h);
            lin.setOrientation(LinearLayout.VERTICAL);
            lin.setPadding(0, 10 * d, 0, 0);
            TextView nm = h.texto(o.optString("nome") + " · " + Health.horas(o.optLong("min")), 14, Tema.texto);
            nm.setTypeface(h.medio);
            lin.addView(nm);
            StringBuilder sub = new StringBuilder(Dia.dia(ini).format(DateTimeFormatter.ofPattern("dd/MM")) + " às " + Dia.hora(ini));
            if (o.optDouble("dist") > 0) sub.append(" · ").append(km(o.optDouble("dist")));
            double r = ritmo(o);
            if (!Double.isNaN(r)) sub.append(" · ").append(ritmoTexto(r));
            if (o.optInt("fcm") > 0) sub.append(" · média ").append(o.optInt("fcm")).append(" bpm");
            sub.append(" · esforço ").append(Dia.e21(o.optInt("esf")));
            lin.addView(h.texto(sub.toString(), 12, Tema.texto3));
            k.addView(lin);
        }
        if (l.isEmpty()) k.addView(h.texto(I18n.t("Nenhum treino ainda."), 13, Tema.texto3), h.margem(6));
        return k;
    }

    // ---- barras empilhadas por zona ----

    static class Empilhadas extends View {
        double[][] z = new double[0][6];
        String[] rot = new String[0];
        final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

        Empilhadas(Context c) { super(c); }

        void definir(double[][] z, String[] rot) { this.z = z; this.rot = rot; invalidate(); }

        @Override
        protected void onDraw(Canvas c) {
            int n = z.length;
            if (n == 0) return;
            float d = getResources().getDisplayMetrics().density;
            float w = getWidth(), h = getHeight(), base = h - 18 * d, topo = 16 * d;
            double max = 30;
            for (double[] s : z) max = Math.max(max, s[1] + s[2] + s[3] + s[4] + s[5]);
            float passo = w / n, larg = Math.min(passo * 0.6f, 30 * d);
            p.setTextAlign(Paint.Align.CENTER);
            p.setTypeface(Tema.fMedio);
            p.setTextSize(10 * d);
            for (int i = 0; i < n; i++) {
                float cx = passo * i + passo / 2, y = base;
                double tot = 0;
                for (int zz = 1; zz < 6; zz++) {
                    float alt = (float) ((base - topo) * z[i][zz] / max);
                    if (alt <= 0) continue;
                    p.setColor(CORES_ZONA[zz]);
                    c.drawRect(cx - larg / 2, y - alt, cx + larg / 2, y, p);
                    y -= alt;
                    tot += z[i][zz];
                }
                if (tot == 0) {
                    p.setColor(Tema.trilho);
                    c.drawRoundRect(new RectF(cx - larg / 2, base - 3 * d, cx + larg / 2, base), 2 * d, 2 * d, p);
                } else {
                    p.setColor(Tema.texto3);
                    c.drawText(String.valueOf(Math.round(tot)), cx, y - 4 * d, p);
                }
                p.setColor(i == n - 1 ? Tema.texto : Tema.texto3);
                c.drawText(rot[i], cx, h - 3 * d, p);
            }
        }
    }

    // ---- rotina guiada: cronômetro em tela cheia ----

    class Rotina {
        final String nome;
        final List<String[]> etapas = new ArrayList<>();   // {nome, segundos, zona}
        int atual, restante;
        boolean pausado;
        final Handler tique = new Handler(Looper.getMainLooper());
        FrameLayout tela;
        TextView tEtapa, tTempo, tProxima, tZona, bPausa;
        View barra;
        int total, decorrido;

        Rotina(String[] r) {
            nome = r[0];
            for (String e : r[2].split(";")) {
                String[] p = e.split("\\|");
                etapas.add(new String[]{p[0], String.valueOf(Integer.parseInt(p[1]) * 60), p[2]});
                total += Integer.parseInt(p[1]) * 60;
            }
        }

        void iniciar() {
            tela = new FrameLayout(h);
            tela.setBackground(Fundo.drawable(h));
            tela.setClickable(true);
            LinearLayout c = new LinearLayout(h);
            c.setOrientation(LinearLayout.VERTICAL);
            c.setGravity(Gravity.CENTER_HORIZONTAL);
            c.setPadding(24 * d, h.topoInset + 24 * d, 24 * d, h.baixoInset + 24 * d);
            tela.addView(c, new FrameLayout.LayoutParams(-1, -1));
            c.addView(h.rotulo(nome.toUpperCase(Locale.ROOT)));
            tEtapa = h.texto("", 30, Tema.texto);
            tEtapa.setTypeface(h.medio);
            tEtapa.setGravity(Gravity.CENTER);
            tEtapa.setPadding(0, 40 * d, 0, 0);
            c.addView(tEtapa);
            tZona = h.texto("", 15, Tema.texto2);
            tZona.setTypeface(h.medio);
            tZona.setPadding(16 * d, 6 * d, 16 * d, 6 * d);
            LinearLayout.LayoutParams zp = new LinearLayout.LayoutParams(-2, -2);
            zp.topMargin = 12 * d;
            c.addView(tZona, zp);
            tTempo = h.texto("", 86, Tema.texto);
            tTempo.setTypeface(h.leve);
            tTempo.setGravity(Gravity.CENTER);
            tTempo.setPadding(0, 24 * d, 0, 0);
            c.addView(tTempo);
            tProxima = h.texto("", 15, Tema.texto3);
            tProxima.setGravity(Gravity.CENTER);
            c.addView(tProxima);
            FrameLayout trilho = new FrameLayout(h);
            trilho.setBackground(h.fundoCor(Tema.trilho, 5));
            barra = new View(h);
            barra.setBackground(h.fundoCor(Tema.ESFORCO, 5));
            trilho.addView(barra, new FrameLayout.LayoutParams(0, -1));
            LinearLayout.LayoutParams tp = new LinearLayout.LayoutParams(-1, 10 * d);
            tp.topMargin = 36 * d;
            c.addView(trilho, tp);
            View espaco = new View(h);
            c.addView(espaco, new LinearLayout.LayoutParams(1, 0, 1));
            LinearLayout bts = new LinearLayout(h);
            bPausa = h.botao(I18n.t("Pausar"));
            bPausa.setOnClickListener(v -> { pausado = !pausado; bPausa.setText(pausado ? I18n.t("Continuar") : I18n.t("Pausar")); });
            bts.addView(bPausa, new LinearLayout.LayoutParams(0, -2, 1));
            TextView parar = h.texto(I18n.t("Encerrar"), 15, Tema.texto);
            parar.setTypeface(h.medio);
            parar.setGravity(Gravity.CENTER);
            parar.setPadding(0, 13 * d, 0, 13 * d);
            parar.setBackground(h.fundoCor(Tema.trilho, 18));
            parar.setOnClickListener(v -> encerrar());
            LinearLayout.LayoutParams pp = new LinearLayout.LayoutParams(0, -2, 1);
            pp.leftMargin = 10 * d;
            bts.addView(parar, pp);
            c.addView(bts, new LinearLayout.LayoutParams(-1, -2));
            h.raiz.addView(tela, new FrameLayout.LayoutParams(-1, -1));
            h.getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            h.telaAberta = this::encerrar;
            atual = 0;
            restante = Integer.parseInt(etapas.get(0)[1]);
            mostrar();
            vibrar(2);
            tique.postDelayed(this::passo, 1000);
        }

        void passo() {
            if (tela == null) return;
            if (!pausado) {
                restante--;
                decorrido++;
                if (restante <= 3 && restante > 0) vibrar(1);
                if (restante <= 0) {
                    atual++;
                    if (atual >= etapas.size()) {
                        vibrar(3);
                        tEtapa.setText(I18n.t("Pronto!"));
                        tTempo.setText("✓");
                        tProxima.setText(I18n.t("Rotina concluída. O treino aparece no app quando o Health sincronizar."));
                        tZona.setVisibility(View.GONE);
                        bPausa.setText(I18n.t("Fechar"));
                        bPausa.setOnClickListener(v -> encerrar());
                        return;
                    }
                    restante = Integer.parseInt(etapas.get(atual)[1]);
                    vibrar(2);
                }
                mostrar();
            }
            tique.postDelayed(this::passo, 1000);
        }

        void mostrar() {
            String[] e = etapas.get(atual);
            int z = Integer.parseInt(e[2]);
            tEtapa.setText(e[0]);
            double fcMax = h.dia != null ? h.dia.fcMaxIdade : 179, rep = h.dia != null ? h.dia.repousoRef() : 65;
            double[] lim = {0, 0.3, 0.5, 0.6, 0.7, 0.8, 1.0};
            int de = (int) Math.round(rep + lim[z] * (fcMax - rep)), ate = (int) Math.round(rep + lim[z + 1] * (fcMax - rep));
            tZona.setText(NOMES_ZONA[z] + " · " + de + "–" + ate + I18n.t(" bpm"));
            tZona.setTextColor(CORES_ZONA[z]);
            tZona.setBackground(h.fundoCor(Tema.comAlfa(CORES_ZONA[z], 0x26), 16));
            tTempo.setText(String.format(Locale.ROOT, "%d:%02d", restante / 60, restante % 60));
            tProxima.setText(atual + 1 < etapas.size() ? I18n.t("Depois: ") + etapas.get(atual + 1)[0] + " · " + Integer.parseInt(etapas.get(atual + 1)[1]) / 60 + I18n.t(" min") : I18n.t("Última etapa"));
            View pai = (View) barra.getParent();
            barra.getLayoutParams().width = (int) Math.round(pai.getWidth() * Math.min(1.0, decorrido / (double) total));
            barra.requestLayout();
        }

        void vibrar(int vezes) {
            Vibrator v = h.getSystemService(Vibrator.class);
            if (v == null) return;
            long[] padrao = vezes == 1 ? new long[]{0, 60} : vezes == 2 ? new long[]{0, 250, 120, 250} : new long[]{0, 400, 150, 400, 150, 400};
            v.vibrate(VibrationEffect.createWaveform(padrao, -1));
        }

        void encerrar() {
            tique.removeCallbacksAndMessages(null);
            h.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            if (tela != null) h.raiz.removeView(tela);
            tela = null;
            h.telaAberta = rol != null && rol.getParent() != null ? Cardio.this::fechar : null;
        }
    }
}

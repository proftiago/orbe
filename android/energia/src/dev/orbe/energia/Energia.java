package dev.orbe.energia;

import android.app.Activity;
import android.content.Intent;
import android.content.IntentFilter;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.LayerDrawable;
import android.os.BatteryManager;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import java.util.Calendar;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

// Orbe Energia: bateria explicada. "Agora" (anel de carga, temperatura,
// potência, gráfico de 24 h, saúde real), "Diagnóstico" (o que aconteceu,
// em português, a partir do histórico do Android), "Apps" (quem gasta, na
// tela e escondido) e "Controle" (o que cada app pode fazer escondido, pelo root).
public class Energia extends Activity {
    static final int ROXO = 0xFF8F6BFF, ROSA = 0xFFFF7AC6, VERDE = 0xFF5BE3A8, LARANJA = 0xFFFFA45B,
        VERMELHO = 0xFFFF6B6B, TEXTO2 = 0xB3FFFFFF, TEXTO3 = 0x73FFFFFF;
    final ExecutorService fila = Executors.newSingleThreadExecutor();
    final Handler principal = new Handler(Looper.getMainLooper());
    LinearLayout conteudo;                         // página sendo montada
    static final int ABAS = 4;
    final LinearLayout[] conteudos = new LinearLayout[ABAS];
    final ScrollView[] rolagens = new ScrollView[ABAS];
    final TextView[] nomesAbas = new TextView[ABAS];
    FrameLayout raiz;
    int baixo;                     // altura da barra de navegação
    Runnable folhaAberta;          // fecha a folha de um app (Controle), se aberta
    Controle controle;            // criado no onCreate (precisa da densidade da tela)
    Paginas paginas;
    View indicador;
    boolean primeiraVez = true;
    int aba = 0, d;
    Analise analise;
    double[] saude;   // capacidade real, de projeto (mAh), ciclos
    final java.util.Set<String> restritos = new java.util.HashSet<>();
    Typeface leve, medio, negrito;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        d = Math.round(getResources().getDisplayMetrics().density);
        controle = new Controle(this);
        leve = Typeface.create("sans-serif-light", Typeface.NORMAL);
        medio = Typeface.create("sans-serif-medium", Typeface.NORMAL);
        negrito = Typeface.create("sans-serif", Typeface.BOLD);
        getWindow().setDecorFitsSystemWindows(false);
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarColor(Color.TRANSPARENT);

        raiz = new FrameLayout(this);
        raiz.setBackground(fundo());
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        raiz.addView(col);

        LinearLayout topo = new LinearLayout(this);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout titulos = new LinearLayout(this);
        titulos.setOrientation(LinearLayout.VERTICAL);
        titulos.addView(rotulo(dataHoje()));
        TextView titulo = texto("Energia", 30, Color.WHITE);
        titulo.setTypeface(negrito);
        titulos.addView(titulo);
        topo.addView(titulos, new LinearLayout.LayoutParams(0, -2, 1));
        TextView atualizar = texto("↻", 22, Color.WHITE);
        atualizar.setGravity(Gravity.CENTER);
        atualizar.setBackground(vidro(22, 0x1AFFFFFF));
        atualizar.setOnClickListener(v -> { v.animate().rotationBy(360).setDuration(600).start(); carregar(); });
        topo.addView(atualizar, new LinearLayout.LayoutParams(44 * d, 44 * d));
        col.addView(topo);

        col.addView(criarAbas(), margemAbas());

        // três páginas lado a lado que acompanham o dedo
        paginas = new Paginas(this);
        for (int i = 0; i < ABAS; i++) {
            rolagens[i] = new ScrollView(this);
            rolagens[i].setVerticalScrollBarEnabled(false);
            rolagens[i].setClipToPadding(false);
            conteudos[i] = new LinearLayout(this);
            conteudos[i].setOrientation(LinearLayout.VERTICAL);
            rolagens[i].addView(conteudos[i]);
            paginas.addView(rolagens[i], new FrameLayout.LayoutParams(-1, -1));
        }
        paginas.ouvinte = new Paginas.Ouvinte() {
            public void posicao(float p) { moverIndicador(p); }
            public void mudou(int p) { aba = p; if (p != 3) controle.sair(); }
        };
        col.addView(paginas, new LinearLayout.LayoutParams(-1, 0, 1));

        raiz.setOnApplyWindowInsetsListener((v, ins) -> {
            android.graphics.Insets s = ins.getInsets(WindowInsets.Type.systemBars());
            col.setPadding(20 * d, s.top + 14 * d, 20 * d, 0);
            baixo = s.bottom;
            for (ScrollView r : rolagens) r.setPadding(0, 0, 0, s.bottom + 28 * d);
            return ins;
        });
        setContentView(raiz);
        carregar();
        if (checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED)
            requestPermissions(new String[]{android.Manifest.permission.POST_NOTIFICATIONS}, 1);
        Aviso.iniciar(this);
    }

    // ---- dados ----

    void carregar() {
        if (analise == null) {
            for (LinearLayout c : conteudos) {
                c.removeAllViews();
                TextView t = texto("Lendo o histórico da bateria…", 15, TEXTO2);
                t.setPadding(4 * d, 24 * d, 0, 0);
                c.addView(t);
            }
        }
        fila.execute(() -> {
            Analise a = new Analise(this);
            a.carregar();
            double[] s = null;
            if (Sistema.temRoot()) {
                String[] v = Sistema.root("cd /sys/class/power_supply/battery; cat charge_full charge_full_design cycle_count").trim().split("\\s+");
                try {
                    s = new double[]{Double.parseDouble(v[0]) / 1000, Double.parseDouble(v[1]) / 1000, v.length > 2 ? Double.parseDouble(v[2]) : -1};
                } catch (Exception ignored) {
                }
            }
            java.util.Set<String> r = new java.util.HashSet<>();
            if (s != null || Sistema.temRoot()) {
                StringBuilder cmd = new StringBuilder();
                int n = 0;
                for (Analise.App app : a.apps) {
                    if (n++ >= 40) break;
                    if (a.protegido(app.pacote)) continue;
                    cmd.append("cmd appops get ").append(app.pacote).append(" RUN_ANY_IN_BACKGROUND | grep -q ignore && echo R:")
                        .append(app.pacote).append('\n');
                }
                for (String l : Sistema.root(cmd.toString()).split("\n")) if (l.startsWith("R:")) r.add(l.substring(2).trim());
            }
            controle.ler();
            double[] sf = s;
            principal.post(() -> {
                analise = a; saude = sf; restritos.clear(); restritos.addAll(r);
                for (java.util.Map.Entry<String, String> x : controle.escolhas.entrySet()) if (x.getValue().contains("f")) restritos.add(x.getKey());
                mostrar();
            });
        });
    }

    // Abas com um destaque (cápsula clara) que desliza junto com as páginas.
    View criarAbas() {
        FrameLayout caixa = new FrameLayout(this);
        caixa.setPadding(4 * d, 4 * d, 4 * d, 4 * d);
        caixa.setBackground(vidro(22, 0x14FFFFFF));
        indicador = new View(this);
        indicador.setBackground(vidro(18, 0xFFEDE7FF));
        // altura fixa pela linha de nomes (MATCH_PARENT aqui esticaria a caixa até o fim da tela)
        caixa.addView(indicador, new FrameLayout.LayoutParams(0, 0));
        LinearLayout linha = new LinearLayout(this);
        String[] nomes = {"Agora", "Diagnóstico", "Apps", "Controle"};
        for (int i = 0; i < ABAS; i++) {
            final int k = i;
            TextView t = texto(nomes[i], 13, TEXTO2);
            t.setSingleLine(true);
            t.setTypeface(medio);
            t.setGravity(Gravity.CENTER);
            t.setPadding(0, 10 * d, 0, 10 * d);
            t.setOnClickListener(v -> irPara(k));
            nomesAbas[i] = t;
            linha.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        }
        caixa.addView(linha, new FrameLayout.LayoutParams(-1, -2));
        caixa.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> {
            int w = (r - l - 8 * d) / ABAS, h = linha.getHeight();
            if (indicador.getLayoutParams().width != w || indicador.getLayoutParams().height != h) {
                indicador.getLayoutParams().width = w;
                indicador.getLayoutParams().height = h;
                indicador.post(indicador::requestLayout);
            }
            moverIndicador(paginas == null ? 0 : paginas.pos);
        });
        return caixa;
    }

    LinearLayout.LayoutParams margemAbas() {
        LinearLayout.LayoutParams ap = new LinearLayout.LayoutParams(-1, -2);
        ap.topMargin = 16 * d;
        ap.bottomMargin = 6 * d;
        return ap;
    }

    void moverIndicador(float p) {
        if (indicador == null) return;
        indicador.setTranslationX(p * indicador.getWidth());
        for (int i = 0; i < ABAS; i++) {
            float perto = Math.max(0, 1 - Math.abs(i - p));   // 1 = em cima do destaque
            nomesAbas[i].setTextColor(misturar(TEXTO2, 0xFF120B2B, perto));
        }
    }

    static int misturar(int a, int b, float t) {
        int r = 0;
        for (int s = 0; s <= 24; s += 8) {
            int ca = (a >>> s) & 0xFF, cb = (b >>> s) & 0xFF;
            r |= Math.round(ca + (cb - ca) * t) << s;
        }
        return r;
    }

    void irPara(int nova) {
        paginas.irPara(nova, true);
    }

    void mostrar() {
        if (analise == null) return;
        for (int i = 0; i < ABAS; i++) mostrarPagina(i);
        // entrada suave dos cartões da página aberta, só na primeira vez
        if (primeiraVez) {
            primeiraVez = false;
            LinearLayout c = conteudos[aba];
            for (int i = 0; i < c.getChildCount(); i++) {
                View v = c.getChildAt(i);
                v.setAlpha(0);
                v.setTranslationY(18 * d);
                v.animate().alpha(1).translationY(0).setStartDelay(40L * i).setDuration(380)
                    .setInterpolator(new DecelerateInterpolator(1.8f)).start();
            }
        }
    }

    void mostrarPagina(int i) {
        conteudo = conteudos[i];
        conteudo.removeAllViews();
        if (analise.pontos.isEmpty()) {
            conteudo.addView(cartao("SEM ACESSO", LARANJA, "Não consegui ler o histórico",
                "Reinstale pelo módulo Orbe Energia no KernelSU, ou rode no PC:\nadb shell pm grant dev.orbe.energia android.permission.DUMP"));
            return;
        }
        if (i == 0) agora();
        else if (i == 1) diagnostico();
        else if (i == 2) apps();
        else controle.pagina(conteudo);
    }

    // ---- Agora ----

    void agora() {
        Intent bat = registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        BatteryManager bm = getSystemService(BatteryManager.class);
        int nivel = bat.getIntExtra(BatteryManager.EXTRA_LEVEL, 0);
        int temp = bat.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0);
        int mv = bat.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0);
        int status = bat.getIntExtra(BatteryManager.EXTRA_STATUS, 0);
        long ua = bm.getLongProperty(BatteryManager.BATTERY_PROPERTY_CURRENT_NOW);
        double ma = ua / 1000.0;   // o Android dá em µA
        double watts = Math.abs(ma) * mv / 1_000_000.0;
        boolean cheio = status == BatteryManager.BATTERY_STATUS_FULL;
        boolean carregando = status == BatteryManager.BATTERY_STATUS_CHARGING || cheio;
        int cap = analise.capacidade > 0 ? analise.capacidade : 6400;

        // anel
        FrameLayout caixa = new FrameLayout(this);
        caixa.setPadding(0, 10 * d, 0, 4 * d);
        Anel anel = new Anel(this, 14);
        String estado = cheio || (carregando && nivel >= 100) ? "carregado" : carregando ? "carregando" : "na bateria";
        anel.definir(nivel, nivel + "%", estado, carregando ? new int[]{VERDE, 0xFF7AF0FF, VERDE} : new int[]{ROXO, ROSA, ROXO});
        caixa.addView(anel, new FrameLayout.LayoutParams(250 * d, 250 * d, Gravity.CENTER));
        conteudo.addView(caixa, new LinearLayout.LayoutParams(-1, -2));

        String quanto;
        if (carregando && nivel >= 100) {
            quanto = "Bateria cheia · pode tirar da tomada";
        } else if (carregando && !cheio && Math.abs(ma) > 50) {
            quanto = "Carga completa em " + Analise.tempo((long) ((cap * (100 - nivel) / 100.0) / Math.abs(ma) * 3600_000));
        } else if (!carregando && Math.abs(ma) > 50) {
            quanto = "Dura mais " + Analise.tempo((long) ((cap * nivel / 100.0) / Math.abs(ma) * 3600_000)) + " neste ritmo";
        } else {
            quanto = cheio ? "Pode tirar da tomada" : "Medindo o consumo…";
        }
        TextView q = texto(quanto, 15, TEXTO2);
        q.setGravity(Gravity.CENTER);
        q.setPadding(0, 6 * d, 0, 14 * d);
        conteudo.addView(q, new LinearLayout.LayoutParams(-1, -2));

        // três medidas
        LinearLayout linha = new LinearLayout(this);
        int corTemp = temp >= 450 ? VERMELHO : temp >= 400 ? LARANJA : VERDE;
        linha.addView(medida("TEMPERATURA", Analise.graus(temp) + "°", temp >= 450 ? "quente" : temp >= 400 ? "morna" : "ótima", corTemp), peso(0));
        linha.addView(medida("POTÊNCIA", String.format(Locale.ROOT, "%.1f W", watts), carregando ? "entrando" : "saindo", ROXO), peso(8));
        linha.addView(medida("CORRENTE", String.format(Locale.ROOT, "%.0f", Math.abs(ma)), "mA", ROSA), peso(8));
        conteudo.addView(linha, margem(4));

        // gráfico
        LinearLayout g = cartaoVazio();
        LinearLayout cab = new LinearLayout(this);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView gt = texto("Últimas 24 horas", 16, Color.WHITE);
        gt.setTypeface(medio);
        cab.addView(gt, new LinearLayout.LayoutParams(0, -2, 1));
        cab.addView(legenda(ROXO, "bateria"));
        cab.addView(legenda(LARANJA, "temperatura"));
        g.addView(cab);
        Grafico gr = new Grafico(this);
        gr.mostrar(analise.pontos);
        LinearLayout.LayoutParams gp = new LinearLayout.LayoutParams(-1, 150 * d);
        gp.topMargin = 12 * d;
        g.addView(gr, gp);
        conteudo.addView(g, margem(12));

        // saúde
        LinearLayout s = cartaoVazio();
        s.setOrientation(LinearLayout.HORIZONTAL);
        s.setGravity(Gravity.CENTER_VERTICAL);
        Anel mini = new Anel(this, 7);
        LinearLayout info = new LinearLayout(this);
        info.setOrientation(LinearLayout.VERTICAL);
        info.addView(rotulo("SAÚDE DA BATERIA"));
        if (saude != null) {
            double pct = 100 * saude[0] / saude[1];
            mini.definir((float) Math.min(100, pct), String.format(Locale.ROOT, "%.0f", pct), "",
                pct >= 85 ? new int[]{VERDE, 0xFF7AF0FF, VERDE} : new int[]{LARANJA, VERMELHO, LARANJA});
            TextView sv = texto(pct >= 90 ? "Excelente" : pct >= 80 ? "Boa" : pct >= 70 ? "Gasta" : "Hora de trocar", 20, Color.WHITE);
            sv.setTypeface(medio);
            info.addView(sv);
            info.addView(texto(String.format(Locale.ROOT, "%.0f de %.0f mAh%s", saude[0], saude[1],
                saude[2] >= 0 ? String.format(Locale.ROOT, " · %.0f ciclos", saude[2]) : ""), 13, TEXTO2));
        } else {
            mini.definir(0, "?", "", null);
            info.addView(texto("Precisa de root", 18, Color.WHITE));
            info.addView(texto("KernelSU → Superusuário → Energia", 13, TEXTO2));
        }
        s.addView(mini, new LinearLayout.LayoutParams(72 * d, 72 * d));
        LinearLayout.LayoutParams ip = new LinearLayout.LayoutParams(0, -2, 1);
        ip.leftMargin = 16 * d;
        s.addView(info, ip);
        conteudo.addView(s, margem(12));
    }

    // ---- Diagnóstico ----

    void diagnostico() {
        TextView intro = texto("Desde a última carga completa, explicado.", 14, TEXTO2);
        intro.setPadding(4 * d, 10 * d, 0, 2 * d);
        conteudo.addView(intro);
        List<Analise.Achado> l = analise.achados();
        for (Analise.Achado a : l) {
            int cor; String tipo;
            switch (a.gravidade) {
                case "quente": cor = VERMELHO; tipo = "CALOR"; break;
                case "gasto": cor = LARANJA; tipo = "GASTO"; break;
                case "ok": cor = VERDE; tipo = "TUDO CERTO"; break;
                default: cor = ROXO; tipo = "DICA";
            }
            LinearLayout c = cartao(tipo, cor, a.titulo, a.texto);
            if (a.pacote != null) c.addView(botaoRestringir(a.pacote, analise.nome(a.pacote), true));
            conteudo.addView(c, margem(12));
        }
    }

    // ---- Apps ----

    void apps() {
        TextView intro = texto("Gasto desde a última carga completa.", 14, TEXTO2);
        intro.setPadding(4 * d, 10 * d, 0, 0);
        conteudo.addView(intro);
        LinearLayout leg = new LinearLayout(this);
        leg.setPadding(4 * d, 6 * d, 0, 4 * d);
        leg.addView(legenda(ROXO, "na tela"));
        leg.addView(legenda(LARANJA, "escondido"));
        conteudo.addView(leg);
        double maior = 1;
        for (Analise.App a : analise.apps) maior = Math.max(maior, a.total);
        LinearLayout lista = cartaoVazio();
        lista.setPadding(14 * d, 6 * d, 14 * d, 6 * d);
        int n = 0;
        for (Analise.App a : analise.apps) {
            if (a.total < 0.5 || n >= 25) break;
            if (n > 0) {
                View sep = new View(this);
                sep.setBackgroundColor(0x14FFFFFF);
                lista.addView(sep, new LinearLayout.LayoutParams(-1, 1));
            }
            lista.addView(linhaApp(a, maior));
            n++;
        }
        conteudo.addView(lista, margem(8));
    }

    View linhaApp(Analise.App a, double maior) {
        LinearLayout l = new LinearLayout(this);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(0, 12 * d, 0, 12 * d);
        ImageView ic = new ImageView(this);
        ic.setImageDrawable(icone(a.pacote));
        l.addView(ic, new LinearLayout.LayoutParams(40 * d, 40 * d));
        LinearLayout meio = new LinearLayout(this);
        meio.setOrientation(LinearLayout.VERTICAL);
        LinearLayout nl = new LinearLayout(this);
        TextView nome = texto(a.nome, 15, Color.WHITE);
        nome.setTypeface(medio);
        nome.setSingleLine(true);
        nome.setEllipsize(android.text.TextUtils.TruncateAt.END);
        nl.addView(nome, new LinearLayout.LayoutParams(0, -2, 1));
        TextView mah = texto(String.format(Locale.ROOT, "%.0f mAh", a.total), 14, TEXTO2);
        nl.addView(mah);
        meio.addView(nl);
        // barra: na tela + escondido, proporcional ao maior gasto
        double esc = a.fundo + a.servico;
        LinearLayout barra = new LinearLayout(this);
        barra.setBackground(vidro(3, 0x14FFFFFF));
        float total = (float) Math.max(0.04, a.total / maior);
        float pf = (float) (a.frente / Math.max(0.01, a.total)), pe = (float) (esc / Math.max(0.01, a.total));
        View f = new View(this); f.setBackground(vidro(3, ROXO));
        View e = new View(this); e.setBackground(vidro(3, LARANJA));
        LinearLayout cheia = new LinearLayout(this);
        cheia.addView(f, new LinearLayout.LayoutParams(0, -1, Math.max(0.001f, pf)));
        cheia.addView(e, new LinearLayout.LayoutParams(0, -1, Math.max(0.001f, pe)));
        View resto = new View(this);
        barra.addView(cheia, new LinearLayout.LayoutParams(0, -1, total));
        barra.addView(resto, new LinearLayout.LayoutParams(0, -1, 1 - total));
        LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(-1, 6 * d);
        bp.topMargin = 7 * d;
        bp.bottomMargin = 6 * d;
        meio.addView(barra, bp);
        meio.addView(texto(String.format(Locale.ROOT, "tela %s · escondido %s%s", Analise.tempo(a.tFrente),
            Analise.tempo(a.tFundo + a.tServico), a.acordou > 0 ? " · acordou " + a.acordou + "x" : ""), 12, TEXTO3));
        LinearLayout.LayoutParams mp = new LinearLayout.LayoutParams(0, -2, 1);
        mp.leftMargin = 14 * d;
        l.addView(meio, mp);
        if (!analise.protegido(a.pacote)) {
            View b = botaoRestringir(a.pacote, a.nome, false);
            LinearLayout.LayoutParams rp = new LinearLayout.LayoutParams(-2, -2);
            rp.leftMargin = 10 * d;
            l.addView(b, rp);
        }
        return l;
    }

    // Alternador: "Restringir" (pode rodar escondido) ⇄ "Restrito" (toque para
    // liberar). Restringir = nível Econômico da aba Controle (o módulo guarda
    // e reaplica em todo boot); liberar = Livre.
    View botaoRestringir(String pacote, String nome, boolean largo) {
        TextView t = texto("", largo ? 14 : 12, 0);
        t.setTypeface(medio);
        t.setGravity(Gravity.CENTER);
        t.setPadding(14 * d, (largo ? 11 : 7) * d, 14 * d, (largo ? 11 : 7) * d);
        if (largo) {
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
            p.topMargin = 14 * d;
            t.setLayoutParams(p);
        }
        Runnable pintar = () -> {
            boolean r = restritos.contains(pacote);
            t.setText(r ? (largo ? nome + " restrito · liberar" : "Restrito ✓") : (largo ? "Restringir " + nome : "Restringir"));
            t.setTextColor(r ? VERDE : 0xFF120B2B);
            t.setBackground(r ? vidro(largo ? 16 : 14, 0x1F5BE3A8) : vidro(largo ? 16 : 14, 0xFFEDE7FF));
        };
        pintar.run();
        t.setOnClickListener(v -> {
            boolean restringir = !restritos.contains(pacote);
            t.setEnabled(false);
            t.setAlpha(0.5f);
            controle.definir(pacote, restringir ? Controle.ECONOMICO : "", ok -> {
                t.setEnabled(true);
                t.setAlpha(1);
                if (!ok) return;
                pintar.run();
                Toast.makeText(this, restringir ? nome + " econômico: só roda quando aberto" : nome + " liberado", Toast.LENGTH_SHORT).show();
                mostrarPagina(3);
            });
        });
        return t;
    }

    // ---- peças visuais ----

    Drawable fundo() {
        GradientDrawable base = new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, new int[]{0xFF0A0720, 0xFF120B2B, 0xFF07061A});
        GradientDrawable brilho = new GradientDrawable();
        brilho.setGradientType(GradientDrawable.RADIAL_GRADIENT);
        brilho.setColors(new int[]{0x406B3FD4, 0x006B3FD4});
        brilho.setGradientRadius(420 * d);
        brilho.setGradientCenter(0.85f, 0.05f);
        GradientDrawable brilho2 = new GradientDrawable();
        brilho2.setGradientType(GradientDrawable.RADIAL_GRADIENT);
        brilho2.setColors(new int[]{0x26FF7AC6, 0x00FF7AC6});
        brilho2.setGradientRadius(380 * d);
        brilho2.setGradientCenter(0.0f, 0.75f);
        return new LayerDrawable(new Drawable[]{base, brilho, brilho2});
    }

    GradientDrawable vidro(int raio, int cor) {
        GradientDrawable g = new GradientDrawable();
        g.setCornerRadius(raio * d);
        g.setColor(cor);
        return g;
    }

    LinearLayout cartaoVazio() {
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setPadding(18 * d, 16 * d, 18 * d, 16 * d);
        GradientDrawable g = new GradientDrawable(GradientDrawable.Orientation.TL_BR, new int[]{0x1FFFFFFF, 0x0DFFFFFF});
        g.setCornerRadius(24 * d);
        g.setStroke(d, 0x1FFFFFFF);
        c.setBackground(g);
        return c;
    }

    LinearLayout cartao(String tipo, int cor, String titulo, String corpo) {
        LinearLayout c = cartaoVazio();
        TextView chip = texto(tipo, 10, cor);
        chip.setTypeface(medio);
        chip.setLetterSpacing(0.14f);
        chip.setPadding(9 * d, 4 * d, 9 * d, 4 * d);
        chip.setBackground(vidro(10, (cor & 0x00FFFFFF) | 0x24000000));
        LinearLayout cl = new LinearLayout(this);
        cl.addView(chip);
        c.addView(cl);
        TextView t = texto(titulo, 17, Color.WHITE);
        t.setTypeface(medio);
        t.setPadding(0, 10 * d, 0, 0);
        c.addView(t);
        TextView x = texto(corpo, 14, TEXTO2);
        x.setPadding(0, 6 * d, 0, 0);
        x.setLineSpacing(0, 1.2f);
        c.addView(x);
        return c;
    }

    LinearLayout medida(String rot, String valor, String sub, int cor) {
        LinearLayout c = cartaoVazio();
        c.setPadding(14 * d, 14 * d, 14 * d, 14 * d);
        TextView r = rotulo(rot);
        r.setTextSize(10);
        r.setLetterSpacing(0.06f);
        r.setSingleLine(true);
        c.addView(r);
        TextView v = texto(valor, 22, Color.WHITE);
        v.setTypeface(leve);
        v.setPadding(0, 6 * d, 0, 2 * d);
        c.addView(v);
        LinearLayout sl = new LinearLayout(this);
        sl.setGravity(Gravity.CENTER_VERTICAL);
        View ponto = new View(this);
        GradientDrawable pg = new GradientDrawable();
        pg.setShape(GradientDrawable.OVAL);
        pg.setColor(cor);
        ponto.setBackground(pg);
        LinearLayout.LayoutParams pp = new LinearLayout.LayoutParams(6 * d, 6 * d);
        pp.rightMargin = 6 * d;
        sl.addView(ponto, pp);
        sl.addView(texto(sub, 12, TEXTO2));
        c.addView(sl);
        return c;
    }

    View legenda(int cor, String s) {
        LinearLayout l = new LinearLayout(this);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(10 * d, 0, 0, 0);
        View ponto = new View(this);
        ponto.setBackground(vidro(3, cor));
        l.addView(ponto, new LinearLayout.LayoutParams(10 * d, 4 * d));
        TextView t = texto(s, 11, TEXTO3);
        t.setPadding(5 * d, 0, 0, 0);
        l.addView(t);
        return l;
    }

    TextView rotulo(String s) {
        TextView t = texto(s, 11, TEXTO3);
        t.setTypeface(medio);
        t.setLetterSpacing(0.14f);
        return t;
    }

    TextView texto(String s, int tam, int cor) {
        TextView v = new TextView(this);
        v.setText(s);
        v.setTextSize(tam);
        v.setTextColor(cor);
        return v;
    }

    LinearLayout.LayoutParams peso(int esquerda) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
        p.leftMargin = esquerda * d;
        return p;
    }

    LinearLayout.LayoutParams margem(int topo) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
        p.topMargin = topo * d;
        return p;
    }

    static String dataHoje() {
        String[] dias = {"DOMINGO", "SEGUNDA", "TERÇA", "QUARTA", "QUINTA", "SEXTA", "SÁBADO"};
        String[] meses = {"JAN", "FEV", "MAR", "ABR", "MAI", "JUN", "JUL", "AGO", "SET", "OUT", "NOV", "DEZ"};
        Calendar c = Calendar.getInstance();
        return dias[c.get(Calendar.DAY_OF_WEEK) - 1] + " · " + c.get(Calendar.DAY_OF_MONTH) + " " + meses[c.get(Calendar.MONTH)];
    }

    @Override
    public void onBackPressed() {
        if (folhaAberta != null) folhaAberta.run();
        else if (controle.selecionando) controle.sair();
        else super.onBackPressed();
    }

    // Ícone do app em miniatura (40 dp), com cache pequeno: o ícone "de verdade"
    // é grande (adaptativo, várias camadas) e, com ~150 apps na lista, ocupava
    // centenas de MB enquanto o serviço da notificação mantinha o processo vivo.
    static final android.util.LruCache<String, android.graphics.Bitmap> ICONES =
        new android.util.LruCache<String, android.graphics.Bitmap>(12 * 1024 * 1024) {
            @Override protected int sizeOf(String k, android.graphics.Bitmap b) { return b.getByteCount(); }
        };

    android.graphics.drawable.Drawable icone(String pacote) {
        android.graphics.Bitmap b = ICONES.get(pacote);
        if (b == null) {
            try {
                android.graphics.drawable.Drawable dr = getPackageManager().getApplicationIcon(pacote);
                int px = 40 * d;
                b = android.graphics.Bitmap.createBitmap(px, px, android.graphics.Bitmap.Config.ARGB_8888);
                android.graphics.Canvas c = new android.graphics.Canvas(b);
                dr.setBounds(0, 0, px, px);
                dr.draw(c);
                ICONES.put(pacote, b);
            } catch (Exception e) {
                return vidro(10, 0x33FFFFFF);
            }
        }
        return new android.graphics.drawable.BitmapDrawable(getResources(), b);
    }

    // Saiu do app: descarta a tela inteira (views, imagens, cache de desenho).
    // O processo continua vivo por causa da notificação, então sem isso a tela
    // ficava na memória o dia todo. Abrir de novo recarrega em ~0,5 s.
    @Override
    protected void onStop() {
        super.onStop();
        if (!isChangingConfigurations()) finish();
    }

    @Override
    public void onTrimMemory(int nivel) {
        super.onTrimMemory(nivel);
        ICONES.evictAll();
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (analise != null) mostrarPagina(0);
    }
}

package dev.orbe.health;

import android.app.Activity;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.time.Duration;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

// Orbe Health: Hoje (as três notas, energia, IA, sinais vitais, sono e
// atividade), Orbe Intelligence (conversa com a IA) e Dados (o que chega do
// Health Connect). Layout no estilo dos apps de saúde com anéis de nota.
public class Health extends Activity {
    final ExecutorService fila = Executors.newSingleThreadExecutor();
    final ExecutorService rede = Executors.newSingleThreadExecutor();
    final Handler principal = new Handler(Looper.getMainLooper());
    Dados dados;
    IA ia;
    Dia dia;
    Typeface leve, medio, negrito;
    int d, aba = 0, topoInset, baixoInset;
    FrameLayout raiz;
    // páginas: 0 Hoje, 1 Orbe Intelligence, 2 Dados, 3 Diário (na barra o Diário vem em 2º)
    static final int PAGINAS = 4;
    static final int[] ORDEM_BARRA = {0, 3, 1, 2};
    final LinearLayout[] paginas = new LinearLayout[PAGINAS];
    final ScrollView[] rolagens = new ScrollView[PAGINAS];
    final TextView[] abas = new TextView[PAGINAS];
    Diario diario;
    Comida comida;
    Intel intel;
    Object[] planoPendente;        // plano esperando a permissão da agenda
    LinearLayout cabecalhoConversa;
    Abas barra;                    // menu de baixo (vidro líquido com a gota)
    String resumoIA;
    boolean resumoCarregando;
    SharedPreferences prefs;
    java.util.TreeMap<java.time.LocalDate, org.json.JSONObject> historico;
    Detalhe detalheAberto;
    Runnable telaAberta;           // fecha a tela de Tendências, se aberta
    Dia.Fonte fonte;               // dados lidos do Health Connect (para Força)
    View faixa;                    // fundo atrás da barra de status (fica por cima das telas)

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        Tema.iniciar(this);
        d = Math.round(getResources().getDisplayMetrics().density);
        leve = Typeface.create("sans-serif-light", Typeface.NORMAL);
        medio = Typeface.create("sans-serif-medium", Typeface.NORMAL);
        negrito = Typeface.create("sans-serif", Typeface.BOLD);
        dados = new Dados(this);
        ia = new IA(this);
        prefs = getSharedPreferences("ia", MODE_PRIVATE);
        getWindow().setDecorFitsSystemWindows(false);
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarColor(Color.TRANSPARENT);

        raiz = new Raiz(this);
        raiz.setBackground(Fundo.drawable(this));
        diario = new Diario(this);
        comida = new Comida(this);
        intel = new Intel(this);
        for (int i = 0; i < PAGINAS; i++) {
            rolagens[i] = new ScrollView(this);
            rolagens[i].setVerticalScrollBarEnabled(false);
            rolagens[i].setClipToPadding(false);
            paginas[i] = new LinearLayout(this);
            paginas[i].setOrientation(LinearLayout.VERTICAL);
            rolagens[i].addView(paginas[i]);
            rolagens[i].setVisibility(i == 0 ? View.VISIBLE : View.GONE);
            raiz.addView(rolagens[i], new FrameLayout.LayoutParams(-1, -1));
        }
        // faixa atrás da barra de status
        // atrás do relógio: vidro desfocado (o conteúdo passa por baixo, borrado)
        Vidro topo = new Vidro(this, 0, rolagens);
        topo.contorno = false;
        topo.forca(0f);
        topo.tinta = Tema.escuro ? 0x660B0B10 : 0x80FFFFFF;
        topo.desfoque = 20 * d;
        faixa = topo;
        raiz.addView(faixa, new FrameLayout.LayoutParams(-1, 0));
        FrameLayout.LayoutParams bp = new FrameLayout.LayoutParams(-1, 70 * d, Gravity.BOTTOM);
        bp.setMargins(16 * d, 0, 16 * d, 12 * d);
        raiz.addView(criarBarra(), bp);
        // tudo que rola redesenha o vidro (os cartões mudam o recorte do fundo; a barra, o desfoque)
        raiz.getViewTreeObserver().addOnScrollChangedListener(this::atualizarVidros);

        raiz.setOnApplyWindowInsetsListener((v, ins) -> {
            android.graphics.Insets s = ins.getInsets(WindowInsets.Type.systemBars());
            android.graphics.Insets t = ins.getInsets(WindowInsets.Type.ime());
            topoInset = s.top;
            baixoInset = Math.max(s.bottom, t.bottom);
            for (ScrollView r : rolagens) r.setPadding(18 * d, s.top + 12 * d, 18 * d, s.bottom + 100 * d);
            faixa.getLayoutParams().height = s.top;
            faixa.requestLayout();
            ((FrameLayout.LayoutParams) barra.getLayoutParams()).bottomMargin = s.bottom + 10 * d;
            barra.requestLayout();
            // com o teclado aberto na conversa, a caixa de texto sobe
            if (entrada != null) {
                ((FrameLayout.LayoutParams) entrada.getLayoutParams()).bottomMargin = s.bottom + 92 * d;
                entrada.requestLayout();
            }
            return ins;
        });
        setContentView(raiz);
        // tema claro: ícones escuros na barra de status (só depois que a janela existe)
        if (!Tema.escuro) getWindow().getInsetsController().setSystemBarsAppearance(
            android.view.WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS | android.view.WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS,
            android.view.WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS | android.view.WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS);
        abrirPeloAviso(getIntent());
        // Teste do leitor de código: am start … --es testar_codigo /sdcard/Download/codigo.png
        String tc = getIntent().getStringExtra("testar_codigo");
        if (tc != null) rede.execute(() -> android.util.Log.i("OrbeHealth", "código lido: " + Codigo.ler(android.graphics.BitmapFactory.decodeFile(tc))));
        // Teste do resumo da manhã: am start -n dev.orbe.health/.Health --ez testar_manha true
        if (getIntent().getBooleanExtra("testar_manha", false)) rede.execute(() -> {
            Dia.Fonte f = Dia.Fonte.buscar(dados, Dia.DIAS_BASE + 5);
            Dia d = new Dia(this, f, java.time.LocalDate.now(Dia.FUSO)).calcular();
            String frase;
            try {
                org.json.JSONObject r = d.resumo();
                Diario.complementar(this, r);
                frase = ia.frase(r);
            } catch (Exception e) {
                frase = "Teste sem IA: " + e.getMessage();
            }
            Manha.notificar(this, d, limparMarkdown(frase));
        });
        // Voltar (Android 13+: o onBackPressed não é mais chamado com o voltar preditivo)
        getOnBackInvokedDispatcher().registerOnBackInvokedCallback(android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT, () -> {
            if (telaAberta != null) telaAberta.run();
            else if (detalheAberto != null) detalheAberto.fechar();
            else if (aba != 0) irPara(0);
            else finish();
        });
    }

    @Override
    protected void onResume() {
        super.onResume();
        carregar(false);
    }

    // ---- barra de baixo ----

    View criarBarra() {
        // menu flutuante de vidro fosco: desfoca a página que passa por baixo
        barra = new Abas(this, 35 * d, rolagens);
        barra.setOrientation(LinearLayout.HORIZONTAL);
        barra.setGravity(Gravity.CENTER_VERTICAL);
        barra.setPadding(6 * d, 6 * d, 6 * d, 6 * d);
        barra.setElevation(10 * d);
        barra.setOutlineProvider(new android.view.ViewOutlineProvider() {
            public void getOutline(View v, android.graphics.Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), 35 * d); o.setAlpha(0.6f); }
        });
        String[] nomes = {"Hoje", "Coach", "Dados", "Diário"};
        int[] icones = {R.drawable.ic_hoje, R.drawable.ic_ia, R.drawable.ic_dados, R.drawable.ic_diario};
        android.widget.LinearLayout[] itens = new android.widget.LinearLayout[PAGINAS];
        for (int pos = 0; pos < PAGINAS; pos++) {
            final int k = ORDEM_BARRA[pos];
            LinearLayout it = new LinearLayout(this);
            it.setOrientation(LinearLayout.VERTICAL);
            it.setGravity(Gravity.CENTER);
            android.widget.ImageView ic = new android.widget.ImageView(this);
            ic.setImageResource(icones[k]);
            it.addView(ic, new LinearLayout.LayoutParams(25 * d, 25 * d));
            TextView t = texto(nomes[k], 12, Tema.texto2);
            t.setTypeface(medio);
            t.setGravity(Gravity.CENTER);
            t.setSingleLine(true);
            t.setPadding(0, 3 * d, 0, 0);
            it.addView(t, new LinearLayout.LayoutParams(-2, -2));
            it.setContentDescription(nomes[k]);
            it.setOnClickListener(v -> { v.performHapticFeedback(android.view.HapticFeedbackConstants.CLOCK_TICK); irPara(k); });
            abas[k] = t;
            itens[pos] = it;
            barra.addView(it, new LinearLayout.LayoutParams(0, -1, 1));
        }
        barra.itens = itens;
        barra.posicionar(posDe(aba));
        barra.pintarItens();
        return barra;
    }

    // fio fino no topo da barra de baixo
    android.graphics.drawable.Drawable linhaTopo() {
        android.graphics.drawable.ShapeDrawable s = new android.graphics.drawable.ShapeDrawable(new android.graphics.drawable.shapes.RectShape());
        s.getPaint().setColor(Tema.linha);
        android.graphics.drawable.LayerDrawable l = new android.graphics.drawable.LayerDrawable(new android.graphics.drawable.Drawable[]{s});
        l.setLayerHeight(0, Math.max(1, d / 2));
        l.setLayerGravity(0, Gravity.TOP);
        return l;
    }

    // Vidro: cartões (recorte do fundo borrado) e barras ao vivo
    final java.util.Set<View> vidros = java.util.Collections.newSetFromMap(new java.util.WeakHashMap<>());

    void atualizarVidros() {
        for (View v : vidros) if (v.isAttachedToWindow()) v.invalidate();
        barra.invalidate();
        faixa.invalidate();
        if (entrada != null) entrada.invalidate();
    }

    void irPara(int k) {
        aba = k;
        for (int i = 0; i < PAGINAS; i++) rolagens[i].setVisibility(i == k ? View.VISIBLE : View.GONE);
        if (entrada != null) entrada.setVisibility(k == 1 ? View.VISIBLE : View.GONE);
        pintarAbas();
        if (k == 1) mostrarConversa();
        if (k == 2) mostrarDados();
        if (k == 3) diario.mostrar(paginas[3]);
    }

    void pintarAbas() {
        if (barra != null) barra.irPara(posDe(aba));      // a gota escorre até a aba
    }

    static int posDe(int pagina) {
        for (int i = 0; i < ORDEM_BARRA.length; i++) if (ORDEM_BARRA[i] == pagina) return i;
        return 0;
    }

    static int misturar(int a, int b, float t) {
        int r = 0;
        for (int s = 0; s <= 24; s += 8) {
            int ca = (a >>> s) & 0xFF, cb = (b >>> s) & 0xFF;
            r |= Math.round(ca + (cb - ca) * t) << s;
        }
        return r;
    }

    // ---- arrastar entre telas ----

    // Raiz que reconhece o arrasto horizontal: a tela atual e a vizinha andam com o dedo e a gota acompanha
    class Raiz extends FrameLayout {
        float x0, y0, ultimoDx;
        boolean arrastando, ignorar;
        android.view.VelocityTracker vt;
        final int folga;

        Raiz(android.content.Context c) {
            super(c);
            folga = android.view.ViewConfiguration.get(c).getScaledTouchSlop();
        }

        boolean livre() { return telaAberta == null && detalheAberto == null; }

        // Telas abertas por cima (detalhes, ajustes, treino) ficam acima da barra, que tem sombra (elevação)
        @Override
        public void onViewAdded(View v) {
            super.onViewAdded(v);
            if (barra == null || v == barra || v == faixa || v == entrada) return;
            for (ScrollView r : rolagens) if (v == r) return;
            v.setElevation(30 * d);
            faixa.setElevation(31 * d);
            atrasDoTopo();
        }

        @Override
        public void onViewRemoved(View v) {
            super.onViewRemoved(v);
            if (faixa != null) atrasDoTopo();
        }

        @Override
        public boolean onInterceptTouchEvent(android.view.MotionEvent e) {
            if (!livre()) return false;
            switch (e.getActionMasked()) {
                case android.view.MotionEvent.ACTION_DOWN:
                    comecar(e);
                    return false;
                case android.view.MotionEvent.ACTION_MOVE:
                    return decidir(e);
            }
            return false;
        }

        @Override
        public boolean onTouchEvent(android.view.MotionEvent e) {
            if (!livre()) return false;
            if (vt != null) vt.addMovement(e);
            switch (e.getActionMasked()) {
                case android.view.MotionEvent.ACTION_DOWN:
                    comecar(e);
                    return true;
                case android.view.MotionEvent.ACTION_MOVE:
                    if (!arrastando) decidir(e);
                    if (arrastando) mover(e.getRawX() - x0);
                    return true;
                case android.view.MotionEvent.ACTION_UP:
                case android.view.MotionEvent.ACTION_CANCEL:
                    if (arrastando) {
                        vt.computeCurrentVelocity(1000);
                        soltar(vt.getXVelocity());
                    }
                    arrastando = false;
                    return true;
            }
            return true;
        }

        void comecar(android.view.MotionEvent e) {
            x0 = e.getRawX();
            y0 = e.getRawY();
            arrastando = false;
            ignorar = rolaDeLado(this, e.getRawX(), e.getRawY());
            if (vt != null) vt.recycle();
            vt = android.view.VelocityTracker.obtain();
            vt.addMovement(e);
        }

        boolean decidir(android.view.MotionEvent e) {
            if (vt != null) vt.addMovement(e);
            float dx = e.getRawX() - x0, dy = e.getRawY() - y0;
            if (!ignorar && Math.abs(dx) > folga * 1.5f && Math.abs(dx) > Math.abs(dy) * 1.3f) {
                arrastando = true;
                x0 = e.getRawX();
                getParent().requestDisallowInterceptTouchEvent(true);
                return true;
            }
            return false;
        }

        // carrosséis e tabelas que rolam de lado ficam com o gesto
        boolean rolaDeLado(View v, float x, float y) {
            if (v.getVisibility() != VISIBLE) return false;
            int[] l = new int[2];
            v.getLocationOnScreen(l);
            if (x < l[0] || y < l[1] || x > l[0] + v.getWidth() || y > l[1] + v.getHeight()) return false;
            if (v instanceof android.widget.HorizontalScrollView && (v.canScrollHorizontally(1) || v.canScrollHorizontally(-1))) return true;
            if (v instanceof android.view.ViewGroup) {
                android.view.ViewGroup g = (android.view.ViewGroup) v;
                for (int i = g.getChildCount() - 1; i >= 0; i--) if (rolaDeLado(g.getChildAt(i), x, y)) return true;
            }
            return false;
        }

        void mover(float dx) {
            int w = getWidth(), pos = posDe(aba);
            // resistência nas pontas (não há tela antes da primeira nem depois da última)
            if ((pos == 0 && dx > 0) || (pos == PAGINAS - 1 && dx < 0)) dx = dx / 3;
            ultimoDx = dx;
            int vizinha = dx < 0 ? pos + 1 : pos - 1;
            for (int i = 0; i < PAGINAS; i++) {
                int p = posDe(i);
                ScrollView r = rolagens[i];
                if (p == pos) { r.setVisibility(VISIBLE); r.setTranslationX(dx); }
                else if (p == vizinha) {
                    if (r.getVisibility() != VISIBLE) prepararPagina(i);
                    r.setVisibility(VISIBLE);
                    r.setTranslationX(dx + (p > pos ? w : -w));
                } else { r.setVisibility(GONE); r.setTranslationX(0); }
            }
            if (entrada != null) {
                entrada.setVisibility(rolagens[1].getVisibility());
                entrada.setTranslationX(rolagens[1].getTranslationX());
            }
            barra.arrastar(pos - dx / w);
            atualizarVidros();
        }

        void soltar(float vx) {
            int w = getWidth(), pos = posDe(aba);
            float min = 400 * getResources().getDisplayMetrics().density;
            int alvo = pos;
            if ((ultimoDx < -w * 0.3f || vx < -min) && pos < PAGINAS - 1) alvo = pos + 1;
            else if ((ultimoDx > w * 0.3f || vx > min) && pos > 0) alvo = pos - 1;
            float de = ultimoDx, ate = alvo == pos ? 0 : (alvo > pos ? -w : w);
            final int destino = alvo;
            android.animation.ValueAnimator a = android.animation.ValueAnimator.ofFloat(de, ate);
            a.setDuration(Math.max(140, (long) (Math.abs(ate - de) / w * 320)));
            a.setInterpolator(new android.view.animation.DecelerateInterpolator(1.6f));
            a.addUpdateListener(x -> {
                float dx = (float) x.getAnimatedValue();
                for (int i = 0; i < PAGINAS; i++) {
                    int p = posDe(i);
                    if (rolagens[i].getVisibility() != VISIBLE) continue;
                    rolagens[i].setTranslationX(dx + (p - pos) * w);
                }
                if (entrada != null) entrada.setTranslationX(rolagens[1].getTranslationX());
                atualizarVidros();
            });
            a.addListener(new android.animation.AnimatorListenerAdapter() {
                @Override public void onAnimationEnd(android.animation.Animator an) {
                    for (ScrollView r : rolagens) r.setTranslationX(0);
                    if (entrada != null) entrada.setTranslationX(0);
                    irPara(ORDEM_BARRA[destino]);
                }
            });
            barra.irPara(destino);
            a.start();
        }
    }

    // O vidro do topo desfoca as páginas e também as telas abertas por cima (detalhes, ajustes, treino)
    void atrasDoTopo() {
        java.util.List<View> l = new java.util.ArrayList<>(java.util.Arrays.asList(rolagens));
        for (int i = 0; i < raiz.getChildCount(); i++) {
            View v = raiz.getChildAt(i);
            if (v.getElevation() >= 30 * d && v != faixa) l.add(v);
        }
        if (faixa instanceof Vidro) ((Vidro) faixa).atras = l.toArray(new View[0]);
        faixa.invalidate();
    }

    // A página vizinha aparece já montada durante o arrasto
    void prepararPagina(int k) {
        if (k == 1) mostrarConversa();
        else if (k == 3 && paginas[3].getChildCount() == 0) diario.mostrar(paginas[3]);
        else if (k == 2 && paginas[2].getChildCount() == 0) mostrarDados();
    }

    // ---- dados ----

    boolean carregando;            // o ↻ fica girando enquanto lê o Health Connect

    // Notificações abrem direto numa aba ("aba" = índice da página; "ontem" = diário de ontem)
    void abrirPeloAviso(android.content.Intent i) {
        if (i == null || !i.hasExtra("aba")) return;
        int k = i.getIntExtra("aba", 0);
        if (i.getBooleanExtra("ontem", false)) diario.dia = java.time.LocalDate.now(Dia.FUSO).minusDays(1);
        raiz.post(() -> irPara(k));
    }

    @Override
    protected void onNewIntent(android.content.Intent i) {
        super.onNewIntent(i);
        setIntent(i);
        if (detalheAberto != null) detalheAberto.fechar();
        if (telaAberta != null) telaAberta.run();
        abrirPeloAviso(i);
    }

    // Botão redondo com ícone (atualizar, voltar): cartão com fio fino e ícone na cor do texto
    android.widget.ImageView botaoIcone(int icone) {
        android.widget.ImageView b = new android.widget.ImageView(this);
        b.setImageResource(icone);
        b.setImageTintList(android.content.res.ColorStateList.valueOf(Tema.texto));
        b.setScaleType(android.widget.ImageView.ScaleType.FIT_CENTER);
        b.setPadding(11 * d, 11 * d, 11 * d, 11 * d);
        GradientDrawable g = new GradientDrawable();
        g.setShape(GradientDrawable.OVAL);
        g.setColor(Tema.cartao);
        g.setStroke(Math.max(1, d / 2), Tema.escuro ? 0x1FFFFFFF : 0x14000000);
        b.setBackground(new android.graphics.drawable.RippleDrawable(
            android.content.res.ColorStateList.valueOf(Tema.comAlfa(Tema.texto, 0x22)), g, null));
        b.setElevation(Tema.escuro ? 0 : 2 * d);
        return b;
    }

    void girar(View v) {
        android.animation.ObjectAnimator a = android.animation.ObjectAnimator.ofFloat(v, View.ROTATION, 0f, 360f);
        a.setDuration(900);
        a.setRepeatCount(android.animation.ValueAnimator.INFINITE);
        a.setInterpolator(new android.view.animation.LinearInterpolator());
        a.start();
    }

    void carregar(boolean forcarIA) {
        if (!dados.permissoesFaltando().isEmpty() && dados.permissoesFaltando().size() == Dados.todasPermissoes().length) {
            mostrarPedido();
            return;
        }
        if (dia == null) {
            paginas[0].removeAllViews();
            paginas[0].addView(cabecalho());
            TextView t = texto("Lendo seus dados…", 15, Tema.texto2);
            t.setPadding(4 * d, 24 * d, 0, 0);
            paginas[0].addView(t);
        }
        carregando = true;
        if (dia != null) mostrarHoje();
        fila.execute(() -> {
            Dia.Fonte fonte = Dia.Fonte.buscar(dados, Dia.DIAS_BASE + 5);
            Dia novo = new Dia(this, fonte, java.time.LocalDate.now(Dia.FUSO)).calcular();
            java.util.TreeMap<java.time.LocalDate, org.json.JSONObject> h = Historico.atualizar(this, fonte, novo);
            Widget.atualizar(this, novo);
            Dia.Fonte fonteLida = fonte;
            principal.post(() -> {
                this.fonte = fonteLida;
                carregando = false;
                dia = novo;
                historico = h;
                Manha.agendar(this);
                mostrarHoje();
                if (aba == 3) diario.mostrar(paginas[3]);     // o Diário usa o peso (metas) e o dia (linha do tempo)
                pedirResumo(forcarIA);
            });
        });
    }

    // O resumo da IA é guardado por dia; refaz quando as notas mudam ou ao atualizar
    void pedirResumo(boolean forcar) {
        String chave = java.time.LocalDate.now() + "|" + dia.recuperacao + "|" + dia.sono + "|" + (dia.esforco / 10);
        if (!forcar && chave.equals(prefs.getString("chave", null))) {
            resumoIA = prefs.getString("texto", null);
            mostrarHoje();
            return;
        }
        if (ia.chave() == null) { resumoIA = null; mostrarHoje(); return; }
        if (resumoCarregando) return;
        resumoCarregando = true;
        mostrarHoje();
        org.json.JSONObject r = dia.resumo();
        Diario.complementar(this, r);
        rede.execute(() -> {
            String txt;
            try {
                txt = ia.resumo(r);
                prefs.edit().putString("chave", chave).putString("texto", txt).apply();
            } catch (Exception e) {
                txt = "Não consegui falar com a IA agora (" + e.getMessage() + "). Toque em ↻ para tentar de novo.";
            }
            String f = txt;
            principal.post(() -> { resumoCarregando = false; resumoIA = f; mostrarHoje(); });
        });
    }

    // ---- Hoje ----

    View cabecalho() {
        LinearLayout topo = new LinearLayout(this);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout tt = new LinearLayout(this);
        tt.setOrientation(LinearLayout.VERTICAL);
        tt.addView(rotulo(dataHoje()));
        TextView t = texto("Hoje", 32, Tema.texto);
        t.setTypeface(negrito);
        tt.addView(t);
        topo.addView(tt, new LinearLayout.LayoutParams(0, -2, 1));
        android.widget.ImageView atualizar = botaoIcone(R.drawable.ic_atualizar);
        atualizar.setContentDescription("Atualizar");
        atualizar.setOnClickListener(v -> { if (!carregando) carregar(true); });
        if (carregando) girar(atualizar);
        topo.addView(atualizar, new LinearLayout.LayoutParams(44 * d, 44 * d));
        android.widget.ImageView ajustes = botaoIcone(R.drawable.ic_ajustes);
        ajustes.setContentDescription("Ajustes");
        ajustes.setOnClickListener(v -> { if (telaAberta == null && detalheAberto == null) new Ajustes(this).abrir(); });
        LinearLayout.LayoutParams ap = new LinearLayout.LayoutParams(44 * d, 44 * d);
        ap.leftMargin = 8 * d;
        topo.addView(ajustes, ap);
        return topo;
    }

    void mostrarHoje() {
        LinearLayout c = paginas[0];
        c.removeAllViews();
        c.addView(cabecalho());
        if (dia == null) return;

        if (dia.diasDeDados < Dia.DIAS_CALIBRAR) {
            TextView aviso = texto("Aprendendo você · " + Math.min(dia.diasDeDados + 1, Dia.DIAS_CALIBRAR) + " de " + Dia.DIAS_CALIBRAR
                + " dias. Até lá as notas usam valores de referência junto com os seus.", 13, Tema.texto2);
            aviso.setLineSpacing(0, 1.15f);
            aviso.setPadding(14 * d, 10 * d, 14 * d, 10 * d);
            aviso.setBackground(fundoCor(Tema.comAlfa(Tema.ENERGIA, 0x26), 14));
            c.addView(aviso, margem(14));
        }

        // os três anéis
        LinearLayout aneis = new LinearLayout(this);
        aneis.addView(tocavel(colunaAnel("Esforço", Tema.ESFORCO, dia.esforco, "ideal " + dia.alvoMin + "–" + dia.alvoMax), "esforco"), new LinearLayout.LayoutParams(0, -2, 1));
        aneis.addView(tocavel(colunaAnel("Recuperação", Tema.RECUPERACAO, dia.recuperacao, faixa(dia.recuperacao)), "recuperacao"), new LinearLayout.LayoutParams(0, -2, 1));
        aneis.addView(tocavel(colunaAnel("Sono", Tema.SONO, dia.sono, dia.temSono ? horas(dia.minDormindo) : "sem dados"), "sono"), new LinearLayout.LayoutParams(0, -2, 1));
        c.addView(aneis, margem(20));

        View pergunta = perguntaTreino();
        if (pergunta != null) c.addView(pergunta, margem(20));
        c.addView(tocavel(cartaoEnergia(), "energia"), margem(pergunta != null ? 12 : 20));
        c.addView(cartaoIA(), margem(12));
        c.addView(tocavel(cartaoEstresse(), "energia"), margem(12));
        c.addView(tocavel(cartaoVitais(), "recuperacao"), margem(12));
        c.addView(tocavel(cartaoSono(), "sono"), margem(12));
        c.addView(tocavel(cartaoAtividade(), "esforco"), margem(12));
        View tend = cartaoTendencias();
        tend.setOnClickListener(v -> { if (telaAberta == null && detalheAberto == null) new Tendencias(this).abrir(); });
        c.addView(tend, margem(12));
    }

    // Prévia das tendências: 3 números com a variação das últimas 2 semanas
    View cartaoTendencias() {
        LinearLayout c = cartao();
        LinearLayout cab = new LinearLayout(this);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = texto("Tendências", 17, Tema.texto);
        t.setTypeface(medio);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        android.widget.ImageView seta = new android.widget.ImageView(this);
        seta.setImageResource(R.drawable.ic_voltar);
        seta.setRotation(180);
        seta.setImageTintList(android.content.res.ColorStateList.valueOf(Tema.texto3));
        cab.addView(seta, new LinearLayout.LayoutParams(20 * d, 20 * d));
        c.addView(cab);
        c.addView(texto("HRV, repouso, sono, peso e mais, em 30 e 90 dias. A variação aparece com 4 semanas de dados.", 12, Tema.texto3));
        LinearLayout lin = new LinearLayout(this);
        String[][] m = {{"hrv", "HRV", "ms"}, {"rep", "Repouso", "bpm"}, {"dorm", "Sono", "h"}};
        for (String[] x : m) {
            double[] v = new double[28];
            java.time.LocalDate hoje = java.time.LocalDate.now(Dia.FUSO);
            for (int i = 0; i < 28; i++) {
                org.json.JSONObject o = historico == null ? null : historico.get(hoje.minusDays(27 - i));
                double y = o == null || !o.has(x[0]) ? Double.NaN : o.optDouble(x[0]);
                v[i] = Double.isNaN(y) || y < 0 ? Double.NaN : x[0].equals("dorm") ? y / 60 : y;
            }
            double a = Tendencias.media(v, 14, 28), b = Tendencias.media(v, 0, 14);
            String var = Double.isNaN(a) || Double.isNaN(b) || b == 0 ? "—" : String.format(Locale.ROOT, "%s %.0f%%", a >= b ? "▲" : "▼", Math.abs((a - b) / b * 100));
            lin.addView(numero(x[1], var), new LinearLayout.LayoutParams(0, -2, 1));
        }
        c.addView(lin, margem(10));
        return c;
    }

    // Tocar abre a tela de detalhe daquela nota
    View tocavel(View v, String tipo) {
        v.setOnClickListener(x -> { if (dia != null && detalheAberto == null) new Detalhe(this).abrir(tipo); });
        return v;
    }

    View cartaoEstresse() {
        LinearLayout c = cartao();
        LinearLayout cab = new LinearLayout(this);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = texto("Estresse", 17, Tema.texto);
        t.setTypeface(medio);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        String nivel = dia.estresse < 0 ? "—" : dia.estresse < 25 ? "Baixo" : dia.estresse < 50 ? "Moderado" : dia.estresse < 75 ? "Alto" : "Muito alto";
        TextView n = texto(nivel + (dia.estresse >= 0 ? " · " + dia.estresse + "%" : ""), 14, dia.estresse >= 50 ? Tema.VERMELHO : Tema.texto2);
        n.setTypeface(medio);
        cab.addView(n);
        c.addView(cab);
        c.addView(texto(dia.estresse < 0 ? "Precisa de mais batimentos em repouso hoje" : "Tempo em estresse alto: " + horas(dia.minEstresseAlto), 12, Tema.texto3));
        Curva cv = new Curva(this, Tema.VERMELHO);
        cv.definir(dia.estresseBloco, 0, 100, dia.bloco(java.time.Instant.now()));
        LinearLayout.LayoutParams cp = new LinearLayout.LayoutParams(-1, 90 * d);
        cp.topMargin = 8 * d;
        c.addView(cv, cp);
        return c;
    }

    View colunaAnel(String nome, int cor, int valor, String sub) {
        LinearLayout l = new LinearLayout(this);
        l.setOrientation(LinearLayout.VERTICAL);
        l.setGravity(Gravity.CENTER_HORIZONTAL);
        Anel a = new Anel(this, cor, 9);
        a.definir(valor);
        l.addView(a, new LinearLayout.LayoutParams(98 * d, 98 * d));
        TextView n = texto(nome, 14, Tema.texto);
        n.setTypeface(medio);
        n.setGravity(Gravity.CENTER);
        n.setPadding(0, 10 * d, 0, 0);
        l.addView(n);
        TextView sb = texto(sub, 12, Tema.texto3);
        sb.setGravity(Gravity.CENTER);
        l.addView(sb);
        return l;
    }

    static String faixa(int rec) {
        return rec < 0 ? "sem dados" : rec >= 67 ? "pronto" : rec >= 34 ? "moderada" : "pegue leve";
    }

    View cartaoEnergia() {
        LinearLayout c = cartao();
        LinearLayout cab = new LinearLayout(this);
        cab.setGravity(Gravity.BOTTOM);
        LinearLayout tt = new LinearLayout(this);
        tt.setOrientation(LinearLayout.VERTICAL);
        tt.addView(rotulo("ENERGIA"));
        TextView v = texto(dia.energia < 0 ? "—" : dia.energia + "%", 34, Tema.texto);
        v.setTypeface(medio);
        tt.addView(v);
        cab.addView(tt, new LinearLayout.LayoutParams(0, -2, 1));
        String estado = dia.energia < 0 ? "" : dia.energia >= 70 ? "Bateria cheia" : dia.energia >= 40 ? "No meio do tanque" : dia.energia >= 20 ? "Guardando energia" : "Na reserva";
        TextView e = texto(estado, 14, Tema.texto2);
        e.setPadding(0, 0, 0, 8 * d);
        cab.addView(e);
        c.addView(cab);
        // barra
        FrameLayout trilho = new FrameLayout(this);
        trilho.setBackground(fundoCor(Tema.trilho, 6));
        View cheio = new View(this);
        GradientDrawable g = new GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT, new int[]{0xFFFFD36F, Tema.ENERGIA});
        g.setCornerRadius(6 * d);
        cheio.setBackground(g);
        trilho.addView(cheio, new FrameLayout.LayoutParams(0, -1));
        trilho.post(() -> {
            cheio.getLayoutParams().width = Math.round(trilho.getWidth() * Math.max(0, dia.energia) / 100f);
            cheio.requestLayout();
        });
        LinearLayout.LayoutParams tp = new LinearLayout.LayoutParams(-1, 12 * d);
        tp.topMargin = 12 * d;
        c.addView(trilho, tp);
        Curva cv = new Curva(this, Tema.ENERGIA);
        cv.definir(dia.energiaBloco, 0, 100, dia.bloco(java.time.Instant.now()));
        LinearLayout.LayoutParams cp = new LinearLayout.LayoutParams(-1, 80 * d);
        cp.topMargin = 12 * d;
        c.addView(cv, cp);
        TextView x = texto("Começou em " + (dia.energiaInicio >= 0 ? dia.energiaInicio + "%" : "—") + " ao acordar e vai baixando com o esforço e o estresse.", 12, Tema.texto3);
        x.setPadding(0, 6 * d, 0, 0);
        c.addView(x);
        return c;
    }

    View cartaoIA() {
        LinearLayout c = cartao();
        TextView t = texto("✦  Orbe Intelligence", 15, Tema.SONO);
        t.setTypeface(medio);
        c.addView(t);
        String corpo;
        if (ia.chave() == null) corpo = "A IA ainda não tem a chave. Conecte o celular no PC para eu colocar.";
        else if (resumoCarregando && resumoIA == null) corpo = "Analisando o seu dia…";
        else corpo = resumoIA == null ? "Toque em ↻ para gerar o resumo de hoje." : limparMarkdown(resumoIA);
        TextView x = texto(corpo, 15, Tema.texto);
        x.setLineSpacing(0, 1.3f);
        x.setPadding(0, 10 * d, 0, 0);
        c.addView(x);
        if (resumoCarregando && resumoIA != null) c.addView(texto("atualizando…", 12, Tema.texto3));
        TextView perguntar = botao("Perguntar algo");
        perguntar.setOnClickListener(v -> irPara(1));
        c.addView(perguntar, margem(14));
        return c;
    }

    View cartaoVitais() {
        LinearLayout c = cartao();
        TextView t = texto("Sinais vitais", 17, Tema.texto);
        t.setTypeface(medio);
        c.addView(t);
        c.addView(texto("Última noite, comparada com a sua média", 12, Tema.texto3));
        c.addView(linhaVital("Variabilidade (HRV)", dia.hrv, "ms", true), margem(12));
        c.addView(separador());
        c.addView(linhaVital("Frequência de repouso", dia.repouso, "bpm", false));
        c.addView(separador());
        c.addView(linhaVital("Respiração", dia.respiracao, "rpm", false));
        return c;
    }

    // maiorMelhor: HRV mais alta é bom; repouso e respiração mais baixos são bons
    View linhaVital(String nome, Dia.Sinal s, String unid, boolean maiorMelhor) {
        LinearLayout l = new LinearLayout(this);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(0, 10 * d, 0, 10 * d);
        LinearLayout tt = new LinearLayout(this);
        tt.setOrientation(LinearLayout.VERTICAL);
        tt.addView(texto(nome, 14, Tema.texto2));
        String media = Double.isNaN(s.base) ? "média: ainda sem dias anteriores" : "média " + num(s.base) + " " + unid + " · " + s.dias + (s.dias == 1 ? " dia" : " dias");
        tt.addView(texto(media, 12, Tema.texto3));
        l.addView(tt, new LinearLayout.LayoutParams(0, -2, 1));
        if (s.tem() && !Double.isNaN(s.base)) {
            double dif = s.hoje - s.base;
            boolean bom = maiorMelhor ? dif >= 0 : dif <= 0;
            boolean igual = Math.abs(dif) < (unid.equals("ms") ? 2 : unid.equals("bpm") ? 1 : 0.3);
            TextView seta = texto(igual ? "＝" : dif > 0 ? "▲" : "▼", 12, igual ? Tema.texto3 : bom ? Tema.RECUPERACAO : Tema.VERMELHO);
            seta.setPadding(0, 0, 8 * d, 0);
            l.addView(seta);
        }
        TextView v = texto(s.tem() ? num(s.hoje) : "—", 22, Tema.texto);
        v.setTypeface(medio);
        l.addView(v);
        TextView u = texto(" " + unid, 13, Tema.texto3);
        l.addView(u);
        return l;
    }

    View cartaoSono() {
        LinearLayout c = cartao();
        if (!dia.temSono) {
            TextView t0 = texto("Sono", 17, Tema.texto);
            t0.setTypeface(medio);
            c.addView(t0);
            c.addView(texto("A noite ainda não chegou do app Health.", 13, Tema.texto3));
            c.addView(estaNoite(), margem(12));
            return c;
        }
        LinearLayout cab = new LinearLayout(this);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = texto("Sono", 17, Tema.texto);
        t.setTypeface(medio);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        cab.addView(texto(Dia.hora(dia.deitou) + " – " + Dia.hora(dia.levantou), 13, Tema.texto3));
        c.addView(cab);
        TextView v = texto(horas(dia.minDormindo), 30, Tema.texto);
        v.setTypeface(medio);
        v.setPadding(0, 6 * d, 0, 0);
        c.addView(v);
        String sub = "dormindo de " + horas(dia.minNaCama) + " na cama";
        if (!Double.isNaN(dia.mediaSonoMin)) sub += " · média " + horas(Math.round(dia.mediaSonoMin));
        c.addView(texto(sub, 12, Tema.texto3));
        if (!dia.fases.isEmpty()) {
            Hipnograma h = new Hipnograma(this);
            h.definir(dia.fases, dia.deitou, dia.levantou);
            c.addView(h, new LinearLayout.LayoutParams(-1, 110 * d));
            LinearLayout leg = new LinearLayout(this);
            leg.addView(legenda(Tema.ACORDADO, "Acordado", dia.minAcordado), new LinearLayout.LayoutParams(0, -2, 1));
            leg.addView(legenda(Tema.REM, "REM", dia.minRem), new LinearLayout.LayoutParams(0, -2, 1));
            leg.addView(legenda(Tema.LEVE, "Leve", dia.minLeve), new LinearLayout.LayoutParams(0, -2, 1));
            leg.addView(legenda(Tema.PROFUNDO, "Profundo", dia.minProfundo), new LinearLayout.LayoutParams(0, -2, 1));
            c.addView(leg, margem(8));
        }
        c.addView(estaNoite(), margem(14));
        return c;
    }

    View estaNoite() {
        TextView t = texto("🌙  Esta noite: deite às " + dia.horaDeitar + " para dormir " + horas(dia.necessidadeSonoMin)
            + " e acordar às " + dia.horaAcordarRef, 13, Tema.texto);
        t.setLineSpacing(0, 1.2f);
        t.setPadding(12 * d, 10 * d, 12 * d, 10 * d);
        t.setBackground(fundoCor(Tema.comAlfa(Tema.SONO, 0x26), 14));
        return t;
    }

    View legenda(int cor, String nome, long min) {
        LinearLayout l = new LinearLayout(this);
        l.setOrientation(LinearLayout.VERTICAL);
        LinearLayout lin = new LinearLayout(this);
        lin.setGravity(Gravity.CENTER_VERTICAL);
        View p = new View(this);
        p.setBackground(fundoCor(cor, 4));
        lin.addView(p, new LinearLayout.LayoutParams(8 * d, 8 * d));
        TextView n = texto(" " + nome, 12, Tema.texto3);
        lin.addView(n);
        l.addView(lin);
        TextView v = texto(horas(min), 14, Tema.texto);
        v.setTypeface(medio);
        l.addView(v);
        return l;
    }

    View cartaoAtividade() {
        LinearLayout c = cartao();
        TextView t = texto("Atividade", 17, Tema.texto);
        t.setTypeface(medio);
        c.addView(t);
        LinearLayout lin = new LinearLayout(this);
        lin.addView(numero("Passos", String.format(new Locale("pt", "BR"), "%,d", dia.passos)), new LinearLayout.LayoutParams(0, -2, 1));
        lin.addView(numero("FC máx hoje", dia.fcMax > 0 ? dia.fcMax + " bpm" : "—"), new LinearLayout.LayoutParams(0, -2, 1));
        lin.addView(numero("Esforço", dia.esforco + "%"), new LinearLayout.LayoutParams(0, -2, 1));
        c.addView(lin, margem(10));
        Forca.Carga cc = Forca.carga(historico, "carga");
        LinearLayout lc = new LinearLayout(this);
        lc.setGravity(Gravity.CENTER_VERTICAL);
        lc.setPadding(0, 10 * d, 0, 0);
        lc.addView(texto("Carga: " + cc.estado.toLowerCase(Locale.ROOT), 13, Tema.texto2), new LinearLayout.LayoutParams(0, -2, 1));
        TextView cardio = texto("Cardio  ›", 13, Tema.texto);
        cardio.setTypeface(medio);
        cardio.setPadding(12 * d, 7 * d, 12 * d, 7 * d);
        cardio.setBackground(fundoCor(Tema.trilho, 14));
        cardio.setOnClickListener(v -> { if (telaAberta == null) { if (detalheAberto != null) detalheAberto.fechar(); new Cardio(this).abrir(); } });
        lc.addView(cardio);
        TextView forca = texto("Força  ›", 13, Tema.texto);
        forca.setTypeface(medio);
        forca.setPadding(12 * d, 7 * d, 12 * d, 7 * d);
        forca.setBackground(fundoCor(Tema.trilho, 14));
        forca.setOnClickListener(v -> { if (telaAberta == null) { if (detalheAberto != null) detalheAberto.fechar(); new Musculacao(this).abrir(); } });
        LinearLayout.LayoutParams fp2 = new LinearLayout.LayoutParams(-2, -2);
        fp2.leftMargin = 6 * d;
        lc.addView(forca, fp2);
        c.addView(lc);
        if (!dia.treinos.isEmpty()) {
            c.addView(separador(), margem(12));
            TextView tt = texto("Treinos", 13, Tema.texto3);
            tt.setPadding(0, 10 * d, 0, 0);
            c.addView(tt);
            for (Dia.Treino tr : dia.treinos) c.addView(linhaTreino(tr), margem(8));
        }
        return c;
    }

    // "Como foi o treino?": aparece para o treino de hoje mais recente ainda sem resposta
    View perguntaTreino() {
        Dia.Treino alvo = null;
        for (Dia.Treino tr : dia.treinos) if (Diario.percebido(this, tr.id) == 0) alvo = tr;
        if (alvo == null) return null;
        final Dia.Treino tr = alvo;
        LinearLayout c = cartao();
        TextView t = texto("Como foi a " + tr.nome.toLowerCase(Locale.ROOT) + " das " + tr.hora + "?", 16, Tema.texto);
        t.setTypeface(medio);
        c.addView(t);
        c.addView(texto(horas(tr.minutos) + (tr.fcMedia > 0 ? " · média " + tr.fcMedia + " bpm" : "") + " · ajuda a IA a entender o seu esforço", 12, Tema.texto3));
        LinearLayout lin = new LinearLayout(this);
        for (int i = 0; i < 5; i++) {
            final int n = i + 1;
            TextView b = texto(Diario.PERCEBIDO[i], 12, Tema.texto);
            b.setGravity(Gravity.CENTER);
            b.setSingleLine(true);
            b.setPadding(0, 10 * d, 0, 10 * d);
            int cor = new int[]{0xFF9AD0FF, 0xFF5BC8A0, 0xFFF5C344, 0xFFFF8A3D, 0xFFFF5A5F}[i];
            b.setBackground(fundoCor(Tema.comAlfa(cor, 0x33), 12));
            b.setOnClickListener(v -> {
                v.performHapticFeedback(android.view.HapticFeedbackConstants.CONFIRM);
                Diario.percebido(this, tr.id, n);
                mostrarHoje();
            });
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -2, 1);
            if (i > 0) p.leftMargin = 5 * d;
            lin.addView(b, p);
        }
        c.addView(lin, margem(12));
        return c;
    }

    // Um treino: anel pequeno com a nota de esforço, nome, duração e batimentos
    View linhaTreino(Dia.Treino tr) {
        LinearLayout l = new LinearLayout(this);
        l.setGravity(Gravity.CENTER_VERTICAL);
        Anel a = new Anel(this, Tema.ESFORCO, 5);
        a.sufixo = "";
        a.definir(tr.esforco);
        l.addView(a, new LinearLayout.LayoutParams(46 * d, 46 * d));
        LinearLayout e = new LinearLayout(this);
        e.setOrientation(LinearLayout.VERTICAL);
        e.setPadding(12 * d, 0, 0, 0);
        TextView n = texto(tr.nome + " · " + horas(tr.minutos), 15, Tema.texto);
        n.setTypeface(medio);
        e.addView(n);
        int sentiu = Diario.percebido(this, tr.id);
        String dist = tr.distanciaM > 0 ? " · " + Cardio.km(tr.distanciaM) + (tr.distanciaM >= 800 ? " · " + Cardio.ritmoTexto(tr.minutos / (tr.distanciaM / 1000)) : "") : "";
        e.addView(texto("às " + tr.hora + dist + (tr.fcMedia > 0 ? " · média " + tr.fcMedia + " bpm · máx " + tr.fcMax : " · sem batimentos")
            + (sentiu > 0 ? " · sentiu " + Diario.PERCEBIDO[sentiu - 1].toLowerCase(Locale.ROOT) : ""), 12, Tema.texto3));
        l.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
        return l;
    }

    View numero(String rot, String valor) {
        LinearLayout l = new LinearLayout(this);
        l.setOrientation(LinearLayout.VERTICAL);
        l.addView(texto(rot, 12, Tema.texto3));
        TextView v = texto(valor, 20, Tema.texto);
        v.setTypeface(medio);
        l.addView(v);
        return l;
    }

    // ---- Coach: cartões (planos, memória, conversas salvas) e o botão que abre a conversa ----

    LinearLayout entrada;          // botão flutuante "Pergunte ao Orbe Intelligence"

    void mostrarConversa() {
        LinearLayout c = paginas[1];
        if (cabecalhoConversa == null) {
            c.removeAllViews();
            LinearLayout tt = new LinearLayout(this);
            tt.setOrientation(LinearLayout.VERTICAL);
            tt.addView(rotulo("SUA IA DE SAÚDE"));
            TextView t = texto("Orbe Intelligence", 30, Tema.texto);
            t.setTypeface(negrito);
            tt.addView(t);
            c.addView(tt);
            TextView intro = texto("Pergunte sobre o seu dia ou peça um gráfico (\"como foi meu sono este mês?\"). Cada conversa fica salva aqui.", 14, Tema.texto2);
            intro.setPadding(0, 6 * d, 0, 0);
            c.addView(intro);
            cabecalhoConversa = new LinearLayout(this);
            cabecalhoConversa.setOrientation(LinearLayout.VERTICAL);
            c.addView(cabecalhoConversa);
            recarregarCoach();

            // botão de vidro: abre a conversa em tela cheia
            Vidro b = new Vidro(this, 28 * d, rolagens[1]);
            b.forca(0.7f);
            b.setOrientation(LinearLayout.HORIZONTAL);
            b.setGravity(Gravity.CENTER_VERTICAL);
            b.setPadding(18 * d, 0, 8 * d, 0);
            android.widget.ImageView ic = new android.widget.ImageView(this);
            ic.setImageResource(R.drawable.ic_ia);
            ic.setImageTintList(android.content.res.ColorStateList.valueOf(Tema.SONO));
            b.addView(ic, new LinearLayout.LayoutParams(22 * d, 22 * d));
            TextView rot = texto("Pergunte ao Orbe Intelligence", 15, Tema.texto);
            rot.setTypeface(medio);
            rot.setPadding(12 * d, 0, 0, 0);
            b.addView(rot, new LinearLayout.LayoutParams(0, -2, 1));
            TextView seta = texto("↑", 18, Tema.textoBotao);
            seta.setGravity(Gravity.CENTER);
            seta.setTypeface(negrito);
            seta.setBackground(fundoCor(Tema.botao, 20));
            b.addView(seta, new LinearLayout.LayoutParams(40 * d, 40 * d));
            b.setOnClickListener(v -> { if (telaAberta == null) new Chat(this, null).abrir(null); });
            entrada = b;
            FrameLayout.LayoutParams ep = new FrameLayout.LayoutParams(-1, 56 * d, Gravity.BOTTOM);
            ep.setMargins(16 * d, 0, 16 * d, baixoInset + 92 * d);
            raiz.addView(entrada, ep);
            rolagens[1].setPadding(18 * d, topoInset + 12 * d, 18 * d, baixoInset + 170 * d);
        }
        entrada.setVisibility(View.VISIBLE);
    }

    // Redesenha os cartões da aba Coach (planos, memória e conversas salvas)
    void recarregarCoach() {
        if (cabecalhoConversa == null) return;
        cabecalhoConversa.removeAllViews();
        cabecalhoConversa.addView(intel.cartaoPlanos(), margem(14));
        cabecalhoConversa.addView(intel.cartaoMemoria(), margem(10));
        cabecalhoConversa.addView(Chat.cartoes(this));
    }

    // Últimos 30 dias do histórico, compactos, para a IA fazer gráficos e comparações
    org.json.JSONArray historicoCompacto() {
        org.json.JSONArray a = new org.json.JSONArray();
        if (historico == null) return a;
        java.time.LocalDate ini = java.time.LocalDate.now(Dia.FUSO).minusDays(29);
        for (java.util.Map.Entry<java.time.LocalDate, org.json.JSONObject> e : historico.tailMap(ini).entrySet()) {
            try {
                org.json.JSONObject o = new org.json.JSONObject(e.getValue().toString());
                o.put("dia", e.getKey().format(java.time.format.DateTimeFormatter.ofPattern("dd/MM")));
                o.remove("deitou"); o.remove("acordou");
                for (String k : new String[]{"rec", "sono", "ene", "est"}) if (o.optInt(k, 0) < 0) o.remove(k);   // -1 = sem dado
                a.put(o);
            } catch (Exception ignored) {
            }
        }
        return a;
    }

    static String limparMarkdown(String s) {
        return s.replace("**", "").replace("__", "").replaceAll("(?m)^#+\\s*", "");
    }

    // ---- Dados (o que chega do Health Connect) ----

    void mostrarDados() {
        LinearLayout c = paginas[2];
        c.removeAllViews();
        LinearLayout tt = new LinearLayout(this);
        tt.setOrientation(LinearLayout.VERTICAL);
        tt.addView(rotulo("HEALTH CONNECT"));
        TextView t = texto("Dados", 30, Tema.texto);
        t.setTypeface(negrito);
        tt.addView(t);
        c.addView(tt);
        TextView lendo = texto("Lendo…", 14, Tema.texto2);
        lendo.setPadding(0, 16 * d, 0, 0);
        c.addView(lendo);
        fila.execute(() -> {
            List<Dados.Resultado> l = dados.inventario();
            principal.post(() -> {
                c.removeView(lendo);
                List<Dados.Resultado> com = new ArrayList<>(), sem = new ArrayList<>();
                for (Dados.Resultado r : l) (r.registros > 0 ? com : sem).add(r);
                Map<String, Integer> apps = new java.util.LinkedHashMap<>();
                for (Dados.Resultado r : com) r.origens.forEach((k, v) -> apps.merge(k, v, Integer::sum));
                StringBuilder f = new StringBuilder();
                for (String a : apps.keySet()) f.append(f.length() > 0 ? ", " : "").append(dados.nomeApp(a));
                TextView gasto = texto("IA: " + IA.gastoMes(this) + " (estimado pelo app)", 13, Tema.texto3);
                gasto.setPadding(0, 6 * d, 0, 0);
                c.addView(gasto);
                TextView res = texto(com.size() + " de " + l.size() + " tipos chegando nos últimos " + Dados.DIAS + " dias"
                    + (f.length() > 0 ? " · de " + f : ""), 14, Tema.texto2);
                res.setPadding(0, 6 * d, 0, 0);
                c.addView(res);
                LinearLayout lista = cartao();
                lista.setPadding(16 * d, 4 * d, 16 * d, 4 * d);
                boolean primeiro = true;
                for (Dados.Resultado r : com) {
                    if (!primeiro) lista.addView(separador());
                    primeiro = false;
                    LinearLayout lin = new LinearLayout(this);
                    lin.setGravity(Gravity.CENTER_VERTICAL);
                    lin.setPadding(0, 12 * d, 0, 12 * d);
                    LinearLayout e = new LinearLayout(this);
                    e.setOrientation(LinearLayout.VERTICAL);
                    e.addView(texto(r.tipo.nome, 14, Tema.texto));
                    e.addView(texto((r.ultimo != null ? Dados.quando(r.ultimo) + " · " : "") + r.registros + " registros", 12, Tema.texto3));
                    lin.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
                    TextView v = texto(r.ultimoValor == null ? "—" : r.ultimoValor, 14, Tema.texto2);
                    v.setGravity(Gravity.END);
                    lin.addView(v, new LinearLayout.LayoutParams(0, -2, 0.9f));
                    lista.addView(lin);
                }
                c.addView(lista, margem(14));
                if (!sem.isEmpty()) {
                    StringBuilder s = new StringBuilder();
                    for (Dados.Resultado r : sem) s.append(s.length() > 0 ? " · " : "").append(r.tipo.nome).append(r.permitido ? "" : " (sem permissão)");
                    TextView x = texto("Não chegam: " + s, 13, Tema.texto3);
                    x.setLineSpacing(0, 1.2f);
                    x.setPadding(4 * d, 14 * d, 4 * d, 0);
                    c.addView(x);
                }
            });
        });
    }

    // ---- fotos de refeição ----

    static final int FOTO = 7, GALERIA = 8, CODIGO = 9;
    android.net.Uri fotoUri;

    static java.util.TreeMap<java.time.LocalDate, org.json.JSONObject> historicoSalvo(android.content.Context c) {
        return Historico.ler(c);
    }

    // Câmera grava direto num arquivo de Pictures/OrbeHealth (sem precisar de FileProvider)
    void tirarFoto() {
        try {
            android.content.ContentValues v = new android.content.ContentValues();
            v.put(android.provider.MediaStore.Images.Media.DISPLAY_NAME, "refeicao-" + System.currentTimeMillis() + ".jpg");
            v.put(android.provider.MediaStore.Images.Media.MIME_TYPE, "image/jpeg");
            v.put(android.provider.MediaStore.Images.Media.RELATIVE_PATH, "Pictures/OrbeHealth");
            fotoUri = getContentResolver().insert(android.provider.MediaStore.Images.Media.EXTERNAL_CONTENT_URI, v);
            android.content.Intent i = new android.content.Intent(android.provider.MediaStore.ACTION_IMAGE_CAPTURE)
                .putExtra(android.provider.MediaStore.EXTRA_OUTPUT, fotoUri)
                .addFlags(android.content.Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
            startActivityForResult(i, FOTO);
        } catch (Exception e) {
            android.widget.Toast.makeText(this, "Não consegui abrir a câmera", android.widget.Toast.LENGTH_SHORT).show();
        }
    }

    // Código de barras: foto pela câmera, lida no próprio celular (Codigo); se não der, a IA leve lê os números
    void lerCodigo() {
        tirarFoto();
        fotoParaCodigo = true;
    }

    boolean fotoParaCodigo;

    void processarCodigo(android.net.Uri u) {
        diario.analisando = "Lendo o código de barras…";
        irPara(3);
        rede.execute(() -> {
            String codigo = null, b64 = null;
            try {
                android.graphics.Bitmap b = android.graphics.ImageDecoder.decodeBitmap(
                    android.graphics.ImageDecoder.createSource(getContentResolver(), u), (dec, info, src) -> {
                        int w = info.getSize().getWidth(), hh = info.getSize().getHeight();
                        float esc = Math.min(1f, 2000f / Math.max(w, hh));
                        dec.setTargetSize(Math.max(1, Math.round(w * esc)), Math.max(1, Math.round(hh * esc)));
                        dec.setAllocator(android.graphics.ImageDecoder.ALLOCATOR_SOFTWARE);
                    });
                codigo = Codigo.ler(b);
                java.io.ByteArrayOutputStream o = new java.io.ByteArrayOutputStream();
                android.graphics.Bitmap menor = android.graphics.Bitmap.createScaledBitmap(b, Math.max(1, b.getWidth() * 1024 / Math.max(b.getWidth(), b.getHeight())),
                    Math.max(1, b.getHeight() * 1024 / Math.max(b.getWidth(), b.getHeight())), true);
                menor.compress(android.graphics.Bitmap.CompressFormat.JPEG, 85, o);
                b64 = android.util.Base64.encodeToString(o.toByteArray(), android.util.Base64.NO_WRAP);
                if (codigo == null && ia.chave() != null) codigo = ia.numerosDoCodigo(b64);
            } catch (Exception e) {
                android.util.Log.w("OrbeHealth", "código: " + e);
            }
            String c = codigo, f = b64;
            getContentResolver().delete(u, null, null);          // a foto do código não precisa ficar na galeria
            principal.post(() -> comida.codigoLido(c, f));
        });
    }

    void escolherFoto() {
        startActivityForResult(new android.content.Intent(android.provider.MediaStore.ACTION_PICK_IMAGES).setType("image/*"), GALERIA);
    }

    @Override
    protected void onActivityResult(int pedido, int resultado, android.content.Intent dados) {
        super.onActivityResult(pedido, resultado, dados);
        if (resultado != RESULT_OK) {
            fotoParaCodigo = false;
            if (pedido == FOTO && fotoUri != null) getContentResolver().delete(fotoUri, null, null);
            return;
        }
        android.net.Uri u = pedido == FOTO ? fotoUri : dados == null ? null : dados.getData();
        if (u == null) return;
        if (pedido == FOTO && fotoParaCodigo) {
            fotoParaCodigo = false;
            processarCodigo(u);
            return;
        }
        // detalhe opcional antes de mandar para a IA
        EditText nota = new EditText(this);
        nota.setHint("Ex.: 200 g de arroz, sem óleo (opcional)");
        nota.setSingleLine(true);
        FrameLayout caixa = new FrameLayout(this);
        caixa.setPadding(22 * d, 8 * d, 22 * d, 0);
        caixa.addView(nota);
        new android.app.AlertDialog.Builder(this).setTitle("Algum detalhe da refeição?").setView(caixa)
            .setPositiveButton("Analisar", (dl, w) -> analisarFoto(u, nota.getText().toString().trim()))
            .setNegativeButton("Pular", (dl, w) -> analisarFoto(u, ""))
            .setCancelable(false).show();
    }

    void analisarFoto(android.net.Uri u, String nota) {
        if (ia.chave() == null) {
            android.widget.Toast.makeText(this, "A IA ainda não tem a chave", android.widget.Toast.LENGTH_LONG).show();
            return;
        }
        diario.analisando = "✦  Lendo a foto…";
        irPara(3);
        rede.execute(() -> {
            String erro = null;
            try {
                // reduz para no máximo 1024 px (mais que isso só gasta, a IA não enxerga melhor)
                android.graphics.Bitmap b = android.graphics.ImageDecoder.decodeBitmap(
                    android.graphics.ImageDecoder.createSource(getContentResolver(), u), (dec, info, src) -> {
                        int w = info.getSize().getWidth(), hh = info.getSize().getHeight();
                        float esc = Math.min(1f, 1024f / Math.max(w, hh));
                        dec.setTargetSize(Math.max(1, Math.round(w * esc)), Math.max(1, Math.round(hh * esc)));
                        dec.setAllocator(android.graphics.ImageDecoder.ALLOCATOR_SOFTWARE);
                    });
                java.io.ByteArrayOutputStream o = new java.io.ByteArrayOutputStream();
                b.compress(android.graphics.Bitmap.CompressFormat.JPEG, 82, o);
                String b64 = android.util.Base64.encodeToString(o.toByteArray(), android.util.Base64.NO_WRAP);
                org.json.JSONObject r = ia.refeicao(b64, nota);
                r.put("hora", Dia.hora(java.time.Instant.now()));
                if (!nota.isEmpty()) r.put("nota", nota);
                Diario.adicionarRefeicao(this, r);
            } catch (Exception e) {
                erro = e.getMessage();
            }
            String f = erro;
            principal.post(() -> {
                diario.analisando = f == null ? null : "Não consegui ler a foto (" + f + ")";
                diario.mostrar(paginas[3]);
                if (f == null) pedirResumo(true);
            });
        });
    }

    // ---- pedir acesso ----

    void mostrarPedido() {
        LinearLayout c = paginas[0];
        c.removeAllViews();
        c.addView(cabecalho());
        LinearLayout k = cartao();
        TextView t = texto("Conectar ao Health Connect", 18, Tema.texto);
        t.setTypeface(medio);
        k.addView(t);
        TextView x = texto("O Orbe Health lê o que o seu Fitbit Air manda para o app Health: sono, batimentos, HRV, passos e exercícios. Os dados ficam no celular.", 14, Tema.texto2);
        x.setLineSpacing(0, 1.2f);
        x.setPadding(0, 8 * d, 0, 0);
        k.addView(x);
        TextView b = botao("Permitir acesso");
        b.setOnClickListener(v -> requestPermissions(Dados.todasPermissoes(), 1));
        k.addView(b, margem(16));
        c.addView(k, margem(16));
    }

    @Override
    public void onRequestPermissionsResult(int pedido, String[] p, int[] r) {
        if (pedido == 3) {
            if (planoPendente != null && checkSelfPermission(android.Manifest.permission.WRITE_CALENDAR) == android.content.pm.PackageManager.PERMISSION_GRANTED)
                intel.paraAgenda((String) planoPendente[0], (org.json.JSONObject) planoPendente[1]);
            planoPendente = null;
            return;
        }
        carregar(false);
    }


    // ---- peças visuais ----

    // Cartão de vidro fosco (as manchas do fundo aparecem desfocadas por trás)
    LinearLayout cartao() {
        Vidro c = new Vidro(this, 24 * d, null);
        c.setPadding(18 * d, 16 * d, 18 * d, 16 * d);
        vidros.add(c);
        return c;
    }

    View separador() {
        View v = new View(this);
        v.setBackgroundColor(Tema.linha);
        v.setLayoutParams(new LinearLayout.LayoutParams(-1, Math.max(1, d / 2)));
        return v;
    }

    GradientDrawable fundoCor(int cor, int raio) {
        GradientDrawable g = new GradientDrawable();
        g.setCornerRadius(raio * d);
        g.setColor(cor);
        return g;
    }

    TextView botao(String s) {
        TextView t = texto(s, 15, Tema.textoBotao);
        t.setTypeface(medio);
        t.setGravity(Gravity.CENTER);
        t.setPadding(0, 13 * d, 0, 13 * d);
        t.setBackground(fundoCor(Tema.botao, 18));
        return t;
    }

    TextView rotulo(String s) {
        TextView t = texto(s, 11, Tema.texto3);
        t.setTypeface(medio);
        t.setLetterSpacing(0.12f);
        return t;
    }

    TextView texto(String s, int tam, int cor) {
        TextView v = new TextView(this);
        v.setText(s);
        v.setTextSize(tam);
        v.setTextColor(cor);
        return v;
    }

    LinearLayout.LayoutParams margem(int topo) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
        p.topMargin = topo * d;
        return p;
    }

    static String horas(long min) {
        return min >= 60 ? (min / 60) + "h" + String.format(Locale.ROOT, "%02d", min % 60) : min + " min";
    }

    static String num(double v) {
        return Math.abs(v - Math.round(v)) < 0.05 ? String.valueOf(Math.round(v)) : String.format(new Locale("pt", "BR"), "%.1f", v);
    }

    static String dataHoje() {
        String[] dias = {"DOMINGO", "SEGUNDA", "TERÇA", "QUARTA", "QUINTA", "SEXTA", "SÁBADO"};
        String[] meses = {"JAN", "FEV", "MAR", "ABR", "MAI", "JUN", "JUL", "AGO", "SET", "OUT", "NOV", "DEZ"};
        Calendar c = Calendar.getInstance();
        return dias[c.get(Calendar.DAY_OF_WEEK) - 1] + " · " + c.get(Calendar.DAY_OF_MONTH) + " " + meses[c.get(Calendar.MONTH)];
    }
}

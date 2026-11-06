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

// Orbe Health. A barra é Hoje, Diário, +, Fitness e Biologia.
// Hoje mostra as três notas, o texto da IA e o estresse com a energia.
// Fitness junta o calendário, o esforço e os treinos. Biologia junta os
// sinais, o sono e o que chega do Health Connect. A conversa com a IA abre
// por cima, a partir do cartão de Hoje ou do +.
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
    // páginas: 0 Hoje, 1 conversa, 2 Biologia, 3 Diário, 4 Fitness
    static final int PAGINAS = 5;
    // deslizar: Hoje, Diário, Fitness, Biologia (o + no meio da barra não é página)
    static final int[] ORDEM = {0, 3, 4, 2};
    static final int[] BARRA = {0, 3, 4, 2};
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
    int geracaoBio;                // descarta um inventário do Health Connect que chegou atrasado
    SharedPreferences prefs;
    java.util.TreeMap<java.time.LocalDate, org.json.JSONObject> historico;
    Detalhe detalheAberto;
    Runnable telaAberta;           // fecha a tela de Tendências, se aberta
    Dia.Fonte fonte;               // dados lidos do Health Connect (para Força)
    View faixa;                    // fundo atrás da barra de status (fica por cima das telas)

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        I18n.iniciar(this);
        Tema.iniciar(this);
        d = Math.round(getResources().getDisplayMetrics().density);
        leve = Tema.fNormal;
        medio = Tema.fMedio;
        negrito = Tema.fSemi;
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
        FrameLayout.LayoutParams bp = new FrameLayout.LayoutParams(-1, 64 * d, Gravity.BOTTOM);
        bp.setMargins(16 * d, 0, 16 * d + 72 * d, 12 * d);
        raiz.addView(criarBarra(), bp);
        raiz.addView(criarMais(), new FrameLayout.LayoutParams(64 * d, 64 * d, Gravity.BOTTOM | Gravity.END));
        raiz.addView(criarPergunta(), new FrameLayout.LayoutParams(-1, 46 * d, Gravity.BOTTOM));
        // tudo que rola redesenha o vidro (os cartões mudam o recorte do fundo; a barra, o desfoque)
        raiz.getViewTreeObserver().addOnScrollChangedListener(this::atualizarVidros);

        raiz.setOnApplyWindowInsetsListener((v, ins) -> {
            android.graphics.Insets s = ins.getInsets(WindowInsets.Type.systemBars());
            android.graphics.Insets t = ins.getInsets(WindowInsets.Type.ime());
            topoInset = s.top;
            baixoInset = Math.max(s.bottom, t.bottom);
            for (ScrollView r : rolagens) r.setPadding(18 * d, s.top + 8 * d, 18 * d, s.bottom + 150 * d);
            faixa.getLayoutParams().height = s.top;
            faixa.requestLayout();
            ((FrameLayout.LayoutParams) barra.getLayoutParams()).bottomMargin = s.bottom + 10 * d;
            barra.requestLayout();
            FrameLayout.LayoutParams mp = (FrameLayout.LayoutParams) mais.getLayoutParams();
            mp.setMargins(0, 0, 16 * d, s.bottom + 10 * d);
            mais.requestLayout();
            FrameLayout.LayoutParams pp = (FrameLayout.LayoutParams) pergunta.getLayoutParams();
            pp.setMargins(16 * d, 0, 16 * d, s.bottom + 10 * d + 64 * d + 10 * d);
            pergunta.requestLayout();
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
                frase = I18n.t("Teste sem IA: ") + e.getMessage();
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
        // Voltar de outro app logo depois não relê tudo; o ↻ atualiza na hora
        boolean recente = dia != null && dia.alvo.equals(java.time.LocalDate.now(Dia.FUSO))
            && android.os.SystemClock.elapsedRealtime() - ultimaLeitura < REVALIDAR_MS;
        if (!recente) carregar(false);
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
        String[] nomes = {I18n.t("Hoje"), I18n.t("Diário"), I18n.t("Fitness"), I18n.t("Biologia")};
        int[] icones = {R.drawable.ic_hoje, R.drawable.ic_diario, R.drawable.ic_dados, R.drawable.ic_coracao};
        android.widget.LinearLayout[] itens = new android.widget.LinearLayout[BARRA.length];
        for (int pos = 0; pos < BARRA.length; pos++) {
            final int k = BARRA[pos];
            LinearLayout it = new LinearLayout(this);
            it.setOrientation(LinearLayout.VERTICAL);
            it.setGravity(Gravity.CENTER);
            android.widget.ImageView ic = new android.widget.ImageView(this);
            ic.setImageResource(icones[pos]);
            it.addView(ic, new LinearLayout.LayoutParams(23 * d, 23 * d));
            TextView t = texto(nomes[pos], 10, Tema.texto2);
            t.setTypeface(medio);
            t.setGravity(Gravity.CENTER);
            t.setSingleLine(true);
            t.setPadding(0, 2 * d, 0, 0);
            it.addView(t, new LinearLayout.LayoutParams(-2, -2));
            it.setContentDescription(nomes[pos]);
            it.setOnClickListener(v -> {
                v.performHapticFeedback(android.view.HapticFeedbackConstants.CLOCK_TICK);
                if (k < 0) abrirMais();
                else irPara(k);
            });
            if (k >= 0) abas[k] = t;
            itens[pos] = it;
            barra.addView(it, new LinearLayout.LayoutParams(0, -1, 1));
        }
        barra.itens = itens;
        barra.posicionar(slotDe(indiceOrdem(aba)));
        barra.pintarItens();
        return barra;
    }

    Vidro mais, pergunta;

    // Botão redondo de vidro com o +, ao lado da barra (como no Bevel)
    View criarMais() {
        mais = new Vidro(this, 32 * d, rolagens);
        mais.forca(0.75f);
        mais.tinta = Tema.escuro ? 0xB30E0E14 : 0xC7FFFFFF;
        mais.desfoque = 18 * d;
        mais.setGravity(Gravity.CENTER);
        mais.setElevation(10 * d);
        mais.setOutlineProvider(new android.view.ViewOutlineProvider() {
            public void getOutline(View v, android.graphics.Outline o) { o.setOval(0, 0, v.getWidth(), v.getHeight()); o.setAlpha(0.6f); }
        });
        android.widget.ImageView ic = new android.widget.ImageView(this);
        ic.setImageResource(R.drawable.ic_mais);
        ic.setImageTintList(android.content.res.ColorStateList.valueOf(Tema.texto));
        mais.addView(ic, new LinearLayout.LayoutParams(26 * d, 26 * d));
        mais.setContentDescription(I18n.t("Registrar"));
        mais.setOnClickListener(v -> { v.performHapticFeedback(android.view.HapticFeedbackConstants.CLOCK_TICK); abrirMais(); });
        return mais;
    }

    // Pílula "Pergunte ao Orbe" acima da barra: abre a conversa com a IA
    View criarPergunta() {
        pergunta = new Vidro(this, 23 * d, rolagens);
        pergunta.forca(0.6f);
        pergunta.tinta = Tema.escuro ? 0xA60E0E14 : 0xBFFFFFFF;
        pergunta.desfoque = 18 * d;
        pergunta.setOrientation(LinearLayout.HORIZONTAL);
        pergunta.setGravity(Gravity.CENTER_VERTICAL);
        pergunta.setPadding(16 * d, 0, 16 * d, 0);
        pergunta.setElevation(8 * d);
        pergunta.setOutlineProvider(new android.view.ViewOutlineProvider() {
            public void getOutline(View v, android.graphics.Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), 23 * d); o.setAlpha(0.5f); }
        });
        android.widget.ImageView ic = new android.widget.ImageView(this);
        ic.setImageResource(R.drawable.ic_ia);
        ic.setImageTintList(android.content.res.ColorStateList.valueOf(Tema.SONO));
        pergunta.addView(ic, new LinearLayout.LayoutParams(20 * d, 20 * d));
        TextView t = texto(I18n.t("Pergunte ao Orbe…"), 14, Tema.texto3);
        t.setPadding(10 * d, 0, 0, 0);
        pergunta.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        pergunta.setContentDescription(I18n.t("Pergunte ao Orbe Intelligence"));
        pergunta.setOnClickListener(v -> { if (telaAberta == null) new Chat(this, null).abrir(null); });
        return pergunta;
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
        if (mais != null) mais.invalidate();
        if (pergunta != null) pergunta.invalidate();
        faixa.invalidate();
        if (entrada != null) entrada.invalidate();
    }

    void irPara(int k) {
        aba = k;
        for (int i = 0; i < PAGINAS; i++) rolagens[i].setVisibility(i == k ? View.VISIBLE : View.GONE);
        if (entrada != null) entrada.setVisibility(k == 1 ? View.VISIBLE : View.GONE);
        if (pergunta != null) pergunta.setVisibility(k == 1 ? View.GONE : View.VISIBLE);
        pintarAbas();
        if (k == 1) mostrarConversa();
        if (k == 2) mostrarBiologia();
        if (k == 3) diario.mostrar(paginas[3]);
        if (k == 4) mostrarFitness();
    }

    void pintarAbas() {
        int i = indiceOrdem(aba);
        if (barra != null && i >= 0) barra.irPara(slotDe(i));      // a gota escorre até a aba
    }

    // -1 quando a página não entra no deslize (a conversa)
    static int indiceOrdem(int pagina) {
        for (int i = 0; i < ORDEM.length; i++) if (ORDEM[i] == pagina) return i;
        return -1;
    }

    // A barra tem um + no meio, então Fitness e Biologia ficam um espaço à frente
    static float slotDe(float ordem) {
        return ordem;
    }

    void abrirMais() {
        Diario.limparAlvo();
        String[] op = {I18n.t("Foto da refeição"), I18n.t("Código de barras"), I18n.t("Abrir o diário"), I18n.t("Perguntar")};
        new android.app.AlertDialog.Builder(this).setTitle(I18n.t("Registrar")).setItems(op, (dl, i) -> {
            if (i == 0) tirarFoto();
            else if (i == 1) lerCodigo();
            else if (i == 2) irPara(3);
            else irPara(1);
        }).show();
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

        boolean livre() { return telaAberta == null && detalheAberto == null && indiceOrdem(aba) >= 0; }

        // Telas abertas por cima (detalhes, ajustes, treino) ficam acima da barra, que tem sombra (elevação)
        @Override
        public void onViewAdded(View v) {
            super.onViewAdded(v);
            if (barra == null || v == barra || v == faixa || v == entrada || v == mais || v == pergunta) return;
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
            int w = getWidth(), pos = indiceOrdem(aba), ultima = ORDEM.length - 1;
            // resistência nas pontas (não há tela antes da primeira nem depois da última)
            if ((pos == 0 && dx > 0) || (pos == ultima && dx < 0)) dx = dx / 3;
            ultimoDx = dx;
            int vizinha = dx < 0 ? pos + 1 : pos - 1;
            for (int i = 0; i < PAGINAS; i++) {
                int p = indiceOrdem(i);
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
            barra.arrastar(slotDe(pos - dx / w));
            atualizarVidros();
        }

        void soltar(float vx) {
            int w = getWidth(), pos = indiceOrdem(aba);
            float min = 400 * getResources().getDisplayMetrics().density;
            int alvo = pos;
            if ((ultimoDx < -w * 0.3f || vx < -min) && pos < ORDEM.length - 1) alvo = pos + 1;
            else if ((ultimoDx > w * 0.3f || vx > min) && pos > 0) alvo = pos - 1;
            float de = ultimoDx, ate = alvo == pos ? 0 : (alvo > pos ? -w : w);
            final int destino = alvo;
            android.animation.ValueAnimator a = android.animation.ValueAnimator.ofFloat(de, ate);
            a.setDuration(Math.max(140, (long) (Math.abs(ate - de) / w * 320)));
            a.setInterpolator(new android.view.animation.DecelerateInterpolator(1.6f));
            a.addUpdateListener(x -> {
                float dx = (float) x.getAnimatedValue();
                for (int i = 0; i < PAGINAS; i++) {
                    int p = indiceOrdem(i);
                    if (p < 0 || rolagens[i].getVisibility() != VISIBLE) continue;
                    rolagens[i].setTranslationX(dx + (p - pos) * w);
                }
                if (entrada != null) entrada.setTranslationX(rolagens[1].getTranslationX());
                atualizarVidros();
            });
            a.addListener(new android.animation.AnimatorListenerAdapter() {
                @Override public void onAnimationEnd(android.animation.Animator an) {
                    for (ScrollView r : rolagens) r.setTranslationX(0);
                    if (entrada != null) entrada.setTranslationX(0);
                    irPara(ORDEM[destino]);
                }
            });
            barra.irPara(slotDe(destino));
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
        else if (k == 2 && paginas[2].getChildCount() == 0) mostrarBiologia();
        else if (k == 3 && paginas[3].getChildCount() == 0) diario.mostrar(paginas[3]);
        else if (k == 4 && paginas[4].getChildCount() == 0) mostrarFitness();
    }

    // ---- dados ----

    boolean carregando;            // o ↻ fica girando enquanto lê o Health Connect
    static final long REVALIDAR_MS = 2 * 60_000;
    long ultimaLeitura;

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
        b.setPadding(10 * d, 10 * d, 10 * d, 10 * d);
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
            TextView t = texto(I18n.t("Lendo seus dados…"), 15, Tema.texto2);
            t.setPadding(4 * d, 24 * d, 0, 0);
            paginas[0].addView(t);
        }
        carregando = true;
        if (dia != null) mostrarHoje();
        ultimaLeitura = android.os.SystemClock.elapsedRealtime();
        boolean primeira = dia == null;
        fila.execute(() -> {
            Dia.Fonte fonte;
            if (primeira) {
                // Mostra as notas de hoje logo; o resto dos batimentos chega logo abaixo
                fonte = Dia.Fonte.buscarRapida(dados, Dia.DIAS_BASE + 5);
                Dia rapido = new Dia(this, fonte, java.time.LocalDate.now(Dia.FUSO)).calcular();
                java.util.TreeMap<java.time.LocalDate, org.json.JSONObject> salvo = historicoSalvo(this);
                principal.post(() -> {
                    if (dia != null) return;
                    dia = rapido;
                    historico = salvo;
                    if (chaveResumo().equals(prefs.getString("chave", null))) resumoIA = prefs.getString("texto", null);
                    mostrarHoje();
                    if (aba == 2) mostrarBiologia();
                    if (aba == 3) diario.mostrar(paginas[3]);
                });
                fonte.completar(dados, Dia.DIAS_BASE + 5);
            } else {
                fonte = Dia.Fonte.buscar(dados, Dia.DIAS_BASE + 5);
            }
            Dia novo = new Dia(this, fonte, java.time.LocalDate.now(Dia.FUSO)).calcular();
            java.util.TreeMap<java.time.LocalDate, org.json.JSONObject> h = Historico.atualizar(this, fonte, novo);
            Widget.atualizar(this, novo);
            Dia.Fonte fonteLida = fonte;
            principal.post(() -> {
                this.fonte = fonteLida;
                carregando = false;
                dia = novo;
                historico = h;
                rede.execute(() -> Recordes.verificarNovos(this));
                atualizarClima(false);
                Manha.agendar(this);
                mostrarHoje();
                if (aba == 2) mostrarBiologia();
                if (aba == 3) diario.mostrar(paginas[3]);     // o Diário usa o peso (metas) e o dia (linha do tempo)
                if (aba == 4) mostrarFitness();
                pedirResumo(forcarIA);
            });
        });
    }

    String chaveResumo() {
        return java.time.LocalDate.now() + "|" + dia.recuperacao + "|" + dia.sono + "|" + (dia.esforco / 10) + (I18n.ingles ? "|en" : "");
    }

    // O resumo da IA é guardado por dia; refaz quando as notas mudam ou ao atualizar
    void pedirResumo(boolean forcar) {
        String chave = chaveResumo();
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
                txt = I18n.t("Não consegui falar com a IA agora (") + e.getMessage() + I18n.t("). Toque em ↻ para tentar de novo.");
            }
            String f = txt;
            principal.post(() -> { resumoCarregando = false; resumoIA = f; mostrarHoje(); });
        });
    }

    // ---- Hoje ----

    // Cabeçalho do Hoje no estilo Bevel: "Hoje, 1 de novembro ⌄" à esquerda, botões redondos à direita
    View cabecalho() {
        LinearLayout topo = new LinearLayout(this);
        topo.setGravity(Gravity.CENTER_VERTICAL);
        topo.setPadding(2 * d, 6 * d, 0, 0);
        java.time.LocalDate hoje = java.time.LocalDate.now(Dia.FUSO);
        String data = I18n.ingles ? "Today, " + hoje.format(java.time.format.DateTimeFormatter.ofPattern("MMMM d", I18n.local))
            : "Hoje, " + hoje.format(java.time.format.DateTimeFormatter.ofPattern("d 'de' MMMM", I18n.local));
        TextView t = texto(data + "  ⌄", 21, Tema.texto);
        t.setTypeface(Tema.fSemi);
        t.setSingleLine(true);
        t.setEllipsize(android.text.TextUtils.TruncateAt.END);
        t.setOnClickListener(v -> { diario.modo = 1; irPara(3); });       // o dia em detalhe fica na linha do tempo do Diário
        topo.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        android.widget.ImageView atualizar = botaoIcone(R.drawable.ic_atualizar);
        atualizar.setContentDescription(I18n.t("Atualizar"));
        atualizar.setOnClickListener(v -> { if (!carregando) carregar(true); });
        if (carregando) girar(atualizar);
        topo.addView(atualizar, new LinearLayout.LayoutParams(38 * d, 38 * d));
        android.widget.ImageView ajustes = botaoIcone(R.drawable.ic_ajustes);
        ajustes.setContentDescription(I18n.t("Ajustes"));
        ajustes.setOnClickListener(v -> { if (telaAberta == null && detalheAberto == null) new Ajustes(this).abrir(); });
        LinearLayout.LayoutParams ap = new LinearLayout.LayoutParams(38 * d, 38 * d);
        ap.leftMargin = 8 * d;
        topo.addView(ajustes, ap);
        return topo;
    }

    void mostrarHoje() {
        LinearLayout c = paginas[0];
        c.removeAllViews();
        c.addView(cabecalho());
        if (dia == null) return;

        // pílulas: estado do dia (como o "Active · Until changed") e energia (no lugar do clima)
        LinearLayout pilulas = new LinearLayout(this);
        pilulas.addView(chipEstado(), new LinearLayout.LayoutParams(0, -2, 1.45f));
        LinearLayout.LayoutParams ep = new LinearLayout.LayoutParams(0, -1, 1);
        ep.leftMargin = 8 * d;
        pilulas.addView(pilulaClima(), ep);
        c.addView(pilulas, margem(12));

        // um cartão: os três anéis com divisórias e, embaixo, a mensagem da IA
        LinearLayout caixa = cartao();
        caixa.setPadding(8 * d, 18 * d, 8 * d, 16 * d);
        LinearLayout aneis = new LinearLayout(this);
        aneis.setOrientation(LinearLayout.HORIZONTAL);
        aneis.addView(tocavel(colunaAnel("Esforço", Tema.ESFORCO, dia.esforco, null), "esforco"), new LinearLayout.LayoutParams(0, -2, 1));
        aneis.addView(divisoria(), new LinearLayout.LayoutParams(Math.max(1, d / 2), -1));
        aneis.addView(tocavel(colunaAnel("Recuperação", Tema.RECUPERACAO, dia.recuperacao, null), "recuperacao"), new LinearLayout.LayoutParams(0, -2, 1));
        aneis.addView(divisoria(), new LinearLayout.LayoutParams(Math.max(1, d / 2), -1));
        aneis.addView(tocavel(colunaAnel("Sono", Tema.SONO, dia.sono, null), "sono"), new LinearLayout.LayoutParams(0, -2, 1));
        caixa.addView(aneis, new LinearLayout.LayoutParams(-1, -2));
        View ia = mensagemIA();
        LinearLayout.LayoutParams ip = new LinearLayout.LayoutParams(-1, -2);
        ip.topMargin = 16 * d;
        ip.leftMargin = 10 * d;
        ip.rightMargin = 10 * d;
        caixa.addView(ia, ip);
        if (dia.diasDeDados < Dia.DIAS_CALIBRAR) {
            TextView aviso = texto(I18n.t("Aprendendo você · ") + Math.min(dia.diasDeDados + 1, Dia.DIAS_CALIBRAR) + I18n.t(" de ") + Dia.DIAS_CALIBRAR
                + I18n.t(" dias. Até lá as notas usam valores de referência junto com os seus."), 11, Tema.texto3);
            aviso.setPadding(10 * d, 10 * d, 10 * d, 0);
            caixa.addView(aviso);
        }
        c.addView(caixa, margem(10));

        View pergunta = perguntaTreino();
        if (pergunta != null) c.addView(pergunta, margem(12));

        c.addView(secao("Estresse e energia"), margem(24));
        c.addView(tocavel(cartaoEstresse(), "energia"), margem(10));
        c.addView(tocavel(cartaoEnergia(), "energia"), margem(10));
        c.addView(secao("Nutrição"), margem(24));
        c.addView(cartaoNutricao(), margem(10));
    }

    TextView secao(String s) {
        TextView t = texto(s, 20, Tema.texto);
        t.setTypeface(Tema.fSemi);
        t.setPadding(4 * d, 0, 0, 0);
        return t;
    }

    View divisoria() {
        View v = new View(this);
        v.setBackgroundColor(Tema.linha);
        return v;
    }

    // Pílula do clima (como no Bevel): ícone do tempo, temperatura e cidade
    View pilulaClima() {
        LinearLayout l = new LinearLayout(this);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(8 * d, 8 * d, 12 * d, 8 * d);
        l.setBackground(fundoCor(Tema.cartao, 26));
        if (!Tema.escuro) l.setElevation(1.5f * d);
        Object[] c = Clima.atual(this);
        boolean perm = Clima.temPermissao(this);
        TextView ic = texto(c == null ? (perm ? "🌡" : "📍") : Clima.icone((Integer) c[1], (Integer) c[2] == 1), 16, Tema.texto);
        ic.setGravity(Gravity.CENTER);
        ic.setBackground(fundoCor(Tema.escuro ? 0x1FFFFFFF : 0xFFF3F4F7, 18));
        l.addView(ic, new LinearLayout.LayoutParams(34 * d, 34 * d));
        LinearLayout tx = new LinearLayout(this);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(8 * d, 0, 0, 0);
        TextView v = texto(c == null ? I18n.t(perm ? "Clima" : "Ver o clima") : Math.round((Float) c[0]) + "°C", 14, Tema.texto);
        v.setTypeface(Tema.fSemi);
        v.setSingleLine(true);
        tx.addView(v);
        String cid = c == null ? I18n.t(perm ? "buscando…" : "toque para ativar") : (String) c[3];
        if (c != null && cid.length() > 15 && cid.contains(", ")) cid = cid.substring(0, cid.lastIndexOf(", "));   // "Rio de Janeiro, RJ" → "Rio de Janeiro"
        TextView s = texto(cid.isEmpty() ? I18n.t("agora") : cid, 12, Tema.texto3);
        s.setSingleLine(true);
        s.setEllipsize(android.text.TextUtils.TruncateAt.END);
        tx.addView(s);
        l.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        l.setOnClickListener(x -> {
            if (!Clima.temPermissao(this)) requestPermissions(new String[]{android.Manifest.permission.ACCESS_COARSE_LOCATION}, 4);
            else atualizarClima(true);
        });
        return l;
    }

    // Busca o clima em segundo plano (no máximo a cada 30 min, ou quando pedido) e redesenha o Hoje
    void atualizarClima(boolean forcar) {
        if (!Clima.temPermissao(this) || (!forcar && !Clima.velho(this))) return;
        rede.execute(() -> {
            if (Clima.atualizar(this)) principal.post(() -> { if (dia != null) mostrarHoje(); });
        });
    }

    // Pílula da energia: raio + % + descrição curta
    View pilulaEnergia() {
        LinearLayout l = new LinearLayout(this);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(8 * d, 8 * d, 12 * d, 8 * d);
        l.setBackground(fundoCor(Tema.cartao, 26));
        if (!Tema.escuro) l.setElevation(1.5f * d);
        TextView ic = texto("⚡", 15, Tema.texto);
        ic.setGravity(Gravity.CENTER);
        ic.setBackground(fundoCor(Tema.comAlfa(Tema.ENERGIA, 0x2E), 18));
        l.addView(ic, new LinearLayout.LayoutParams(34 * d, 34 * d));
        LinearLayout tx = new LinearLayout(this);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(8 * d, 0, 0, 0);
        TextView v = texto(dia.energia < 0 ? "—" : dia.energia + "%", 14, Tema.texto);
        v.setTypeface(Tema.fSemi);
        tx.addView(v);
        TextView s = texto("Energia", 12, Tema.texto3);
        tx.addView(s);
        l.addView(tx);
        l.setOnClickListener(x -> { if (detalheAberto == null) new Detalhe(this).abrir("energia"); });
        return l;
    }

    // Mensagem da IA dentro do cartão dos anéis: emoji + título e 3 linhas (toque para ler tudo)
    View mensagemIA() {
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        int h = Calendar.getInstance().get(Calendar.HOUR_OF_DAY);
        String titulo = (h < 12 ? "☀️ " : h < 18 ? "🌤 " : "🌙 ") + I18n.t(h < 12 ? "Bom dia" : h < 18 ? "Boa tarde" : "Boa noite");
        String corpo;
        if (ia.chave() == null) corpo = "A IA ainda não tem a chave. Coloque em Ajustes › Chave da API.";
        else if (resumoCarregando && resumoIA == null) corpo = "Analisando o seu dia…";
        else corpo = resumoIA == null ? "Toque em ↻ para gerar o resumo de hoje." : limparMarkdown(resumoIA).trim();
        if (resumoIA != null) {
            int nl = corpo.indexOf('\n');
            if (nl > 0 && nl < 70) { titulo = corpo.substring(0, nl).trim(); corpo = corpo.substring(nl + 1).trim(); }
        }
        TextView t = texto(titulo, 16, Tema.texto);
        t.setTypeface(Tema.fSemi);
        c.addView(t);
        TextView x = texto(corpo, 14, Tema.texto2);
        x.setLineSpacing(0, 1.25f);
        x.setPadding(0, 6 * d, 0, 0);
        x.setMaxLines(3);
        x.setEllipsize(android.text.TextUtils.TruncateAt.END);
        c.addView(x);
        if (resumoCarregando && resumoIA != null) c.addView(texto("atualizando…", 12, Tema.texto3));
        final String completo = corpo, tit = titulo;
        c.setOnClickListener(v -> {
            if (resumoIA == null) return;
            boolean aberto = x.getMaxLines() > 3;
            x.setMaxLines(aberto ? 3 : 40);
        });
        return c;
    }

    // Estresse de hoje: três números coloridos com divisórias, como no Bevel
    View cartaoEstresse() {
        LinearLayout c = cartao();
        LinearLayout cab = new LinearLayout(this);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        View bola = new View(this);
        bola.setBackground(fundoCor(Tema.RECUPERACAO, 4));
        cab.addView(bola, new LinearLayout.LayoutParams(8 * d, 8 * d));
        TextView t = texto("Estresse de hoje", 15, Tema.texto);
        t.setTypeface(medio);
        t.setPadding(8 * d, 0, 0, 0);
        cab.addView(t);
        c.addView(cab);
        c.addView(texto(I18n.t("Atualizado às ") + Dia.hora(java.time.Instant.now()), 12, Tema.texto3));
        double maior = Double.NaN, menor = Double.NaN, soma = 0;
        int n = 0;
        if (dia.estresseBloco != null) for (double v : dia.estresseBloco) {
            if (Double.isNaN(v)) continue;
            if (n == 0 || v > maior) maior = v;
            if (n == 0 || v < menor) menor = v;
            soma += v;
            n++;
        }
        int media = dia.estresse >= 0 ? dia.estresse : n == 0 ? -1 : (int) Math.round(soma / n);
        LinearLayout lin = new LinearLayout(this);
        lin.addView(numeroColorido(n == 0 ? "—" : String.valueOf(Math.round(maior)), "Maior", 0xFFFF6A3D), new LinearLayout.LayoutParams(0, -2, 1));
        lin.addView(divisoria(), new LinearLayout.LayoutParams(Math.max(1, d / 2), -1));
        lin.addView(numeroColorido(n == 0 ? "—" : String.valueOf(Math.round(menor)), "Menor", 0xFF2EC4B6), new LinearLayout.LayoutParams(0, -2, 1));
        lin.addView(divisoria(), new LinearLayout.LayoutParams(Math.max(1, d / 2), -1));
        lin.addView(numeroColorido(media < 0 ? "—" : String.valueOf(media), "Média", 0xFF2EC4B6), new LinearLayout.LayoutParams(0, -2, 1));
        c.addView(lin, margem(12));
        return c;
    }

    View numeroColorido(String v, String nome, int cor) {
        LinearLayout l = new LinearLayout(this);
        l.setOrientation(LinearLayout.VERTICAL);
        l.setPadding(12 * d, 0, 0, 0);
        TextView x = texto(v, 28, cor);           // cores vivas, como no Bevel (legíveis no claro e no escuro)
        x.setTypeface(Tema.fSemi);
        l.addView(x);
        l.addView(texto(nome, 13, Tema.texto2));
        return l;
    }

    // Energia: raio + barra de tracinhos (verdes até o nível atual)
    View cartaoEnergia() {
        LinearLayout c = cartao();
        c.setOrientation(LinearLayout.HORIZONTAL);
        c.setGravity(Gravity.CENTER_VERTICAL);
        c.setPadding(16 * d, 14 * d, 16 * d, 14 * d);
        TextView ic = texto("⚡", 18, Tema.RECUPERACAO);
        c.addView(ic);
        Tracos tr = new Tracos(this, dia.energia < 0 ? 0 : dia.energia / 100f);
        LinearLayout.LayoutParams tp = new LinearLayout.LayoutParams(0, 22 * d, 1);
        tp.leftMargin = 10 * d;
        tp.rightMargin = 10 * d;
        c.addView(tr, tp);
        TextView v = texto(dia.energia < 0 ? "—" : dia.energia + "%", 15, Tema.texto);
        v.setTypeface(Tema.fSemi);
        c.addView(v);
        return c;
    }

    static class Tracos extends View {
        final float fr;
        final android.graphics.Paint p = new android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG);
        Tracos(android.content.Context c, float fr) { super(c); this.fr = fr; }
        @Override
        protected void onDraw(android.graphics.Canvas c) {
            float d = getResources().getDisplayMetrics().density, w = getWidth(), h = getHeight();
            float passo = 4.2f * d;
            int n = (int) (w / passo), cheios = Math.round(n * Math.min(1, fr));
            p.setStrokeWidth(2f * d);
            p.setStrokeCap(android.graphics.Paint.Cap.ROUND);
            for (int i = 0; i < n; i++) {
                float t = n <= 1 ? 0 : (float) i / (n - 1);
                p.setColor(i < cheios ? misturar(0xFF7BE07F, 0xFF2FCB7E, t) : Tema.trilho);
                float x = i * passo + passo / 2;
                c.drawLine(x, 2 * d, x, h - 2 * d, p);
            }
        }
    }

    // Estado do dia, a partir da recuperação. Sem número inventado.
    View chipEstado() {
        String s, sub, ic;
        int cor;
        int rec = dia.recuperacao;
        if (rec < 0) { s = "Sem dados ainda"; cor = Tema.texto2; ic = "…"; sub = "Use o relógio esta noite"; }
        else if (rec >= 67) { s = "Pronto para treinar"; cor = Tema.RECUPERACAO; ic = "🏃"; sub = "Recuperação " + rec + "%"; }
        else if (rec >= 34) { s = "Treine com controle"; cor = Tema.ENERGIA; ic = "🚶"; sub = "Recuperação " + rec + "%"; }
        else { s = "Dia de recuperar"; cor = Tema.VERMELHO; ic = "🧘"; sub = "Recuperação " + rec + "%"; }
        LinearLayout l = new LinearLayout(this);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setPadding(8 * d, 8 * d, 12 * d, 8 * d);
        l.setBackground(fundoCor(Tema.cartao, 26));
        if (!Tema.escuro) l.setElevation(1.5f * d);
        TextView i = texto(ic, 15, Tema.texto);
        i.setGravity(Gravity.CENTER);
        android.graphics.drawable.GradientDrawable g = new android.graphics.drawable.GradientDrawable(
            android.graphics.drawable.GradientDrawable.Orientation.TL_BR, new int[]{misturar(cor, 0xFFFFFFFF, 0.25f), cor});
        g.setCornerRadius(18 * d);
        i.setBackground(g);
        l.addView(i, new LinearLayout.LayoutParams(34 * d, 34 * d));
        LinearLayout tx = new LinearLayout(this);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(10 * d, 0, 0, 0);
        TextView t = texto(s, 14, Tema.texto);
        t.setTypeface(Tema.fSemi);
        t.setSingleLine(true);
        t.setEllipsize(android.text.TextUtils.TruncateAt.END);
        tx.addView(t);
        TextView st = texto(I18n.t(sub.replaceAll(" \\d+%$", "")) + (rec >= 0 ? " " + rec + "%" : ""), 12, Tema.texto3);
        st.setSingleLine(true);
        tx.addView(st);
        l.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        TextView ch = texto("⌄", 14, Tema.texto3);
        l.addView(ch);
        l.setOnClickListener(v -> { if (detalheAberto == null) new Detalhe(this).abrir("recuperacao"); });
        return l;
    }

    // Prévia das tendências: 3 números com a variação das últimas 2 semanas
    View cartaoTendencias() {
        LinearLayout c = cartao();
        LinearLayout cab = new LinearLayout(this);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = texto(I18n.t("Tendências"), 17, Tema.texto);
        t.setTypeface(medio);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        android.widget.ImageView seta = new android.widget.ImageView(this);
        seta.setImageResource(R.drawable.ic_voltar);
        seta.setRotation(180);
        seta.setImageTintList(android.content.res.ColorStateList.valueOf(Tema.texto3));
        cab.addView(seta, new LinearLayout.LayoutParams(20 * d, 20 * d));
        c.addView(cab);
        c.addView(texto(I18n.t("HRV, repouso, sono, peso e mais, em 30 e 90 dias. A variação aparece com 4 semanas de dados."), 12, Tema.texto3));
        LinearLayout lin = new LinearLayout(this);
        String[][] m = {{"hrv", "HRV", "ms"}, {"rep", I18n.t("Repouso"), "bpm"}, {"dorm", I18n.t("Sono"), "h"}};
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

    // Maior, menor e média saem dos blocos reais do dia. Sem amostra, fica "—".
    View cartaoEstresseEnergia() {
        LinearLayout c = cartao();
        TextView t = texto(I18n.t("Estresse de hoje"), 15, Tema.texto2);
        t.setTypeface(medio);
        c.addView(t);
        double maior = Double.NaN, menor = Double.NaN, soma = 0;
        int n = 0;
        if (dia.estresseBloco != null) {
            for (double v : dia.estresseBloco) {
                if (Double.isNaN(v)) continue;
                if (n == 0 || v > maior) maior = v;
                if (n == 0 || v < menor) menor = v;
                soma += v;
                n++;
            }
        }
        String media = dia.estresse >= 0 ? dia.estresse + "%" : n == 0 ? "—" : Math.round(soma / n) + "%";
        LinearLayout lin = new LinearLayout(this);
        lin.addView(numero(I18n.t("Maior"), n == 0 ? "—" : Math.round(maior) + "%"), new LinearLayout.LayoutParams(0, -2, 1));
        lin.addView(numero(I18n.t("Menor"), n == 0 ? "—" : Math.round(menor) + "%"), new LinearLayout.LayoutParams(0, -2, 1));
        lin.addView(numero(I18n.t("Média"), media), new LinearLayout.LayoutParams(0, -2, 1));
        c.addView(lin, margem(10));
        c.addView(texto(n == 0 ? I18n.t("Precisa de mais batimentos em repouso hoje") : I18n.t("Tempo em estresse alto: ") + horas(dia.minEstresseAlto), 12, Tema.texto3));

        View sep = separador();
        LinearLayout.LayoutParams sp = new LinearLayout.LayoutParams(-1, Math.max(1, d / 2));
        sp.topMargin = 14 * d;
        sp.bottomMargin = 14 * d;
        c.addView(sep, sp);

        LinearLayout cab = new LinearLayout(this);
        cab.setGravity(Gravity.BOTTOM);
        LinearLayout tt = new LinearLayout(this);
        tt.setOrientation(LinearLayout.VERTICAL);
        tt.addView(rotulo(I18n.t("ENERGIA")));
        TextView v = texto(dia.energia < 0 ? "—" : dia.energia + "%", 28, Tema.texto);
        v.setTypeface(medio);
        tt.addView(v);
        cab.addView(tt, new LinearLayout.LayoutParams(0, -2, 1));
        String estado = dia.energia < 0 ? "" : dia.energia >= 70 ? "Bateria cheia" : dia.energia >= 40 ? "No meio do tanque" : dia.energia >= 20 ? "Guardando energia" : "Na reserva";
        TextView e = texto(estado, 14, Tema.texto2);
        e.setPadding(0, 0, 0, 6 * d);
        cab.addView(e);
        c.addView(cab);
        FrameLayout trilho = new FrameLayout(this);
        trilho.setBackground(fundoCor(Tema.trilho, 6));
        View cheio = new View(this);
        GradientDrawable g = new GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT, new int[]{0xFFFFD36F, Tema.ENERGIA});
        g.setCornerRadius(6 * d);
        cheio.setBackground(g);
        trilho.addView(cheio, new FrameLayout.LayoutParams(0, -1));
        trilho.addOnLayoutChangeListener((view, l, t0, r, b, ol, ot, orr, ob) -> {
            if (r - l == 0 || dia == null || dia.energia < 0) return;
            int w = Math.round((r - l) * dia.energia / 100f);
            if (cheio.getWidth() == w) return;
            cheio.getLayoutParams().width = w;
            cheio.requestLayout();
        });
        LinearLayout.LayoutParams tp = new LinearLayout.LayoutParams(-1, 12 * d);
        tp.topMargin = 10 * d;
        c.addView(trilho, tp);
        TextView x = texto(I18n.t("Começou em ") + (dia.energiaInicio >= 0 ? dia.energiaInicio + "%" : "—") + I18n.t(" ao acordar."), 12, Tema.texto3);
        x.setPadding(0, 8 * d, 0, 0);
        c.addView(x);
        return c;
    }

    View colunaAnel(String nome, int cor, int valor, String sub) {
        LinearLayout l = new LinearLayout(this);
        l.setOrientation(LinearLayout.VERTICAL);
        l.setGravity(Gravity.CENTER_HORIZONTAL);
        Anel a = new Anel(this, cor, 7);
        a.prato = true;
        // degradês do Bevel: esforço amarelo→laranja, recuperação amarelo→verde, sono azul-claro→índigo
        if (cor == Tema.ESFORCO) { a.cor = 0xFFFFD15C; a.cor2 = 0xFFFF9F2E; }
        else if (cor == Tema.RECUPERACAO) { a.cor = 0xFFE5D44A; a.cor2 = 0xFF34C759; }
        else if (cor == Tema.SONO) { a.cor = 0xFFA9C4FF; a.cor2 = 0xFF5B5BF0; }
        a.definir(valor);
        int lado = Math.min(92 * d, (getResources().getDisplayMetrics().widthPixels - 96 * d) / 3);
        l.addView(a, new LinearLayout.LayoutParams(lado, lado));
        TextView n = texto(nome, 15, Tema.texto2);
        n.setGravity(Gravity.CENTER);
        n.setPadding(0, 8 * d, 0, 0);
        l.addView(n);
        if (sub != null) {
            TextView sb = texto(sub, 12, Tema.texto3);
            sb.setGravity(Gravity.CENTER);
            l.addView(sb);
        }
        return l;
    }

    // Nutrição no Hoje (como o "Today's foods" do Bevel): nota do dia e pontinhos de proteína, carbo e gordura
    View cartaoNutricao() {
        LinearLayout c = cartao();
        TextView t = texto(I18n.t("Alimentos de hoje"), 14, Tema.texto2);
        t.setTypeface(medio);
        c.addView(t);
        java.time.LocalDate hoje = java.time.LocalDate.now(Dia.FUSO);
        org.json.JSONArray r = Diario.ler(this, "refeicoes.json").get(hoje);
        double[] tot = Diario.totais(r);
        double[] meta = Comida.metas(this, dia != null ? dia.peso : Double.NaN);
        LinearLayout lin = new LinearLayout(this);
        lin.setGravity(Gravity.CENTER_VERTICAL);
        int nota = Comida.nota(tot, meta, Diario.kcalUltra(r));
        Anel a = new Anel(this, 0xFFFFD45C, 5);
        a.cor2 = Tema.ENERGIA;
        a.sufixo = "";
        a.definir(nota);
        lin.addView(a, new LinearLayout.LayoutParams(60 * d, 60 * d));
        String[] nomes = {I18n.t("Proteína"), I18n.t("Carbo"), I18n.t("Gordura")};
        int[] cores = {0xFFE5739B, Tema.AZUL, Tema.ESFORCO};
        for (int i = 0; i < 3; i++) {
            LinearLayout col = new LinearLayout(this);
            col.setOrientation(LinearLayout.VERTICAL);
            col.setPadding(i == 0 ? 14 * d : 8 * d, 0, 0, 0);
            TextView n = texto(Math.round(tot[i + 1]) + I18n.t(" g"), 13, Tema.texto);
            n.setTypeface(medio);
            col.addView(n);
            Pontos pt = new Pontos(this, cores[i], tot[i + 1] / Math.max(1, meta[i + 1]));
            LinearLayout.LayoutParams pp = new LinearLayout.LayoutParams(-1, 16 * d);
            pp.topMargin = 4 * d;
            col.addView(pt, pp);
            col.addView(texto(nomes[i], 11, Tema.texto3));
            lin.addView(col, new LinearLayout.LayoutParams(0, -2, 1));
        }
        c.addView(lin, margem(10));
        TextView kc = texto(Math.round(tot[0]) + " / " + Math.round(meta[0]) + I18n.t(" kcal") + (nota < 0 ? "" : " · " + (nota >= 80 ? I18n.t("ótima") : nota >= 60 ? I18n.t("boa") : nota >= 40 ? I18n.t("regular") : I18n.t("fraca"))), 12, Tema.texto3);
        kc.setPadding(0, 8 * d, 0, 0);
        c.addView(kc);
        c.setOnClickListener(v -> { diario.modo = 1; irPara(3); });
        return c;
    }

    // Duas fileiras de pontinhos: os coloridos mostram quanto da meta já foi
    static class Pontos extends View {
        final int cor;
        final double fr;
        final android.graphics.Paint p = new android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG);
        Pontos(android.content.Context c, int cor, double fr) { super(c); this.cor = cor; this.fr = fr; }
        @Override
        protected void onDraw(android.graphics.Canvas c) {
            int colunas = 10, linhas = 2, total = colunas * linhas;
            float w = getWidth(), h = getHeight(), passo = Math.min(w / colunas, h / linhas), r = passo * 0.28f;
            int cheios = (int) Math.round(Math.min(1, fr) * total);
            for (int i = 0; i < total; i++) {
                int col = i / linhas, lin = i % linhas;
                p.setColor(i < cheios ? cor : Tema.trilho);
                c.drawCircle(col * passo + passo / 2, lin * passo + passo / 2, r, p);
            }
        }
    }

    static String faixa(int rec) {
        return rec < 0 ? I18n.t("sem dados") : rec >= 67 ? I18n.t("pronto") : rec >= 34 ? I18n.t("moderada") : I18n.t("pegue leve");
    }

    View cartaoIA() {
        LinearLayout c = cartao();
        int h = Calendar.getInstance().get(Calendar.HOUR_OF_DAY);
        String titulo = h < 12 ? I18n.t("Bom dia") : h < 18 ? I18n.t("Boa tarde") : I18n.t("Boa noite");
        String corpo;
        if (ia.chave() == null) corpo = I18n.t("A IA ainda não tem a chave. Coloque em Ajustes › Chave da API.");
        else if (resumoCarregando && resumoIA == null) corpo = I18n.t("Analisando o seu dia…");
        else corpo = resumoIA == null ? I18n.t("Toque em ↻ para gerar o resumo de hoje.") : limparMarkdown(resumoIA).trim();
        // a IA escreve o título (com emoji) na primeira linha
        if (resumoIA != null) {
            int nl = corpo.indexOf('\n');
            if (nl > 0 && nl < 70) { titulo = corpo.substring(0, nl).trim(); corpo = corpo.substring(nl + 1).trim(); }
        }
        TextView t = texto(titulo, 16, Tema.texto);
        t.setTypeface(Tema.fSemi);
        c.addView(t);
        TextView x = texto(corpo, 14, Tema.texto2);
        x.setLineSpacing(0, 1.3f);
        x.setPadding(0, 6 * d, 0, 0);
        c.addView(x);
        if (resumoCarregando && resumoIA != null) c.addView(texto(I18n.t("atualizando…"), 12, Tema.texto3));
        return c;
    }

    View cartaoVitais() {
        LinearLayout c = cartao();
        TextView t = texto(I18n.t("Sinais vitais"), 17, Tema.texto);
        t.setTypeface(medio);
        c.addView(t);
        c.addView(texto(I18n.t("Última noite, comparada com a sua média"), 12, Tema.texto3));
        c.addView(linhaVital(I18n.t("Variabilidade (HRV)"), dia.hrv, "ms", true), margem(12));
        c.addView(separador());
        c.addView(linhaVital(I18n.t("Frequência de repouso"), dia.repouso, "bpm", false));
        c.addView(separador());
        c.addView(linhaVital(I18n.t("Respiração"), dia.respiracao, "rpm", false));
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
        String media = Double.isNaN(s.base) ? I18n.t("média: ainda sem dias anteriores") : I18n.t("média ") + num(s.base) + " " + unid + " · " + s.dias + (s.dias == 1 ? I18n.t(" dia") : I18n.t(" dias"));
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
            TextView t0 = texto(I18n.t("Sono"), 17, Tema.texto);
            t0.setTypeface(medio);
            c.addView(t0);
            c.addView(texto(I18n.t("A noite ainda não chegou do app Health."), 13, Tema.texto3));
            c.addView(estaNoite(), margem(12));
            return c;
        }
        LinearLayout cab = new LinearLayout(this);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = texto(I18n.t("Sono"), 17, Tema.texto);
        t.setTypeface(medio);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        cab.addView(texto(Dia.hora(dia.deitou) + " – " + Dia.hora(dia.levantou), 13, Tema.texto3));
        c.addView(cab);
        TextView v = texto(horas(dia.minDormindo), 30, Tema.texto);
        v.setTypeface(medio);
        v.setPadding(0, 6 * d, 0, 0);
        c.addView(v);
        String sub = I18n.t("dormindo de ") + horas(dia.minNaCama) + I18n.t(" na cama");
        if (!Double.isNaN(dia.mediaSonoMin)) sub += I18n.t(" · média ") + horas(Math.round(dia.mediaSonoMin));
        c.addView(texto(sub, 12, Tema.texto3));
        if (!dia.fases.isEmpty()) {
            Hipnograma h = new Hipnograma(this);
            h.definir(dia.fases, dia.deitou, dia.levantou);
            c.addView(h, new LinearLayout.LayoutParams(-1, 110 * d));
            LinearLayout leg = new LinearLayout(this);
            leg.addView(legenda(Tema.ACORDADO, I18n.t("Acordado"), dia.minAcordado), new LinearLayout.LayoutParams(0, -2, 1));
            leg.addView(legenda(Tema.REM, "REM", dia.minRem), new LinearLayout.LayoutParams(0, -2, 1));
            leg.addView(legenda(Tema.LEVE, I18n.t("Leve"), dia.minLeve), new LinearLayout.LayoutParams(0, -2, 1));
            leg.addView(legenda(Tema.PROFUNDO, I18n.t("Profundo"), dia.minProfundo), new LinearLayout.LayoutParams(0, -2, 1));
            c.addView(leg, margem(8));
        }
        c.addView(estaNoite(), margem(14));
        return c;
    }

    View estaNoite() {
        TextView t = texto(I18n.t("🌙  Esta noite: deite às ") + dia.horaDeitar + I18n.t(" para dormir ") + horas(dia.necessidadeSonoMin)
            + I18n.t(" e acordar às ") + dia.horaAcordarRef, 13, Tema.texto);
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
        tituloComSeta(c, I18n.t("Atividade"));
        LinearLayout lin = new LinearLayout(this);
        lin.addView(numero(I18n.t("Passos"), String.format(I18n.local, "%,d", dia.passos)), new LinearLayout.LayoutParams(0, -2, 1));
        lin.addView(numero(I18n.t("FC máx hoje"), dia.fcMax > 0 ? dia.fcMax + I18n.t(" bpm") : "—"), new LinearLayout.LayoutParams(0, -2, 1));
        lin.addView(numero(I18n.t("Esforço"), dia.esforco + "%"), new LinearLayout.LayoutParams(0, -2, 1));
        c.addView(lin, margem(10));
        Forca.Carga cc = Forca.carga(historico, "carga");
        LinearLayout lc = new LinearLayout(this);
        lc.setGravity(Gravity.CENTER_VERTICAL);
        lc.setPadding(0, 10 * d, 0, 0);
        lc.addView(texto(I18n.t("Carga: ") + cc.estado.toLowerCase(Locale.ROOT), 13, Tema.texto2), new LinearLayout.LayoutParams(0, -2, 1));
        TextView cardio = texto(I18n.t("Cardio  ›"), 13, Tema.texto);
        cardio.setTypeface(medio);
        cardio.setPadding(12 * d, 7 * d, 12 * d, 7 * d);
        cardio.setBackground(fundoCor(Tema.trilho, 14));
        cardio.setOnClickListener(v -> { if (telaAberta == null) { if (detalheAberto != null) detalheAberto.fechar(); new Cardio(this).abrir(); } });
        lc.addView(cardio);
        TextView forca = texto(I18n.t("Força  ›"), 13, Tema.texto);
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
            TextView tt = texto(I18n.t("Treinos"), 13, Tema.texto3);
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
        TextView t = texto(I18n.t("Como foi a ") + tr.nome.toLowerCase(Locale.ROOT) + I18n.t(" das ") + tr.hora + "?", 16, Tema.texto);
        t.setTypeface(medio);
        c.addView(t);
        c.addView(texto(horas(tr.minutos) + (tr.fcMedia > 0 ? I18n.t(" · média ") + tr.fcMedia + I18n.t(" bpm") : "") + I18n.t(" · ajuda a IA a entender o seu esforço"), 12, Tema.texto3));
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
        e.addView(texto(I18n.t("às ") + tr.hora + dist + (tr.fcMedia > 0 ? I18n.t(" · média ") + tr.fcMedia + I18n.t(" bpm · máx ") + tr.fcMax : I18n.t(" · sem batimentos"))
            + (sentiu > 0 ? I18n.t(" · sentiu ") + Diario.PERCEBIDO[sentiu - 1].toLowerCase(Locale.ROOT) : ""), 12, Tema.texto3));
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

    LinearLayout entrada;          // botão flutuante I18n.t("Pergunte ao Orbe Intelligence")

    void mostrarConversa() {
        LinearLayout c = paginas[1];
        if (cabecalhoConversa == null) {
            c.removeAllViews();
            LinearLayout tt = new LinearLayout(this);
            tt.setOrientation(LinearLayout.VERTICAL);
            tt.addView(rotulo(I18n.t("SUA IA DE SAÚDE")));
            TextView t = texto(I18n.t("Orbe Intelligence"), 30, Tema.texto);
            t.setTypeface(negrito);
            tt.addView(t);
            c.addView(tt);
            TextView intro = texto(I18n.t("Pergunte sobre o seu dia ou peça um gráfico (\"como foi meu sono este mês?\"). Cada conversa fica salva aqui."), 14, Tema.texto2);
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
            TextView rot = texto(I18n.t("Pergunte ao Orbe Intelligence"), 15, Tema.texto);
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

    // ---- Biologia (sinais, sono, tendências e o Health Connect) ----

    void mostrarBiologia() {
        int g = ++geracaoBio;
        LinearLayout c = paginas[2];
        c.removeAllViews();
        c.addView(tituloPagina(I18n.t("Biologia"), I18n.t("Sinais, sono e Health Connect")));
        if (dia == null) {
            TextView esp = texto(I18n.t("Lendo seus dados…"), 15, Tema.texto2);
            esp.setPadding(0, 16 * d, 0, 0);
            c.addView(esp);
            return;
        }
        c.addView(tocavel(cartaoVitais(), "recuperacao"), margem(16));
        c.addView(tocavel(cartaoSono(), "sono"), margem(12));
        View tend = cartaoTendencias();
        tend.setOnClickListener(v -> { if (telaAberta == null && detalheAberto == null) new Tendencias(this).abrir(); });
        c.addView(tend, margem(12));
        TextView sec = texto(I18n.t("Health Connect"), 20, Tema.texto);
        sec.setTypeface(medio);
        c.addView(sec, margem(22));
        TextView lendo = texto(I18n.t("Lendo…"), 14, Tema.texto2);
        lendo.setPadding(0, 8 * d, 0, 0);
        c.addView(lendo);
        fila.execute(() -> {
            List<Dados.Resultado> l = dados.inventario();
            principal.post(() -> {
                if (g != geracaoBio) return;
                c.removeView(lendo);
                List<Dados.Resultado> com = new ArrayList<>(), sem = new ArrayList<>();
                for (Dados.Resultado r : l) (r.registros > 0 ? com : sem).add(r);
                Map<String, Integer> apps = new java.util.LinkedHashMap<>();
                for (Dados.Resultado r : com) r.origens.forEach((k, v) -> apps.merge(k, v, Integer::sum));
                StringBuilder f = new StringBuilder();
                for (String a : apps.keySet()) f.append(f.length() > 0 ? ", " : "").append(dados.nomeApp(a));
                TextView gasto = texto(I18n.t("IA: ") + IA.gastoMes(this) + I18n.t(" (estimado pelo app)"), 13, Tema.texto3);
                gasto.setPadding(0, 6 * d, 0, 0);
                c.addView(gasto);
                TextView res = texto(com.size() + I18n.t(" de ") + l.size() + I18n.t(" tipos chegando nos últimos ") + Dados.DIAS + I18n.t(" dias")
                    + (f.length() > 0 ? I18n.t(" · de ") + f : ""), 14, Tema.texto2);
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
                    e.addView(texto((r.ultimo != null ? Dados.quando(r.ultimo) + " · " : "") + r.registros + I18n.t(" registros"), 12, Tema.texto3));
                    lin.addView(e, new LinearLayout.LayoutParams(0, -2, 1));
                    TextView v = texto(r.ultimoValor == null ? "—" : r.ultimoValor, 14, Tema.texto2);
                    v.setGravity(Gravity.END);
                    lin.addView(v, new LinearLayout.LayoutParams(0, -2, 0.9f));
                    lista.addView(lin);
                }
                c.addView(lista, margem(14));
                if (!sem.isEmpty()) {
                    StringBuilder s = new StringBuilder();
                    for (Dados.Resultado r : sem) s.append(s.length() > 0 ? " · " : "").append(r.tipo.nome).append(r.permitido ? "" : I18n.t(" (sem permissão)"));
                    TextView x = texto(I18n.t("Não chegam: ") + s, 13, Tema.texto3);
                    x.setLineSpacing(0, 1.2f);
                    x.setPadding(4 * d, 14 * d, 4 * d, 0);
                    c.addView(x);
                }
            });
        });
    }

    // ---- Fitness (calendário de esforço, faixa do dia e treinos) ----

    void mostrarFitness() {
        LinearLayout c = paginas[4];
        c.removeAllViews();
        c.addView(tituloPagina(I18n.t("Fitness"), I18n.t("Treinos, cargas e gráficos")));
        if (dia == null) {
            TextView esp = texto(I18n.t("Lendo seus dados…"), 15, Tema.texto2);
            esp.setPadding(0, 16 * d, 0, 0);
            c.addView(esp);
            return;
        }
        new Fitness(this).montar(c);
        c.addView(tocavel(cartaoAtividade(), "esforco"), margem(12));
    }

    // Depois de fixar/desafixar um gráfico no detalhe
    void recarregarFitness() {
        if (paginas[4].getChildCount() > 0) mostrarFitness();
    }

    // Cinco semanas, de segunda a domingo. A cor é a faixa do esforço guardado, não uma contagem de treinos.
    View calendarioEsforco() {
        LinearLayout caixa = cartao();
        String[] letras = new String[7];
        for (int li = 0; li < 7; li++) letras[li] = java.time.DayOfWeek.of(li + 1).getDisplayName(java.time.format.TextStyle.NARROW, I18n.local).toUpperCase(I18n.local);
        LinearLayout head = new LinearLayout(this);
        for (String s : letras) {
            TextView t = texto(s, 11, Tema.texto3);
            t.setGravity(Gravity.CENTER);
            head.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        }
        caixa.addView(head);
        java.time.LocalDate hoje = java.time.LocalDate.now(Dia.FUSO);
        java.time.LocalDate inicio = hoje.minusDays(hoje.getDayOfWeek().getValue() - 1L + 28);
        for (int sem = 0; sem < 5; sem++) {
            LinearLayout row = new LinearLayout(this);
            for (int col = 0; col < 7; col++) {
                java.time.LocalDate diaC = inicio.plusDays(sem * 7L + col);
                FrameLayout cel = new FrameLayout(this);
                int esf = -1;
                if (!diaC.isAfter(hoje) && historico != null) {
                    org.json.JSONObject o = historico.get(diaC);
                    if (o != null) esf = o.optInt("esf", -1);
                }
                View ponto = new View(this);
                GradientDrawable g = new GradientDrawable();
                g.setShape(GradientDrawable.OVAL);
                g.setColor(diaC.isAfter(hoje) ? 0x00000000 : corDoEsforco(esf));
                if (diaC.equals(hoje)) g.setStroke(Math.max(1, d), Tema.texto);
                ponto.setBackground(g);
                cel.addView(ponto, new FrameLayout.LayoutParams(11 * d, 11 * d, Gravity.CENTER));
                cel.setContentDescription(diaC + (esf < 0 ? "" : I18n.t(", esforço ") + esf));
                LinearLayout.LayoutParams cp = new LinearLayout.LayoutParams(0, 26 * d, 1);
                row.addView(cel, cp);
            }
            caixa.addView(row);
        }
        LinearLayout leg = new LinearLayout(this);
        leg.setGravity(Gravity.CENTER_VERTICAL);
        leg.setPadding(0, 6 * d, 0, 0);
        itemLegenda(leg, Tema.trilho, I18n.t("sem dados"));
        itemLegenda(leg, Tema.comAlfa(Tema.ESFORCO, 0x55), I18n.t("leve"));
        itemLegenda(leg, Tema.comAlfa(Tema.ESFORCO, 0xAA), I18n.t("médio"));
        itemLegenda(leg, Tema.ESFORCO, I18n.t("forte"));
        caixa.addView(leg);
        return caixa;
    }

    static int corDoEsforco(int esf) {
        if (esf < 0) return Tema.trilho;
        if (esf < 34) return Tema.comAlfa(Tema.ESFORCO, 0x55);
        if (esf < 67) return Tema.comAlfa(Tema.ESFORCO, 0xAA);
        return Tema.ESFORCO;
    }

    void itemLegenda(LinearLayout lin, int cor, String nome) {
        LinearLayout it = new LinearLayout(this);
        it.setGravity(Gravity.CENTER_VERTICAL);
        View p = new View(this);
        GradientDrawable g = new GradientDrawable();
        g.setShape(GradientDrawable.OVAL);
        g.setColor(cor);
        p.setBackground(g);
        it.addView(p, new LinearLayout.LayoutParams(8 * d, 8 * d));
        it.addView(texto(" " + nome, 11, Tema.texto3));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-2, -2);
        if (lin.getChildCount() > 0) lp.leftMargin = 10 * d;
        lin.addView(it, lp);
    }

    View faixaEsforco() {
        LinearLayout c = cartao();
        tituloComSeta(c, I18n.t("Esforço"));
        String situacao;
        int cor;
        if (dia.esforco < 0) { situacao = I18n.t("Sem dados"); cor = Tema.texto3; }
        else if (dia.esforco < dia.alvoMin) { situacao = I18n.t("Abaixo da faixa"); cor = Tema.texto2; }
        else if (dia.esforco <= dia.alvoMax) { situacao = I18n.t("Na faixa"); cor = Tema.RECUPERACAO; }
        else { situacao = I18n.t("Acima da faixa"); cor = Tema.ESFORCO; }
        LinearLayout lin = new LinearLayout(this);
        lin.setGravity(Gravity.BOTTOM);
        TextView v = texto(dia.esforco < 0 ? "—" : dia.esforco + "%", 32, Tema.texto);
        v.setTypeface(medio);
        lin.addView(v, new LinearLayout.LayoutParams(0, -2, 1));
        TextView st = texto(situacao, 14, cor);
        st.setTypeface(medio);
        st.setPadding(0, 0, 0, 6 * d);
        lin.addView(st);
        c.addView(lin, margem(4));
        c.addView(texto(I18n.t("Faixa de hoje: ") + dia.alvoMin + "–" + dia.alvoMax, 12, Tema.texto3));
        FrameLayout tr = new FrameLayout(this);
        tr.setBackground(fundoCor(Tema.trilho, 5));
        View banda = new View(this);
        banda.setBackground(fundoCor(Tema.comAlfa(Tema.ESFORCO, 0x44), 5));
        tr.addView(banda, new FrameLayout.LayoutParams(0, -1));
        View marca = new View(this);
        marca.setBackground(fundoCor(Tema.ESFORCO, 2));
        FrameLayout.LayoutParams mp = new FrameLayout.LayoutParams(3 * d, -1);
        tr.addView(marca, mp);
        tr.addOnLayoutChangeListener((view, l, t0, r, b, ol, ot, orr, ob) -> {
            int w = r - l;
            if (w == 0 || dia == null) return;
            FrameLayout.LayoutParams bp = (FrameLayout.LayoutParams) banda.getLayoutParams();
            int esq = Math.round(w * dia.alvoMin / 100f);
            int larg = Math.max(2 * d, Math.round(w * (dia.alvoMax - dia.alvoMin) / 100f));
            if (bp.leftMargin != esq || bp.width != larg) {
                bp.leftMargin = esq;
                bp.width = larg;
                banda.setLayoutParams(bp);
            }
            if (dia.esforco < 0) { marca.setVisibility(View.GONE); return; }
            marca.setVisibility(View.VISIBLE);
            int x = Math.max(0, Math.min(w - mp.width, Math.round(w * Math.min(100, dia.esforco) / 100f) - mp.width / 2));
            if (mp.leftMargin != x) { mp.leftMargin = x; marca.setLayoutParams(mp); }
        });
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, 10 * d);
        lp.topMargin = 12 * d;
        c.addView(tr, lp);
        return c;
    }

    LinearLayout tituloPagina(String nome, String sub) {
        LinearLayout tt = new LinearLayout(this);
        tt.setOrientation(LinearLayout.VERTICAL);
        tt.setGravity(Gravity.CENTER_HORIZONTAL);
        tt.setPadding(0, 4 * d, 0, 2 * d);
        TextView t = texto(nome, 17, Tema.texto);
        t.setTypeface(Tema.fSemi);
        t.setGravity(Gravity.CENTER);
        tt.addView(t);
        TextView s = texto(sub, 12, Tema.texto3);
        s.setGravity(Gravity.CENTER);
        s.setPadding(0, 1 * d, 0, 0);
        tt.addView(s);
        return tt;
    }

    void tituloComSeta(LinearLayout c, String nome) {
        LinearLayout cab = new LinearLayout(this);
        cab.setGravity(Gravity.CENTER_VERTICAL);
        TextView t = texto(nome, 17, Tema.texto);
        t.setTypeface(medio);
        cab.addView(t, new LinearLayout.LayoutParams(0, -2, 1));
        android.widget.ImageView seta = new android.widget.ImageView(this);
        seta.setImageResource(R.drawable.ic_voltar);
        seta.setRotation(180);
        seta.setImageTintList(android.content.res.ColorStateList.valueOf(Tema.texto3));
        cab.addView(seta, new LinearLayout.LayoutParams(18 * d, 18 * d));
        c.addView(cab);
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
            android.widget.Toast.makeText(this, I18n.t("Não consegui abrir a câmera"), android.widget.Toast.LENGTH_SHORT).show();
        }
    }

    // Código de barras: foto pela câmera, lida no próprio celular (Codigo); se não der, a IA leve lê os números
    void lerCodigo() {
        tirarFoto();
        fotoParaCodigo = true;
    }

    boolean fotoParaCodigo;

    void processarCodigo(android.net.Uri u) {
        diario.analisando = I18n.t("Lendo o código de barras…");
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
        nota.setHint(I18n.t("Ex.: 200 g de arroz, sem óleo (opcional)"));
        nota.setSingleLine(true);
        FrameLayout caixa = new FrameLayout(this);
        caixa.setPadding(22 * d, 8 * d, 22 * d, 0);
        caixa.addView(nota);
        new android.app.AlertDialog.Builder(this).setTitle(I18n.t("Algum detalhe da refeição?")).setView(caixa)
            .setPositiveButton(I18n.t("Analisar"), (dl, w) -> analisarFoto(u, nota.getText().toString().trim()))
            .setNegativeButton(I18n.t("Pular"), (dl, w) -> analisarFoto(u, ""))
            .setCancelable(false).show();
    }

    void analisarFoto(android.net.Uri u, String nota) {
        if (ia.chave() == null) {
            android.widget.Toast.makeText(this, I18n.t("A IA ainda não tem a chave"), android.widget.Toast.LENGTH_LONG).show();
            return;
        }
        diario.analisando = I18n.t("✦  Lendo a foto…");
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
                diario.analisando = f == null ? null : I18n.t("Não consegui ler a foto (") + f + ")";
                diario.mostrarDia();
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
        TextView t = texto(I18n.t("Conectar ao Health Connect"), 18, Tema.texto);
        t.setTypeface(medio);
        k.addView(t);
        TextView x = texto(I18n.t("O Orbe Health lê o que o seu Fitbit Air manda para o app Health: sono, batimentos, HRV, passos e exercícios. Os dados ficam no celular."), 14, Tema.texto2);
        x.setLineSpacing(0, 1.2f);
        x.setPadding(0, 8 * d, 0, 0);
        k.addView(x);
        TextView b = botao(I18n.t("Permitir acesso"));
        b.setOnClickListener(v -> requestPermissions(Dados.todasPermissoes(), 1));
        k.addView(b, margem(16));
        c.addView(k, margem(16));
    }

    @Override
    public void onRequestPermissionsResult(int pedido, String[] p, int[] r) {
        if (pedido == 4) {
            if (Clima.temPermissao(this)) atualizarClima(true);
            if (dia != null) mostrarHoje();
            return;
        }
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
    // Cartão no estilo Bevel: branco (grafite no escuro), cantos bem redondos, fio e sombra quase invisíveis
    LinearLayout cartao() {
        LinearLayout c = new LinearLayout(this);
        c.setOrientation(LinearLayout.VERTICAL);
        GradientDrawable g = new GradientDrawable();
        g.setCornerRadius(22 * d);
        g.setColor(Tema.cartao);
        if (Tema.escuro) g.setStroke(Math.max(1, d / 2), Tema.linha);
        c.setBackground(g);
        c.setPadding(18 * d, 16 * d, 18 * d, 16 * d);
        if (!Tema.escuro) {
            c.setElevation(2.5f * d);
            c.setOutlineAmbientShadowColor(0x26000000);
            c.setOutlineSpotShadowColor(0x1A3A4A80);
        }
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
        v.setText(I18n.t(s));          // textos que chegam prontos (estados, grupos) também se traduzem
        v.setTypeface(Tema.fNormal);
        if (tam >= 22) v.setLetterSpacing(-0.02f);
        return v;
    }

    LinearLayout.LayoutParams margem(int topo) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
        p.topMargin = topo * d;
        return p;
    }

    static String horas(long min) {
        return min >= 60 ? (min / 60) + "h" + String.format(Locale.ROOT, "%02d", min % 60) : min + I18n.t(" min");
    }

    static String num(double v) {
        return Math.abs(v - Math.round(v)) < 0.05 ? String.valueOf(Math.round(v)) : String.format(I18n.local, "%.1f", v);
    }

    static String tituloData() {
        String[] meses = {I18n.t("janeiro"), I18n.t("fevereiro"), I18n.t("março"), I18n.t("abril"), I18n.t("maio"), I18n.t("junho"), I18n.t("julho"), I18n.t("agosto"), I18n.t("setembro"), I18n.t("outubro"), I18n.t("novembro"), I18n.t("dezembro")};
        Calendar c = Calendar.getInstance();
        return I18n.t("Hoje, ") + c.get(Calendar.DAY_OF_MONTH) + I18n.t(" de ") + meses[c.get(Calendar.MONTH)];
    }

    static String dataHoje() {
        java.time.LocalDate h = java.time.LocalDate.now(Dia.FUSO);
        return (h.format(java.time.format.DateTimeFormatter.ofPattern("EEEE", I18n.local)) + " · "
            + h.format(java.time.format.DateTimeFormatter.ofPattern(I18n.ingles ? "MMM d" : "d MMM", I18n.local))).toUpperCase(I18n.local).replace(".", "");
    }
}

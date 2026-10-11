package dev.orbe.ilha;

import android.animation.Animator;
import android.animation.AnimatorListenerAdapter;
import android.animation.TimeInterpolator;
import android.animation.ValueAnimator;
import android.app.PendingIntent;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Outline;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewTreeObserver;
import android.view.ViewGroup;
import android.view.ViewOutlineProvider;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * A Orbe Ilha: pílula preta em volta da câmera que vira cartão quando algo
 * acontece. Estados:
 *   IDLE      pílula pequena encaixada na câmera (não recebe toques)
 *   COMPACT   pílula larga com algo em andamento: chamada, timer ou música
 *   BANNER    aviso rápido (notificação, carregador) que some sozinho
 *   EXPANDED  cartão grande (música com controles, chamada, timer)
 * A forma muda com mola; o conteúdo troca com um fade curto.
 */
final class Island {
    static final int IDLE = 0, COMPACT = 1, BANNER = 2, EXPANDED = 3;

    private final Context ctx;
    private final WindowManager wm;
    private final Handler ui = new Handler(Looper.getMainLooper());
    float dp;                 // dp já multiplicado pelo tamanho da ilha (ajuste)
    private float scale = 1f;
    private int screenW;

    // Câmera (centro e raio, em px da tela)
    private float camX, camY, camR;

    // Estilo ColorOS 17 (Fluid Cloud): pílula de vidro embaixo, acima da barra de gestos
    private final boolean cos;
    private int screenH, navBottom;
    private View glass;                 // fundo desfocado (BackgroundBlurDrawable do sistema)
    private Object blur;                // o drawable de desfoque, se o Android deixou criar
    private ValueAnimator pulse;

    // Janela e desenho
    private FrameLayout root;
    private WindowManager.LayoutParams lp;
    private Shape shape;
    private FrameLayout content;
    private final RectF cur = new RectF(), from = new RectF(), to = new RectF();
    private float curRadius, fromRadius, toRadius;
    private ValueAnimator morph;
    private int state = IDLE;
    private boolean hidden;

    // Conteúdo atual (o que a ilha está mostrando)
    private View shown;
    private Runnable bannerEnd;
    private Runnable tapAction;
    private Runnable longAction;
    private final Runnable ticker = this::tick;
    private final Sources src;

    interface Sources {
        /** Atividade em andamento de maior prioridade (chamada > timer > música), ou null. */
        Activity ongoing();
    }

    /** Algo que a ilha pode mostrar em compacto e expandido. */
    interface Activity {
        View compactLeft(Island is);
        View compactRight(Island is);
        View expanded(Island is);
        int expandedHeightDp();
        void open();
        /** chamado a cada segundo enquanto visível (relógios, progresso) */
        default void tick() { }
    }

    Island(Context ctx, Sources src) {
        this.ctx = ctx;
        this.src = src;
        this.wm = ctx.getSystemService(WindowManager.class);
        this.scale = Cfg.scale(ctx);
        this.cos = Cfg.colorOS(ctx);
        this.dp = ctx.getResources().getDisplayMetrics().density * scale;
    }

    // ================================================================= janela
    void attach() {
        screenW = wm.getCurrentWindowMetrics().getBounds().width();
        screenH = wm.getCurrentWindowMetrics().getBounds().height();
        navBottom = wm.getCurrentWindowMetrics().getWindowInsets()
                .getInsets(android.view.WindowInsets.Type.navigationBars()).bottom;
        android.view.DisplayCutout cut = wm.getCurrentWindowMetrics().getWindowInsets().getDisplayCutout();
        android.graphics.Rect cam = cut != null ? cut.getBoundingRectTop() : null;
        if (cam != null && !cam.isEmpty()) {
            camX = cam.exactCenterX();
            camY = cam.exactCenterY();
            camR = Math.min(cam.width(), cam.height()) / 2f;
        } else {
            camX = screenW / 2f;
            camY = 16 * dp;
            camR = 6 * dp;
        }

        android.util.Log.i("OrbeIlha", "câmera=" + cam + " centro=" + camX + "," + camY + " raio=" + camR + " tela=" + screenW + "x" + screenH);
        // acerto fino da altura (ajuste), em dp sem escala
        camY += Cfg.offsetY(ctx) * ctx.getResources().getDisplayMetrics().density;

        root = new FrameLayout(ctx) {
            @Override public boolean dispatchTouchEvent(MotionEvent e) {
                if (e.getActionMasked() == MotionEvent.ACTION_OUTSIDE) { onOutside(); return true; }
                return super.dispatchTouchEvent(e);
            }
        };
        if (cos) {
            glass = new View(ctx);
            root.addView(glass, new FrameLayout.LayoutParams(0, 0));
        }
        shape = new Shape(ctx);
        root.addView(shape, new FrameLayout.LayoutParams(-1, -1));
        content = new FrameLayout(ctx);
        content.setClipToOutline(true);
        root.addView(content, new FrameLayout.LayoutParams(0, 0));
        Gestures g = new Gestures();
        content.setOnTouchListener(g);

        lp = new WindowManager.LayoutParams(
                1, 1, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
                        | WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH
                        | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                PixelFormat.TRANSLUCENT);
        lp.gravity = Gravity.TOP | Gravity.START;
        lp.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS;
        lp.setTitle("OrbeIlha");
        fixedPlaced = false;                          // nova janela (girou a tela, mudou o ajuste)
        useTouchRegion();
        RectF idle = boundsFor(IDLE, 0);
        cur.set(idle);
        curRadius = idle.height() / 2;
        shape.setVisibility(View.INVISIBLE); if (glass != null) glass.setVisibility(View.INVISIBLE);
        placeWindow(idle, idle);
        winX = lp.x;
        winY = lp.y;
        layoutContent();
        // Posição REAL da janela: o sistema aplica a mudança de tamanho/posição um quadro
        // depois de pedida. Desenhar pela posição pedida fazia a pílula pular para o lado
        // por um quadro no fim das animações; aqui só reposicionamos quando ela muda de fato.
        root.getViewTreeObserver().addOnPreDrawListener(() -> {
            if (root == null) return true;
            root.getLocationOnScreen(loc);
            if (loc[0] == winX && loc[1] == winY) return true;
            winX = loc[0];
            winY = loc[1];
            layoutContent();
            shape.invalidate();
            return false;                                  // pula este quadro e desenha já certo
        });
        wm.addView(root, lp);
        setTouchable(false);
        if (cos) root.post(this::makeBlur);       // precisa da janela já presa à tela
        refresh();
    }

    void detach() {
        ui.removeCallbacksAndMessages(null);
        if (root != null && root.isAttachedToWindow()) wm.removeViewImmediate(root);
        root = null;
    }

    /** Some em paisagem (vídeos, jogos); volta em pé. */
    void setHidden(boolean h) {
        if (hidden == h || root == null) return;
        hidden = h;
        root.setVisibility(h ? View.GONE : View.VISIBLE);
    }

    private void setTouchable(boolean on) {
        int f = lp.flags;
        if (on) f &= ~WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE;
        else f |= WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE;
        if (f != lp.flags) {
            lp.flags = f;
            if (root != null && root.isAttachedToWindow()) wm.updateViewLayout(root, lp);
        }
    }

    /**
     * A janela fica PARADA cobrindo o topo da tela; só a área da ilha recebe toques
     * (região de toque, como a interface do sistema faz). Mover/redimensionar a janela
     * a cada animação fazia a pílula pular para o lado por um quadro: o Android aplica
     * a posição nova e o desenho novo em momentos diferentes.
     */
    private final android.graphics.Rect touch = new android.graphics.Rect();
    private int winX, winY;
    private final int[] loc = new int[2];
    private boolean regionOk, fixedPlaced;

    private void placeWindow(RectF a, RectF b) {
        RectF u = new RectF(a);
        u.union(b);
        int pad = (int) ((cos ? 18 : 2) * dp);
        touch.set((int) Math.floor(u.left) - pad, (int) Math.floor(u.top) - pad,
                (int) Math.ceil(u.right) + pad, (int) Math.ceil(u.bottom) + pad);
        if (regionOk) {
            if (!fixedPlaced) {
                fixedPlaced = true;
                lp.x = 0;
                lp.y = 0;
                lp.width = screenW;
                lp.height = (int) (Math.max(0, camY) + 250 * dp);   // cabe a ilha aberta (até 184 dp) esticada
                if (root != null && root.isAttachedToWindow()) wm.updateViewLayout(root, lp);
            }
            if (root != null) root.invalidate();               // recalcula a região de toque
        } else {
            lp.x = touch.left;
            lp.y = touch.top;
            lp.width = touch.width();
            lp.height = touch.height();
            if (root != null && root.isAttachedToWindow()) wm.updateViewLayout(root, lp);
        }
        layoutContent();
    }

    /** Liga a região de toque (API interna do Android, liberada pelo HiddenApiBypass). */
    private void useTouchRegion() {
        try {
            org.lsposed.hiddenapibypass.HiddenApiBypass.addHiddenApiExemptions("");
            Class<?> l = Class.forName("android.view.ViewTreeObserver$OnComputeInternalInsetsListener");
            Object proxy = java.lang.reflect.Proxy.newProxyInstance(l.getClassLoader(), new Class<?>[]{l}, (o, m, args) -> {
                if (m.getDeclaringClass() == Object.class) {
                    switch (m.getName()) {
                        case "equals": return o == args[0];
                        case "hashCode": return System.identityHashCode(o);
                        default: return "OrbeIlhaToque";
                    }
                }
                if ("onComputeInternalInsets".equals(m.getName())) {
                    Object info = args[0];
                    info.getClass().getMethod("setTouchableInsets", int.class).invoke(info, 3);   // TOUCHABLE_INSETS_REGION
                    ((android.graphics.Region) info.getClass().getField("touchableRegion").get(info)).set(touch);
                }
                return null;
            });
            ViewTreeObserver.class.getMethod("addOnComputeInternalInsetsListener", l).invoke(root.getViewTreeObserver(), proxy);
            regionOk = true;
        } catch (Throwable t) {
            regionOk = false;
            android.util.Log.w("OrbeIlha", "sem região de toque, janela móvel: " + t);
        }
    }

    private void layoutContent() {
        FrameLayout.LayoutParams p = (FrameLayout.LayoutParams) content.getLayoutParams();
        p.width = Math.round(to.isEmpty() ? cur.width() : to.width());
        p.height = Math.round(to.isEmpty() ? cur.height() : to.height());
        p.leftMargin = Math.round((to.isEmpty() ? cur.left : to.left) - winX);
        p.topMargin = Math.round((to.isEmpty() ? cur.top : to.top) - winY);
        content.setLayoutParams(p);
        final float r = to.isEmpty() ? curRadius : toRadius;
        syncGlass();
        content.setOutlineProvider(new ViewOutlineProvider() {
            @Override public void getOutline(View v, Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), r); }
        });
        shape.invalidate();
    }

    // ============================================================= geometria
    /** Largura da pílula com algo rolando (ajuste), nunca menor que a câmera + ícones. */
    int compactW() { return Math.max(Cfg.compactW(ctx), Math.round((camR * 2) / dp) + 64); }

    private float compactH() { return Math.max(cos ? 38 * dp : 34 * dp, camR * 2 + 6 * dp); }

    /** Retângulo da ilha em cada estado (centrada na câmera). */
    private RectF boundsFor(int st, int expandedHdp) {
        float h, w;
        float top = Math.max(0, camY - compactH() / 2);
        switch (st) {
            case COMPACT: w = Math.min(screenW - 24 * dp, compactW() * dp); h = compactH(); break;
            case BANNER: w = Math.min(screenW - 20 * dp, 380 * dp); h = 74 * dp; break;
            case EXPANDED: w = Math.min(screenW - 16 * dp, 400 * dp); h = expandedHdp * dp; break;
            default: {
                // parada: encolhe até o tamanho do furo da câmera (fica invisível)
                float d = camR * 2 + 2;
                return new RectF(camX - d / 2, camY - d / 2, camX + d / 2, camY + d / 2);
            }
        }
        float left = camX - w / 2;
        left = Math.max(8 * dp, Math.min(screenW - 8 * dp - w, left));
        return new RectF(left, top, left + w, top + h);
    }

    private float radiusFor(int st, RectF r) {
        if (cos) return st == EXPANDED ? 36 * dp : r.height() / 2;
        if (st == EXPANDED) return 42 * dp;
        if (st == BANNER) return 37 * dp;
        return r.height() / 2;
    }

    // ============================================================== transições
    private void go(int st, View newContent, int expandedHdp) {
        RectF target = boundsFor(st, expandedHdp);
        boolean grow = target.width() * target.height() > cur.width() * cur.height() + 1;
        state = st;
        if (morph != null) morph.cancel();
        from.set(cur);
        fromRadius = curRadius;
        to.set(target);
        toRadius = radiusFor(st, target);
        placeWindow(cur, target);
        setTouchable(st != IDLE);
        if (st != IDLE) shape.setVisibility(View.VISIBLE); if (glass != null) glass.setVisibility(View.VISIBLE);
        swapContent(newContent, grow);
        if (grow && st != COMPACT) root.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK);

        TimeInterpolator spring = grow ? new Spring(0.62, 13) : new Spring(0.86, 14);
        morph = ValueAnimator.ofFloat(0f, 1f);
        morph.setDuration(grow ? 620 : 460);
        morph.addUpdateListener(a -> {
            float f = spring.getInterpolation(a.getAnimatedFraction());
            cur.set(lerp(from.left, to.left, f), lerp(from.top, to.top, f),
                    lerp(from.right, to.right, f), lerp(from.bottom, to.bottom, f));
            curRadius = lerp(fromRadius, toRadius, Math.min(1f, f));
            syncGlass();                                   // antes do desenho: vidro e forma no mesmo quadro
            shape.invalidate();
        });
        morph.addListener(new AnimatorListenerAdapter() {
            boolean cancelled;
            @Override public void onAnimationCancel(Animator a) { cancelled = true; }
            @Override public void onAnimationEnd(Animator a) {
                if (cancelled) return;
                cur.set(to);
                curRadius = toRadius;
                placeWindow(to, to);
                syncGlass();
                // parada: depois de encolher para dentro da câmera, some de vez
                if (state == IDLE) shape.setVisibility(View.INVISIBLE); if (glass != null) glass.setVisibility(View.INVISIBLE);
            }
        });
        morph.start();
    }

    private void swapContent(View v, boolean grow) {
        View old = shown;
        shown = v;
        if (old != null) {
            old.animate().cancel();
            // Encolhendo: o conteúdo grande sai na hora. Se ficasse esmaecendo, ele seria
            // espremido no tamanho novo da pílula e "tremeria" para o lado antes de sumir.
            if (grow) old.animate().alpha(0f).setDuration(90).withEndAction(() -> content.removeView(old)).start();
            else content.removeView(old);
        }
        if (v != null) {
            v.setAlpha(0f);
            v.setScaleX(grow ? 0.92f : 1f);
            v.setScaleY(grow ? 0.92f : 1f);
            content.addView(v, new FrameLayout.LayoutParams(-1, -1));
            v.animate().alpha(1f).scaleX(1f).scaleY(1f).setStartDelay(grow ? 140 : 60)
                    .setDuration(grow ? 380 : 200).setInterpolator(new Spring(0.75, 12)).start();
        }
    }

    static float lerp(float a, float b, float f) { return a + (b - a) * f; }

    // ============================================================= o que mostrar
    /** Volta ao que está em andamento (ou à pílula parada). */
    void refresh() {
        if (root == null) return;
        if (state == BANNER) return;                 // o aviso volta sozinho ao terminar
        Activity now = src.ongoing();
        if (now == null) dismissed = null;
        final Activity a = now == dismissed ? null : now;   // dispensada: some até mudar
        if (state == EXPANDED && a != null && a == expandedOf) return;
        expandedOf = null;
        if (a == null) {
            if (state != IDLE || shown != null) go(IDLE, null, 0);
            tapAction = longAction = null;
            ui.removeCallbacks(ticker);
            return;
        }
        go(COMPACT, compactRow(a.compactLeft(this), a.compactRight(this)), 0);
        tapAction = () -> expand(a);
        longAction = () -> expand(a);
        startTicker();
    }

    private Activity expandedOf;
    private Activity dismissed;

    void expand(Activity a) {
        expandedOf = a;
        go(EXPANDED, a.expanded(this), a.expandedHeightDp());
        tapAction = a::open;
        longAction = () -> { expandedOf = null; refresh(); };
        startTicker();
        ui.removeCallbacks(autoCollapse);
        ui.postDelayed(autoCollapse, 8000);
    }

    private final Runnable autoCollapse = () -> { if (state == EXPANDED) { expandedOf = null; refresh(); } };

    /** Aviso rápido (notificação): some sozinho em alguns segundos. */
    void banner(Drawable icon, Bitmap avatar, String title, String text, PendingIntent open, int ms) {
        if (root == null || hidden) return;
        View v = bannerView(icon, avatar, title, text);
        go(BANNER, v, 0);
        tapAction = () -> {
            if (open != null) try { open.send(ctx, 0, null, null, null, null, Util.bal()); } catch (Exception ignored) { }
            endBanner();
        };
        longAction = tapAction;
        ui.removeCallbacks(endBannerR);
        ui.postDelayed(endBannerR, ms);
    }

    /** Aviso compacto (carregador, bateria fraca). */
    void flash(View left, View right, int ms) {
        if (root == null || hidden) return;
        go(COMPACT, compactRow(left, right), 0);
        state = BANNER;
        tapAction = this::endBanner;
        longAction = null;
        ui.removeCallbacks(endBannerR);
        ui.postDelayed(endBannerR, ms);
    }

    private final Runnable endBannerR = this::endBanner;

    private void endBanner() {
        ui.removeCallbacks(endBannerR);
        state = COMPACT;                              // deixa o refresh decidir
        refresh();
        if (src.ongoing() == null) go(IDLE, null, 0);
    }

    /** Recolhe a ilha aberta (teste e uso interno). */
    void collapse() { onOutside(); }

    private void onOutside() {
        if (state == EXPANDED) { expandedOf = null; refresh(); }
    }

    private void startTicker() {
        ui.removeCallbacks(ticker);
        ui.postDelayed(ticker, 1000);
    }

    private void tick() {
        Activity a = state == EXPANDED ? expandedOf : (state == COMPACT ? src.ongoing() : null);
        if (a == null) return;
        a.tick();
        ui.postDelayed(ticker, 1000);
    }

    // ============================================================ peças visuais
    View compactRow(View left, View right) {
        LinearLayout row = new LinearLayout(ctx);
        row.setGravity(Gravity.CENTER_VERTICAL);
        int pad = (int) ((compactW() < 170 ? 7 : 9) * dp);
        row.setPadding(pad, 0, (int) ((compactW() < 170 ? 9 : 12) * dp), 0);
        if (left != null) row.addView(left);
        View gap = new View(ctx);
        row.addView(gap, new LinearLayout.LayoutParams(0, 1, 1f));
        if (right != null) row.addView(right);
        return row;
    }

    private View bannerView(Drawable icon, Bitmap avatar, String title, String text) {
        LinearLayout row = new LinearLayout(ctx);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding((int) (14 * dp), 0, (int) (20 * dp), 0);
        ImageView iv = new ImageView(ctx);
        if (avatar != null) iv.setImageBitmap(avatar);
        else if (icon != null) iv.setImageDrawable(icon);
        iv.setScaleType(ImageView.ScaleType.CENTER_CROP);
        roundClip(iv, avatar != null ? 23 * dp : 12 * dp);
        row.addView(iv, new LinearLayout.LayoutParams((int) (46 * dp), (int) (46 * dp)));
        LinearLayout col = new LinearLayout(ctx);
        col.setOrientation(LinearLayout.VERTICAL);
        LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(0, -2, 1f);
        clp.leftMargin = (int) (12 * dp);
        col.addView(text(title, 15, Color.WHITE, true, 1));
        TextView t = text(text, 13.5f, 0xFFB0B0B5, false, 2);
        col.addView(t);
        row.addView(col, clp);
        return row;
    }

    TextView text(String s, float sp, int color, boolean bold, int lines) {
        TextView t = new TextView(ctx);
        t.setText(s == null ? "" : s);
        t.setTextColor(color);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp * scale);
        t.setTypeface(Typeface.create("sans-serif", bold ? Typeface.BOLD : Typeface.NORMAL));
        t.setMaxLines(lines);
        t.setEllipsize(TextUtils.TruncateAt.END);
        t.setIncludeFontPadding(false);
        if (lines > 1) t.setLineSpacing(0, 1.08f);
        return t;
    }

    void roundClip(View v, float r) {
        v.setClipToOutline(true);
        v.setOutlineProvider(new ViewOutlineProvider() {
            @Override public void getOutline(View x, Outline o) { o.setRoundRect(0, 0, x.getWidth(), x.getHeight(), r); }
        });
    }

    int px(float d) { return Math.round(d * dp); }

    /** O fundo que muda de forma: preto (iPhone) ou vidro (ColorOS 17). */
    private final class Shape extends View {
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint edge = new Paint(Paint.ANTI_ALIAS_FLAG);
        Shape(Context c) {
            super(c);
            p.setColor(Color.BLACK);
            edge.setStyle(Paint.Style.STROKE);
        }
        @Override protected void onDraw(Canvas c) {
            if (root == null) return;
            float ox = winX, oy = winY;
            float l = cur.left - ox, t = cur.top - oy, r = cur.right - ox, b = cur.bottom - oy;
            if (!cos) { c.drawRoundRect(l, t, r, b, curRadius, curRadius, p); return; }
            float rr = curRadius;
            // sombra suave embaixo (a pílula "flutua")
            p.setShader(null);
            // quanto maior a ilha, mais escuro o vidro (aberta, capa e controles precisam de contraste)
            float k = Math.max(0f, Math.min(1f, (cur.height() - compactH()) / (70 * dp)));
            int a = blur != null ? Math.round(0x3A + k * (0xE8 - 0x3A)) : 0xE8;
            p.setColor((a << 24) | 0x0E0E12);
            p.setShadowLayer(16 * dp, 0, 5 * dp, 0x50000000);
            c.drawRoundRect(l, t, r, b, rr, rr, p);
            p.clearShadowLayer();
            // brilho no alto, como luz batendo no vidro
            p.setShader(new android.graphics.LinearGradient(0, t, 0, t + Math.min(cur.height() * 0.55f, 70 * dp),
                    0x2EFFFFFF, 0x00FFFFFF, android.graphics.Shader.TileMode.CLAMP));
            c.drawRoundRect(l, t, r, b, rr, rr, p);
            p.setShader(null);
            // borda em degradê: clara em cima, some embaixo
            edge.setStrokeWidth(1.2f * dp);
            edge.setShader(new android.graphics.LinearGradient(0, t, 0, b, 0x80FFFFFF, 0x14FFFFFF,
                    android.graphics.Shader.TileMode.CLAMP));
            float h = edge.getStrokeWidth() / 2;
            c.drawRoundRect(l + h, t + h, r - h, b - h, rr, rr, edge);
        }
    }

    /** Cria o desfoque de fundo do próprio Android (o mesmo dos painéis do sistema). */
    private void makeBlur() {
        try {
            org.lsposed.hiddenapibypass.HiddenApiBypass.addHiddenApiExemptions("");
            Object vri = View.class.getMethod("getViewRootImpl").invoke(root);
            blur = vri.getClass().getMethod("createBackgroundBlurDrawable").invoke(vri);
            blur.getClass().getMethod("setBlurRadius", int.class).invoke(blur, Math.round(40 * dp));
            blur.getClass().getMethod("setColor", int.class).invoke(blur, 0x00000000);
            glass.setBackground((Drawable) blur);
        } catch (Throwable t) {
            blur = null;
            android.util.Log.w("OrbeIlha", "sem desfoque de fundo: " + t);
        }
    }

    /** A camada de vidro acompanha a forma da ilha a cada quadro. */
    private void syncGlass() {
        if (glass == null || blur == null) return;
        int l = Math.round(cur.left - winX), t = Math.round(cur.top - winY);
        glass.layout(l, t, l + Math.round(cur.width()), t + Math.round(cur.height()));
        try { blur.getClass().getMethod("setCornerRadius", float.class).invoke(blur, curRadius); } catch (Throwable ignored) { }
        glass.setVisibility(shape.getVisibility());
    }

    /** Toque: abre/expande; segurar: expande/recolhe; deslizar para cima: recolhe. */
    private final class Gestures implements View.OnTouchListener {
        float downY;
        boolean longFired;
        final Runnable longPress = () -> {
            longFired = true;
            root.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS);
            if (longAction != null) longAction.run();
        };
        @Override public boolean onTouch(View v, MotionEvent e) {
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    downY = e.getRawY();
                    longFired = false;
                    content.animate().scaleX(0.96f).scaleY(0.96f).setDuration(120).start();
                    ui.postDelayed(longPress, 420);
                    return true;
                case MotionEvent.ACTION_MOVE: {
                    if (!cos) return true;
                    float dy = e.getRawY() - downY;
                    if (Math.abs(dy) > 8 * dp) ui.removeCallbacks(longPress);
                    float k = Math.min(Math.abs(dy), 320f) / 320f;
                    root.setPivotX(root.getWidth() / 2f);
                    root.setPivotY(0);                            // presa no topo: estica para baixo
                    root.setTranslationY(dy < 0 ? dy * 0.18f : 0);
                    root.setScaleY(1f + k * 0.16f);
                    root.setScaleX(1f - k * 0.07f);
                    return true;
                }
                case MotionEvent.ACTION_UP:
                    ui.removeCallbacks(longPress);
                    if (cos) {
                        float dy = e.getRawY() - downY;
                        root.animate().translationY(0).scaleX(1f).scaleY(1f).setDuration(520)
                                .setInterpolator(new Spring(0.45, 12)).start();
                        content.animate().scaleX(1f).scaleY(1f).setDuration(300).start();
                        if (longFired) return true;
                        if (dy < -28 * dp) {                      // para cima: recolhe / dispensa
                            if (state == BANNER) endBanner();
                            else if (state == EXPANDED) { expandedOf = null; refresh(); }
                            else { dismissed = src.ongoing(); refresh(); }
                            return true;
                        }
                        if (dy > 40 * dp && state == COMPACT) {   // para baixo: expande
                            Activity a = src.ongoing();
                            if (a != null) expand(a);
                            return true;
                        }
                        if (Math.abs(dy) > 16 * dp) return true;
                        if (tapAction != null) tapAction.run();
                        return true;
                    }
                    content.animate().scaleX(1f).scaleY(1f).setDuration(300).setInterpolator(new Spring(0.5, 14)).start();
                    if (longFired) return true;
                    if (downY - e.getRawY() > 24 * dp) {           // deslizou para cima
                        if (state == BANNER) endBanner();
                        else if (state == EXPANDED) { expandedOf = null; refresh(); }
                        return true;
                    }
                    if (tapAction != null) tapAction.run();
                    return true;
                case MotionEvent.ACTION_CANCEL:
                    ui.removeCallbacks(longPress);
                    content.animate().scaleX(1f).scaleY(1f).setDuration(200).start();
                    return true;
            }
            return true;
        }
    }

    /** Mola amortecida normalizada (0..1). */
    static final class Spring implements TimeInterpolator {
        private final double z, w, wd;
        Spring(double damping, double stiffness) { z = damping; w = stiffness; wd = w * Math.sqrt(1 - z * z); }
        @Override public float getInterpolation(float t) {
            if (t >= 1f) return 1f;
            double e = Math.exp(-z * w * t);
            return (float) (1 - e * (Math.cos(wd * t) + (z * w / wd) * Math.sin(wd * t)));
        }
    }
}

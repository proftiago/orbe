package dev.orbe.pastas;

import android.animation.Animator;
import android.animation.AnimatorListenerAdapter;
import android.animation.TimeInterpolator;
import android.animation.ValueAnimator;
import android.app.Activity;
import android.content.Context;
import android.content.ContextWrapper;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.RenderEffect;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.GridLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.window.OnBackInvokedCallback;
import android.window.OnBackInvokedDispatcher;

import java.util.List;

import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;

/** A pasta em tela cheia: fundo desfocado, nome no topo, apps em grade. */
final class OrbeFolder {
    static boolean bypass;              // true = deixa o launcher abrir a pasta original
    static OrbeFolder current;

    private static final int COLUMNS = 4;
    private static final int OPEN_MS = 560, CLOSE_MS = 300;

    private final Activity act;
    private final Object folder, info;
    private final View icon;
    private final float dp;
    private FrameLayout root;
    private View dim;
    private Backdrop backdrop;
    private LinearLayout panel;
    private GridLayout grid;
    private TextView title;
    private android.widget.EditText editor;
    private View blurTarget;
    private ValueAnimator anim;
    private OnBackInvokedCallback back;
    private boolean closing;

    private OrbeFolder(Activity act, Object folder, Object info, View icon) {
        this.act = act;
        this.folder = folder;
        this.info = info;
        this.icon = icon;
        this.dp = act.getResources().getDisplayMetrics().density;
    }

    static boolean show(Object folder, Object info, View icon) {
        Activity act = activityOf(icon.getContext());
        if (act == null) return false;
        if (current != null) current.close(false);
        current = new OrbeFolder(act, folder, info, icon);
        current.build();
        current.open();
        return true;
    }

    static boolean isOpen() {
        return current != null && !current.closing;
    }

    static void clearIfIdle(Activity act) {
        if (current != null) return;
        View content = act.findViewById(android.R.id.content);
        if (content != null) content.setRenderEffect(null);
    }

    static void dismiss(boolean animate) {
        if (current != null) current.close(animate);
    }

    private static Activity activityOf(Context c) {
        while (c instanceof ContextWrapper) {
            if (c instanceof Activity) return (Activity) c;
            c = ((ContextWrapper) c).getBaseContext();
        }
        return null;
    }

    // ------------------------------------------------------------------ tela
    private void build() {
        ViewGroup decor = (ViewGroup) act.getWindow().getDecorView();
        blurTarget = act.findViewById(android.R.id.content);

        root = new FrameLayout(act);
        root.setClickable(true);                       // toques não vazam para o launcher
        root.setOnClickListener(v -> close(true));     // tocar fora fecha

        // Vidro em tela cheia: papel de parede desfocado pelo motor do Axion...
        backdrop = new Backdrop(act);
        root.addView(backdrop, new FrameLayout.LayoutParams(-1, -1));
        // ...e a cor do vidro por cima (tom e transparência dos ajustes)
        dim = new View(act);
        dim.setBackground(glassPanel());
        dim.setAlpha(0f);
        root.addView(dim, new FrameLayout.LayoutParams(-1, -1));

        WindowInsets wi = decor.getRootWindowInsets();
        int top = wi != null ? wi.getInsets(WindowInsets.Type.systemBars()).top : (int) (32 * dp);
        int bottom = wi != null ? wi.getInsets(WindowInsets.Type.systemBars()).bottom : (int) (24 * dp);

        // panel = tela inteira que anima; dentro, uma rolagem cujo conteúdo fica
        // centralizado na vertical quando cabe (fillViewport)
        panel = new LinearLayout(act);
        panel.setOrientation(LinearLayout.VERTICAL);
        root.addView(panel, new FrameLayout.LayoutParams(-1, -1));

        ScrollView scroll = new ScrollView(act);
        scroll.setVerticalScrollBarEnabled(false);
        scroll.setOverScrollMode(View.OVER_SCROLL_NEVER);
        scroll.setFillViewport(true);
        scroll.setClipToPadding(false);
        scroll.setPadding(0, top + (int) (24 * dp), 0, bottom + (int) (24 * dp));
        panel.addView(scroll, new LinearLayout.LayoutParams(-1, -1));

        LinearLayout block = new LinearLayout(act);
        block.setOrientation(LinearLayout.VERTICAL);
        block.setGravity(Gravity.TOP | Gravity.CENTER_HORIZONTAL);   // como na foto: nome no alto, apps logo abaixo
        block.setClickable(true);
        block.setOnClickListener(v -> close(true));     // tocar numa área vazia fecha
        scroll.addView(block, new FrameLayout.LayoutParams(-1, -1));

        // Nome da pasta em cima da grade
        TextView title = new TextView(act);
        CharSequence name = (CharSequence) XposedHelpers.getObjectField(info, "title");
        title.setText(TextUtils.isEmpty(name) ? "Toque para dar um nome" : name);
        if (TextUtils.isEmpty(name)) title.setAlpha(0.6f);
        title.setOnClickListener(v -> rename(title));
        title.setTextColor(Color.WHITE);
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 34);
        title.setTypeface(Typeface.create(Typeface.DEFAULT, 400, false));
        title.setGravity(Gravity.START);
        title.setShadowLayer(14 * dp, 0, 2 * dp, 0x55000000);
        title.setSingleLine(true);
        title.setEllipsize(TextUtils.TruncateAt.END);
        int sideTitle = (int) (20 * dp) + (int) (4 * dp);
        LinearLayout.LayoutParams tlp = new LinearLayout.LayoutParams(-1, -2);
        tlp.leftMargin = sideTitle;
        tlp.rightMargin = (int) (28 * dp);
        tlp.topMargin = (int) (act.getResources().getDisplayMetrics().heightPixels * 0.13f);
        block.addView(title, tlp);
        this.title = title;

        List<?> items = (List<?>) XposedHelpers.callMethod(info, "getContents");
        TextView count = new TextView(act);
        count.setText(items.size() + (items.size() == 1 ? " app" : " apps"));
        count.setTextColor(0xB3FFFFFF);
        count.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14);
        count.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(-1, -2);
        clp.topMargin = (int) (2 * dp);
        clp.bottomMargin = (int) (30 * dp);
        count.setVisibility(View.GONE);
        block.addView(count, clp);
        View gap = new View(act);
        block.addView(gap, new LinearLayout.LayoutParams(1, (int) (26 * dp)));

        // Grade de apps
        GridLayout grid = new GridLayout(act);
        grid.setColumnCount(COLUMNS);
        int side = (int) (20 * dp);
        int cellW = (act.getResources().getDisplayMetrics().widthPixels - 2 * side) / COLUMNS;
        int iconPx = (int) (58 * dp);
        int i = 0;
        for (Object item : items) {
            View cell = cell(item, cellW, iconPx);
            cell.setAlpha(0f);
            cell.setTranslationY(18 * dp);
            cell.setTag(i++);
            grid.addView(cell);
        }
        this.grid = grid;
        LinearLayout.LayoutParams glp = new LinearLayout.LayoutParams(-2, -2);
        glp.bottomMargin = (int) (40 * dp);          // um pouco acima do centro exato
        block.addView(grid, glp);

        root.setFocusableInTouchMode(true);
        root.setOnKeyListener((v, code, e) -> {
            if (code == android.view.KeyEvent.KEYCODE_BACK && e.getAction() == android.view.KeyEvent.ACTION_UP) {
                close(true);
                return true;
            }
            return code == android.view.KeyEvent.KEYCODE_BACK;
        });
        decor.addView(root, new ViewGroup.LayoutParams(-1, -1));
        root.requestFocus();
    }

    private View cell(Object item, int width, int iconPx) {
        LinearLayout c = new LinearLayout(act);
        c.setOrientation(LinearLayout.VERTICAL);
        c.setGravity(Gravity.CENTER_HORIZONTAL);
        c.setPadding(0, (int) (10 * dp), 0, (int) (14 * dp));

        ImageView iv = new ImageView(act);
        try {
            Drawable d = (Drawable) XposedHelpers.callMethod(item, "newIcon", act);
            iv.setImageDrawable(d);
        } catch (Throwable t) {
            XposedBridge.log("OrbePastas: ícone: " + t);
        }
        c.addView(iv, new LinearLayout.LayoutParams(iconPx, iconPx));

        TextView label = new TextView(act);
        Object t = XposedHelpers.getObjectField(item, "title");
        label.setText(t != null ? t.toString() : "");
        label.setTextColor(Color.WHITE);
        label.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f);
        label.setShadowLayer(6 * dp, 0, 1 * dp, 0x66000000);
        label.setGravity(Gravity.CENTER);
        label.setMaxLines(1);
        label.setEllipsize(TextUtils.TruncateAt.END);
        LinearLayout.LayoutParams llp = new LinearLayout.LayoutParams(-1, -2);
        llp.topMargin = (int) (7 * dp);
        llp.leftMargin = llp.rightMargin = (int) (4 * dp);
        c.addView(label, llp);

        GridLayout.LayoutParams lp = new GridLayout.LayoutParams();
        lp.width = width;
        c.setLayoutParams(lp);

        // Toque de leve: o ícone afunda com mola
        c.setOnTouchListener((v, e) -> {
            switch (e.getActionMasked()) {
                case android.view.MotionEvent.ACTION_DOWN:
                    iv.animate().scaleX(.88f).scaleY(.88f).setDuration(140).setInterpolator(new DecelerateInterpolator()).start();
                    break;
                case android.view.MotionEvent.ACTION_UP:
                case android.view.MotionEvent.ACTION_CANCEL:
                    iv.animate().scaleX(1f).scaleY(1f).setDuration(420).setInterpolator(new Spring(0.45f, 14f)).start();
                    break;
            }
            return false;
        });
        c.setOnClickListener(v -> launch(iv, item));
        c.setOnLongClickListener(v -> {
            v.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS);
            openOriginal();
            return true;
        });
        return c;
    }

    /** Cor do vidro em tela cheia, conforme os ajustes (um pouco mais forte, para ler os nomes). */
    private android.graphics.drawable.ColorDrawable glassPanel() {
        String tone = Prefs.glassTone();
        int base = "light".equals(tone) ? 0xFFFFFF : "dark".equals(tone) ? 0x000000 : 0x1C1C1E;
        int pct = Math.min(100, Prefs.glassOpacity() + 12);
        return new android.graphics.drawable.ColorDrawable((Math.round(pct * 2.55f) << 24) | base);
    }

    /** Desenha o fundo desfocado com o AxBackdropBlurSurface do Axion (o do vidro dos menus). */
    final class Backdrop extends View {
        private Object surface;
        private float frac;
        private boolean failed;

        Backdrop(Context c) { super(c); }

        void setFraction(float f) { frac = f; invalidate(); }

        boolean working() { return !failed; }

        @Override protected void onDraw(android.graphics.Canvas canvas) {
            if (failed || frac <= 0.01f) return;
            try {
                if (surface == null) {
                    Class<?> cls = XposedHelpers.findClass("com.android.launcher3.graphics.AxBackdropBlurSurface",
                            act.getClassLoader());
                    surface = XposedHelpers.newInstance(cls, this, act);
                }
                boolean ok = (Boolean) XposedHelpers.callMethod(surface, "drawRegion", canvas, this,
                        0, 0, getWidth(), getHeight(), null, frac);
                if (!ok) failed = true;
            } catch (Throwable t) {
                failed = true;
                XposedBridge.log("OrbePastas: fundo desfocado: " + t);
            }
        }

        void release() {
            if (surface != null) try { XposedHelpers.callMethod(surface, "release"); } catch (Throwable ignored) { }
            surface = null;
        }
    }

    /** Toque no nome: vira um campo de texto; Enter (ou fechar a pasta) salva. */
    private void rename(TextView tv) {
        if (editor != null) return;
        CharSequence cur = (CharSequence) XposedHelpers.getObjectField(info, "title");
        android.widget.EditText ed = new android.widget.EditText(act);
        ed.setText(cur == null ? "" : cur);
        ed.setHint("Nome da pasta");
        ed.setHintTextColor(0x80FFFFFF);
        ed.setTextColor(Color.WHITE);
        ed.setTextSize(TypedValue.COMPLEX_UNIT_SP, 34);
        ed.setTypeface(tv.getTypeface());
        ed.setGravity(Gravity.CENTER);
        ed.setSingleLine(true);
        ed.setSelectAllOnFocus(true);
        ed.setImeOptions(android.view.inputmethod.EditorInfo.IME_ACTION_DONE);
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(0x33FFFFFF);
        bg.setCornerRadius(18 * dp);
        ed.setBackground(bg);
        ed.setPadding((int) (16 * dp), (int) (6 * dp), (int) (16 * dp), (int) (6 * dp));
        ViewGroup parent = (ViewGroup) tv.getParent();
        int idx = parent.indexOfChild(tv);
        tv.setVisibility(View.GONE);
        parent.addView(ed, idx, tv.getLayoutParams());
        editor = ed;
        ed.setOnEditorActionListener((v, actionId, e) -> { finishRename(true); return true; });
        ed.requestFocus();
        ed.post(() -> {
            android.view.inputmethod.InputMethodManager imm =
                    (android.view.inputmethod.InputMethodManager) act.getSystemService(Context.INPUT_METHOD_SERVICE);
            imm.showSoftInput(ed, 0);
        });
    }

    private void finishRename(boolean save) {
        if (editor == null) return;
        android.widget.EditText ed = editor;
        editor = null;
        String name = ed.getText().toString().trim();
        android.view.inputmethod.InputMethodManager imm =
                (android.view.inputmethod.InputMethodManager) act.getSystemService(Context.INPUT_METHOD_SERVICE);
        imm.hideSoftInputFromWindow(ed.getWindowToken(), 0);
        if (save) {
            try {
                Object writer = XposedHelpers.callMethod(act, "getModelWriter");
                XposedHelpers.callMethod(info, "setTitle", name, writer);
                XposedHelpers.callMethod(icon, "onTitleChanged", name);
                try {
                    Object fn = XposedHelpers.callMethod(folder, "getFolderName");
                    XposedHelpers.callMethod(fn, "setText", name);
                } catch (Throwable ignored) { }
                icon.requestLayout();
                icon.invalidate();
            } catch (Throwable t) {
                XposedBridge.log("OrbePastas: renomear: " + t);
            }
            title.setText(name.isEmpty() ? "Toque para dar um nome" : name);
            title.setAlpha(name.isEmpty() ? 0.6f : 1f);
        }
        ((ViewGroup) ed.getParent()).removeView(ed);
        title.setVisibility(View.VISIBLE);
        root.requestFocus();
    }

    private void launch(View v, Object item) {
        try {
            Intent intent = (Intent) XposedHelpers.callMethod(item, "getIntent");
            XposedHelpers.callMethod(act, "startActivitySafely", v, intent, item);
        } catch (Throwable t) {
            XposedBridge.log("OrbePastas: abrir app: " + t);
        }
        // fecha depois que a animação de abertura do app começou
        root.postDelayed(() -> close(false), 450);
    }

    /** Segurar um app: volta para a pasta original (arrastar, renomear, organizar). */
    private void openOriginal() {
        close(false);
        bypass = true;
        try {
            XposedHelpers.callMethod(folder, "animateOpen");
        } finally {
            bypass = false;
        }
    }

    // ------------------------------------------------------------- animações
    private void open() {
        int[] loc = new int[2];
        icon.getLocationInWindow(loc);
        float cx = loc[0] + icon.getWidth() / 2f, cy = loc[1] + icon.getHeight() / 2f;
        float start = Math.max(0.12f, icon.getWidth() / (float) Math.max(1, act.getWindow().getDecorView().getWidth()));
        panel.setPivotX(cx);
        panel.setPivotY(cy);
        panel.setScaleX(start);
        panel.setScaleY(start);
        panel.setAlpha(0f);
        icon.animate().alpha(0f).setDuration(120).start();

        if (android.os.Build.VERSION.SDK_INT >= 33) {
            back = () -> close(true);
            act.getOnBackInvokedDispatcher().registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_OVERLAY, back);
        }

        TimeInterpolator spring = new Spring(0.74f, 11.5f);
        TimeInterpolator ease = new DecelerateInterpolator(1.8f);
        anim = ValueAnimator.ofFloat(0f, 1f);
        anim.setDuration(OPEN_MS);
        anim.addUpdateListener(a -> {
            float f = a.getAnimatedFraction();
            float s = spring.getInterpolation(f);
            float e = ease.getInterpolation(Math.min(1f, f * 1.6f));
            panel.setScaleX(start + (1 - start) * s);
            panel.setScaleY(start + (1 - start) * s);
            panel.setAlpha(Math.min(1f, f * 3f));
            setBackdrop(e);
        });
        anim.start();

        // Os apps entram um a um, de leve
        for (int i = 0; i < grid.getChildCount(); i++) {
            View c = grid.getChildAt(i);
            c.animate().alpha(1f).translationY(0f).setStartDelay(90 + i * 18L).setDuration(520)
                    .setInterpolator(new Spring(0.7f, 12f)).start();
        }
    }

    private void close(boolean animate) {
        if (closing || root == null) return;
        if (editor != null) finishRename(true);       // fechou editando: salva o nome
        closing = true;
        if (back != null && android.os.Build.VERSION.SDK_INT >= 33) {
            act.getOnBackInvokedDispatcher().unregisterOnBackInvokedCallback(back);
        }
        if (anim != null) anim.cancel();
        icon.animate().alpha(1f).setStartDelay(animate ? CLOSE_MS / 2 : 0).setDuration(160).start();
        if (!animate) { finish(); return; }

        float s0 = panel.getScaleX(), start = Math.max(0.12f, icon.getWidth() / (float) Math.max(1, root.getWidth()));
        float a0 = panel.getAlpha();
        TimeInterpolator ease = new DecelerateInterpolator(1.4f);
        anim = ValueAnimator.ofFloat(0f, 1f);
        anim.setDuration(CLOSE_MS);
        anim.addUpdateListener(a -> {
            float f = ease.getInterpolation(a.getAnimatedFraction());
            panel.setScaleX(s0 + (start - s0) * f);
            panel.setScaleY(s0 + (start - s0) * f);
            panel.setAlpha(a0 * (1 - Math.min(1f, f * 1.4f)));
            setBackdrop(1 - f);
        });
        anim.addListener(new AnimatorListenerAdapter() {
            @Override public void onAnimationEnd(Animator animation) { finish(); }
        });
        anim.start();
    }

    private void finish() {
        try { setBackdrop(0f); } catch (Throwable t) { XposedBridge.log("OrbePastas: limpar: " + t); }
        if (blurTarget != null) blurTarget.setRenderEffect(null);
        if (backdrop != null) backdrop.release();
        ViewGroup parent = (ViewGroup) root.getParent();
        if (parent != null) parent.removeView(root);
        root = null;
        if (current == this) current = null;
    }

    /** Vidro: fundo desfocado (Axion) + cor; sem o motor do Axion, desfoca o launcher como antes. */
    private void setBackdrop(float f) {
        dim.setAlpha(f);
        if (backdrop != null) backdrop.setFraction(f);
        boolean fallback = backdrop == null || !backdrop.working();
        float r = fallback ? Math.max(10, Math.min(60, Prefs.openBlur())) * dp * f : 0f;
        if (blurTarget != null) {
            blurTarget.setRenderEffect(r < 0.5f ? null : RenderEffect.createBlurEffect(r, r, Shader.TileMode.CLAMP));
        }
    }

    /** Mola amortecida (0..1), parecida com as molas do Orbe no notebook. */
    static final class Spring implements TimeInterpolator {
        private final double z, w, wd;

        Spring(float damping, float stiffness) {
            z = damping;
            w = stiffness;
            wd = w * Math.sqrt(1 - z * z);
        }

        @Override
        public float getInterpolation(float t) {
            if (t >= 1f) return 1f;
            double e = Math.exp(-z * w * t);
            return (float) (1 - e * (Math.cos(wd * t) + (z * w / wd) * Math.sin(wd * t)));
        }
    }
}

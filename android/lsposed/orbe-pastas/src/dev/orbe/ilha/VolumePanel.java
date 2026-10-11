package dev.orbe.ilha;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.RectF;
import android.graphics.drawable.Drawable;
import android.media.AudioManager;
import android.os.Handler;
import android.os.Looper;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.util.ArrayList;
import java.util.List;

/**
 * Painel de volume do Orbe no estilo ColorOS: barra vertical de vidro, fina e
 * de cantos suaves, na lateral direita, com preenchimento branco e mola. Em cima,
 * o modo (tocar / vibrar / silencioso); embaixo, um botão que abre ao lado as
 * outras barras (toque, notificação, alarme, ligação). Arrastar ajusta; no limite
 * a barra estica de leve. Os botões de volume chegam pelo IslandService.
 */
final class VolumePanel {
    private static final int[] STREAMS = {AudioManager.STREAM_MUSIC, AudioManager.STREAM_RING,
            AudioManager.STREAM_NOTIFICATION, AudioManager.STREAM_ALARM, AudioManager.STREAM_VOICE_CALL};

    private final Context ctx;
    private final WindowManager wm;
    private final AudioManager am;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final float dp;

    private FrameLayout root;
    private LinearLayout row;
    private Bar main;
    private Square mode, more;
    private final List<View> extras = new ArrayList<>();
    private final List<Bar> bars = new ArrayList<>();
    private WindowManager.LayoutParams lp;
    private boolean shown, expanded;
    private int mainStream = -1;
    private final Runnable hide = this::hide;

    VolumePanel(Context ctx) {
        this.ctx = ctx;
        this.wm = ctx.getSystemService(WindowManager.class);
        this.am = ctx.getSystemService(AudioManager.class);
        this.dp = ctx.getResources().getDisplayMetrics().density;
    }

    private int px(float v) { return Math.round(v * dp); }

    int stream() {
        int m = am.getMode();
        return (m == AudioManager.MODE_IN_CALL || m == AudioManager.MODE_IN_COMMUNICATION)
                ? AudioManager.STREAM_VOICE_CALL : AudioManager.STREAM_MUSIC;
    }

    /** Botão de volume: +1 ou -1 degrau na barra principal, e mostra o painel. */
    void step(int dir) {
        show();
        main.nudge(dir);
        later(expanded ? 4000 : 2200);
    }

    private void later(long ms) {
        ui.removeCallbacks(hide);
        ui.postDelayed(hide, ms);
    }

    private void build() {
        root = new FrameLayout(ctx);
        root.setPadding(px(12), px(10), px(12), px(10));
        root.setClipChildren(false);
        root.setClipToPadding(false);
        root.setOnTouchListener((v, e) -> {
            if (e.getActionMasked() == MotionEvent.ACTION_OUTSIDE) { hide(); return true; }
            return false;
        });

        // linha de barras (as extras entram à esquerda da principal)
        row = new LinearLayout(ctx);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.BOTTOM);
        row.setClipChildren(false);
        root.addView(row, new FrameLayout.LayoutParams(-2, -2, Gravity.END));

        lp = new WindowManager.LayoutParams(-2, -2,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                        | WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                PixelFormat.TRANSLUCENT);
        lp.gravity = Gravity.END | Gravity.CENTER_VERTICAL;
        lp.x = px(6);
        lp.y = -px(30);
        lp.setTitle("OrbeVolume");
    }

    /** Coluna da barra principal: modo em cima, barra, botão de abrir embaixo. */
    private View mainColumn(int stream) {
        LinearLayout col = new LinearLayout(ctx);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.CENTER_HORIZONTAL);
        col.setClipChildren(false);
        mode = new Square(ctx, Square.MODE);
        col.addView(mode, new LinearLayout.LayoutParams(px(44), px(44)));
        main = new Bar(ctx, stream);
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(px(44), px(196));
        bl.topMargin = px(10);
        col.addView(main, bl);
        bars.add(main);
        more = new Square(ctx, Square.MORE);
        LinearLayout.LayoutParams ml = new LinearLayout.LayoutParams(px(44), px(34));
        ml.topMargin = px(10);
        col.addView(more, ml);
        col.addView(label(name(stream)), new LinearLayout.LayoutParams(px(64), px(18)));
        return col;
    }

    private TextView label(String s) {
        TextView t = new TextView(ctx);
        t.setText(s);
        t.setTextColor(0xE6FFFFFF);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f);
        t.setShadowLayer(px(4), 0, px(1), 0x99000000);
        t.setGravity(Gravity.CENTER);
        t.setSingleLine(true);
        t.setVisibility(expanded ? View.VISIBLE : View.INVISIBLE);
        t.setTag("label");
        return t;
    }

    static String name(int s) {
        switch (s) {
            case AudioManager.STREAM_RING: return "Toque";
            case AudioManager.STREAM_NOTIFICATION: return "Notificação";
            case AudioManager.STREAM_ALARM: return "Alarme";
            case AudioManager.STREAM_VOICE_CALL: return "Ligação";
            default: return "Mídia";
        }
    }

    void show() {
        if (root == null) build();
        int s = stream();
        if (s != mainStream) {                       // entrou/saiu de ligação: refaz a coluna principal
            collapse(false);
            row.removeAllViews();
            bars.clear();
            row.addView(mainColumn(s));
            mainStream = s;
        }
        later(2200);
        if (!shown) {
            wm.addView(root, lp);
            shown = true;
            for (Bar b : bars) b.sync(false);
            mode.invalidate();
            root.post(() -> { blur(mode); blur(main); blur(more); });
            root.setTranslationX(40 * dp);
            root.setAlpha(0f);
            root.animate().translationX(0).alpha(1f).setDuration(420)
                    .setInterpolator(new Island.Spring(0.62, 13)).start();
        }
    }

    void hide() {
        if (!shown) return;
        ui.removeCallbacks(hide);
        root.animate().translationX(40 * dp).alpha(0f).setDuration(220).withEndAction(() -> {
            if (shown && root.isAttachedToWindow()) wm.removeViewImmediate(root);
            shown = false;
            collapse(false);
        }).start();
    }

    /** Abre as outras barras ao lado, uma a uma, com mola. */
    private void expand() {
        if (expanded) { collapse(true); return; }
        expanded = true;
        more.invalidate();
        int i = 0;
        for (int s : STREAMS) {
            if (s == mainStream) continue;
            LinearLayout col = new LinearLayout(ctx);
            col.setOrientation(LinearLayout.VERTICAL);
            col.setGravity(Gravity.CENTER_HORIZONTAL);
            Bar b = new Bar(ctx, s);
            col.addView(b, new LinearLayout.LayoutParams(px(44), px(196)));
            col.addView(new View(ctx), new LinearLayout.LayoutParams(1, px(44)));   // alinha com a barra principal
            col.addView(label(name(s)), new LinearLayout.LayoutParams(px(64), px(18)));
            row.addView(col, i, new LinearLayout.LayoutParams(px(64), -2));
            extras.add(col);
            bars.add(b);
            b.sync(false);
            col.setAlpha(0f);
            col.setTranslationX(px(24));
            col.animate().alpha(1f).translationX(0).setStartDelay(30L * (3 - i)).setDuration(380)
                    .setInterpolator(new Island.Spring(0.7, 13)).start();
            col.post(() -> blur(b));
            i++;
        }
        for (int k = 0; k < row.getChildCount(); k++) showLabels(row.getChildAt(k), true);
        later(4000);
    }

    private void collapse(boolean animate) {
        if (!expanded) return;
        expanded = false;
        if (more != null) more.invalidate();
        final List<View> going = new ArrayList<>(extras);
        extras.clear();
        for (View v : going) bars.removeIf(b -> b.getParent() == v);
        // Todas saem juntas numa só animação (o desfoque some junto) e a janela encolhe
        // uma vez só no fim: remover uma a uma fazia a janela mudar de largura aos saltos.
        Runnable done = () -> {
            for (View v : going) row.removeView(v);
            if (!expanded) for (int k = 0; k < row.getChildCount(); k++) showLabels(row.getChildAt(k), false);
        };
        if (!animate) { done.run(); return; }
        for (View v : going) v.animate().cancel();
        ValueAnimator out = ValueAnimator.ofFloat(0f, 1f);
        out.setDuration(200);
        out.setInterpolator(new android.view.animation.PathInterpolator(0.3f, 0f, 0.8f, 0.15f));
        out.addUpdateListener(a -> {
            float f = (float) a.getAnimatedValue();
            for (View v : going) {
                v.setAlpha(1f - f);
                v.setTranslationX(px(24) * f);
                View bar = ((LinearLayout) v).getChildAt(0);
                if (bar.getBackground() != null) bar.getBackground().setAlpha(Math.round(255 * (1f - f)));
            }
        });
        out.addListener(new android.animation.AnimatorListenerAdapter() {
            @Override public void onAnimationEnd(android.animation.Animator a) { done.run(); }
        });
        out.start();
        later(2200);
    }

    private static void showLabels(View v, boolean on) {
        if (v instanceof LinearLayout) {
            LinearLayout l = (LinearLayout) v;
            for (int i = 0; i < l.getChildCount(); i++)
                if ("label".equals(l.getChildAt(i).getTag())) l.getChildAt(i).setVisibility(on ? View.VISIBLE : View.INVISIBLE);
        }
    }

    /** Desfoque de fundo do sistema atrás da peça (cantos iguais aos dela). */
    private void blur(View v) {
        try {
            org.lsposed.hiddenapibypass.HiddenApiBypass.addHiddenApiExemptions("");
            Object vri = View.class.getMethod("getViewRootImpl").invoke(root);
            if (vri == null) return;
            Object d = vri.getClass().getMethod("createBackgroundBlurDrawable").invoke(vri);
            d.getClass().getMethod("setBlurRadius", int.class).invoke(d, px(30));
            d.getClass().getMethod("setCornerRadius", float.class).invoke(d, (float) px(14));
            d.getClass().getMethod("setColor", int.class).invoke(d, 0x00000000);
            v.setBackground((Drawable) d);
        } catch (Throwable ignored) { }
    }

    // ===================================================================
    /** Uma barra de volume (um fluxo de áudio). */
    private final class Bar extends View {
        final int stream;
        private final Paint glass = new Paint(Paint.ANTI_ALIAS_FLAG), fill = new Paint(Paint.ANTI_ALIAS_FLAG),
                edge = new Paint(Paint.ANTI_ALIAS_FLAG), icon = new Paint(Paint.ANTI_ALIAS_FLAG);
        private float level, drawn;
        private ValueAnimator anim;
        private float downY, downLevel;

        Bar(Context c, int stream) {
            super(c);
            this.stream = stream;
            glass.setColor(0x3DFFFFFF);
            fill.setColor(0xF2FFFFFF);
            edge.setStyle(Paint.Style.STROKE);
            edge.setStrokeWidth(1.2f * dp);
            edge.setColor(0x66FFFFFF);
        }

        int min() { return am.getStreamMinVolume(stream); }
        int max() { return am.getStreamMaxVolume(stream); }

        /** Lê o volume atual do sistema. */
        void sync(boolean animate) {
            setLevel((float) (am.getStreamVolume(stream) - min()) / Math.max(1, max() - min()), animate);
        }

        void nudge(int dir) {
            int cur = am.getStreamVolume(stream);
            int next = Math.max(min(), Math.min(max(), cur + dir));
            if (next != cur) set(next);
            sync(true);
            if (next == cur) stretch(dir);              // já no limite: estica
        }

        private void set(int idx) {
            try { am.setStreamVolume(stream, idx, 0); }
            catch (SecurityException ignored) { }       // toque/notificação no Não Perturbe
        }

        void setLevel(float l, boolean animate) {
            level = Math.max(0, Math.min(1, l));
            if (anim != null) anim.cancel();
            if (!animate) { drawn = level; invalidate(); return; }
            anim = ValueAnimator.ofFloat(drawn, level);
            anim.setDuration(380);
            anim.setInterpolator(new Island.Spring(0.7, 14));
            anim.addUpdateListener(a -> { drawn = (float) a.getAnimatedValue(); invalidate(); });
            anim.start();
        }

        void stretch(int dir) {
            setPivotY(dir > 0 ? getHeight() : 0);
            animate().scaleY(1.05f).scaleX(0.95f).setDuration(110).withEndAction(() ->
                    animate().scaleY(1f).scaleX(1f).setDuration(420).setInterpolator(new Island.Spring(0.4, 14)).start()).start();
            performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK);
        }

        @Override protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight(), r = 14 * dp;
            c.drawRoundRect(0, 0, w, h, r, r, glass);
            Path clip = new Path();
            clip.addRoundRect(new RectF(0, 0, w, h), r, r, Path.Direction.CW);
            c.save();
            c.clipPath(clip);
            c.drawRect(0, h * (1 - Math.max(0, Math.min(1, drawn))), w, h, fill);
            c.restore();
            float half = edge.getStrokeWidth() / 2;
            c.drawRoundRect(half, half, w - half, h - half, r, r, edge);
            icon.setColor(drawn > 0.14f ? 0xFF2C2C2E : Color.WHITE);
            Glyphs.draw(c, icon, stream, w / 2, h - w * 0.62f, w * 0.44f, drawn <= 0.001f, drawn > 0.5f);
        }

        @Override public boolean onTouchEvent(MotionEvent e) {
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    downY = e.getY();
                    downLevel = level;
                    ui.removeCallbacks(hide);
                    animate().scaleX(1.08f).setDuration(160).start();
                    return true;
                case MotionEvent.ACTION_MOVE: {
                    float l = downLevel + (downY - e.getY()) / getHeight();
                    if (l > 1 || l < 0) {
                        setPivotY(l > 1 ? getHeight() : 0);
                        setScaleY(1 + Math.min(0.08f, Math.abs(l > 1 ? l - 1 : l) * 0.25f));
                    } else setScaleY(1);
                    int idx = Math.round(min() + Math.max(0, Math.min(1, l)) * (max() - min()));
                    if (idx != am.getStreamVolume(stream)) {
                        set(idx);
                        performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK);
                    }
                    level = Math.max(0, Math.min(1, l));
                    drawn = level;
                    invalidate();
                    return true;
                }
                case MotionEvent.ACTION_UP: case MotionEvent.ACTION_CANCEL:
                    animate().scaleX(1f).scaleY(1f).setDuration(420).setInterpolator(new Island.Spring(0.45, 13)).start();
                    sync(true);
                    for (Bar b : bars) if (b != this) b.sync(true);   // toque e notificação podem andar juntos
                    if (mode != null) mode.invalidate();
                    later(expanded ? 4000 : 1800);
                    return true;
            }
            return true;
        }
    }

    /** Botões de cantos suaves: modo (tocar/vibrar/silencioso) e abrir as outras barras. */
    private final class Square extends View {
        static final int MODE = 0, MORE = 1;
        private final int kind;
        private final Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG), ic = new Paint(Paint.ANTI_ALIAS_FLAG),
                edge = new Paint(Paint.ANTI_ALIAS_FLAG);

        Square(Context c, int kind) {
            super(c);
            this.kind = kind;
            edge.setStyle(Paint.Style.STROKE);
            edge.setStrokeWidth(1.2f * dp);
            edge.setColor(0x66FFFFFF);
            setOnClickListener(v -> {
                performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK);
                animate().scaleX(.88f).scaleY(.88f).setDuration(90).withEndAction(() ->
                        animate().scaleX(1f).scaleY(1f).setDuration(380).setInterpolator(new Island.Spring(0.45, 14)).start()).start();
                if (kind == MORE) { expand(); return; }
                int m = am.getRingerMode();
                int next = m == AudioManager.RINGER_MODE_NORMAL ? AudioManager.RINGER_MODE_VIBRATE
                        : m == AudioManager.RINGER_MODE_VIBRATE ? AudioManager.RINGER_MODE_SILENT : AudioManager.RINGER_MODE_NORMAL;
                try { am.setRingerMode(next); } catch (SecurityException ignored) { }
                invalidate();
                for (Bar b : bars) b.sync(true);
                later(expanded ? 4000 : 2200);
            });
        }

        @Override protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight(), r = 14 * dp, cx = w / 2, cy = h / 2;
            boolean lit = kind == MODE ? am.getRingerMode() != AudioManager.RINGER_MODE_NORMAL : expanded;
            bg.setColor(lit ? 0xF2FFFFFF : 0x3DFFFFFF);
            c.drawRoundRect(0, 0, w, h, r, r, bg);
            float half = edge.getStrokeWidth() / 2;
            c.drawRoundRect(half, half, w - half, h - half, r, r, edge);
            ic.setColor(lit ? 0xFF2C2C2E : Color.WHITE);
            float s = Math.min(w, h) * 0.5f;
            if (kind == MORE) {                       // três pontinhos
                ic.setStyle(Paint.Style.FILL);
                for (int i = -1; i <= 1; i++) c.drawCircle(cx + i * s * .42f, cy, s * .1f, ic);
                return;
            }
            int m = am.getRingerMode();
            if (m == AudioManager.RINGER_MODE_VIBRATE) {
                Glyphs.stroke(ic, s);
                c.drawRoundRect(cx - s * .26f, cy - s * .42f, cx + s * .26f, cy + s * .42f, s * .1f, s * .1f, ic);
                c.drawLine(cx - s * .5f, cy - s * .18f, cx - s * .5f, cy + s * .18f, ic);
                c.drawLine(cx + s * .5f, cy - s * .18f, cx + s * .5f, cy + s * .18f, ic);
                return;
            }
            Glyphs.bell(c, ic, cx, cy, s, m == AudioManager.RINGER_MODE_SILENT);
        }
    }

    /** Ícones desenhados de cada fluxo de áudio. */
    static final class Glyphs {
        static void draw(Canvas c, Paint p, int stream, float cx, float cy, float s, boolean muted, boolean loud) {
            switch (stream) {
                case AudioManager.STREAM_RING: bell(c, p, cx, cy, s, muted); return;
                case AudioManager.STREAM_NOTIFICATION: bubble(c, p, cx, cy, s, muted); return;
                case AudioManager.STREAM_ALARM: alarm(c, p, cx, cy, s); return;
                case AudioManager.STREAM_VOICE_CALL: phone(c, p, cx, cy, s); return;
                default: speaker(c, p, cx, cy, s, muted, loud);
            }
        }

        static void stroke(Paint p, float s) {
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeWidth(s * .11f);
            p.setStrokeCap(Paint.Cap.ROUND);
            p.setStrokeJoin(Paint.Join.ROUND);
        }

        static void slash(Canvas c, Paint p, float cx, float cy, float s) {
            stroke(p, s);
            c.drawLine(cx - s * .46f, cy - s * .46f, cx + s * .46f, cy + s * .46f, p);
        }

        static void speaker(Canvas c, Paint p, float cx, float cy, float s, boolean muted, boolean loud) {
            p.setStyle(Paint.Style.FILL);
            Path b = new Path();
            b.moveTo(cx - s * .5f, cy - s * .18f); b.lineTo(cx - s * .22f, cy - s * .18f); b.lineTo(cx + s * .06f, cy - s * .42f);
            b.lineTo(cx + s * .06f, cy + s * .42f); b.lineTo(cx - s * .22f, cy + s * .18f); b.lineTo(cx - s * .5f, cy + s * .18f); b.close();
            c.drawPath(b, p);
            stroke(p, s);
            if (muted) {
                c.drawLine(cx + s * .2f, cy - s * .16f, cx + s * .5f, cy + s * .16f, p);
                c.drawLine(cx + s * .5f, cy - s * .16f, cx + s * .2f, cy + s * .16f, p);
                return;
            }
            c.drawArc(new RectF(cx - s * .02f, cy - s * .22f, cx + s * .34f, cy + s * .22f), -55, 110, false, p);
            if (loud) c.drawArc(new RectF(cx - s * .1f, cy - s * .42f, cx + s * .56f, cy + s * .42f), -55, 110, false, p);
        }

        static void bell(Canvas c, Paint p, float cx, float cy, float s, boolean muted) {
            p.setStyle(Paint.Style.FILL);
            Path b = new Path();
            b.moveTo(cx - s * .38f, cy + s * .22f);
            b.cubicTo(cx - s * .26f, cy + s * .02f, cx - s * .32f, cy - s * .4f, cx, cy - s * .4f);
            b.cubicTo(cx + s * .32f, cy - s * .4f, cx + s * .26f, cy + s * .02f, cx + s * .38f, cy + s * .22f);
            b.close();
            c.drawPath(b, p);
            c.drawCircle(cx, cy + s * .34f, s * .09f, p);
            if (muted) slash(c, p, cx, cy, s);
        }

        static void bubble(Canvas c, Paint p, float cx, float cy, float s, boolean muted) {
            stroke(p, s);
            c.drawRoundRect(cx - s * .42f, cy - s * .32f, cx + s * .42f, cy + s * .32f, s * .14f, s * .14f, p);
            p.setStyle(Paint.Style.FILL);
            c.drawCircle(cx + s * .4f, cy - s * .32f, s * .15f, p);
            if (muted) slash(c, p, cx, cy, s);
        }

        static void alarm(Canvas c, Paint p, float cx, float cy, float s) {
            stroke(p, s);
            c.drawCircle(cx, cy + s * .04f, s * .38f, p);
            c.drawLine(cx, cy + s * .04f, cx, cy - s * .18f, p);
            c.drawLine(cx, cy + s * .04f, cx + s * .16f, cy + s * .14f, p);
            c.drawLine(cx - s * .46f, cy - s * .28f, cx - s * .28f, cy - s * .46f, p);
            c.drawLine(cx + s * .46f, cy - s * .28f, cx + s * .28f, cy - s * .46f, p);
        }

        static void phone(Canvas c, Paint p, float cx, float cy, float s) {
            // fone de telefone: arco grosso com as duas pontas
            stroke(p, s);
            p.setStrokeWidth(s * .2f);
            c.drawArc(new RectF(cx - s * .4f, cy - s * .4f, cx + s * .4f, cy + s * .4f), 120, 120, false, p);
            p.setStyle(Paint.Style.FILL);
            c.save();
            c.rotate(-30, cx, cy);
            c.drawRoundRect(cx - s * .5f, cy + s * .06f, cx - s * .22f, cy + s * .3f, s * .07f, s * .07f, p);
            c.drawRoundRect(cx - s * .5f, cy - s * .3f, cx - s * .22f, cy - s * .06f, s * .07f, s * .07f, p);
            c.restore();
        }
    }
}

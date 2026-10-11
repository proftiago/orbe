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
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;

/**
 * Painel de volume do Orbe no estilo ColorOS: cápsula vertical de vidro na
 * lateral direita, preenchimento branco com mola, ícone do alto-falante que
 * muda com o nível e um botão de modo (tocar / vibrar / silencioso). Arrastar
 * ajusta; no máximo ou no mínimo a cápsula estica de leve ("líquido").
 * Os botões de volume chegam pelo serviço de acessibilidade (IslandService).
 */
final class VolumePanel {
    private final Context ctx;
    private final WindowManager wm;
    private final AudioManager am;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final float dp;

    private FrameLayout root;
    private Capsule cap;
    private ModeButton mode;
    private WindowManager.LayoutParams lp;
    private Object blur;
    private boolean shown;
    private final Runnable hide = this::hide;

    VolumePanel(Context ctx) {
        this.ctx = ctx;
        this.wm = ctx.getSystemService(WindowManager.class);
        this.am = ctx.getSystemService(AudioManager.class);
        this.dp = ctx.getResources().getDisplayMetrics().density;
    }

    int stream() {
        int m = am.getMode();
        return (m == AudioManager.MODE_IN_CALL || m == AudioManager.MODE_IN_COMMUNICATION)
                ? AudioManager.STREAM_VOICE_CALL : AudioManager.STREAM_MUSIC;
    }

    /** Botão de volume: +1 ou -1 degrau, e mostra o painel. */
    void step(int dir) {
        int s = stream();
        int max = am.getStreamMaxVolume(s), min = am.getStreamMinVolume(s);
        int cur = am.getStreamVolume(s);
        int next = Math.max(min, Math.min(max, cur + dir));
        if (next != cur) am.setStreamVolume(s, next, 0);
        show();
        if (cap != null) {
            cap.setLevel((float) (next - min) / Math.max(1, max - min), true);
            if (next == cur) cap.stretch(dir);           // já no limite: estica
        }
    }

    private void build() {
        root = new FrameLayout(ctx);
        int w = Math.round(58 * dp), h = Math.round(232 * dp);
        // botão de modo (tocar/vibrar/silencioso), em cima
        mode = new ModeButton(ctx);
        FrameLayout.LayoutParams ml = new FrameLayout.LayoutParams(w, w, Gravity.TOP | Gravity.CENTER_HORIZONTAL);
        root.addView(mode, ml);
        // cápsula
        cap = new Capsule(ctx);
        FrameLayout.LayoutParams cl = new FrameLayout.LayoutParams(w, h, Gravity.TOP | Gravity.CENTER_HORIZONTAL);
        cl.topMargin = w + Math.round(10 * dp);
        root.addView(cap, cl);

        lp = new WindowManager.LayoutParams(w + Math.round(24 * dp), h + w + Math.round(34 * dp),
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                        | WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
                PixelFormat.TRANSLUCENT);
        lp.gravity = Gravity.END | Gravity.CENTER_VERTICAL;
        lp.x = Math.round(10 * dp);
        lp.y = -Math.round(40 * dp);
        lp.setTitle("OrbeVolume");
        root.setPadding(Math.round(12 * dp), Math.round(10 * dp), Math.round(12 * dp), Math.round(10 * dp));
        root.setOnTouchListener((v, e) -> {
            if (e.getActionMasked() == MotionEvent.ACTION_OUTSIDE) { hide(); return true; }
            return false;
        });
    }

    void show() {
        if (root == null) build();
        ui.removeCallbacks(hide);
        ui.postDelayed(hide, 2200);
        int s = stream();
        int max = am.getStreamMaxVolume(s), min = am.getStreamMinVolume(s);
        if (!shown) {
            wm.addView(root, lp);
            shown = true;
            root.post(this::makeBlur);
            cap.setLevel((float) (am.getStreamVolume(s) - min) / Math.max(1, max - min), false);
            mode.refresh();
            // entra deslizando da borda, com mola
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
            blur = null;
        }).start();
    }

    /** Desfoque de fundo do sistema nas duas peças (cápsula e botão). */
    private void makeBlur() {
        try {
            org.lsposed.hiddenapibypass.HiddenApiBypass.addHiddenApiExemptions("");
            Object vri = View.class.getMethod("getViewRootImpl").invoke(root);
            for (View v : new View[]{mode, cap}) {
                Object d = vri.getClass().getMethod("createBackgroundBlurDrawable").invoke(vri);
                d.getClass().getMethod("setBlurRadius", int.class).invoke(d, Math.round(30 * dp));
                d.getClass().getMethod("setCornerRadius", float.class).invoke(d, v.getWidth() / 2f);
                d.getClass().getMethod("setColor", int.class).invoke(d, 0x00000000);
                v.setBackground((Drawable) d);
                if (v == cap) blur = d;
            }
        } catch (Throwable ignored) { }
    }

    // ===================================================================
    /** A cápsula: vidro, preenchimento branco com mola e ícone embaixo. */
    private final class Capsule extends View {
        private final Paint glass = new Paint(Paint.ANTI_ALIAS_FLAG), fill = new Paint(Paint.ANTI_ALIAS_FLAG),
                edge = new Paint(Paint.ANTI_ALIAS_FLAG), icon = new Paint(Paint.ANTI_ALIAS_FLAG);
        private float level, shown;
        private ValueAnimator anim;
        private float downY, downLevel;

        Capsule(Context c) {
            super(c);
            glass.setColor(0x3DFFFFFF);
            fill.setColor(0xF2FFFFFF);
            edge.setStyle(Paint.Style.STROKE);
            edge.setStrokeWidth(1.2f * dp);
            edge.setColor(0x66FFFFFF);
        }

        void setLevel(float l, boolean animate) {
            level = Math.max(0, Math.min(1, l));
            if (anim != null) anim.cancel();
            if (!animate) { shown = level; invalidate(); return; }
            anim = ValueAnimator.ofFloat(shown, level);
            anim.setDuration(380);
            anim.setInterpolator(new Island.Spring(0.7, 14));
            anim.addUpdateListener(a -> { shown = (float) a.getAnimatedValue(); invalidate(); });
            anim.start();
        }

        /** Estica um pouco no limite e volta com mola. */
        void stretch(int dir) {
            setPivotY(dir > 0 ? getHeight() : 0);
            animate().scaleY(1.05f).scaleX(0.96f).setDuration(110).withEndAction(() ->
                    animate().scaleY(1f).scaleX(1f).setDuration(420).setInterpolator(new Island.Spring(0.4, 14)).start()).start();
            performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK);
        }

        @Override protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight(), r = w / 2;
            c.drawRoundRect(0, 0, w, h, r, r, glass);
            // preenchimento, recortado na forma da cápsula
            Path clip = new Path();
            clip.addRoundRect(new RectF(0, 0, w, h), r, r, Path.Direction.CW);
            c.save();
            c.clipPath(clip);
            float top = h * (1 - Math.max(0, Math.min(1, shown)));
            c.drawRect(0, top, w, h, fill);
            c.restore();
            float half = edge.getStrokeWidth() / 2;
            c.drawRoundRect(half, half, w - half, h - half, r, r, edge);
            drawSpeaker(c, w / 2, h - w * 0.62f, w * 0.42f);
        }

        /** Alto-falante: escuro sobre o branco, claro sobre o vidro; ondas pelo nível. */
        private void drawSpeaker(Canvas c, float cx, float cy, float s) {
            boolean onFill = shown > 0.12f;
            icon.setColor(onFill ? 0xFF2C2C2E : Color.WHITE);
            icon.setStyle(Paint.Style.FILL);
            Path p = new Path();
            p.moveTo(cx - s * .5f, cy - s * .18f); p.lineTo(cx - s * .22f, cy - s * .18f); p.lineTo(cx + s * .06f, cy - s * .42f);
            p.lineTo(cx + s * .06f, cy + s * .42f); p.lineTo(cx - s * .22f, cy + s * .18f); p.lineTo(cx - s * .5f, cy + s * .18f); p.close();
            c.drawPath(p, icon);
            icon.setStyle(Paint.Style.STROKE);
            icon.setStrokeWidth(s * .1f);
            icon.setStrokeCap(Paint.Cap.ROUND);
            if (shown <= 0.001f) {                        // mudo: um X
                c.drawLine(cx + s * .2f, cy - s * .16f, cx + s * .5f, cy + s * .16f, icon);
                c.drawLine(cx + s * .5f, cy - s * .16f, cx + s * .2f, cy + s * .16f, icon);
                return;
            }
            c.drawArc(new RectF(cx - s * .02f, cy - s * .22f, cx + s * .34f, cy + s * .22f), -55, 110, false, icon);
            if (shown > 0.5f) c.drawArc(new RectF(cx - s * .1f, cy - s * .42f, cx + s * .56f, cy + s * .42f), -55, 110, false, icon);
        }

        // arrastar para ajustar
        @Override public boolean onTouchEvent(MotionEvent e) {
            int s = stream();
            int max = am.getStreamMaxVolume(s), min = am.getStreamMinVolume(s);
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    downY = e.getY();
                    downLevel = level;
                    ui.removeCallbacks(hide);
                    animate().scaleX(1.06f).setDuration(160).start();
                    return true;
                case MotionEvent.ACTION_MOVE: {
                    float l = downLevel + (downY - e.getY()) / getHeight();
                    if (l > 1 || l < 0) {                      // passou do limite: estica
                        float over = Math.min(0.08f, Math.abs(l > 1 ? l - 1 : l) * 0.25f);
                        setPivotY(l > 1 ? getHeight() : 0);
                        setScaleY(1 + over);
                    } else setScaleY(1);
                    int idx = Math.round(min + Math.max(0, Math.min(1, l)) * (max - min));
                    if (idx != am.getStreamVolume(s)) {
                        am.setStreamVolume(s, idx, 0);
                        performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK);
                    }
                    level = Math.max(0, Math.min(1, l));
                    shown = level;
                    invalidate();
                    return true;
                }
                case MotionEvent.ACTION_UP: case MotionEvent.ACTION_CANCEL:
                    animate().scaleX(1f).scaleY(1f).setDuration(420).setInterpolator(new Island.Spring(0.45, 13)).start();
                    ui.postDelayed(hide, 1800);
                    return true;
            }
            return true;
        }
    }

    /** Botão de modo: tocar → vibrar → silencioso. */
    private final class ModeButton extends View {
        private final Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG), ic = new Paint(Paint.ANTI_ALIAS_FLAG),
                edge = new Paint(Paint.ANTI_ALIAS_FLAG);
        ModeButton(Context c) {
            super(c);
            edge.setStyle(Paint.Style.STROKE);
            edge.setStrokeWidth(1.2f * dp);
            edge.setColor(0x66FFFFFF);
            setOnClickListener(v -> {
                int m = am.getRingerMode();
                int next = m == AudioManager.RINGER_MODE_NORMAL ? AudioManager.RINGER_MODE_VIBRATE
                        : m == AudioManager.RINGER_MODE_VIBRATE ? AudioManager.RINGER_MODE_SILENT : AudioManager.RINGER_MODE_NORMAL;
                try { am.setRingerMode(next); } catch (SecurityException ignored) { }   // silencioso pede permissão de Não Perturbe
                refresh();
                performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK);
                animate().scaleX(.86f).scaleY(.86f).setDuration(90).withEndAction(() ->
                        animate().scaleX(1f).scaleY(1f).setDuration(380).setInterpolator(new Island.Spring(0.45, 14)).start()).start();
                ui.removeCallbacks(hide);
                ui.postDelayed(hide, 2200);
            });
        }
        void refresh() { invalidate(); }
        @Override protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight(), r = Math.min(w, h) / 2, cx = w / 2, cy = h / 2;
            int m = am.getRingerMode();
            boolean normal = m == AudioManager.RINGER_MODE_NORMAL;
            bg.setColor(normal ? 0x3DFFFFFF : 0xF2FFFFFF);
            c.drawCircle(cx, cy, r, bg);
            c.drawCircle(cx, cy, r - edge.getStrokeWidth() / 2, edge);
            ic.setColor(normal ? Color.WHITE : 0xFF2C2C2E);
            float s = r * 0.9f;
            if (m == AudioManager.RINGER_MODE_VIBRATE) {
                ic.setStyle(Paint.Style.STROKE);
                ic.setStrokeWidth(s * .1f);
                c.drawRoundRect(cx - s * .22f, cy - s * .36f, cx + s * .22f, cy + s * .36f, s * .08f, s * .08f, ic);
                c.drawLine(cx - s * .42f, cy - s * .16f, cx - s * .42f, cy + s * .16f, ic);
                c.drawLine(cx + s * .42f, cy - s * .16f, cx + s * .42f, cy + s * .16f, ic);
                return;
            }
            // sino
            ic.setStyle(Paint.Style.FILL);
            Path p = new Path();
            p.moveTo(cx - s * .34f, cy + s * .2f);
            p.cubicTo(cx - s * .24f, cy + s * .02f, cx - s * .3f, cy - s * .36f, cx, cy - s * .36f);
            p.cubicTo(cx + s * .3f, cy - s * .36f, cx + s * .24f, cy + s * .02f, cx + s * .34f, cy + s * .2f);
            p.close();
            c.drawPath(p, ic);
            c.drawCircle(cx, cy + s * .3f, s * .08f, ic);
            if (m == AudioManager.RINGER_MODE_SILENT) {           // silencioso: risco
                ic.setStyle(Paint.Style.STROKE);
                ic.setStrokeWidth(s * .1f);
                ic.setStrokeCap(Paint.Cap.ROUND);
                c.drawLine(cx - s * .42f, cy - s * .42f, cx + s * .42f, cy + s * .42f, ic);
            }
        }
    }
}

package dev.orbe.pastas;

import android.animation.ValueAnimator;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.os.Bundle;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.view.animation.PathInterpolator;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * Menu de desligar estilo iPhone (desenho do PenguinOS, Apache 2.0): sobre a tela
 * desfocada, três controles de deslizar — desligar, reiniciar e emergência — e um
 * botão de fechar embaixo. Aberto pelo PowerMenu (gancho na interface do sistema).
 */
public class PowerActivity extends Activity {
    private float dp;
    private FrameLayout root;
    private LinearLayout col;
    private boolean leaving;

    private int px(float v) { return Math.round(v * dp); }

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        dp = getResources().getDisplayMetrics().density;
        setShowWhenLocked(true);
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarColor(Color.TRANSPARENT);
        getWindow().setDecorFitsSystemWindows(false);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_BLUR_BEHIND | WindowManager.LayoutParams.FLAG_DIM_BEHIND
                | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS);
        WindowManager.LayoutParams wl = getWindow().getAttributes();
        wl.setBlurBehindRadius(px(40));
        wl.dimAmount = 0.4f;
        wl.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS;
        getWindow().setAttributes(wl);

        root = new FrameLayout(this);

        col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.CENTER_HORIZONTAL);
        col.setPadding(px(33), 0, px(33), 0);
        FrameLayout.LayoutParams cl = new FrameLayout.LayoutParams(-1, -2, Gravity.TOP);
        cl.topMargin = Math.round(getResources().getDisplayMetrics().heightPixels * 0.12f);
        root.addView(col, cl);

        col.addView(new Slider(this, Slider.OFF, "deslize para desligar", () -> power("desligar")), new LinearLayout.LayoutParams(-1, px(86)));
        col.addView(new View(this), new LinearLayout.LayoutParams(1, px(52)));
        col.addView(new Slider(this, Slider.RESTART, "deslize para reiniciar", () -> power("reiniciar")), new LinearLayout.LayoutParams(-1, px(86)));
        col.addView(new View(this), new LinearLayout.LayoutParams(1, px(22)));
        col.addView(new Slider(this, Slider.SOS, "emergência", this::emergency), new LinearLayout.LayoutParams(-1, px(86)));
        TextView hint = new TextView(this);
        hint.setText("Deslize para abrir a ligação de emergência");
        hint.setTextColor(0x99FFFFFF);
        hint.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14);
        hint.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams hl = new LinearLayout.LayoutParams(-2, -2);
        hl.topMargin = px(14);
        col.addView(hint, hl);

        // fechar (X)
        View close = new View(this) {
            final Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG), x = new Paint(Paint.ANTI_ALIAS_FLAG);
            { bg.setColor(0x40FFFFFF); x.setColor(Color.WHITE); x.setStrokeWidth(2.6f * dp); x.setStrokeCap(Paint.Cap.ROUND); }
            @Override protected void onDraw(Canvas c) {
                float r = getWidth() / 2f;
                c.drawCircle(r, r, r, bg);
                float s = r * 0.32f;
                c.drawLine(r - s, r - s, r + s, r + s, x);
                c.drawLine(r + s, r - s, r - s, r + s, x);
            }
        };
        close.setContentDescription("Fechar");
        close.setOnClickListener(v -> leave());
        FrameLayout.LayoutParams xl = new FrameLayout.LayoutParams(px(72), px(72), Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
        xl.bottomMargin = px(64);
        root.addView(close, xl);
        setContentView(root);

        // entrada: cada controle desce com mola, um depois do outro
        for (int i = 0; i < col.getChildCount(); i++) {
            View v = col.getChildAt(i);
            v.setAlpha(0f);
            v.setTranslationY(-px(30));
            v.animate().alpha(1f).translationY(0).setStartDelay(40L * i).setDuration(520)
                    .setInterpolator(new PathInterpolator(0.2f, 1.2f, 0.3f, 1f)).start();
        }
        close.setAlpha(0f);
        close.setScaleX(0.6f);
        close.setScaleY(0.6f);
        close.animate().alpha(1f).scaleX(1f).scaleY(1f).setStartDelay(120).setDuration(420)
                .setInterpolator(new PathInterpolator(0.2f, 1.3f, 0.3f, 1f)).start();
    }

    @Override public void onBackPressed() { leave(); }

    // Fecha quando a tela apaga ou ao ir para a tela inicial. (Não dá para fechar no
    // onPause: na tela de bloqueio o Android pausa a tela por um instante logo ao abrir.)
    private final android.content.BroadcastReceiver screenOff = new android.content.BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) { finish(); }
    };

    @Override protected void onStart() {
        super.onStart();
        registerReceiver(screenOff, new android.content.IntentFilter(Intent.ACTION_SCREEN_OFF), Context.RECEIVER_EXPORTED);
    }

    @Override protected void onStop() {
        super.onStop();
        try { unregisterReceiver(screenOff); } catch (Exception ignored) { }
    }

    @Override protected void onUserLeaveHint() { finish(); }


    private void leave() {
        if (leaving) return;
        leaving = true;
        root.animate().alpha(0f).setDuration(180).withEndAction(() -> {
            finish();
            overridePendingTransition(0, 0);
        }).start();
    }

    private void power(String acao) {
        leaving = true;
        sendBroadcast(new Intent(PowerMenu.ACTION).setPackage("com.android.systemui").putExtra("acao", acao),
                PowerMenu.PERMISSION);
        // a interface do sistema mostra a animação de desligar/reiniciar
        root.animate().alpha(0f).setStartDelay(400).setDuration(300).withEndAction(this::finish).start();
    }

    private void emergency() {
        leaving = true;
        try {
            startActivity(new Intent("com.android.phone.EmergencyDialer.DIAL").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        } catch (Exception e) {
            startActivity(new Intent(Intent.ACTION_DIAL).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        }
        finish();
    }

    // ===================================================================
    /** Controle de deslizar (bolinha branca que corre num trilho de vidro). */
    final class Slider extends View {
        static final int OFF = 0, RESTART = 1, SOS = 2;
        private final int kind;
        private final String label;
        private final Runnable action;
        private final Paint track = new Paint(Paint.ANTI_ALIAS_FLAG), thumb = new Paint(Paint.ANTI_ALIAS_FLAG),
                icon = new Paint(Paint.ANTI_ALIAS_FLAG), text = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Matrix shimmer = new Matrix();
        private float pos;              // 0..1
        private float downX, downPos;
        private boolean dragging, done;
        private final long t0 = System.currentTimeMillis();

        Slider(Context c, int kind, String label, Runnable action) {
            super(c);
            this.kind = kind;
            this.label = label;
            this.action = action;
            track.setColor(0x33FFFFFF);
            thumb.setColor(kind == SOS ? 0xFFFF3B30 : Color.WHITE);
            text.setTextSize(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 19, c.getResources().getDisplayMetrics()));
            text.setTypeface(Typeface.create(Typeface.DEFAULT, 400, false));
            setContentDescription(label);
        }

        private float pad() { return 3 * dp; }
        private float thumbR() { return (getHeight() - 2 * pad()) / 2f; }
        private float travel() { return getWidth() - 2 * pad() - 2 * thumbR(); }

        @Override protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight(), r = h / 2f;
            c.drawRoundRect(0, 0, w, h, r, r, track);

            // texto com brilho correndo (some conforme a bolinha avança)
            float tr = thumbR(), cx0 = pad() + tr;
            float textLeft = cx0 + tr;
            float tw = text.measureText(label);
            float tx = textLeft + (w - textLeft - tw) / 2f, ty = h / 2f - (text.descent() + text.ascent()) / 2f;
            float t = ((System.currentTimeMillis() - t0) % 2200) / 2200f;
            float sx = tx - tw + t * tw * 3f;
            LinearGradient g = new LinearGradient(0, 0, tw, 0, new int[]{0x80FFFFFF, 0xFFFFFFFF, 0x80FFFFFF},
                    new float[]{0f, 0.5f, 1f}, Shader.TileMode.CLAMP);
            shimmer.setTranslate(sx, 0);
            g.setLocalMatrix(shimmer);
            text.setShader(g);
            text.setAlpha(Math.round(255 * Math.max(0f, 1f - pos * 2.2f)));
            c.drawText(label, tx, ty, text);

            // bolinha
            float cx = cx0 + travel() * pos, cy = h / 2f;
            c.drawCircle(cx, cy, tr, thumb);
            drawIcon(c, cx, cy, tr * 0.5f);
            if (!done && isAttachedToWindow()) postInvalidateOnAnimation();
        }

        private void drawIcon(Canvas c, float cx, float cy, float s) {
            icon.setStyle(Paint.Style.STROKE);
            icon.setStrokeCap(Paint.Cap.ROUND);
            icon.setStrokeWidth(s * 0.17f);
            switch (kind) {
                case OFF:
                    icon.setColor(0xFFFF3B30);
                    c.drawArc(new RectF(cx - s * .62f, cy - s * .56f, cx + s * .62f, cy + s * .68f), -60, 300, false, icon);
                    c.drawLine(cx, cy - s * .78f, cx, cy - s * .02f, icon);
                    break;
                case RESTART: {
                    // seta circular: arco de 300° e a ponta (triângulo) no fim, apontando no sentido do giro
                    icon.setColor(0xFF1C1C1E);
                    float r = s * .6f;
                    RectF o = new RectF(cx - r, cy - r, cx + r, cy + r);
                    c.drawArc(o, -60, 290, false, icon);
                    double a = Math.toRadians(-60 + 290);                     // fim do arco
                    float ex = cx + (float) (Math.cos(a) * r), ey = cy + (float) (Math.sin(a) * r);
                    double d = a + Math.PI / 2;                               // tangente (sentido horário)
                    float hx = (float) Math.cos(d), hy = (float) Math.sin(d);
                    float nx = (float) Math.cos(a), ny = (float) Math.sin(a);
                    float L = s * .42f, W = s * .3f;
                    Path p = new Path();
                    p.moveTo(ex + hx * L * .6f, ey + hy * L * .6f);
                    p.lineTo(ex - hx * L * .4f + nx * W, ey - hy * L * .4f + ny * W);
                    p.lineTo(ex - hx * L * .4f - nx * W, ey - hy * L * .4f - ny * W);
                    p.close();
                    icon.setStyle(Paint.Style.FILL);
                    c.drawPath(p, icon);
                    break;
                }
                case SOS: {
                    Paint t = new Paint(Paint.ANTI_ALIAS_FLAG);
                    t.setColor(Color.WHITE);
                    t.setTextSize(s * 1.0f);
                    t.setTypeface(Typeface.create(Typeface.DEFAULT, 700, false));
                    t.setTextAlign(Paint.Align.CENTER);
                    c.drawText("SOS", cx, cy - (t.descent() + t.ascent()) / 2f, t);
                    break;
                }
            }
        }

        @Override public boolean onTouchEvent(MotionEvent e) {
            if (done) return true;
            float tr = thumbR(), cx = pad() + tr + travel() * pos;
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    if (Math.abs(e.getX() - cx) > tr * 1.3f) return false;        // só pela bolinha
                    dragging = true;
                    downX = e.getX();
                    downPos = pos;
                    getParent().requestDisallowInterceptTouchEvent(true);
                    animate().scaleX(1.02f).scaleY(1.02f).setDuration(120).start();
                    return true;
                case MotionEvent.ACTION_MOVE:
                    if (!dragging) return false;
                    pos = Math.max(0f, Math.min(1f, downPos + (e.getX() - downX) / Math.max(1f, travel())));
                    invalidate();
                    return true;
                case MotionEvent.ACTION_UP: case MotionEvent.ACTION_CANCEL:
                    if (!dragging) return false;
                    dragging = false;
                    animate().scaleX(1f).scaleY(1f).setDuration(200).start();
                    if (pos > 0.85f && e.getActionMasked() == MotionEvent.ACTION_UP) {
                        done = true;
                        settle(1f, () -> {
                            performHapticFeedback(HapticFeedbackConstants.CONFIRM);
                            action.run();
                        });
                    } else settle(0f, null);
                    return true;
            }
            return false;
        }

        private void settle(float target, Runnable end) {
            ValueAnimator a = ValueAnimator.ofFloat(pos, target);
            a.setDuration(target > 0 ? 160 : 420);
            a.setInterpolator(new PathInterpolator(0.2f, target > 0 ? 1f : 1.25f, 0.3f, 1f));
            a.addUpdateListener(v -> { pos = (float) v.getAnimatedValue(); invalidate(); });
            if (end != null) a.addListener(new android.animation.AnimatorListenerAdapter() {
                @Override public void onAnimationEnd(android.animation.Animator x) { end.run(); }
            });
            a.start();
        }
    }
}

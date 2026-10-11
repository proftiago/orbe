package dev.orbe.pastas;

import android.app.AlarmManager;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.drawable.GradientDrawable;
import android.os.BatteryManager;
import android.os.Handler;
import android.os.Looper;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.text.DateFormat;
import java.util.Date;

import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;

/**
 * Widgets da tela de bloqueio (ideia do PenguinOS): uma fileira de pílulas de vidro
 * acima do relógio com clima, bateria e próximo alarme. Fica DENTRO da tela de
 * bloqueio do sistema (keyguard_root_view): some junto ao desbloquear, ao puxar a
 * Central e com a tela apagada. O clima vem do app (Weather, nos ajustes do Orbe).
 */
final class LockWidgets {
    static void install(ClassLoader cl) {
        Class<?> root = XposedHelpers.findClass("com.android.systemui.keyguard.ui.view.KeyguardRootView", cl);
        XposedBridge.hookAllConstructors(root, new XC_MethodHook() {
            @Override protected void afterHookedMethod(MethodHookParam p) {
                try { attach((ViewGroup) p.thisObject); }
                catch (Throwable t) { XposedBridge.log("OrbePastas: widgets do bloqueio: " + t); }
            }
        });
        XposedBridge.log("OrbePastas: widgets do bloqueio prontos");
    }

    /**
     * A fileira fica na camada ACIMA da tela de bloqueio (um FrameLayout comum): dentro da
     * keyguard_root_view (ConstraintLayout montado por "blueprints") ela ficava com largura
     * zero. Para sumir junto, copia a cada quadro a transparência, o deslocamento e a
     * visibilidade da tela de bloqueio.
     */
    private static void attach(ViewGroup keyguard) {
        Context c = keyguard.getContext();
        Row row = new Row(c);
        keyguard.addOnAttachStateChangeListener(new View.OnAttachStateChangeListener() {
            @Override public void onViewAttachedToWindow(View v) {
                if (!(keyguard.getParent() instanceof ViewGroup)) return;
                ViewGroup host = (ViewGroup) keyguard.getParent();
                if (row.getParent() != host) {
                    if (row.getParent() instanceof ViewGroup) ((ViewGroup) row.getParent()).removeView(row);
                    host.addView(row, host.indexOfChild(keyguard) + 1,
                            new android.widget.FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
                }
                host.getViewTreeObserver().addOnPreDrawListener(() -> {
                    boolean show = keyguard.getVisibility() == View.VISIBLE && keyguard.getAlpha() > 0.01f && row.wanted;
                    int vis = show ? View.VISIBLE : View.INVISIBLE;
                    if (row.getVisibility() != vis) row.setVisibility(vis);
                    if (row.getAlpha() != keyguard.getAlpha()) row.setAlpha(keyguard.getAlpha());
                    float ty = keyguard.getTranslationY() + row.baseY;
                    if (row.getTranslationY() != ty) row.setTranslationY(ty);
                    return true;
                });
            }
            @Override public void onViewDetachedFromWindow(View v) { }
        });
    }

    /** A fileira: posiciona-se abaixo da barra de status e se atualiza sozinha. */
    static final class Row extends LinearLayout {
        private final float dp;
        private final Handler ui = new Handler(Looper.getMainLooper());
        private final Chip weather, battery, alarm;
        private boolean screenOn = true;
        boolean wanted = true;
        float baseY;
        private final Runnable tick = new Runnable() {
            @Override public void run() { update(); ui.postDelayed(this, 60000); }
        };
        private final BroadcastReceiver rx = new BroadcastReceiver() {
            @Override public void onReceive(Context c, Intent i) {
                String a = i.getAction();
                if (Intent.ACTION_SCREEN_OFF.equals(a)) screenOn = false;
                else if (Intent.ACTION_SCREEN_ON.equals(a)) screenOn = true;
                update();
            }
        };

        Row(Context c) {
            super(c);
            dp = c.getResources().getDisplayMetrics().density;
            setOrientation(HORIZONTAL);
            setGravity(Gravity.CENTER);
            setClipChildren(false);
            weather = new Chip(c, dp);
            battery = new Chip(c, dp);
            alarm = new Chip(c, dp);
            for (Chip ch : new Chip[]{weather, battery, alarm}) {
                LayoutParams lp = new LayoutParams(-2, Math.round(40 * dp));
                lp.leftMargin = lp.rightMargin = Math.round(5 * dp);
                addView(ch, lp);
            }
        }

        @Override protected void onAttachedToWindow() {
            super.onAttachedToWindow();
            IntentFilter f = new IntentFilter();
            f.addAction(Intent.ACTION_BATTERY_CHANGED);
            f.addAction(Intent.ACTION_SCREEN_ON);
            f.addAction(Intent.ACTION_SCREEN_OFF);
            f.addAction(AlarmManager.ACTION_NEXT_ALARM_CLOCK_CHANGED);
            getContext().registerReceiver(rx, f, Context.RECEIVER_EXPORTED);
            ui.post(tick);
        }

        @Override protected void onDetachedFromWindow() {
            ui.removeCallbacks(tick);
            try { getContext().unregisterReceiver(rx); } catch (Exception ignored) { }
            super.onDetachedFromWindow();
        }

        // a barra de status tem ~170 px; a fileira fica logo abaixo (ajuste fino nos ajustes)
        @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
            super.onLayout(changed, l, t, r, b);
            int top = 0;
            android.view.WindowInsets wi = getRootWindowInsets();
            if (wi != null) top = wi.getInsets(android.view.WindowInsets.Type.statusBars()).top;
            if (top == 0) top = Math.round(48 * dp);
            baseY = top + Prefs.lockWidgetsY() * dp + 10 * dp;
        }

        void update() {
            Prefs.refresh();
            boolean on = Prefs.lockWidgets() && screenOn;
            wanted = on;
            invalidate();
            if (!on) return;
            Context c = getContext();

            // clima (só se a informação for recente: até 3 h)
            long wt = Prefs.wxTime();
            if (wt > 0 && System.currentTimeMillis() - wt < 3 * 3600_000L) {
                weather.set(Glyph.weather(Prefs.wxCode(), Prefs.wxDay()), Prefs.wxTemp() + "°");
                weather.setVisibility(VISIBLE);
            } else weather.setVisibility(GONE);

            // bateria
            Intent b = c.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
            if (b != null) {
                int lvl = Math.round(100f * b.getIntExtra(BatteryManager.EXTRA_LEVEL, 0) / Math.max(1, b.getIntExtra(BatteryManager.EXTRA_SCALE, 100)));
                boolean charging = b.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0;
                battery.set(charging ? Glyph.BOLT : Glyph.BATTERY, lvl + "%");
                battery.glyph.level = lvl / 100f;
                battery.glyph.color = charging ? 0xFF30D158 : lvl <= 20 ? 0xFFFF453A : Color.WHITE;
                battery.glyph.invalidate();
            }

            // próximo alarme (só se houver um nas próximas 24 h)
            AlarmManager am = c.getSystemService(AlarmManager.class);
            AlarmManager.AlarmClockInfo next = am == null ? null : am.getNextAlarmClock();
            if (next != null && next.getTriggerTime() - System.currentTimeMillis() < 24 * 3600_000L) {
                alarm.set(Glyph.ALARM, DateFormat.getTimeInstance(DateFormat.SHORT).format(new Date(next.getTriggerTime())));
                alarm.setVisibility(VISIBLE);
            } else alarm.setVisibility(GONE);
            requestLayout();
        }
    }

    /** Pílula de vidro: ícone + texto. */
    static final class Chip extends LinearLayout {
        final Glyph glyph;
        final TextView text;

        Chip(Context c, float dp) {
            super(c);
            setGravity(Gravity.CENTER_VERTICAL);
            setPadding(Math.round(12 * dp), 0, Math.round(14 * dp), 0);
            GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(20 * dp);
            bg.setColor(0x2EFFFFFF);
            bg.setStroke(Math.max(1, Math.round(1.2f * dp)), 0x47FFFFFF);
            setBackground(bg);
            glyph = new Glyph(c);
            addView(glyph, new LayoutParams(Math.round(20 * dp), Math.round(20 * dp)));
            text = new TextView(c);
            text.setTextColor(Color.WHITE);
            text.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15);
            text.setTypeface(android.graphics.Typeface.create(android.graphics.Typeface.DEFAULT, 600, false));
            LayoutParams tl = new LayoutParams(-2, -2);
            tl.leftMargin = Math.round(7 * dp);
            addView(text, tl);
        }

        void set(int kind, String value) {
            glyph.kind = kind;
            glyph.invalidate();
            text.setText(value);
        }
    }

    /** Ícones desenhados (clima, bateria, alarme). */
    static final class Glyph extends View {
        static final int SUN = 0, MOON = 1, PARTLY = 2, CLOUD = 3, RAIN = 4, STORM = 5, SNOW = 6, FOG = 7, PARTLY_NIGHT = 8,
                BATTERY = 10, BOLT = 11, ALARM = 12;
        int kind;
        float level = 1f;
        int color = Color.WHITE;
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

        Glyph(Context c) { super(c); }

        /** Código WMO do Open-Meteo -> ícone. */
        static int weather(int code, boolean day) {
            if (code == 0) return day ? SUN : MOON;
            if (code <= 2) return day ? PARTLY : PARTLY_NIGHT;
            if (code == 3) return CLOUD;
            if (code == 45 || code == 48) return FOG;
            if (code >= 71 && code <= 77 || code == 85 || code == 86) return SNOW;
            if (code >= 95) return STORM;
            return RAIN;
        }

        @Override protected void onDraw(Canvas c) {
            float s = Math.min(getWidth(), getHeight()), cx = getWidth() / 2f, cy = getHeight() / 2f;
            p.setColor(color);
            p.setStyle(Paint.Style.FILL);
            p.setStrokeCap(Paint.Cap.ROUND);
            switch (kind) {
                case SUN: {
                    p.setColor(0xFFFFD60A);
                    c.drawCircle(cx, cy, s * .2f, p);
                    p.setStyle(Paint.Style.STROKE);
                    p.setStrokeWidth(s * .09f);
                    for (int i = 0; i < 8; i++) {
                        double a = Math.PI / 4 * i;
                        c.drawLine(cx + (float) Math.cos(a) * s * .32f, cy + (float) Math.sin(a) * s * .32f,
                                cx + (float) Math.cos(a) * s * .44f, cy + (float) Math.sin(a) * s * .44f, p);
                    }
                    break;
                }
                case MOON: {
                    Path m = new Path();
                    m.addCircle(cx, cy, s * .34f, Path.Direction.CW);
                    Path cut = new Path();
                    cut.addCircle(cx + s * .18f, cy - s * .12f, s * .3f, Path.Direction.CW);
                    m.op(cut, Path.Op.DIFFERENCE);
                    p.setColor(0xFFE5E5EA);
                    c.drawPath(m, p);
                    break;
                }
                case PARTLY_NIGHT: {
                    Path m = new Path();
                    m.addCircle(cx - s * .1f, cy - s * .12f, s * .22f, Path.Direction.CW);
                    Path cut = new Path();
                    cut.addCircle(cx + s * .02f, cy - s * .2f, s * .18f, Path.Direction.CW);
                    m.op(cut, Path.Op.DIFFERENCE);
                    p.setColor(0xFFE5E5EA);
                    c.drawPath(m, p);
                    p.setColor(Color.WHITE);
                    cloud(c, cx + s * .06f, cy + s * .08f, s * .8f);
                    break;
                }
                case PARTLY:
                    p.setColor(0xFFFFD60A);
                    c.drawCircle(cx - s * .1f, cy - s * .12f, s * .2f, p);
                    p.setColor(Color.WHITE);
                    cloud(c, cx + s * .06f, cy + s * .08f, s * .8f);
                    break;
                case CLOUD: case FOG:
                    cloud(c, cx, cy, s);
                    if (kind == FOG) {
                        p.setStyle(Paint.Style.STROKE);
                        p.setStrokeWidth(s * .07f);
                        c.drawLine(cx - s * .36f, cy + s * .34f, cx + s * .36f, cy + s * .34f, p);
                    }
                    break;
                case RAIN: case STORM: case SNOW:
                    cloud(c, cx, cy - s * .12f, s * .9f);
                    p.setColor(kind == STORM ? 0xFFFFD60A : 0xFF64D2FF);
                    if (kind == STORM) {
                        Path b = new Path();
                        b.moveTo(cx + s * .04f, cy + s * .08f); b.lineTo(cx - s * .1f, cy + s * .3f);
                        b.lineTo(cx, cy + s * .3f); b.lineTo(cx - s * .06f, cy + s * .48f);
                        b.lineTo(cx + s * .12f, cy + s * .24f); b.lineTo(cx + s * .02f, cy + s * .24f); b.close();
                        c.drawPath(b, p);
                    } else {
                        for (int i = -1; i <= 1; i++) {
                            if (kind == SNOW) c.drawCircle(cx + i * s * .2f, cy + s * .34f, s * .05f, p);
                            else {
                                p.setStyle(Paint.Style.STROKE);
                                p.setStrokeWidth(s * .07f);
                                c.drawLine(cx + i * s * .2f, cy + s * .24f, cx + i * s * .2f - s * .06f, cy + s * .42f, p);
                            }
                        }
                    }
                    break;
                case BATTERY: case BOLT: {
                    float w = s * .8f, h = s * .44f, l = cx - w / 2 - s * .04f, t = cy - h / 2;
                    p.setStyle(Paint.Style.STROKE);
                    p.setStrokeWidth(s * .07f);
                    p.setColor(0xB3FFFFFF);
                    c.drawRoundRect(l, t, l + w, t + h, s * .1f, s * .1f, p);
                    p.setStyle(Paint.Style.FILL);
                    c.drawRoundRect(l + w + s * .03f, cy - s * .08f, l + w + s * .09f, cy + s * .08f, s * .03f, s * .03f, p);
                    p.setColor(color);
                    float in = s * .08f;
                    c.drawRoundRect(l + in, t + in, l + in + (w - 2 * in) * Math.max(0.08f, level), t + h - in, s * .05f, s * .05f, p);
                    break;
                }
                case ALARM: {
                    p.setColor(0xFFFF9F0A);
                    p.setStyle(Paint.Style.STROKE);
                    p.setStrokeWidth(s * .09f);
                    c.drawCircle(cx, cy + s * .04f, s * .3f, p);
                    c.drawLine(cx, cy + s * .04f, cx, cy - s * .14f, p);
                    c.drawLine(cx, cy + s * .04f, cx + s * .12f, cy + s * .12f, p);
                    c.drawLine(cx - s * .38f, cy - s * .22f, cx - s * .24f, cy - s * .36f, p);
                    c.drawLine(cx + s * .38f, cy - s * .22f, cx + s * .24f, cy - s * .36f, p);
                    break;
                }
            }
        }

        private void cloud(Canvas c, float cx, float cy, float s) {
            int col = p.getColor();
            p.setStyle(Paint.Style.FILL);
            p.setColor(kind == PARTLY || kind == PARTLY_NIGHT ? Color.WHITE : 0xFFE5E5EA);
            Path cl = new Path();
            cl.addCircle(cx - s * .16f, cy + s * .04f, s * .17f, Path.Direction.CW);
            cl.addCircle(cx + s * .06f, cy - s * .06f, s * .22f, Path.Direction.CW);
            cl.addCircle(cx + s * .24f, cy + s * .06f, s * .15f, Path.Direction.CW);
            cl.addRoundRect(new RectF(cx - s * .33f, cy + s * .02f, cx + s * .39f, cy + s * .21f), s * .1f, s * .1f, Path.Direction.CW);
            c.drawPath(cl, p);
            p.setColor(col);
        }
    }
}

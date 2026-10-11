package dev.orbe.ilha;

import android.app.ActivityOptions;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.os.Bundle;
import android.view.View;

/** Ícones desenhados à mão (sem recursos) e as barrinhas de áudio. */
final class Icons {
    static final int PLAY = 0, PAUSE = 1, PREV = 2, NEXT = 3, BOLT = 4, PHONE = 5, TIMER = 6, BELL = 7,
            BELL_OFF = 8, VIBRATE = 9, HEADPHONES = 10, BLUETOOTH = 11, TORCH = 12, HOTSPOT = 13, UNLOCK = 14,
            ALARM = 15, SHIELD = 16, PLANE = 17, REC = 18, STOPWATCH = 19, MIC = 20;

    static final class Icon extends View {
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        private int kind;
        private float progress = -1;       // TIMER/BOLT: anel de progresso (0..1), -1 = sem anel

        Icon(Context c, int kind, int color) {
            super(c);
            this.kind = kind;
            p.setColor(color);
        }

        void set(int k) { if (kind != k) { kind = k; invalidate(); } }
        void setColor(int c) { p.setColor(c); invalidate(); }
        void setProgress(float f) { progress = f; invalidate(); }

        @Override protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight(), s = Math.min(w, h), cx = w / 2, cy = h / 2;
            Path path = new Path();
            p.setStyle(Paint.Style.FILL);
            switch (kind) {
                case PLAY:
                    path.moveTo(cx - s * .26f, cy - s * .34f);
                    path.lineTo(cx + s * .36f, cy);
                    path.lineTo(cx - s * .26f, cy + s * .34f);
                    path.close();
                    rounded(c, path);
                    break;
                case PAUSE: {
                    float bw = s * .2f, bh = s * .62f, r = bw / 2.4f;
                    c.drawRoundRect(cx - s * .26f, cy - bh / 2, cx - s * .26f + bw, cy + bh / 2, r, r, p);
                    c.drawRoundRect(cx + s * .06f, cy - bh / 2, cx + s * .06f + bw, cy + bh / 2, r, r, p);
                    break;
                }
                case PREV: case NEXT: {
                    float d = kind == NEXT ? 1 : -1;
                    for (int i = 0; i < 2; i++) {
                        float ox = cx + d * (i == 0 ? -s * .2f : s * .1f);
                        path.reset();
                        path.moveTo(ox - d * s * .17f, cy - s * .24f);
                        path.lineTo(ox + d * s * .17f, cy);
                        path.lineTo(ox - d * s * .17f, cy + s * .24f);
                        path.close();
                        rounded(c, path);
                    }
                    break;
                }
                case BOLT:
                    ring(c, cx, cy, s);
                    path.moveTo(cx + s * .06f, cy - s * .34f);
                    path.lineTo(cx - s * .18f, cy + s * .04f);
                    path.lineTo(cx - s * .01f, cy + s * .04f);
                    path.lineTo(cx - s * .06f, cy + s * .34f);
                    path.lineTo(cx + s * .18f, cy - s * .05f);
                    path.lineTo(cx + s * .01f, cy - s * .05f);
                    path.close();
                    rounded(c, path);
                    break;
                case PHONE: {
                    p.setStyle(Paint.Style.STROKE);
                    p.setStrokeWidth(s * .13f);
                    p.setStrokeCap(Paint.Cap.ROUND);
                    RectF o = new RectF(cx - s * .3f, cy - s * .3f, cx + s * .3f, cy + s * .3f);
                    c.drawArc(o, 100, 160, false, p);
                    p.setStyle(Paint.Style.FILL);
                    c.drawCircle(cx - s * .05f + (float) (s * .3f * Math.cos(Math.toRadians(100))),
                            cy + (float) (s * .3f * Math.sin(Math.toRadians(100))), s * .1f, p);
                    c.drawCircle(cx + (float) (s * .3f * Math.cos(Math.toRadians(260))) - s * .03f,
                            cy + (float) (s * .3f * Math.sin(Math.toRadians(260))) + s * .02f, s * .1f, p);
                    break;
                }
                case TIMER: {
                    ring(c, cx, cy, s);
                    p.setStyle(Paint.Style.STROKE);
                    p.setStrokeWidth(s * .1f);
                    p.setStrokeCap(Paint.Cap.ROUND);
                    c.drawCircle(cx, cy + s * .04f, s * .28f, p);
                    c.drawLine(cx, cy + s * .04f, cx, cy - s * .12f, p);
                    c.drawLine(cx - s * .1f, cy - s * .38f, cx + s * .1f, cy - s * .38f, p);
                    break;
                }
                case BELL_OFF: case VIBRATE: case HEADPHONES: case BLUETOOTH: case TORCH: case HOTSPOT:
                case UNLOCK: case ALARM: case SHIELD: case PLANE: case REC: case STOPWATCH: case MIC:
                    more(c, cx, cy, s);
                    break;
                case BELL: {
                    path.moveTo(cx - s * .3f, cy + s * .2f);
                    path.cubicTo(cx - s * .22f, cy + s * .05f, cx - s * .26f, cy - s * .32f, cx, cy - s * .32f);
                    path.cubicTo(cx + s * .26f, cy - s * .32f, cx + s * .22f, cy + s * .05f, cx + s * .3f, cy + s * .2f);
                    path.close();
                    c.drawPath(path, p);
                    c.drawCircle(cx, cy + s * .3f, s * .07f, p);
                    break;
                }
            }
        }

        private void line(float s) {
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeWidth(s * .1f);
            p.setStrokeCap(Paint.Cap.ROUND);
            p.setStrokeJoin(Paint.Join.ROUND);
        }

        /** Ícones dos eventos do sistema (traço arredondado, como os demais). */
        private void more(Canvas c, float cx, float cy, float s) {
            Path path = new Path();
            switch (kind) {
                case BELL_OFF: {
                    int layer = c.saveLayer(0, 0, getWidth(), getHeight(), null);
                    path.moveTo(cx - s * .3f, cy + s * .2f);
                    path.cubicTo(cx - s * .22f, cy + s * .05f, cx - s * .26f, cy - s * .32f, cx, cy - s * .32f);
                    path.cubicTo(cx + s * .26f, cy - s * .32f, cx + s * .22f, cy + s * .05f, cx + s * .3f, cy + s * .2f);
                    path.close();
                    c.drawPath(path, p);
                    c.drawCircle(cx, cy + s * .3f, s * .07f, p);
                    line(s);
                    p.setStrokeWidth(s * .22f);                  // abre uma folga transparente atrás do risco
                    p.setXfermode(new android.graphics.PorterDuffXfermode(android.graphics.PorterDuff.Mode.CLEAR));
                    c.drawLine(cx - s * .36f, cy - s * .38f, cx + s * .36f, cy + s * .38f, p);
                    p.setXfermode(null);
                    p.setStrokeWidth(s * .09f);
                    c.drawLine(cx - s * .36f, cy - s * .38f, cx + s * .36f, cy + s * .38f, p);
                    c.restoreToCount(layer);
                    break;
                }
                case VIBRATE:
                    line(s);
                    c.drawRoundRect(cx - s * .17f, cy - s * .3f, cx + s * .17f, cy + s * .3f, s * .07f, s * .07f, p);
                    c.drawLine(cx - s * .34f, cy - s * .14f, cx - s * .34f, cy + s * .14f, p);
                    c.drawLine(cx + s * .34f, cy - s * .14f, cx + s * .34f, cy + s * .14f, p);
                    break;
                case HEADPHONES:
                    line(s);
                    c.drawArc(new RectF(cx - s * .32f, cy - s * .32f, cx + s * .32f, cy + s * .32f), 180, 180, false, p);
                    p.setStyle(Paint.Style.FILL);
                    c.drawRoundRect(cx - s * .38f, cy - s * .02f, cx - s * .2f, cy + s * .3f, s * .07f, s * .07f, p);
                    c.drawRoundRect(cx + s * .2f, cy - s * .02f, cx + s * .38f, cy + s * .3f, s * .07f, s * .07f, p);
                    break;
                case BLUETOOTH:
                    line(s);
                    path.moveTo(cx - s * .2f, cy - s * .16f);
                    path.lineTo(cx + s * .18f, cy + s * .16f);
                    path.lineTo(cx, cy + s * .34f);
                    path.lineTo(cx, cy - s * .34f);
                    path.lineTo(cx + s * .18f, cy - s * .16f);
                    path.lineTo(cx - s * .2f, cy + s * .16f);
                    c.drawPath(path, p);
                    break;
                case TORCH:
                    path.moveTo(cx - s * .2f, cy - s * .34f);
                    path.lineTo(cx + s * .2f, cy - s * .34f);
                    path.lineTo(cx + s * .2f, cy - s * .16f);
                    path.lineTo(cx + s * .1f, cy - s * .02f);
                    path.lineTo(cx + s * .1f, cy + s * .34f);
                    path.lineTo(cx - s * .1f, cy + s * .34f);
                    path.lineTo(cx - s * .1f, cy - s * .02f);
                    path.lineTo(cx - s * .2f, cy - s * .16f);
                    path.close();
                    rounded(c, path);
                    break;
                case HOTSPOT:
                    p.setStyle(Paint.Style.FILL);
                    c.drawCircle(cx, cy + s * .02f, s * .07f, p);
                    line(s);
                    c.drawArc(new RectF(cx - s * .18f, cy - s * .16f, cx + s * .18f, cy + s * .2f), 200, 140, false, p);
                    c.drawArc(new RectF(cx - s * .34f, cy - s * .32f, cx + s * .34f, cy + s * .36f), 200, 140, false, p);
                    c.drawLine(cx, cy + s * .1f, cx, cy + s * .36f, p);
                    break;
                case UNLOCK:
                    p.setStyle(Paint.Style.FILL);
                    c.drawRoundRect(cx - s * .26f, cy - s * .04f, cx + s * .26f, cy + s * .34f, s * .07f, s * .07f, p);
                    line(s);
                    c.drawArc(new RectF(cx - s * .02f, cy - s * .4f, cx + s * .34f, cy + s * .04f), 180, 180, false, p);
                    c.drawLine(cx - s * .02f, cy - s * .18f, cx - s * .02f, cy - s * .04f, p);
                    break;
                case ALARM:
                    line(s);
                    c.drawCircle(cx, cy + s * .04f, s * .28f, p);
                    c.drawLine(cx, cy + s * .04f, cx, cy - s * .12f, p);
                    c.drawLine(cx, cy + s * .04f, cx + s * .12f, cy + s * .12f, p);
                    c.drawLine(cx - s * .36f, cy - s * .2f, cx - s * .22f, cy - s * .34f, p);
                    c.drawLine(cx + s * .36f, cy - s * .2f, cx + s * .22f, cy - s * .34f, p);
                    break;
                case SHIELD:
                    path.moveTo(cx, cy - s * .36f);
                    path.lineTo(cx + s * .28f, cy - s * .24f);
                    path.cubicTo(cx + s * .28f, cy + s * .08f, cx + s * .16f, cy + s * .26f, cx, cy + s * .36f);
                    path.cubicTo(cx - s * .16f, cy + s * .26f, cx - s * .28f, cy + s * .08f, cx - s * .28f, cy - s * .24f);
                    path.close();
                    c.drawPath(path, p);
                    break;
                case PLANE:
                    path.moveTo(cx, cy - s * .38f);
                    path.cubicTo(cx + s * .06f, cy - s * .38f, cx + s * .06f, cy - s * .3f, cx + s * .06f, cy - s * .12f);
                    path.lineTo(cx + s * .38f, cy + s * .06f);
                    path.lineTo(cx + s * .38f, cy + s * .14f);
                    path.lineTo(cx + s * .06f, cy + s * .04f);
                    path.lineTo(cx + s * .06f, cy + s * .24f);
                    path.lineTo(cx + s * .16f, cy + s * .32f);
                    path.lineTo(cx + s * .16f, cy + s * .38f);
                    path.lineTo(cx, cy + s * .33f);
                    path.lineTo(cx - s * .16f, cy + s * .38f);
                    path.lineTo(cx - s * .16f, cy + s * .32f);
                    path.lineTo(cx - s * .06f, cy + s * .24f);
                    path.lineTo(cx - s * .06f, cy + s * .04f);
                    path.lineTo(cx - s * .38f, cy + s * .14f);
                    path.lineTo(cx - s * .38f, cy + s * .06f);
                    path.lineTo(cx - s * .06f, cy - s * .12f);
                    path.cubicTo(cx - s * .06f, cy - s * .3f, cx - s * .06f, cy - s * .38f, cx, cy - s * .38f);
                    c.drawPath(path, p);
                    break;
                case REC:
                    c.drawCircle(cx, cy, s * .24f, p);
                    break;
                case STOPWATCH:
                    line(s);
                    c.drawCircle(cx, cy + s * .06f, s * .28f, p);
                    c.drawLine(cx, cy + s * .06f, cx + s * .1f, cy - s * .06f, p);
                    c.drawLine(cx - s * .08f, cy - s * .36f, cx + s * .08f, cy - s * .36f, p);
                    c.drawLine(cx + s * .22f, cy - s * .2f, cx + s * .3f, cy - s * .28f, p);
                    break;
                case MIC:
                    p.setStyle(Paint.Style.FILL);
                    c.drawRoundRect(cx - s * .12f, cy - s * .36f, cx + s * .12f, cy + s * .08f, s * .12f, s * .12f, p);
                    line(s);
                    c.drawArc(new RectF(cx - s * .24f, cy - s * .16f, cx + s * .24f, cy + s * .22f), 0, 180, false, p);
                    c.drawLine(cx, cy + s * .22f, cx, cy + s * .36f, p);
                    break;
            }
            p.setStyle(Paint.Style.FILL);
        }

        private void ring(Canvas c, float cx, float cy, float s) {
            if (progress < 0) return;
            Paint q = new Paint(Paint.ANTI_ALIAS_FLAG);
            q.setStyle(Paint.Style.STROKE);
            q.setStrokeWidth(s * .08f);
            q.setStrokeCap(Paint.Cap.ROUND);
            q.setColor((p.getColor() & 0x00FFFFFF) | 0x40000000);
            RectF o = new RectF(cx - s * .46f, cy - s * .46f, cx + s * .46f, cy + s * .46f);
            c.drawOval(o, q);
            q.setColor(p.getColor());
            c.drawArc(o, -90, 360 * Math.max(0, Math.min(1, progress)), false, q);
        }

        private void rounded(Canvas c, Path path) {
            p.setStrokeJoin(Paint.Join.ROUND);
            p.setStyle(Paint.Style.FILL_AND_STROKE);
            p.setStrokeWidth(getHeight() * .06f);
            c.drawPath(path, p);
            p.setStyle(Paint.Style.FILL);
        }
    }

    /** Barrinhas de áudio que dançam enquanto a música toca. */
    static final class Waves extends View {
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        private boolean playing;
        private final float[] phase = { 0f, 1.7f, 0.9f, 2.6f };
        private long start = System.currentTimeMillis();

        Waves(Context c, int color) { super(c); p.setColor(color); }
        void setPlaying(boolean on) { playing = on; invalidate(); }
        void setColor(int c) { p.setColor(c); invalidate(); }

        @Override protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight(), bw = w / 7f;
            float t = (System.currentTimeMillis() - start) / 1000f;
            for (int i = 0; i < 4; i++) {
                float k = playing ? (float) (0.35 + 0.65 * Math.abs(Math.sin(t * (3.2 + i * 0.7) + phase[i]))) : 0.28f;
                float bh = Math.max(bw, h * k);
                float x = bw * (0.5f + i * 1.75f);
                c.drawRoundRect(x, (h - bh) / 2, x + bw, (h + bh) / 2, bw / 2, bw / 2, p);
            }
            if (playing && isAttachedToWindow()) postInvalidateOnAnimation();
        }
    }

    /** Barra de progresso fina (música). */
    static final class Bar extends View {
        private final Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG), fg = new Paint(Paint.ANTI_ALIAS_FLAG);
        private float f;
        Bar(Context c) { super(c); bg.setColor(0x33FFFFFF); fg.setColor(0xFFFFFFFF); }
        void set(float v) { f = Math.max(0, Math.min(1, v)); invalidate(); }
        @Override protected void onDraw(Canvas c) {
            float h = getHeight(), w = getWidth(), r = h / 2;
            c.drawRoundRect(0, 0, w, h, r, r, bg);
            if (f > 0) c.drawRoundRect(0, 0, Math.max(h, w * f), h, r, r, fg);
        }
    }

    /** Cor média (mais viva) de uma capa de álbum, para as barrinhas. */
    static int accentOf(Bitmap b) {
        if (b == null) return 0xFFFFFFFF;
        Bitmap s = Bitmap.createScaledBitmap(b, 12, 12, true);
        long r = 0, g = 0, bl = 0; int n = 0;
        for (int x = 0; x < 12; x++) for (int y = 0; y < 12; y++) {
            int c = s.getPixel(x, y);
            int cr = (c >> 16) & 255, cg = (c >> 8) & 255, cb = c & 255;
            int max = Math.max(cr, Math.max(cg, cb)), min = Math.min(cr, Math.min(cg, cb));
            if (max - min < 30 || max < 60) continue;          // ignora cinzas e escuros
            r += cr; g += cg; bl += cb; n++;
        }
        if (n == 0) return 0xFFFFFFFF;
        float[] hsv = new float[3];
        android.graphics.Color.RGBToHSV((int) (r / n), (int) (g / n), (int) (bl / n), hsv);
        hsv[1] = Math.min(1f, hsv[1] * 1.2f);
        hsv[2] = Math.max(0.85f, hsv[2]);
        return android.graphics.Color.HSVToColor(hsv);
    }
}

final class Util {
    /** Opções para abrir um app a partir da ilha (Android 14+ pede permissão explícita). */
    static Bundle bal() {
        ActivityOptions o = ActivityOptions.makeBasic();
        if (android.os.Build.VERSION.SDK_INT >= 34) {
            o.setPendingIntentBackgroundActivityStartMode(ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED);
        }
        return o.toBundle();
    }

    static String clock(long ms) {
        long s = Math.max(0, ms / 1000);
        long h = s / 3600, m = s % 3600 / 60, sec = s % 60;
        return h > 0 ? String.format("%d:%02d:%02d", h, m, sec) : String.format("%d:%02d", m, sec);
    }
}

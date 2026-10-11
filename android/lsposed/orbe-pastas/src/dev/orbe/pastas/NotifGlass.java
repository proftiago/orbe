package dev.orbe.pastas;

import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.drawable.Drawable;
import android.view.View;

import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;

/**
 * Notificações com a mesma cara dos blocos da Central: fundo desfocado do Axion
 * (shouldUseAxBlurBackground, que vem desligado), cor de vidro igual à dos blocos
 * desligados (branco fosco no vidro claro) e a mesma borda branca fina.
 */
final class NotifGlass {
    private static final Paint EDGE = new Paint(Paint.ANTI_ALIAS_FLAG);
    private static final ThreadLocal<Integer> DRAWING = ThreadLocal.withInitial(() -> 0);
    private static boolean logged;

    /**
     * Mesma aparência dos blocos desligados da Central (QsGlass). A cor entra em duas
     * camadas no cartão (sobreposição do desfoque + fundo), por isso a dose é menor.
     */
    static int cardColor(int original) {
        float glass = Prefs.qsGlassOpacity() / 100f;
        if (Prefs.qsLight()) return (Math.round(255 * glass * 0.26f) << 24) | 0xFFFFFF;
        int a = Math.round(Prefs.qsGlassOpacity() * 2.55f);
        return (Math.min((original >>> 24) & 0xFF, a) << 24) | (original & 0xFFFFFF);
    }

    static void install(ClassLoader cl) {
        Class<?> act = XposedHelpers.findClass(
                "com.android.systemui.statusbar.notification.row.ActivatableNotificationView", cl);
        Class<?> bgv = XposedHelpers.findClass(
                "com.android.systemui.statusbar.notification.row.NotificationBackgroundView", cl);

        XposedHelpers.findAndHookMethod(act, "shouldUseAxBlurBackground", new XC_MethodHook() {
            @Override protected void afterHookedMethod(MethodHookParam p) {
                if (Prefs.notifGlass()) p.setResult(true);
            }
        });
        XposedHelpers.findAndHookMethod(act, "calculateBgColor", boolean.class, boolean.class, new XC_MethodHook() {
            @Override protected void afterHookedMethod(MethodHookParam p) {
                if (Prefs.notifGlass() && p.getResult() instanceof Integer) p.setResult(cardColor((Integer) p.getResult()));
            }
        });
        // a cor também chega direto no fundo (animações, tons de app): mesma regra
        XposedHelpers.findAndHookMethod(bgv, "setTint", int.class, new XC_MethodHook() {
            @Override protected void beforeHookedMethod(MethodHookParam p) {
                if (Prefs.notifGlass() && (Integer) p.args[0] != 0) p.args[0] = cardColor((Integer) p.args[0]);
            }
        });
        // Com o desfoque ligado, quem pinta o cartão é a sobreposição do BlurEngine, com a cor
        // SurfaceEffectColors.surfaceEffect1 (o setOverlayColor é curto e fica embutido no onDraw,
        // então trocamos a cor na origem, só enquanto o fundo da notificação desenha).
        try {
            Class<?> sec = XposedHelpers.findClass("com.android.systemui.common.shared.colors.SurfaceEffectColors", cl);
            XposedHelpers.findAndHookMethod(sec, "surfaceEffect1", android.content.Context.class, new XC_MethodHook() {
                @Override protected void afterHookedMethod(MethodHookParam p) {
                    if (!Prefs.notifGlass() || DRAWING.get() == 0 || !(p.getResult() instanceof Integer)) return;
                    p.setResult(cardColor((Integer) p.getResult()));
                    if (!logged) { logged = true; XposedBridge.log("OrbePastas: notificação com cor de vidro " + Integer.toHexString((Integer) p.getResult())); }
                }
            });
        } catch (Throwable t) { XposedBridge.log("OrbePastas: notificações (sobreposição): " + t); }
        try {
            Class<?> eng = XposedHelpers.findClass("com.android.axion.blur.BlurEngine", cl);
            for (java.lang.reflect.Method m : eng.getDeclaredMethods()) {
                if (!m.getName().startsWith("drawInternal")) continue;
                XposedBridge.hookMethod(m, new XC_MethodHook() {
                    @Override protected void beforeHookedMethod(MethodHookParam p) {
                        if (!Prefs.notifGlass() || DRAWING.get() == 0) return;
                        Object e = java.lang.reflect.Modifier.isStatic(((java.lang.reflect.Method) p.method).getModifiers()) ? p.args[0] : p.thisObject;
                        if (e == null) return;
                        int cur = XposedHelpers.getIntField(e, "overlayColor");
                        int want = cardColor(cur);
                        if (cur != want) XposedHelpers.setIntField(e, "overlayColor", want);
                        if (!logged) { logged = true; XposedBridge.log("OrbePastas: notificação com cor de vidro " + Integer.toHexString(want)); }
                    }
                });
            }
        } catch (Throwable t) { XposedBridge.log("OrbePastas: notificações (desenho): " + t); }

        // cantos atuais (topo, base) para a borda
        XposedHelpers.findAndHookMethod(bgv, "setRadius", float.class, float.class, new XC_MethodHook() {
            @Override protected void afterHookedMethod(MethodHookParam p) {
                XposedHelpers.setAdditionalInstanceField(p.thisObject, "orbeR", new float[]{(Float) p.args[0], (Float) p.args[1]});
                ((View) p.thisObject).invalidate();
            }
        });
        // borda branca fina, como a dos blocos
        XposedHelpers.findAndHookMethod(bgv, "onDraw", Canvas.class, new XC_MethodHook() {
            @Override protected void beforeHookedMethod(MethodHookParam p) { DRAWING.set(DRAWING.get() + 1); }
            @Override protected void afterHookedMethod(MethodHookParam p) {
                DRAWING.set(DRAWING.get() - 1);
                if (!Prefs.notifGlass() || !Prefs.qsGlassEdge()) return;
                try { edge((View) p.thisObject, (Canvas) p.args[0]); } catch (Throwable ignored) { }
            }
        });
        XposedBridge.log("OrbePastas: notificações de vidro prontas");
    }

    private static void edge(View v, Canvas c) {
        Drawable bg = (Drawable) XposedHelpers.getObjectField(v, "mBackground");
        if (bg == null) return;
        Rect b = bg.getBounds();
        if (b.width() <= 0 || b.height() <= 0) return;
        float[] r = (float[]) XposedHelpers.getAdditionalInstanceField(v, "orbeR");
        float top = r != null ? r[0] : 0, bottom = r != null ? r[1] : 0;
        float dp = v.getResources().getDisplayMetrics().density;
        EDGE.setStyle(Paint.Style.STROKE);
        EDGE.setStrokeWidth(1.2f * dp);
        EDGE.setColor(0x47FFFFFF);
        float h = EDGE.getStrokeWidth() / 2;
        android.graphics.Path path = new android.graphics.Path();
        path.addRoundRect(b.left + h, b.top + h, b.right - h, b.bottom - h,
                new float[]{top, top, top, top, bottom, bottom, bottom, bottom}, android.graphics.Path.Direction.CW);
        c.drawPath(path, EDGE);
    }
}

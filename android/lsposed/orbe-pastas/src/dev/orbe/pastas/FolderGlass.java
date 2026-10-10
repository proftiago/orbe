package dev.orbe.pastas;

import android.content.Context;
import android.graphics.Canvas;
import android.view.View;

import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;

/**
 * Pasta fechada com fundo de vidro: o Axion já tem o desfoque de fundo
 * (AxBackdropBlurSurface, o mesmo dos menus), mas deixou desligado para as
 * pastas (ENABLE_FOLDER_BLUR = false). Aqui desenhamos esse desfoque antes do
 * ícone da pasta e trocamos a cor sólida do fundo pela cor translúcida do vidro.
 * Se o desfoque do launcher estiver desligado nas configurações do Axion, a
 * pasta fica como era.
 */
final class FolderGlass {
    private static final ThreadLocal<Object> DREW = new ThreadLocal<>();     // PreviewBackground desenhado com vidro
    private static final ThreadLocal<Context> CTX = new ThreadLocal<>();
    private static final ThreadLocal<float[]> EDGE = new ThreadLocal<>();   // l, t, r, b, raio
    private static final android.graphics.Paint EDGE_PAINT = new android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG);
    private static Class<?> surfaceCls, colorsCls;

    static void install(ClassLoader cl) {
        Class<?> iconCls = XposedHelpers.findClass("com.android.launcher3.folder.FolderIcon", cl);
        Class<?> bgCls = XposedHelpers.findClass("com.android.launcher3.folder.PreviewBackground", cl);
        surfaceCls = XposedHelpers.findClass("com.android.launcher3.graphics.AxBackdropBlurSurface", cl);
        try { colorsCls = XposedHelpers.findClass("com.android.axion.blur.AxBlurColors", cl); } catch (Throwable ignored) { }

        XposedHelpers.findAndHookMethod(iconCls, "dispatchDraw", Canvas.class, new XC_MethodHook() {
            @Override
            protected void beforeHookedMethod(MethodHookParam param) {
                DREW.remove();
                View icon = (View) param.thisObject;
                try {
                    Object bg = XposedHelpers.getObjectField(icon, "mBackground");
                    if (!XposedHelpers.getBooleanField(icon, "mBackgroundIsVisible")) return;
                    if ((Boolean) XposedHelpers.callMethod(bg, "drawingDelegated")) return;
                    if (icon.getLayerType() == View.LAYER_TYPE_HARDWARE) { icon.postInvalidateOnAnimation(); return; }
                    Object surface = surfaceFor(icon);
                    // Área e cantos do fundo da pasta, como o launcher desenha agora
                    android.graphics.RectF r = new android.graphics.RectF();
                    XposedHelpers.callMethod(bg, "getScaledBounds", r);
                    float radius = (Float) XposedHelpers.callMethod(bg, "getDrawnCornerRadius");
                    float[] radii = { radius, radius, radius, radius, radius, radius, radius, radius };
                    boolean drew = (Boolean) XposedHelpers.callMethod(surface, "drawRegion", param.args[0], icon,
                            Math.round(r.left), Math.round(r.top), Math.round(r.right), Math.round(r.bottom), radii, 1f);
                    if (drew) {
                        DREW.set(bg);
                        CTX.set(icon.getContext());
                        if (Prefs.glassEdge()) EDGE.set(new float[]{ r.left, r.top, r.right, r.bottom, radius });
                    }
                } catch (Throwable t) {
                    XposedBridge.log("OrbePastas: vidro: " + t);
                }
            }

            @Override
            protected void afterHookedMethod(MethodHookParam param) {
                // Borda clara fina, como a beirada de um vidro
                float[] e = EDGE.get();
                if (e != null) {
                    float dp = ((View) param.thisObject).getResources().getDisplayMetrics().density;
                    EDGE_PAINT.setStyle(android.graphics.Paint.Style.STROKE);
                    EDGE_PAINT.setStrokeWidth(1.1f * dp);
                    EDGE_PAINT.setColor(0x38FFFFFF);
                    float h = EDGE_PAINT.getStrokeWidth() / 2;
                    ((Canvas) param.args[0]).drawRoundRect(e[0] + h, e[1] + h, e[2] - h, e[3] - h, e[4], e[4], EDGE_PAINT);
                }
                DREW.remove();
                CTX.remove();
                EDGE.remove();
            }
        });

        // Com o vidro desenhado, o fundo da pasta usa a cor translúcida do Axion
        XposedHelpers.findAndHookMethod(bgCls, "getBgColor", new XC_MethodHook() {
            @Override
            protected void afterHookedMethod(MethodHookParam param) {
                if (DREW.get() == param.thisObject) param.setResult(glassColor(CTX.get()));
            }
        });
    }

    private static Object surfaceFor(View icon) {
        Object s = XposedHelpers.getAdditionalInstanceField(icon, "orbeGlass");
        Object ver = XposedHelpers.getAdditionalInstanceField(icon, "orbeGlassVer");
        if (s != null && ver != null && (Integer) ver == Prefs.version()) return s;
        if (s != null) {
            try { XposedHelpers.callMethod(s, "release"); } catch (Throwable ignored) { }
        }
        XposedHelpers.setAdditionalInstanceField(icon, "orbeGlassVer", Prefs.version());
        Object activity = XposedHelpers.getObjectField(icon, "mActivity");
        s = XposedHelpers.newInstance(surfaceCls, icon, activity);
        XposedHelpers.setAdditionalInstanceField(icon, "orbeGlass", s);
        final Object surface = s;
        icon.addOnAttachStateChangeListener(new View.OnAttachStateChangeListener() {
            @Override public void onViewAttachedToWindow(View v) { }
            @Override public void onViewDetachedFromWindow(View v) {
                try { XposedHelpers.callMethod(surface, "release"); } catch (Throwable ignored) { }
                XposedHelpers.removeAdditionalInstanceField(v, "orbeGlass");
                v.removeOnAttachStateChangeListener(this);
            }
        });
        return s;
    }

    private static int glassColor(Context ctx) {
        int base = 0xFF1C1C1E;
        String tone = Prefs.glassTone();
        if ("light".equals(tone)) base = 0xFFFFFFFF;
        else if ("dark".equals(tone)) base = 0xFF000000;
        else if (colorsCls != null && ctx != null) {
            try { base = (Integer) XposedHelpers.callStaticMethod(colorsCls, "surfaceEffect0", ctx); }
            catch (Throwable t) {
                try {
                    Object inst = XposedHelpers.getStaticObjectField(colorsCls, "INSTANCE");
                    base = (Integer) XposedHelpers.callMethod(inst, "surfaceEffect0", ctx);
                } catch (Throwable ignored) { }
            }
        }
        int alpha = Math.round(Math.max(0, Math.min(100, Prefs.glassOpacity())) * 2.55f);
        return (alpha << 24) | (base & 0x00FFFFFF);
    }
}

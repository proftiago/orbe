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
                    }
                } catch (Throwable t) {
                    XposedBridge.log("OrbePastas: vidro: " + t);
                }
            }

            @Override
            protected void afterHookedMethod(MethodHookParam param) {
                DREW.remove();
                CTX.remove();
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
        if (s != null) return s;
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
        if (colorsCls != null && ctx != null) {
            try { return (Integer) XposedHelpers.callStaticMethod(colorsCls, "surfaceEffect0", ctx); } catch (Throwable ignored) { }
            try {
                Object inst = XposedHelpers.getStaticObjectField(colorsCls, "INSTANCE");
                return (Integer) XposedHelpers.callMethod(inst, "surfaceEffect0", ctx);
            } catch (Throwable ignored) { }
        }
        return 0x33FFFFFF;
    }
}

package dev.orbe.pastas;

import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.view.View;
import android.view.ViewGroup;

import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;

/**
 * Dock de vidro: uma "barra" arredondada de vidro atrás dos apps do dock
 * (Hotseat), com o mesmo desfoque do Axion, a cor e a borda das pastas.
 * Some junto com os ícones quando o launcher os esconde (gaveta, recentes).
 */
final class DockGlass {
    private static Class<?> surfaceCls;
    private static final Paint FILL = new Paint(Paint.ANTI_ALIAS_FLAG);
    private static final Paint EDGE = new Paint(Paint.ANTI_ALIAS_FLAG);

    static void install(ClassLoader cl) {
        Class<?> cellLayout = XposedHelpers.findClass("com.android.launcher3.CellLayout", cl);
        surfaceCls = XposedHelpers.findClass("com.android.launcher3.graphics.AxBackdropBlurSurface", cl);
        XposedHelpers.findAndHookMethod(cellLayout, "dispatchDraw", Canvas.class, new XC_MethodHook() {
            @Override
            protected void beforeHookedMethod(MethodHookParam param) {
                View v = (View) param.thisObject;
                if (!"com.android.launcher3.Hotseat".equals(v.getClass().getName())) return;
                if (!Prefs.dockGlass()) return;
                try {
                    draw(v, (Canvas) param.args[0]);
                } catch (Throwable t) {
                    XposedBridge.log("OrbePastas: dock: " + t);
                }
            }
        });
    }

    private static void draw(View hotseat, Canvas canvas) {
        ViewGroup icons = (ViewGroup) XposedHelpers.callMethod(hotseat, "getShortcutsAndWidgets");
        if (icons == null || icons.getChildCount() == 0) return;
        float alpha = icons.getAlpha();
        if (alpha <= 0.02f || icons.getVisibility() != View.VISIBLE) return;
        float dp = hotseat.getResources().getDisplayMetrics().density;

        // Área que cobre todos os ícones do dock, com um respiro em volta
        RectF r = null;
        for (int i = 0; i < icons.getChildCount(); i++) {
            View c = icons.getChildAt(i);
            if (c.getVisibility() != View.VISIBLE) continue;
            RectF b = new RectF(c.getLeft(), c.getTop(), c.getRight(), c.getBottom());
            if (r == null) r = b; else r.union(b);
        }
        if (r == null) return;
        r.offset(icons.getLeft() + icons.getTranslationX(), icons.getTop() + icons.getTranslationY());
        float pad = 8 * dp;
        r.inset(-pad, -pad * 0.6f);
        r.left = Math.max(r.left, 6 * dp);
        r.right = Math.min(r.right, hotseat.getWidth() - 6 * dp);
        float radius = Math.min(r.height() / 2f, 30 * dp);

        Object surface = XposedHelpers.getAdditionalInstanceField(hotseat, "orbeDock");
        Object ver = XposedHelpers.getAdditionalInstanceField(hotseat, "orbeDockVer");
        if (surface == null || ver == null || (Integer) ver != Prefs.version()) {
            if (surface != null) try { XposedHelpers.callMethod(surface, "release"); } catch (Throwable ignored) { }
            Object activity = XposedHelpers.callStaticMethod(
                    XposedHelpers.findClass("com.android.launcher3.views.ActivityContext", hotseat.getClass().getClassLoader()),
                    "lookupContext", hotseat.getContext());
            surface = XposedHelpers.newInstance(surfaceCls, hotseat, activity);
            XposedHelpers.setAdditionalInstanceField(hotseat, "orbeDock", surface);
            XposedHelpers.setAdditionalInstanceField(hotseat, "orbeDockVer", Prefs.version());
        }
        float[] radii = { radius, radius, radius, radius, radius, radius, radius, radius };
        boolean drew = (Boolean) XposedHelpers.callMethod(surface, "drawRegion", canvas, hotseat,
                Math.round(r.left), Math.round(r.top), Math.round(r.right), Math.round(r.bottom), radii, alpha);
        if (!drew) return;

        // Cor do vidro (mesmos ajustes das pastas) e borda clara
        String tone = Prefs.glassTone();
        int base = "light".equals(tone) ? 0xFFFFFF : "dark".equals(tone) ? 0x000000 : 0x1C1C1E;
        int a = Math.round(Math.max(0, Math.min(100, Prefs.glassOpacity())) * 2.55f * alpha);
        FILL.setColor((a << 24) | base);
        canvas.drawRoundRect(r, radius, radius, FILL);
        if (Prefs.glassEdge()) {
            EDGE.setStyle(Paint.Style.STROKE);
            EDGE.setStrokeWidth(1.1f * dp);
            EDGE.setColor(((int) (0x38 * alpha) << 24) | 0xFFFFFF);
            float h = EDGE.getStrokeWidth() / 2;
            canvas.drawRoundRect(r.left + h, r.top + h, r.right - h, r.bottom - h, radius, radius, EDGE);
        }
    }
}

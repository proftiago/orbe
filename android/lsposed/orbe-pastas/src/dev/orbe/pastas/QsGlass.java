package dev.orbe.pastas;

import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;

/**
 * Central de Controle de vidro (estilo ColorOS 17), na SystemUI do Axion.
 *
 * A Central do Axion é feita em Compose; as cores de cada bloco chegam no
 * objeto AxTileColors(fundo, fundo do ícone, ícone, texto, subtexto, …). Aqui
 * deixamos os fundos translúcidos: os blocos desligados ficam bem
 * transparentes (o desfoque da cortina aparece por trás, como vidro) e os
 * ligados (cor de destaque) um pouco mais sólidos, para dar para ver o que está ligado.
 * Textos e ícones não mudam.
 *
 * Cor do Compose (sRGB) num long: os 32 bits de cima são o ARGB.
 */
final class QsGlass {
    static void install(ClassLoader cl) {
        Class<?> colors = XposedHelpers.findClass("com.android.systemui.qs.ax.ui.grid.AxTileColors", cl);
        XposedBridge.hookAllConstructors(colors, new XC_MethodHook() {
            @Override protected void beforeHookedMethod(MethodHookParam p) {
                if (!Prefs.qsGlass() || p.args.length < 2) return;
                float glass = Prefs.qsGlassOpacity() / 100f;        // blocos desligados (padrão 38%)
                // Vidro claro: bloco ligado fica branco com ícone e texto escuros (como no iOS 26)
                if (Prefs.qsLight() && p.args.length >= 6 && isActive((Long) p.args[0])) {
                    p.args[0] = argb(0xF2FFFFFF);
                    p.args[1] = argb(0xFFFFFFFF);
                    p.args[2] = argb(0xFF1C1C1E);
                    p.args[3] = argb(0xFF1C1C1E);
                    p.args[4] = argb(0xFF1C1C1E);
                    p.args[5] = argb(0x991C1C1E);
                    return;
                }
                p.args[0] = translucent((Long) p.args[0], glass);
                p.args[1] = translucent((Long) p.args[1], Math.min(1f, glass + 0.25f));
            }
        });
        // Blocos redondos pequenos: a cor vem de AxTileColorsDefaults.backgroundTileColors()
        try {
            Class<?> defs = XposedHelpers.findClass("com.android.systemui.qs.ax.ui.grid.AxTileColorsDefaults", cl);
            for (java.lang.reflect.Method m : defs.getDeclaredMethods()) {
                if (!m.getName().startsWith("backgroundTileColors") || m.getReturnType() != long.class) continue;
                XposedBridge.hookMethod(m, new XC_MethodHook() {
                    @Override protected void afterHookedMethod(MethodHookParam p) {
                        if (Prefs.qsGlass() && p.getResult() instanceof Long)
                            p.setResult(translucent((Long) p.getResult(), Prefs.qsGlassOpacity() / 100f));
                    }
                });
            }
        } catch (Throwable t) { XposedBridge.log("OrbePastas: central (redondos): " + t); }

        // Barras verticais (brilho/volume): preenchimento branco no vidro claro.
        // A barra lê MaterialTheme.colorScheme.primary enquanto é montada; durante a montagem
        // dela (marcada por um ThreadLocal) devolvemos uma cópia do tema com primary branco.
        try {
            Class<?> mt = XposedHelpers.findClass("androidx.compose.material3.MaterialTheme", cl);
            for (String n : new String[]{"com.android.systemui.qs.ax.ui.controls.AxCapsuleVerticalSliderKt",
                    "com.android.systemui.qs.ax.ui.controls.AxExpressiveVerticalSliderKt"}) {
                Class<?> sl = XposedHelpers.findClass(n, cl);
                for (java.lang.reflect.Method m : sl.getDeclaredMethods()) {
                    if (!m.getName().startsWith("Ax")) continue;
                    XposedBridge.hookMethod(m, new XC_MethodHook() {
                        @Override protected void beforeHookedMethod(MethodHookParam p) { IN_SLIDER.set(IN_SLIDER.get() + 1); }
                        @Override protected void afterHookedMethod(MethodHookParam p) { IN_SLIDER.set(IN_SLIDER.get() - 1); }
                    });
                }
            }
            for (java.lang.reflect.Method m : mt.getDeclaredMethods()) {
                if (!m.getName().equals("getColorScheme")) continue;
                XposedBridge.hookMethod(m, new XC_MethodHook() {
                    @Override protected void afterHookedMethod(MethodHookParam p) {
                        if (IN_SLIDER.get() <= 0 || !Prefs.qsGlass() || !Prefs.qsLight() || p.getResult() == null) return;
                        Object w = whiteScheme(p.getResult());
                        if (w != null) p.setResult(w);
                    }
                });
            }
        } catch (Throwable t) { XposedBridge.log("OrbePastas: central (barras): " + t); }

        // Cor-base das células (barras de volume/brilho, cartões): vidro também
        try {
            Class<?> cell = XposedHelpers.findClass("com.android.systemui.qs.ax.ui.grid.AxQsCellConfig", cl);
            for (java.lang.reflect.Method m : cell.getDeclaredMethods()) {
                if (!m.getName().startsWith("backgroundColor") || m.getReturnType() != long.class) continue;
                XposedBridge.hookMethod(m, new XC_MethodHook() {
                    @Override protected void afterHookedMethod(MethodHookParam p) {
                        if (Prefs.qsGlass() && p.getResult() instanceof Long)
                            p.setResult(forceAlpha((Long) p.getResult(), Prefs.qsGlassOpacity() / 100f));
                    }
                });
            }
        } catch (Throwable t) { XposedBridge.log("OrbePastas: central (células): " + t); }

        // Borda clara de vidro em cada bloco: AxTileExpandable recebe a forma e o Modifier do bloco
        try {
            Class<?> tileKt = XposedHelpers.findClass("com.android.systemui.qs.ax.ui.grid.AxTileKt", cl);
            Class<?> borderKt = XposedHelpers.findClass("androidx.compose.foundation.BorderKt", cl);
            Class<?> modifierCls = XposedHelpers.findClass("androidx.compose.ui.Modifier", cl);
            Class<?> shapeCls = XposedHelpers.findClass("androidx.compose.ui.graphics.Shape", cl);
            final java.lang.reflect.Method border = borderKt.getDeclaredMethod("border-xT4_qwU",
                    modifierCls, float.class, long.class, shapeCls);
            for (java.lang.reflect.Method m : tileKt.getDeclaredMethods()) {
                if (!m.getName().equals("AxTileExpandable")) continue;
                Class<?>[] pt = m.getParameterTypes();
                int iShape = -1, iMod = -1;
                for (int i = 0; i < pt.length; i++) {
                    if (pt[i] == shapeCls && iShape < 0) iShape = i;
                    if (pt[i] == modifierCls && iMod < 0) iMod = i;
                }
                if (iShape < 0 || iMod < 0) continue;
                final int is = iShape, im = iMod;
                XposedBridge.hookMethod(m, new XC_MethodHook() {
                    @Override protected void beforeHookedMethod(MethodHookParam p) {
                        if (!Prefs.qsGlass() || !Prefs.qsGlassEdge() || p.args[is] == null || p.args[im] == null) return;
                        try {
                            long white = (0x47FFFFFFL & 0xFFFFFFFFL) << 32;      // branco a ~28%
                            p.args[im] = border.invoke(null, p.args[im], 1.2f, white, p.args[is]);
                        } catch (Throwable ignored) { }
                    }
                });
            }
        } catch (Throwable t) { XposedBridge.log("OrbePastas: central (borda): " + t); }

        // Cartão de música: o fundo do cartão também vira vidro
        try {
            Class<?> theme = XposedHelpers.findClass("com.android.systemui.qs.ax.ui.media.AxMediaTheme", cl);
            XposedBridge.hookAllConstructors(theme, new XC_MethodHook() {
                @Override protected void beforeHookedMethod(MethodHookParam p) {
                    if (!Prefs.qsGlass() || p.args.length < 2 || !(p.args[1] instanceof Long)) return;
                    p.args[1] = forceAlpha((Long) p.args[1], Prefs.qsGlassOpacity() / 100f + 0.1f);
                    if (p.args.length > 2 && p.args[2] instanceof Long)
                        p.args[2] = forceAlpha((Long) p.args[2], 0.5f);       // véu sobre a capa, mais leve
                }
            });
        } catch (Throwable t) { XposedBridge.log("OrbePastas: central (música): " + t); }
        XposedBridge.log("OrbePastas: central de controle de vidro pronta");
    }

    static final ThreadLocal<Integer> IN_SLIDER = ThreadLocal.withInitial(() -> 0);
    private static final java.util.Map<Object, Object> WHITE = java.util.Collections.synchronizedMap(new java.util.WeakHashMap<>());

    /** Cópia do ColorScheme com primary branco (e onPrimary escuro), feita uma vez por tema. */
    static Object whiteScheme(Object scheme) {
        Object cached = WHITE.get(scheme);
        if (cached != null) return cached;
        try {
            Class<?> c = scheme.getClass();
            java.lang.reflect.Field uf = Class.forName("sun.misc.Unsafe").getDeclaredField("theUnsafe");
            uf.setAccessible(true);
            Object unsafe = uf.get(null);
            Object copy = unsafe.getClass().getMethod("allocateInstance", Class.class).invoke(unsafe, c);
            for (Class<?> k = c; k != null && k != Object.class; k = k.getSuperclass()) {
                for (java.lang.reflect.Field f : k.getDeclaredFields()) {
                    if (java.lang.reflect.Modifier.isStatic(f.getModifiers())) continue;
                    f.setAccessible(true);
                    f.set(copy, f.get(scheme));
                }
            }
            setColor(copy, "primary", 0xF2FFFFFF);
            setColor(copy, "onPrimary", 0xFF2C2C2E);
            WHITE.put(scheme, copy);
            return copy;
        } catch (Throwable t) {
            XposedBridge.log("OrbePastas: tema branco: " + t);
            WHITE.put(scheme, scheme);
            return scheme;
        }
    }

    private static void setColor(Object o, String name, int c) throws Exception {
        for (Class<?> k = o.getClass(); k != null; k = k.getSuperclass()) {
            for (java.lang.reflect.Field f : k.getDeclaredFields()) {
                if (!f.getName().equals(name) && !f.getName().startsWith(name + "$")) continue;
                f.setAccessible(true);
                if (f.getType() == long.class) { f.setLong(o, argb(c)); return; }
                Object v = f.get(o);                         // MutableState<Color>?
                if (v != null) {
                    Class<?> colorCls = Class.forName("androidx.compose.ui.graphics.Color", false, o.getClass().getClassLoader());
                    Object boxed = colorCls.getDeclaredMethod("box-impl", long.class).invoke(null, argb(c));
                    try { v.getClass().getMethod("setValue", Object.class).invoke(v, boxed); return; } catch (NoSuchMethodException ignored) { }
                }
            }
        }
    }

    static long argb(int c) { return ((long) c & 0xFFFFFFFFL) << 32; }

    /** Cor de bloco ligado (viva ou clara)? */
    static boolean isActive(long c) {
        if ((c & 0x3FL) != 0) return false;
        int argb = (int) (c >>> 32);
        int r = (argb >> 16) & 0xFF, g = (argb >> 8) & 0xFF, b = argb & 0xFF;
        float max = Math.max(r, Math.max(g, b)) / 255f, min = Math.min(r, Math.min(g, b)) / 255f;
        float sat = max == 0 ? 0 : (max - min) / max;
        return max > 0.62f || sat > 0.35f;
    }

    /** Translúcida sempre (sem distinguir ligado/desligado). */
    static long forceAlpha(long c, float k) {
        if ((c & 0x3FL) != 0) return c;
        int argb = (int) (c >>> 32);
        if (Prefs.qsLight()) {                 // vidro claro: branco translúcido
            int na = Math.round(255 * Math.min(1f, k) * 0.6f);
            return ((long) ((na << 24) | 0xFFFFFF) & 0xFFFFFFFFL) << 32;
        }
        int a = Math.round(((argb >>> 24) & 0xFF) * Math.min(1f, k));
        return ((long) ((a << 24) | (argb & 0xFFFFFF)) & 0xFFFFFFFFL) << 32;
    }

    /** Deixa a cor translúcida; cores vivas/claras (bloco ligado) ficam mais sólidas. */
    static long translucent(long c, float glass) {
        if ((c & 0x3FL) != 0) return c;                 // só cores sRGB
        int argb = (int) (c >>> 32);
        int a = (argb >>> 24) & 0xFF;
        if (a == 0) return c;
        int r = (argb >> 16) & 0xFF, g = (argb >> 8) & 0xFF, b = argb & 0xFF;
        float max = Math.max(r, Math.max(g, b)) / 255f, min = Math.min(r, Math.min(g, b)) / 255f;
        float sat = max == 0 ? 0 : (max - min) / max;
        boolean active = max > 0.62f || sat > 0.35f;
        if (!active && Prefs.qsLight()) {
            // vidro fosco claro: branco translúcido (como na foto de referência)
            int na = Math.round(255 * glass * 0.62f);
            return ((long) ((na << 24) | 0xFFFFFF) & 0xFFFFFFFFL) << 32;
        }
        float k = active ? Math.min(1f, glass + 0.5f) : glass;
        int na = Math.round(a * k);
        long out = ((long) ((na << 24) | (argb & 0xFFFFFF)) & 0xFFFFFFFFL) << 32;
        return out;
    }
}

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
                p.args[0] = translucent((Long) p.args[0], glass);
                p.args[1] = translucent((Long) p.args[1], Math.min(1f, glass + 0.25f));
            }
        });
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

    /** Translúcida sempre (sem distinguir ligado/desligado). */
    static long forceAlpha(long c, float k) {
        if ((c & 0x3FL) != 0) return c;
        int argb = (int) (c >>> 32);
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
        float k = active ? Math.min(1f, glass + 0.5f) : glass;
        int na = Math.round(a * k);
        long out = ((long) ((na << 24) | (argb & 0xFFFFFF)) & 0xFFFFFFFFL) << 32;
        return out;
    }
}

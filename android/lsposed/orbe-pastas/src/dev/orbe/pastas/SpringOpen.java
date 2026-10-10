package dev.orbe.pastas;

import android.view.animation.Interpolator;

import java.lang.reflect.Method;

import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;

/**
 * Abrir apps com mola: o motor de animação do Axion (AxPlayerImpl) recebe a
 * curva que faz a janela do app crescer a partir do ícone. Trocamos só essa
 * curva por uma mola amortecida (passa ~3% do tamanho final e assenta), como
 * as animações do Orbe no notebook. O resto da animação do Axion fica igual.
 */
final class SpringOpen {
    /** Mola normalizada para a duração da animação (0..1 -> 0..~1.03 -> 1). */
    static final class SpringInterpolator implements Interpolator {
        private final double z, w, wd;
        SpringInterpolator(double damping, double stiffness) {
            z = damping; w = stiffness; wd = w * Math.sqrt(1 - z * z);
        }
        @Override public float getInterpolation(float t) {
            if (t <= 0f) return 0f;
            if (t >= 1f) return 1f;
            double e = Math.exp(-z * w * t);
            return (float) (1 - e * (Math.cos(wd * t) + (z * w / wd) * Math.sin(wd * t)));
        }
    }

    private static final Interpolator SPRING = new SpringInterpolator(0.74, 10.5);

    static void install(ClassLoader cl) {
        Class<?> player = XposedHelpers.findClass("com.android.launcher3.AxPlayerImpl", cl);
        int hooked = 0;
        for (Method m : player.getDeclaredMethods()) {
            if (!m.getName().equals("createOpeningAnimator")) continue;
            Class<?>[] p = m.getParameterTypes();
            int idx = -1;
            for (int i = 0; i < p.length; i++) if (p[i] == Interpolator.class) { idx = i; break; }
            if (idx < 0) continue;
            final int at = idx;
            XposedBridge.hookMethod(m, new XC_MethodHook() {
                @Override protected void beforeHookedMethod(MethodHookParam param) {
                    if (Prefs.springOpen()) param.args[at] = SPRING;
                }
            });
            hooked++;
        }
        XposedBridge.log("OrbePastas: abrir com mola: " + hooked + " gancho(s)");
    }
}

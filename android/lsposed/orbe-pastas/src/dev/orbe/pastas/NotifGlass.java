package dev.orbe.pastas;

import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;

/**
 * Notificações em cartões de vidro (estilo ColorOS 17). O Axion já tem um fundo
 * desfocado para os cartões (shouldUseAxBlurBackground / mAxBlur), mas deixa
 * desligado; aqui ligamos e deixamos a cor do cartão translúcida.
 */
final class NotifGlass {
    static void install(ClassLoader cl) {
        Class<?> act = XposedHelpers.findClass(
                "com.android.systemui.statusbar.notification.row.ActivatableNotificationView", cl);
        XposedHelpers.findAndHookMethod(act, "shouldUseAxBlurBackground", new XC_MethodHook() {
            @Override protected void afterHookedMethod(MethodHookParam p) {
                if (Prefs.notifGlass()) p.setResult(true);
            }
        });
        // cor do cartão: mantém o tom, tira opacidade
        XposedHelpers.findAndHookMethod(act, "calculateBgColor", boolean.class, boolean.class, new XC_MethodHook() {
            @Override protected void afterHookedMethod(MethodHookParam p) {
                if (!Prefs.notifGlass() || !(p.getResult() instanceof Integer)) return;
                int c = (Integer) p.getResult();
                int a = Math.round(Prefs.qsGlassOpacity() * 2.55f);
                p.setResult((Math.min((c >>> 24) & 0xFF, a) << 24) | (c & 0xFFFFFF));
            }
        });
        XposedBridge.log("OrbePastas: notificações de vidro prontas");
    }
}

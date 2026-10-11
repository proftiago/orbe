package dev.orbe.pastas;

import android.content.Context;
import android.content.Intent;

import java.lang.reflect.Proxy;

import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;

/**
 * Tocar no cartão de música da Central de Controle abre o player do Orbe (estilo
 * iPhone) em vez do app. O cartão chama session.getOnClick(); devolvemos uma
 * função nossa que recolhe a Central e abre o PlayerActivity.
 */
final class QsPlayer {
    static void install(ClassLoader cl) {
        Class<?> fn1 = XposedHelpers.findClass("kotlin.jvm.functions.Function1", cl);
        Object unit = XposedHelpers.getStaticObjectField(XposedHelpers.findClass("kotlin.Unit", cl), "INSTANCE");
        XC_MethodHook hook = new XC_MethodHook() {
            @Override protected void afterHookedMethod(MethodHookParam p) {
                if (!Prefs.qsPlayer()) return;
                p.setResult(Proxy.newProxyInstance(cl, new Class<?>[]{fn1}, (proxy, m, args) -> {
                    if (!"invoke".equals(m.getName())) {
                        if ("hashCode".equals(m.getName())) return System.identityHashCode(proxy);
                        if ("equals".equals(m.getName())) return proxy == args[0];
                        return "OrbePlayerClick";
                    }
                    openPlayer();
                    return unit;
                }));
            }
        };
        for (String c : new String[]{
                "com.android.systemui.media.remedia.domain.interactor.MediaInteractorImpl$toMediaSessionModel$1",
                "com.android.systemui.qs.ax.shared.model.AxMediaSessionModel"}) {
            try {
                XposedHelpers.findAndHookMethod(XposedHelpers.findClass(c, cl), "getOnClick", hook);
            } catch (Throwable t) { XposedBridge.log("OrbePastas: player (" + c + "): " + t); }
        }
        // Cartão sem música tocando ("No media playing"): também abre o player
        try {
            XposedHelpers.findAndHookMethod(XposedHelpers.findClass("com.android.systemui.qs.ax.ui.viewmodel.AxMediaViewModel", cl),
                    "openLastMediaApp", XposedHelpers.findClass("com.android.systemui.animation.Expandable", cl), new XC_MethodHook() {
                        @Override protected void beforeHookedMethod(MethodHookParam p) {
                            if (!Prefs.qsPlayer()) return;
                            openPlayer();
                            p.setResult(null);
                        }
                    });
        } catch (Throwable t) { XposedBridge.log("OrbePastas: player (sem música): " + t); }
        XposedBridge.log("OrbePastas: player da central pronto");
    }

    private static void openPlayer() {
        XposedBridge.log("OrbePastas: abrindo o player");
        try {
            Context ctx = android.app.AndroidAppHelper.currentApplication();
            Object sbm = ctx.getSystemService("statusbar");
            try { sbm.getClass().getMethod("collapsePanels").invoke(sbm); } catch (Throwable ignored) { }
            Intent i = new Intent().setClassName("dev.orbe.pastas", "dev.orbe.pastas.PlayerActivity")
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK | Intent.FLAG_ACTIVITY_NO_ANIMATION);
            ctx.startActivity(i);
        } catch (Throwable t) {
            XposedBridge.log("OrbePastas: abrir player: " + t);
        }
    }
}

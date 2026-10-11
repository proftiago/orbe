package dev.orbe.pastas;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.PowerManager;

import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;

/**
 * Menu de desligar estilo iPhone (ideia do PenguinOS): segurar o botão de ligar
 * (ou o botão de desligar da Central) abre a PowerActivity do Orbe no lugar do
 * menu do Axion. Desligar/reiniciar são feitos AQUI, na interface do sistema, que
 * já tem a permissão; o app só pede, por um aviso que exige a permissão de
 * assinatura do Orbe (nenhum outro app consegue desligar o celular por aqui).
 */
final class PowerMenu {
    static final String ACTION = "dev.orbe.POWER";
    static final String PERMISSION = "dev.orbe.pastas.permission.POWER";
    private static boolean registered;

    static void install(ClassLoader cl) {
        Class<?> impl = XposedHelpers.findClass("com.android.systemui.globalactions.GlobalActionsImpl", cl);
        Class<?> lite = XposedHelpers.findClass("com.android.systemui.globalactions.GlobalActionsDialogLite", cl);

        // segurar o botão de ligar
        XposedBridge.hookAllMethods(impl, "showGlobalActions", new XC_MethodHook() {
            @Override protected void beforeHookedMethod(MethodHookParam p) {
                if (!Prefs.powerIos()) return;
                Context c = (Context) XposedHelpers.getObjectField(p.thisObject, "mContext");
                if (!open(c)) return;
                // avisa o sistema que o menu abriu; senão ele mostra o menu antigo depois de 5 s
                Object mgr = p.args.length > 0 ? p.args[0] : null;
                try {
                    if (mgr != null) {
                        XposedHelpers.callMethod(mgr, "onGlobalActionsShown");
                        XposedHelpers.callMethod(mgr, "onGlobalActionsHidden");
                    }
                } catch (Throwable ignored) { }
                p.setResult(null);
            }
        });
        // botão de desligar da Central (chama o diálogo direto)
        XposedBridge.hookAllMethods(lite, "showOrHideDialog", new XC_MethodHook() {
            @Override protected void beforeHookedMethod(MethodHookParam p) {
                if (!Prefs.powerIos()) return;
                Context c = (Context) XposedHelpers.getObjectField(p.thisObject, "mContext");
                if (open(c)) p.setResult(null);
            }
        });
        XposedBridge.log("OrbePastas: menu de desligar pronto");
    }

    private static boolean open(Context c) {
        try {
            listen(c);
            // fecha a Central, se estiver aberta
            try { c.sendBroadcast(new Intent(Intent.ACTION_CLOSE_SYSTEM_DIALOGS)); } catch (Throwable ignored) { }
            Intent i = new Intent().setClassName(Prefs.BuildInfo.PACKAGE, Prefs.BuildInfo.PACKAGE + ".PowerActivity")
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK | Intent.FLAG_ACTIVITY_NO_ANIMATION);
            XposedHelpers.callMethod(c, "startActivityAsUser", i, android.os.Process.myUserHandle());
            return true;
        } catch (Throwable t) {
            XposedBridge.log("OrbePastas: menu de desligar: " + t);
            return false;                                  // deixa o menu do Axion abrir
        }
    }

    /** Recebe "desligar"/"reiniciar" do app (só de quem tem a permissão de assinatura do Orbe). */
    private static synchronized void listen(Context c) {
        if (registered) return;
        registered = true;
        BroadcastReceiver rx = new BroadcastReceiver() {
            @Override public void onReceive(Context ctx, Intent i) {
                PowerManager pm = ctx.getSystemService(PowerManager.class);
                String a = i.getStringExtra("acao");
                XposedBridge.log("OrbePastas: energia: " + a);
                try {
                    if ("reiniciar".equals(a)) pm.reboot(null);
                    else if ("desligar".equals(a)) XposedHelpers.callMethod(pm, "shutdown", false, "userrequested", false);
                } catch (Throwable t) {
                    XposedBridge.log("OrbePastas: energia falhou: " + t);
                }
            }
        };
        c.getApplicationContext().registerReceiver(rx, new IntentFilter(ACTION), PERMISSION, null, Context.RECEIVER_EXPORTED);
    }
}

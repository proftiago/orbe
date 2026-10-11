package dev.orbe.pastas;

import android.view.View;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;
import de.robv.android.xposed.callbacks.XC_LoadPackage.LoadPackageParam;

/**
 * Orbe Pastas: no lugar da pasta pequena do Launcher3 (Axion), abre uma pasta
 * em tela cheia com o fundo desfocado e o nome no topo (estilo HyperOS/ColorOS).
 *
 * O gancho fica em Folder.animateOpen(): quando o launcher vai abrir uma pasta,
 * mostramos a nossa tela (OrbeFolder) e pulamos a original. Segurar um app na
 * nossa tela abre a pasta original, para arrastar, reorganizar e renomear.
 */
public class Hook implements IXposedHookLoadPackage {
    static final String LAUNCHER = "com.android.launcher3";
    static final int CONTAINER_ALL_APPS = -104;

    @Override
    public void handleLoadPackage(LoadPackageParam lp) {
        if ("com.android.systemui".equals(lp.packageName)) {
            try { QsGlass.install(lp.classLoader); } catch (Throwable t) { XposedBridge.log("OrbePastas: central: " + t); }
            try { NotifGlass.install(lp.classLoader); } catch (Throwable t) { XposedBridge.log("OrbePastas: notificações: " + t); }
            try { QsPlayer.install(lp.classLoader); } catch (Throwable t) { XposedBridge.log("OrbePastas: player: " + t); }
            try { LockWidgets.install(lp.classLoader); } catch (Throwable t) { XposedBridge.log("OrbePastas: widgets do bloqueio: " + t); }
            try { PowerMenu.install(lp.classLoader); } catch (Throwable t) { XposedBridge.log("OrbePastas: menu de desligar: " + t); }
            return;
        }
        if (!LAUNCHER.equals(lp.packageName)) return;
        try {
            Class<?> folderCls = XposedHelpers.findClass("com.android.launcher3.folder.Folder", lp.classLoader);
            XposedHelpers.findAndHookMethod(folderCls, "animateOpen", new XC_MethodHook() {
                @Override
                protected void beforeHookedMethod(MethodHookParam param) {
                    if (OrbeFolder.bypass) return;          // edição: pasta original
                    Object folder = param.thisObject;
                    try {
                        Object info = XposedHelpers.getObjectField(folder, "mInfo");
                        // Pastas da gaveta de apps do Axion ficam com o visual original
                        if (XposedHelpers.getIntField(info, "container") == CONTAINER_ALL_APPS) return;
                        View icon = (View) XposedHelpers.getObjectField(folder, "mFolderIcon");
                        if (icon == null || !icon.isAttachedToWindow()) return;
                        if (OrbeFolder.show(folder, info, icon)) param.setResult(null);
                    } catch (Throwable t) {
                        XposedBridge.log("OrbePastas: " + t);   // em caso de erro, abre a original
                    }
                }
            });
            // Botão Home (ou gesto) com a pasta aberta: fecha com animação;
            // saiu do launcher (abriu um app): fecha sem animação
            Class<?> launcherCls = XposedHelpers.findClass("com.android.launcher3.Launcher", lp.classLoader);
            XposedHelpers.findAndHookMethod(launcherCls, "onNewIntent", android.content.Intent.class, new XC_MethodHook() {
                @Override protected void beforeHookedMethod(MethodHookParam param) { OrbeFolder.dismiss(true); }
            });
            XposedHelpers.findAndHookMethod(launcherCls, "onStop", new XC_MethodHook() {
                @Override protected void afterHookedMethod(MethodHookParam param) { OrbeFolder.dismiss(false); }
            });
            // Voltar (botão ou gesto) com a nossa pasta aberta: fecha ela
            try {
                XposedHelpers.findAndHookMethod(launcherCls, "onBackPressed", new XC_MethodHook() {
                    @Override protected void beforeHookedMethod(MethodHookParam param) {
                        if (OrbeFolder.isOpen()) { OrbeFolder.dismiss(true); param.setResult(null); }
                    }
                });
            } catch (Throwable t) { XposedBridge.log("OrbePastas: voltar: " + t); }
            // Gesto de Home / qualquer "fechar tudo" do launcher também fecha a pasta
            try {
                Class<?> afv = XposedHelpers.findClass("com.android.launcher3.AbstractFloatingView", lp.classLoader);
                XC_MethodHook closeAll = new XC_MethodHook() {
                    @Override protected void beforeHookedMethod(MethodHookParam param) {
                        boolean anim = param.args.length > 1 && param.args[1] instanceof Boolean && (Boolean) param.args[1];
                        OrbeFolder.dismiss(anim);
                    }
                };
                for (java.lang.reflect.Method m : afv.getDeclaredMethods()) {
                    if (m.getName().startsWith("closeAllOpenViews") || m.getName().equals("closeOpenViews")) {
                        XposedBridge.hookMethod(m, closeAll);
                    }
                }
            } catch (Throwable t) { XposedBridge.log("OrbePastas: fechar tudo: " + t); }

            // Nome embaixo da pasta fechada: escondido (dá para ligar nos ajustes)
            try {
                Class<?> iconCls = XposedHelpers.findClass("com.android.launcher3.folder.FolderIcon", lp.classLoader);
                XposedHelpers.findAndHookMethod(iconCls, "shouldShowFolderName", new XC_MethodHook() {
                    @Override protected void afterHookedMethod(MethodHookParam param) {
                        if (!Prefs.showLabel()) param.setResult(false);
                    }
                });
            } catch (Throwable t) { XposedBridge.log("OrbePastas: nome: " + t); }

            // Pasta fechada com vidro: usa o desfoque de fundo do próprio Axion
            try { FolderGlass.install(lp.classLoader); } catch (Throwable t) { XposedBridge.log("OrbePastas: vidro: " + t); }

            // Abrir apps com mola (motor de animação do Axion)
            try { SpringOpen.install(lp.classLoader); } catch (Throwable t) { XposedBridge.log("OrbePastas: mola: " + t); }

            // Dock de vidro
            try { DockGlass.install(lp.classLoader); } catch (Throwable t) { XposedBridge.log("OrbePastas: dock: " + t); }

            // Proteção: ao voltar para a tela inicial sem pasta aberta, garante que
            // nenhum desfoque ficou ligado (desfoque esquecido = GPU trabalhando à toa)
            XposedHelpers.findAndHookMethod(launcherCls, "onResume", new XC_MethodHook() {
                @Override protected void afterHookedMethod(MethodHookParam param) {
                    android.app.Activity a = (android.app.Activity) param.thisObject;
                    OrbeFolder.clearIfIdle(a);
                    if (Prefs.refresh()) Settings.apply(a);   // ajustes mudaram no app
                }
            });
            XposedBridge.log("OrbePastas: pronto no launcher");
        } catch (Throwable t) {
            XposedBridge.log("OrbePastas: não achei a pasta do launcher: " + t);
        }
    }
}

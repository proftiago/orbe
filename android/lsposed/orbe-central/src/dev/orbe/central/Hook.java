package dev.orbe.central;

import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;
import de.robv.android.xposed.callbacks.XC_LoadPackage;

/** Passo 1: só entra na área dos QS tiles (QSFragmentCompose) e põe uma camada nossa, vazia, por cima.
 *  Qualquer erro aqui é capturado e só registrado: o SystemUI segue normal. */
public class Hook implements IXposedHookLoadPackage {
    static final String TAG = "OrbeCentral: ";
    static volatile FrameLayout layer;
    static volatile float expansion;

    @Override public void handleLoadPackage(XC_LoadPackage.LoadPackageParam lp) {
        if (!"com.android.systemui".equals(lp.packageName)) return;
        try {
            Class<?> qs = XposedHelpers.findClass("com.android.systemui.qs.composefragment.QSFragmentCompose", lp.classLoader);
            XposedBridge.hookAllMethods(qs, "onCreateView", new XC_MethodHook() {
                @Override protected void afterHookedMethod(MethodHookParam p) {
                    try {
                        View orig = (View) p.getResult();
                        if (orig == null) return;
                        FrameLayout wrap = new FrameLayout(orig.getContext());
                        wrap.setClipChildren(false);
                        wrap.addView(orig, new FrameLayout.LayoutParams(-1, -1));
                        FrameLayout l = new FrameLayout(orig.getContext());
                        l.setClickable(false);
                        wrap.addView(l, new FrameLayout.LayoutParams(-1, -1));
                        layer = l;
                        p.setResult(wrap);
                        XposedBridge.log(TAG + "camada criada");
                    } catch (Throwable t) {
                        XposedBridge.log(TAG + "onCreateView falhou: " + t);
                    }
                }
            });
            XposedBridge.hookAllMethods(qs, "setQsExpansion", new XC_MethodHook() {
                @Override protected void afterHookedMethod(MethodHookParam p) {
                    try {
                        float e = (float) p.args[0];
                        if (Math.abs(e - expansion) > 0.25f || e == 0f || e == 1f) XposedBridge.log(TAG + "expansão " + e);
                        expansion = e;
                    } catch (Throwable ignored) {
                    }
                }
            });
            XposedBridge.log(TAG + "ganchos prontos");
        } catch (Throwable t) {
            XposedBridge.log(TAG + "não achei a cortina em Compose: " + t);
        }
    }
}

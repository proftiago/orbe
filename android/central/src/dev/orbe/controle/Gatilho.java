package dev.orbe.controle;

import android.accessibilityservice.AccessibilityService;
import android.content.res.Configuration;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.View;
import android.view.WindowManager;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityWindowInfo;

/** Serviço de acessibilidade só para o gesto: uma faixa invisível por cima da barra de status,
 *  do lado direito. Puxar dali para baixo abre a Central (acompanhando o dedo); o lado
 *  esquerdo continua abrindo as notificações do sistema. Não lê o conteúdo das telas. */
public final class Gatilho extends AccessibilityService {
    static Gatilho instance;
    private WindowManager wm;
    private View strip;
    private WindowManager.LayoutParams slp;
    private Painel painel;
    private boolean stripShown;
    /** O sistema rouba as puxadas que começam na barra de status (e abre a cortina dele).
     *  Quando o dedo desceu do canto direito, trocamos a cortina pelo nosso painel. */
    private long rightPullAt;

    int statusBar() {
        int id = getResources().getIdentifier("status_bar_height", "dimen", "android");
        return id > 0 ? getResources().getDimensionPixelSize(id) : Ui.dp(28);
    }

    @Override protected void onServiceConnected() {
        instance = this;
        Ui.init(this);
        wm = getSystemService(WindowManager.class);
        painel = new Painel(this, wm);
        new Thread(() -> Su.fast("true")).start();     // abre o terminal com root antes do primeiro gesto
        strip = new View(this);
        strip.setOnTouchListener(new View.OnTouchListener() {
            float y0;
            boolean drag;
            VelocityTracker vt;

            @Override public boolean onTouch(View v, MotionEvent e) {
                if (vt == null) vt = VelocityTracker.obtain();
                vt.addMovement(e);
                switch (e.getActionMasked()) {
                    case MotionEvent.ACTION_DOWN:
                        y0 = e.getRawY();
                        drag = false;
                        rightPullAt = System.currentTimeMillis();
                        // Segura a cortina do sistema por um instante (o desbloqueio vai no mesmo comando,
                        // então volta sozinho mesmo se o app fechar). Em segundo plano no terminal.
                        Su.fast("(cmd statusbar send-disable-flag statusbar-expansion; sleep 1.5; cmd statusbar send-disable-flag none) &");
                        break;
                    case MotionEvent.ACTION_MOVE: {
                        float dy = e.getRawY() - y0;
                        if (!drag && dy > Ui.dp(8)) drag = true;
                        if (drag) painel.drag(dy);
                        break;
                    }
                    case MotionEvent.ACTION_UP:
                    case MotionEvent.ACTION_CANCEL: {
                        vt.computeCurrentVelocity(1000);
                        float vy = vt.getYVelocity();
                        vt.recycle();
                        vt = null;
                        if (e.getActionMasked() == MotionEvent.ACTION_CANCEL) {
                            // O sistema roubou o gesto: abre a Central direto e vigia a cortina dele
                            if (!drag && e.getRawY() - y0 < Ui.dp(4)) break;
                            painel.open();
                            rightPullAt = System.currentTimeMillis();
                            sweepShade(0);
                        } else {
                            rightPullAt = 0;
                            if (drag) painel.release(vy);
                        }
                        break;
                    }
                }
                return true;
            }
        });
        int w = Math.round(getResources().getDisplayMetrics().widthPixels * 0.42f);
        slp = new WindowManager.LayoutParams(w, statusBar() + Ui.dp(4), WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS, PixelFormat.TRANSLUCENT);
        slp.gravity = Gravity.TOP | Gravity.END;
        slp.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS;
        slp.setFitInsetsTypes(0);
        updateStrip();
    }

    /** A faixa só existe quando a barra de status está à mostra, em pé e sem a cortina aberta:
     *  assim não rouba toques de jogos e vídeos em tela cheia. */
    private void updateStrip() {
        boolean want = getResources().getConfiguration().orientation == Configuration.ORIENTATION_PORTRAIT
            && statusBarVisible();   // com o painel aberto ela fica por baixo dele (não pode sair no meio do gesto)
        if (want == stripShown) return;
        stripShown = want;
        try {
            if (want) wm.addView(strip, slp);
            else wm.removeView(strip);
        } catch (Exception ignored) {
        }
    }

    /** Cortina do sistema aberta logo depois de uma puxada no canto direito: fecha e abre a Central. */
    private void checkShade() {
        if (rightPullAt == 0 || System.currentTimeMillis() - rightPullAt > 2500) return;
        if (!shadeOpen()) return;
        closeShade();
        if (!painel.isOpen()) painel.open();
    }

    private void closeShade() {
        performGlobalAction(GLOBAL_ACTION_DISMISS_NOTIFICATION_SHADE);
        Su.fast("cmd statusbar collapse");
    }

    /** Durante 2 s depois do gesto, fecha a cortina do sistema se ela escapar (o dedo ainda pode estar puxando). */
    private void sweepShade(int n) {
        if (n > 13) { rightPullAt = 0; return; }
        if (shadeOpen()) closeShade();
        strip.postDelayed(() -> sweepShade(n + 1), 150);
    }

    private boolean shadeOpen() {
        try {
            int sh = getResources().getDisplayMetrics().heightPixels;
            Rect r = new Rect();
            for (AccessibilityWindowInfo w : getWindows()) {
                if (w.getType() != AccessibilityWindowInfo.TYPE_SYSTEM) continue;
                w.getBoundsInScreen(r);
                if (r.top <= 0 && r.height() > sh / 3) return true;
            }
        } catch (Exception ignored) {
        }
        return false;
    }

    private boolean statusBarVisible() {
        try {
            int sh = getResources().getDisplayMetrics().heightPixels;
            boolean bar = false;
            Rect r = new Rect();
            for (AccessibilityWindowInfo w : getWindows()) {
                if (w.getType() != AccessibilityWindowInfo.TYPE_SYSTEM) continue;
                w.getBoundsInScreen(r);
                if (r.top <= 0 && r.height() > sh / 2) return false;     // cortina de notificações aberta
                if (r.top <= 0 && r.height() <= statusBar() * 2) bar = true;
            }
            return bar;
        } catch (Exception e) {
            return true;
        }
    }

    @Override public void onAccessibilityEvent(AccessibilityEvent e) {
        if (e.getEventType() == AccessibilityEvent.TYPE_WINDOWS_CHANGED
            || e.getEventType() == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) { checkShade(); updateStrip(); }
    }

    @Override public void onConfigurationChanged(Configuration c) {
        super.onConfigurationChanged(c);
        if (painel != null && painel.isOpen()) painel.remove();
        updateStrip();
    }

    void openPanel() { if (painel != null) painel.open(); }

    @Override public void onInterrupt() { }

    @Override public void onDestroy() {
        instance = null;
        if (painel != null) painel.remove();
        if (stripShown) try { wm.removeView(strip); } catch (Exception ignored) { }
        super.onDestroy();
    }
}

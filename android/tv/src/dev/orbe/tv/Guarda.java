package dev.orbe.tv;

import android.accessibilityservice.AccessibilityService;
import android.content.Intent;
import android.view.KeyEvent;
import android.view.accessibility.AccessibilityEvent;

// O Google TV insiste em abrir a própria tela inicial no botão Home.
// Quando ela aparece, abrimos a Orbe TV por cima (mesma ideia do Projectivy).
public class Guarda extends AccessibilityService {
    static final String[] LAUNCHERS = { "com.google.android.tvlauncher", "com.google.android.apps.tv.launcherx" };
    long ultimo;

    @Override public void onAccessibilityEvent(AccessibilityEvent e) {
        if (e.getEventType() != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED || e.getPackageName() == null) return;
        String p = e.getPackageName().toString();
        for (String l : LAUNCHERS) {
            if (!l.equals(p)) continue;
            long agora = System.currentTimeMillis();
            if (agora - ultimo < 700) return;
            ultimo = agora;
            Intent i = new Intent(this, Home.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT);
            startActivity(i);
            return;
        }
    }

    // Botão Home do controle: abre a Orbe TV direto (sem a tela do Google TV piscar antes)
    @Override protected boolean onKeyEvent(KeyEvent e) {
        if (e.getKeyCode() != KeyEvent.KEYCODE_HOME) return false;
        if (e.getAction() == KeyEvent.ACTION_UP && !e.isCanceled() && !e.isLongPress()) abrir();
        return true;
    }

    void abrir() {
        ultimo = System.currentTimeMillis();
        startActivity(new Intent(this, Home.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT));
    }

    @Override public void onInterrupt() {}
}

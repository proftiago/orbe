package dev.orbe.controle;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.provider.Settings;
import android.view.Gravity;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Tela do app: diz se o gesto está ligado e deixa abrir a Central para testar. */
public final class Inicio extends Activity {
    @Override protected void onResume() {
        super.onResume();
        Ui.init(this);
        // "abrir": abre a Central direto (usado para testar pelo cabo)
        if (getIntent().getBooleanExtra("abrir", false) && Gatilho.instance != null) {
            getIntent().removeExtra("abrir");
            finish();
            Gatilho.instance.openPanel();
            return;
        }
        LinearLayout l = new LinearLayout(this);
        l.setOrientation(LinearLayout.VERTICAL);
        l.setGravity(Gravity.CENTER_HORIZONTAL);
        l.setPadding(Ui.dp(28), Ui.dp(90), Ui.dp(28), Ui.dp(28));
        l.setBackgroundColor(0xFF0B0D16);
        l.addView(Ui.text(this, "Orbe Central", 30, Ui.WHITE, 700));
        boolean on = Gatilho.instance != null;
        TextView t = Ui.text(this, on
            ? (Ui.t("Desligado").equals("Off") ? "Pull down from the top-right corner to open it." : "Puxe o canto direito do topo para baixo para abrir.")
            : (Ui.t("Desligado").equals("Off") ? "Turn on Orbe Central in Accessibility." : "Ligue o Orbe Central em Acessibilidade."), 16, 0xCCFFFFFF, 400);
        t.setGravity(Gravity.CENTER);
        t.setPadding(0, Ui.dp(14), 0, Ui.dp(28));
        l.addView(t);
        TextView b = Ui.text(this, on ? (Ui.t("Desligado").equals("Off") ? "Open now" : "Abrir agora")
            : (Ui.t("Desligado").equals("Off") ? "Accessibility" : "Acessibilidade"), 16, 0xFF0B0D16, 600);
        b.setGravity(Gravity.CENTER);
        b.setBackground(Ui.rounded(Ui.WHITE, 24));
        b.setOnClickListener(v -> {
            if (Gatilho.instance != null) { finish(); Gatilho.instance.openPanel(); }
            else startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS));
        });
        l.addView(b, new LinearLayout.LayoutParams(Ui.dp(200), Ui.dp(48)));
        setContentView(l);
    }
}

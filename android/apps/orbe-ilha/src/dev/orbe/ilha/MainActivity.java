package dev.orbe.ilha;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Intent;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.provider.Settings;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.WindowInsets;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

/** Tela do app: mostra se a ilha está ligada, atalhos para as permissões e testes. */
public class MainActivity extends Activity {
    private float dp;
    private LinearLayout col;

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        dp = getResources().getDisplayMetrics().density;
        getWindow().setStatusBarColor(0xFF000000);
        getWindow().setNavigationBarColor(0xFF000000);
        ScrollView sv = new ScrollView(this);
        sv.setBackgroundColor(0xFF000000);
        col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        sv.addView(col);
        sv.setOnApplyWindowInsetsListener((v, ins) -> {
            android.graphics.Insets i = ins.getInsets(WindowInsets.Type.systemBars());
            col.setPadding(px(18), i.top + px(64), px(18), i.bottom + px(24));
            return WindowInsets.CONSUMED;
        });
        setContentView(sv);
    }

    @Override protected void onResume() {
        super.onResume();
        build();
    }

    private void build() {
        col.removeAllViews();
        col.addView(text("Orbe Ilha", 30, 0xFFFFFFFF, true));
        TextView sub = text("Música, carregador, notificações, chamadas e timers em volta da câmera.", 14, 0xFF8A8A8E, false);
        sub.setPadding(0, px(4), 0, px(20));
        col.addView(sub);

        boolean a11y = enabled(Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES, IslandService.class);
        boolean notif = enabled("enabled_notification_listeners", NotifService.class);
        col.addView(row(a11y ? "✓  Ilha ligada" : "Ligar a ilha",
                "Acessibilidade › Orbe Ilha (permite desenhar em cima da barra de status)",
                a11y, () -> startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))));
        col.addView(row(notif ? "✓  Lendo notificações" : "Permitir notificações",
                "Para mostrar música, chamadas, timers e mensagens",
                notif, () -> startActivity(new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))));

        TextView t = text("TESTAR", 12.5f, 0xFF8A8A8E, true);
        t.setPadding(px(6), px(24), 0, px(8));
        col.addView(t);
        col.addView(row("Aviso de mensagem", "Mostra um aviso de exemplo na ilha", true, () -> test("aviso")));
        col.addView(row("Carregador", "Mostra a animação de carregando", true, () -> test("carregador")));

        TextView tips = text("Na ilha: toque para abrir · segure para expandir · deslize para cima para recolher.", 13, 0xFF8A8A8E, false);
        tips.setGravity(Gravity.CENTER);
        tips.setPadding(px(8), px(24), px(8), 0);
        col.addView(tips);
    }

    private void test(String what) {
        sendBroadcast(new Intent("dev.orbe.ilha.TESTE").setPackage(getPackageName()).putExtra("o", what));
        moveTaskToBack(true);      // volta para a tela de antes, para ver a ilha
    }

    private boolean enabled(String key, Class<?> cls) {
        String v = Settings.Secure.getString(getContentResolver(), key);
        return v != null && v.contains(new ComponentName(this, cls).flattenToString());
    }

    private LinearLayout row(String title, String hint, boolean ok, Runnable r) {
        LinearLayout v = new LinearLayout(this);
        v.setOrientation(LinearLayout.VERTICAL);
        v.setPadding(px(16), px(14), px(16), px(14));
        GradientDrawable g = new GradientDrawable();
        g.setColor(0xFF141416);
        g.setCornerRadius(px(20));
        v.setBackground(g);
        v.addView(text(title, 16, ok ? 0xFFFFFFFF : 0xFFFF9F0A, true));
        TextView h = text(hint, 12.5f, 0xFF8A8A8E, false);
        h.setPadding(0, px(3), 0, 0);
        v.addView(h);
        v.setOnClickListener(x -> r.run());
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(-1, -2);
        lp.bottomMargin = px(8);
        v.setLayoutParams(lp);
        return v;
    }

    private TextView text(String s, float sp, int color, boolean bold) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTextColor(color);
        if (bold) t.setTypeface(Typeface.create(Typeface.DEFAULT, 600, false));
        return t;
    }

    private int px(float v) { return Math.round(v * dp); }
}

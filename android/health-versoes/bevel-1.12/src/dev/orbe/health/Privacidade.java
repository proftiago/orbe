package dev.orbe.health;

import android.app.Activity;
import android.graphics.Color;
import android.os.Bundle;
import android.widget.ScrollView;
import android.widget.TextView;

// Tela que o Health Connect abre em "Como este app usa seus dados".
// Sem ela o sistema não libera as permissões de saúde.
public class Privacidade extends Activity {
    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        int d = Math.round(getResources().getDisplayMetrics().density);
        ScrollView rol = new ScrollView(this);
        rol.setBackgroundColor(0xFF06141A);
        TextView t = new TextView(this);
        t.setTextColor(Color.WHITE);
        t.setTextSize(15);
        t.setLineSpacing(0, 1.25f);
        t.setPadding(24 * d, 48 * d, 24 * d, 48 * d);
        t.setText(I18n.t("Orbe Health · como seus dados são usados\n\n")
            + I18n.t("O Orbe Health lê do Health Connect os seus dados de sono, batimentos, variabilidade cardíaca, ")
            + I18n.t("oxigênio, respiração, temperatura da pele, passos, distância, calorias, exercícios, VO₂ máx e peso.\n\n")
            + I18n.t("Eles são usados só para calcular as suas notas de recuperação, esforço e sono e explicar o seu dia.\n\n")
            + I18n.t("Os dados ficam no celular. Quando a análise por IA estiver ligada, apenas um resumo com os números ")
            + I18n.t("do dia (sem nome nem identificação) é enviado à IA para gerar o texto.\n\n")
            + I18n.t("O app não escreve nada no Health Connect e não compartilha seus dados com mais ninguém. ")
            + I18n.t("Você pode tirar o acesso a qualquer momento em Configurações → Health Connect."));
        rol.addView(t);
        setContentView(rol);
    }
}

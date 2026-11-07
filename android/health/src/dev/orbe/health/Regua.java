package dev.orbe.health;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.util.Locale;

// Seletor de arrastar: uma linha com marcas e o valor grande em cima. Serve para quantidades
// (copos de café, dias na semana) e para horários. Vibra de leve a cada passo.
class Regua extends View {
    interface Formato { String de(int valor); }

    final int min, max, passo;
    final Formato formato;
    int valor;
    final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

    Regua(Context c, int min, int max, int passo, int valor, Formato formato) {
        super(c);
        this.min = min;
        this.max = max;
        this.passo = passo;
        this.formato = formato;
        this.valor = limitar(valor);
        setFocusable(true);
        setContentDescription(formato.de(this.valor));
    }

    // Horário do dia, em minutos desde a meia-noite
    static Regua horario(Context c, int minutos, int passo) {
        return new Regua(c, 0, 1440 - passo, passo, minutos, Regua::hhmm);
    }

    static String hhmm(int m) { return String.format(Locale.ROOT, "%02d:%02d", m / 60, m % 60); }

    static int minutos(java.time.LocalTime t) { return t.getHour() * 60 + t.getMinute(); }

    int limitar(int v) {
        int n = min + Math.round((v - min) / (float) passo) * passo;
        return Math.max(min, Math.min(max, n));
    }

    float dp(float x) { return x * getResources().getDisplayMetrics().density; }
    float margem() { return dp(16); }

    @Override
    protected void onMeasure(int w, int h) {
        setMeasuredDimension(MeasureSpec.getSize(w), Math.round(dp(118)));
    }

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        int a = e.getActionMasked();
        if (a == MotionEvent.ACTION_DOWN || a == MotionEvent.ACTION_MOVE) {
            // o arraste é da régua, não da rolagem nem da troca de abas
            if (getParent() != null) getParent().requestDisallowInterceptTouchEvent(true);
            float fr = (e.getX() - margem()) / Math.max(1, getWidth() - 2 * margem());
            int novo = limitar(Math.round(min + Math.max(0, Math.min(1, fr)) * (max - min)));
            if (novo != valor) {
                valor = novo;
                performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK);
                setContentDescription(formato.de(valor));
                invalidate();
            }
            return true;
        }
        if (a == MotionEvent.ACTION_UP) performClick();
        return true;
    }

    @Override
    public boolean performClick() { return super.performClick(); }

    @Override
    protected void onDraw(Canvas c) {
        float w = getWidth(), m = margem(), y = dp(78), largura = w - 2 * m;
        float x = m + largura * (valor - min) / Math.max(1, max - min);

        // valor em cima
        p.setStyle(Paint.Style.FILL);
        p.setTextAlign(Paint.Align.CENTER);
        p.setTypeface(Tema.fNumeroM);
        p.setTextSize(dp(40));
        p.setColor(Tema.texto);
        c.drawText(formato.de(valor), w / 2, dp(46), p);

        // marcas: no máximo umas 24, para não virar um borrão nos horários
        int passos = (max - min) / passo, cada = 1;
        while (passos / cada > 24) cada++;
        for (int i = 0; i <= passos; i += cada) {
            float tx = m + largura * i / Math.max(1, passos);
            p.setColor(tx <= x ? Tema.texto : Tema.texto3);
            c.drawRect(tx - dp(0.75f), y - dp(6), tx + dp(0.75f), y + dp(6), p);
        }
        // a linha: preenchida até o valor
        p.setColor(Tema.trilho);
        c.drawRoundRect(m, y - dp(2), m + largura, y + dp(2), dp(2), dp(2), p);
        p.setColor(Tema.texto);
        c.drawRoundRect(m, y - dp(2), x, y + dp(2), dp(2), dp(2), p);
        // o botão de arrastar
        c.drawCircle(x, y, dp(11), p);
        p.setColor(Tema.fundo);
        c.drawCircle(x, y, dp(4), p);

        // limites
        p.setTypeface(Tema.fNormal);
        p.setTextSize(dp(11));
        p.setColor(Tema.texto3);
        p.setTextAlign(Paint.Align.LEFT);
        c.drawText(formato.de(min), m - dp(4), dp(108), p);
        p.setTextAlign(Paint.Align.RIGHT);
        c.drawText(formato.de(max), m + largura + dp(4), dp(108), p);
    }

    // Janela com uma ou mais réguas; rotulos[i] pode ser null
    static void dialogo(Health h, String titulo, String[] rotulos, Regua[] reguas, Runnable ok) {
        dialogo(h, titulo, rotulos, reguas, ok, null, null);
    }

    static void dialogo(Health h, String titulo, String[] rotulos, Regua[] reguas, Runnable ok, String outro, Runnable aoOutro) {
        LinearLayout l = new LinearLayout(h);
        l.setOrientation(LinearLayout.VERTICAL);
        l.setPadding(14 * h.d, 6 * h.d, 14 * h.d, 0);
        for (int i = 0; i < reguas.length; i++) {
            if (rotulos != null && rotulos[i] != null) {
                TextView t = h.texto(rotulos[i], 14, Tema.texto2);
                t.setGravity(Gravity.CENTER);
                t.setPadding(0, i > 0 ? 14 * h.d : 0, 0, 0);
                l.addView(t);
            }
            l.addView(reguas[i], new LinearLayout.LayoutParams(-1, -2));
        }
        AlertDialog.Builder b = new AlertDialog.Builder(h).setTitle(titulo).setView(l)
            .setPositiveButton(I18n.t("Salvar"), (d, w) -> ok.run())
            .setNegativeButton(I18n.t("Cancelar"), null);
        if (outro != null) b.setNeutralButton(outro, (d, w) -> aoOutro.run());
        b.show();
    }
}

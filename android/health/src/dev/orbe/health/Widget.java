package dev.orbe.health;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.widget.RemoteViews;

// Widget da tela inicial: os três anéis (Esforço, Recuperação, Sono) e a
// energia. Widget não aceita View própria, então tudo é desenhado num bitmap.
// Os números vêm do último cálculo (app aberto ou rotina da manhã).
public class Widget extends AppWidgetProvider {

    // Guarda os números e redesenha todos os widgets
    static void atualizar(Context c, Dia d) {
        c.getSharedPreferences("widget", Context.MODE_PRIVATE).edit()
            .putInt("esf", d.esforco).putInt("rec", d.recuperacao).putInt("sono", d.sono).putInt("ene", d.energia)
            .putString("quando", Dia.hora(java.time.Instant.now())).apply();
        AppWidgetManager m = AppWidgetManager.getInstance(c);
        int[] ids = m.getAppWidgetIds(new ComponentName(c, Widget.class));
        if (ids.length > 0) new Widget().onUpdate(c, m, ids);
    }

    @Override
    public void onUpdate(Context c, AppWidgetManager m, int[] ids) {
        I18n.iniciar(c);
        Tema.iniciar(c);
        SharedPreferences p = c.getSharedPreferences("widget", Context.MODE_PRIVATE);
        RemoteViews v = new RemoteViews(c.getPackageName(), R.layout.widget);
        v.setImageViewBitmap(R.id.imagem, desenhar(c, p));
        Intent abrir = new Intent(c, Health.class).setFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        v.setOnClickPendingIntent(R.id.imagem, PendingIntent.getActivity(c, 0, abrir, PendingIntent.FLAG_IMMUTABLE));
        for (int id : ids) m.updateAppWidget(id, v);
    }

    static Bitmap desenhar(Context c, SharedPreferences p) {
        int w = 1000, h = 460;
        Bitmap b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        Canvas cv = new Canvas(b);
        Paint pt = new Paint(Paint.ANTI_ALIAS_FLAG);
        pt.setColor(Tema.cartao);
        cv.drawRoundRect(new RectF(0, 0, w, h), 64, 64, pt);
        String[] nomes = {I18n.t("Sono").toUpperCase(I18n.local), I18n.t("Recuperação").toUpperCase(I18n.local), I18n.t("Esforço").toUpperCase(I18n.local)};
        int[] cores = {Tema.SONO, Tema.corRecuperacao(p.getInt("rec", -1)), Tema.ESFORCO};
        int[] valores = {p.getInt("sono", -1), p.getInt("rec", -1), p.getInt("esf", -1)};
        float r = 92, esp = 24;
        for (int i = 0; i < 3; i++) {
            float cx = w / 6f * (1 + 2 * i), cy = 150;
            RectF o = new RectF(cx - r, cy - r, cx + r, cy + r);
            pt.setStyle(Paint.Style.STROKE);
            pt.setStrokeWidth(esp);
            pt.setStrokeCap(Paint.Cap.BUTT);
            pt.setColor(Tema.trilho);
            cv.drawArc(o, 0, 360, false, pt);
            if (valores[i] > 0) {
                pt.setColor(cores[i]);
                cv.drawArc(o, -90, 360f * valores[i] / 100f, false, pt);
            }
            pt.setStyle(Paint.Style.FILL);
            pt.setTextAlign(Paint.Align.CENTER);
            pt.setColor(Tema.texto);
            pt.setTypeface(Tema.fNumero);
            pt.setTextSize(72);
            cv.drawText(valores[i] < 0 ? "—" : i == 2 ? Dia.e21(valores[i]) : valores[i] + "%", cx, cy + 25, pt);
            pt.setTypeface(Tema.fSemi);
            pt.setTextSize(28);
            pt.setColor(Tema.texto2);
            cv.drawText(nomes[i], cx, cy + r + 58, pt);
        }
        // energia
        int ene = p.getInt("ene", -1);
        float y = 370;
        pt.setTextAlign(Paint.Align.LEFT);
        pt.setTextSize(32);
        pt.setColor(Tema.texto3);
        cv.drawText(I18n.t("Energia"), 60, y + 12, pt);
        RectF trilho = new RectF(220, y - 12, w - 190, y + 12);
        pt.setColor(Tema.trilho);
        cv.drawRoundRect(trilho, 12, 12, pt);
        if (ene > 0) {
            pt.setColor(Tema.ENERGIA);
            cv.drawRoundRect(new RectF(trilho.left, trilho.top, trilho.left + trilho.width() * ene / 100f, trilho.bottom), 12, 12, pt);
        }
        pt.setColor(Tema.texto);
        pt.setTextAlign(Paint.Align.RIGHT);
        pt.setTextSize(40);
        cv.drawText(ene < 0 ? "—" : ene + "%", w - 60, y + 14, pt);
        pt.setTextSize(24);
        pt.setColor(Tema.texto3);
        String q = p.getString("quando", null);
        if (q != null) cv.drawText(I18n.t("atualizado ") + q, w - 60, 52, pt);
        return b;
    }
}

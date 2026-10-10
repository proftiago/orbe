package dev.orbe.pastas;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.Context;
import android.content.Intent;
import android.provider.AlarmClock;
import android.widget.RemoteViews;

import java.util.Locale;

/**
 * Widget "Relógio Orbe": hora grande e fina (Comfortaa) e a data embaixo, como
 * o relógio da área de trabalho do Orbe no notebook. O TextClock se atualiza
 * sozinho (sem serviço rodando); tocar abre o app do Relógio.
 */
public class ClockWidget extends AppWidgetProvider {
    @Override
    public void onUpdate(Context ctx, AppWidgetManager mgr, int[] ids) {
        for (int id : ids) mgr.updateAppWidget(id, views(ctx));
    }

    static RemoteViews views(Context ctx) {
        RemoteViews v = new RemoteViews(ctx.getPackageName(), R.layout.widget_clock);
        // Data no formato do idioma do celular ("sábado, 10 de outubro" / "Saturday, October 10")
        boolean pt = Locale.getDefault().getLanguage().equals("pt");
        String date = pt ? "EEEE, d 'de' MMMM" : "EEEE, MMMM d";
        v.setCharSequence(R.id.clock_date, "setFormat12Hour", date);
        v.setCharSequence(R.id.clock_date, "setFormat24Hour", date);
        Intent open = new Intent(AlarmClock.ACTION_SHOW_ALARMS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        v.setOnClickPendingIntent(R.id.clock_root,
                PendingIntent.getActivity(ctx, 0, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT));
        return v;
    }
}

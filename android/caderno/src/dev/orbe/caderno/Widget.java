package dev.orbe.caderno;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.widget.RemoteViews;

// Widget da tela inicial: "+ Tarefa" (captura rápida), "Nota" e "Hoje".
public class Widget extends AppWidgetProvider {
    @Override
    public void onUpdate(Context ctx, AppWidgetManager m, int[] ids) {
        RemoteViews v = new RemoteViews(ctx.getPackageName(), R.layout.widget);
        v.setOnClickPendingIntent(R.id.tarefa, abrir(ctx, 1, "dev.orbe.caderno.CAPTURA", null));
        v.setOnClickPendingIntent(R.id.nota, abrir(ctx, 2, "dev.orbe.caderno.ABRIR", "caderno:/library/notes/new"));
        v.setOnClickPendingIntent(R.id.hoje, abrir(ctx, 3, "dev.orbe.caderno.ABRIR", "caderno:/today"));
        v.setOnClickPendingIntent(R.id.titulo, abrir(ctx, 4, "dev.orbe.caderno.ABRIR", "caderno:/today"));
        for (int id : ids) m.updateAppWidget(id, v);
    }

    static PendingIntent abrir(Context ctx, int cod, String acao, String dados) {
        Intent i = new Intent(acao).setClass(ctx, Caderno.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        if (dados != null) i.setData(Uri.parse(dados));
        return PendingIntent.getActivity(ctx, cod, i, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }
}

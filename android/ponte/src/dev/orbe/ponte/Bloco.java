package dev.orbe.ponte;

import android.app.PendingIntent;
import android.content.Intent;
import android.service.quicksettings.TileService;

// Botão do painel rápido "Enviar ao PC": manda o que está copiado. O Android
// só deixa ler a área de transferência com uma tela na frente, por isso abre
// a Ponte por um instante.
public class Bloco extends TileService {
    @Override
    public void onClick() {
        Intent i = new Intent(Ponte.ENVIAR_COPIADO).setClass(this, Ponte.class)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        startActivityAndCollapse(PendingIntent.getActivity(this, 0, i, PendingIntent.FLAG_IMMUTABLE));
    }
}

package dev.orbe.ponte;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

// Liga a ponte quando o celular liga (ou o app é atualizado).
public class Inicio extends BroadcastReceiver {
    @Override
    public void onReceive(Context c, Intent i) {
        if (!Rede.chave(c).isEmpty()) Servico.iniciar(c);
    }
}

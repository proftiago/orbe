package dev.orbe.icones;

/** Só existe para o pacote ser encontrado pelos launchers; abre e fecha. */
public class Info extends android.app.Activity {
    @Override protected void onCreate(android.os.Bundle b) {
        super.onCreate(b);
        android.widget.Toast.makeText(this, "Escolha \"Orbe Ícones\" nas configurações da tela inicial", android.widget.Toast.LENGTH_LONG).show();
        finish();
    }
}

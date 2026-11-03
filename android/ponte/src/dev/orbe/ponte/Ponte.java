package dev.orbe.ponte;

import android.Manifest;
import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.ComponentName;
import android.content.Intent;
import android.database.Cursor;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.provider.OpenableColumns;
import android.provider.Settings;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.Switch;
import android.widget.TextView;
import android.widget.Toast;

import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;

// Tela da Ponte: estado da conexão, enviar o que está copiado, enviar arquivo
// e ligar o envio de notificações. Também recebe "Compartilhar → Enviar ao
// PC" de qualquer app e a chave do "orbe-ponte parear" (extra "chave").
public class Ponte extends Activity {
    static final String ENVIAR_COPIADO = "dev.orbe.ponte.ENVIAR_COPIADO";
    TextView estado;
    Switch notifs;
    boolean enviarCopiadoAoFocar;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        guardarChave(getIntent());
        if (!Rede.chave(this).isEmpty()) Servico.iniciar(this);
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != 0)
            requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 1);

        if (tratarCompartilhado(getIntent())) return;
        enviarCopiadoAoFocar = ENVIAR_COPIADO.equals(getIntent().getAction());
        montarTela();
    }

    // Chave vinda do "orbe-ponte parear" (app aberto do zero ou já aberto).
    boolean guardarChave(Intent i) {
        String k = i.getStringExtra("chave");
        if (k == null || !k.matches("[0-9a-f]{32}")) return false;
        Rede.prefs(this).edit().putString("chave", k).apply();
        Toast.makeText(this, "Chave do PC guardada", Toast.LENGTH_SHORT).show();
        return true;
    }

    @Override
    protected void onNewIntent(Intent i) {
        super.onNewIntent(i);
        setIntent(i);
        if (guardarChave(i)) Servico.iniciar(this);
        if (tratarCompartilhado(i)) return;
        if (ENVIAR_COPIADO.equals(i.getAction())) enviarCopiadoAoFocar = true;
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (estado != null) atualizar();
    }

    // O Android só entrega a área de transferência com a janela em foco.
    @Override
    public void onWindowFocusChanged(boolean foco) {
        super.onWindowFocusChanged(foco);
        if (foco && enviarCopiadoAoFocar) {
            enviarCopiadoAoFocar = false;
            enviarCopiado(true);
        }
    }

    void enviarCopiado(boolean fecharDepois) {
        ClipData c = getSystemService(ClipboardManager.class).getPrimaryClip();
        CharSequence t = c != null && c.getItemCount() > 0 ? c.getItemAt(0).coerceToText(this) : null;
        if (t == null || t.length() == 0) {
            Toast.makeText(this, "Nada copiado", Toast.LENGTH_SHORT).show();
        } else {
            Rede.enviar(this, "/texto", t.toString().getBytes(StandardCharsets.UTF_8), null, this::resultado);
        }
        if (fecharDepois) moveTaskToBack(true);
    }

    boolean tratarCompartilhado(Intent i) {
        String a = i.getAction();
        if (!Intent.ACTION_SEND.equals(a) && !Intent.ACTION_SEND_MULTIPLE.equals(a)) return false;
        ArrayList<Uri> uris = new ArrayList<>();
        if (Intent.ACTION_SEND_MULTIPLE.equals(a)) {
            ArrayList<Uri> l = i.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri.class);
            if (l != null) uris.addAll(l);
        } else {
            Uri u = i.getParcelableExtra(Intent.EXTRA_STREAM, Uri.class);
            if (u != null) uris.add(u);
        }
        if (uris.isEmpty()) {
            String t = i.getStringExtra(Intent.EXTRA_TEXT);
            if (t != null) Rede.enviar(this, "/texto", t.getBytes(StandardCharsets.UTF_8), null, this::resultado);
        } else {
            for (Uri u : uris) enviarArquivo(u);
        }
        finish();
        return true;
    }

    void enviarArquivo(Uri u) {
        try (InputStream in = getContentResolver().openInputStream(u)) {
            byte[] dados = Rede.ler(in);
            Rede.enviar(this, "/arquivo", dados, nomeDe(u), this::resultado);
        } catch (Exception e) {
            Toast.makeText(this, "Não deu para ler o arquivo", Toast.LENGTH_SHORT).show();
        }
    }

    String nomeDe(Uri u) {
        try (Cursor c = getContentResolver().query(u, new String[]{OpenableColumns.DISPLAY_NAME}, null, null, null)) {
            if (c != null && c.moveToFirst()) return c.getString(0);
        } catch (Exception ignored) {
        }
        return "arquivo";
    }

    void resultado(boolean ok, String erro) {
        getMainExecutor().execute(() -> Toast.makeText(getApplicationContext(),
            ok ? "Enviado ao PC" : "Não foi: " + erro, Toast.LENGTH_SHORT).show());
    }

    // ---- tela ----

    void montarTela() {
        int d = Math.round(getResources().getDisplayMetrics().density);
        getWindow().setStatusBarColor(Color.parseColor("#0B0820"));
        getWindow().setNavigationBarColor(Color.parseColor("#0B0820"));
        LinearLayout t = new LinearLayout(this);
        t.setOrientation(LinearLayout.VERTICAL);
        t.setPadding(24 * d, 56 * d, 24 * d, 24 * d);
        GradientDrawable fundo = new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
            new int[]{0xFF0B0820, 0xFF24124F});
        t.setBackground(fundo);

        TextView titulo = texto("Ponte", 34, Color.WHITE);
        titulo.setTypeface(null, android.graphics.Typeface.BOLD);
        t.addView(titulo);
        estado = texto("", 15, 0xFFCFC4F2);
        estado.setPadding(0, 6 * d, 0, 28 * d);
        t.addView(estado);

        t.addView(botao("Enviar o que copiei", v -> enviarCopiado(false), d));
        t.addView(botao("Enviar arquivo…", v -> startActivityForResult(
            new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
                .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true), 2), d));

        notifs = new Switch(this);
        notifs.setText("Mostrar as notificações do celular no PC");
        notifs.setTextColor(Color.WHITE);
        notifs.setTextSize(15);
        notifs.setPadding(4 * d, 20 * d, 4 * d, 8 * d);
        notifs.setOnCheckedChangeListener((s, on) -> {
            Rede.prefs(this).edit().putBoolean("notificacoes", on).apply();
            if (on && !temAcessoNotificacoes())
                startActivity(new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS));
        });
        t.addView(notifs);

        TextView dica = texto("No PC: copiar já manda para cá. Compartilhar → \"Enviar ao PC\" em qualquer app. "
            + "Botão \"Enviar ao PC\" no painel rápido manda o que está copiado.\n\n"
            + "Funciona em qualquer Wi-Fi, com o PC ligado e na mesma rede.", 13, 0x99FFFFFF);
        dica.setPadding(4 * d, 24 * d, 4 * d, 0);
        t.addView(dica);
        setContentView(t);
        atualizar();
    }

    boolean temAcessoNotificacoes() {
        String s = Settings.Secure.getString(getContentResolver(), "enabled_notification_listeners");
        return s != null && s.contains(new ComponentName(this, Notificacoes.class).flattenToString());
    }

    void atualizar() {
        String pc = Rede.pc(this), nome = Rede.prefs(this).getString("pc_nome", "");
        if (Rede.chave(this).isEmpty()) estado.setText("Sem chave. No PC, rode: orbe-ponte parear");
        else if (pc == null) estado.setText("Procurando o PC no Wi-Fi…");
        else estado.setText("PC: " + (nome.isEmpty() ? pc : nome + " (" + pc + ")"));
        notifs.setChecked(Rede.prefs(this).getBoolean("notificacoes", true) && temAcessoNotificacoes());
    }

    TextView texto(String s, int tam, int cor) {
        TextView v = new TextView(this);
        v.setText(s);
        v.setTextSize(tam);
        v.setTextColor(cor);
        return v;
    }

    TextView botao(String s, View.OnClickListener acao, int d) {
        TextView v = texto(s, 16, Color.WHITE);
        v.setGravity(Gravity.CENTER);
        v.setPadding(0, 16 * d, 0, 16 * d);
        GradientDrawable g = new GradientDrawable();
        g.setColor(0x26FFFFFF);
        g.setStroke(d, 0x40FFFFFF);
        g.setCornerRadius(18 * d);
        v.setBackground(g);
        v.setOnClickListener(acao);
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
        p.bottomMargin = 12 * d;
        v.setLayoutParams(p);
        return v;
    }

    @Override
    protected void onActivityResult(int cod, int res, Intent dados) {
        if (cod != 2 || res != RESULT_OK || dados == null) return;
        if (dados.getClipData() != null) {
            for (int i = 0; i < dados.getClipData().getItemCount(); i++) enviarArquivo(dados.getClipData().getItemAt(i).getUri());
        } else if (dados.getData() != null) {
            enviarArquivo(dados.getData());
        }
    }
}

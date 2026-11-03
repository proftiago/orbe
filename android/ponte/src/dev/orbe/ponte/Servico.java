package dev.orbe.ponte;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.net.Uri;
import android.net.wifi.WifiManager;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.provider.MediaStore;

import java.io.BufferedInputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;

// Fica rodando (notificação fixa discreta): ouve o anúncio do PC na rede de
// rede, se registra nele e recebe do PC textos (área de transferência) e
// arquivos (Download/Ponte).
public class Servico extends Service {
    static final int FIXA = 1;
    final Handler principal = new Handler(Looper.getMainLooper());
    volatile boolean rodando;
    WifiManager.MulticastLock trava;
    long ultimoOla;
    int avisos = 100;

    static void iniciar(Context c) {
        c.startForegroundService(new Intent(c, Servico.class));
    }

    @Override
    public void onCreate() {
        super.onCreate();
        NotificationManager nm = getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel("ponte", "Ponte ligada", NotificationManager.IMPORTANCE_MIN));
        nm.createNotificationChannel(new NotificationChannel("pc", "Recebido do PC", NotificationManager.IMPORTANCE_DEFAULT));
        startForeground(FIXA, fixa("Procurando o PC…"), ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE);
        trava = getSystemService(WifiManager.class).createMulticastLock("ponte");
        trava.setReferenceCounted(false);
        trava.acquire();
        rodando = true;
        new Thread(this::ouvirAnuncio, "anuncio").start();
        new Thread(this::servir, "servidor").start();
        new Thread(this::procurar, "procurar").start();
    }

    // Reserva para redes que bloqueiam o anúncio por broadcast (ou rede nova):
    // se o PC não falou nada há um tempo, varre a rede local atrás dele.
    void procurar() {
        try { Thread.sleep(8_000); } catch (InterruptedException e) { return; }
        while (rodando) {
            if (System.currentTimeMillis() - ultimoOla > 90_000) {
                String pc = Rede.procurarPc(this);
                if (pc != null) {
                    ultimoOla = System.currentTimeMillis();
                    status("Conectado a " + Rede.prefs(this).getString("pc_nome", "PC"));
                } else {
                    status("Procurando o PC nesta rede…");
                }
            }
            try { Thread.sleep(30_000); } catch (InterruptedException e) { return; }
        }
    }

    @Override
    public int onStartCommand(Intent i, int f, int id) { return START_STICKY; }

    @Override
    public IBinder onBind(Intent i) { return null; }

    @Override
    public void onDestroy() {
        rodando = false;
        if (trava != null) trava.release();
        super.onDestroy();
    }

    Notification fixa(String texto) {
        PendingIntent abrir = PendingIntent.getActivity(this, 0, new Intent(this, Ponte.class), PendingIntent.FLAG_IMMUTABLE);
        return new Notification.Builder(this, "ponte").setSmallIcon(R.drawable.icone_frente)
            .setContentTitle("Ponte com o PC").setContentText(texto).setContentIntent(abrir).setOngoing(true).build();
    }

    void status(String texto) {
        getSystemService(NotificationManager.class).notify(FIXA, fixa(texto));
    }

    // Anúncio do PC: "orbe-ponte <porta> <nome>" a cada 5 s por broadcast UDP.
    void ouvirAnuncio() {
        try (DatagramSocket s = new DatagramSocket(Rede.PORTA_ANUNCIO)) {
            s.setBroadcast(true);
            byte[] buf = new byte[256];
            while (rodando) {
                DatagramPacket p = new DatagramPacket(buf, buf.length);
                s.receive(p);
                String[] m = new String(p.getData(), 0, p.getLength(), StandardCharsets.UTF_8).trim().split(" ");
                if (m.length < 2 || !m[0].equals("orbe-ponte")) continue;
                String ip = p.getAddress().getHostAddress();
                int porta = Integer.parseInt(m[1]);
                String nome = m.length > 2 ? m[2] : ip;
                boolean mudou = !ip.equals(Rede.prefs(this).getString("pc_ip", ""));
                Rede.prefs(this).edit().putString("pc_ip", ip).putInt("pc_porta", porta).putString("pc_nome", nome).apply();
                long agora = System.currentTimeMillis();
                if (mudou || agora - ultimoOla > 60_000) {
                    ultimoOla = agora;
                    Rede.enviar(this, "/ola", new byte[0], null, (ok, erro) ->
                        status(ok ? "Conectado a " + nome : "PC encontrado, mas recusou: " + erro));
                }
            }
        } catch (Exception e) {
            status("Erro ao ouvir a rede: " + e.getMessage());
        }
    }

    void servir() {
        try (ServerSocket srv = new ServerSocket(Rede.PORTA_CELULAR)) {
            while (rodando) {
                Socket s = srv.accept();
                new Thread(() -> atender(s)).start();
            }
        } catch (Exception e) {
            status("Erro no servidor: " + e.getMessage());
        }
    }

    static String linha(InputStream in) throws Exception {
        StringBuilder b = new StringBuilder();
        int c;
        while ((c = in.read()) >= 0 && c != '\n') if (c != '\r') b.append((char) c);
        return b.toString();
    }

    void atender(Socket s) {
        try (Socket sock = s) {
            sock.setSoTimeout(120_000);
            InputStream in = new BufferedInputStream(sock.getInputStream());
            String[] req = linha(in).split(" ");
            String chave = "", tamanho = "0";
            for (String h; !(h = linha(in)).isEmpty(); ) {
                int i = h.indexOf(':');
                if (i < 0) continue;
                String k = h.substring(0, i).trim().toLowerCase(), v = h.substring(i + 1).trim();
                if (k.equals("x-orbe-chave")) chave = v;
                if (k.equals("content-length")) tamanho = v;
            }
            int cod = 200;
            String meu = Rede.chave(this);
            if (req.length < 2 || meu.isEmpty()
                || !MessageDigest.isEqual(meu.getBytes(), chave.getBytes())) {
                cod = 403;
            } else {
                byte[] corpo = new byte[Integer.parseInt(tamanho)];
                int lido = 0;
                while (lido < corpo.length) {
                    int n = in.read(corpo, lido, corpo.length - lido);
                    if (n < 0) break;
                    lido += n;
                }
                String caminho = req[1], nome = null;
                int q = caminho.indexOf("?nome=");
                if (q >= 0) {
                    nome = URLDecoder.decode(caminho.substring(q + 6), "UTF-8");
                    caminho = caminho.substring(0, q);
                }
                if (caminho.equals("/texto")) recebeuTexto(new String(corpo, StandardCharsets.UTF_8));
                else if (caminho.equals("/arquivo")) recebeuArquivo(nome, corpo);
                else cod = 404;
            }
            OutputStream o = sock.getOutputStream();
            o.write(("HTTP/1.1 " + cod + " X\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok").getBytes());
            o.flush();
        } catch (Exception ignored) {
        }
    }

    void recebeuTexto(String t) {
        principal.post(() -> getSystemService(ClipboardManager.class).setPrimaryClip(ClipData.newPlainText("PC", t)));
        String limpo = t.trim();
        if (limpo.matches("https?://\\S+")) {
            Intent abrir = new Intent(Intent.ACTION_VIEW, Uri.parse(limpo));
            aviso("Link do PC", limpo, PendingIntent.getActivity(this, avisos, abrir, PendingIntent.FLAG_IMMUTABLE));
        }
    }

    void recebeuArquivo(String nome, byte[] dados) throws Exception {
        if (nome == null || nome.isEmpty()) nome = "arquivo";
        ContentValues v = new ContentValues();
        v.put(MediaStore.Downloads.DISPLAY_NAME, nome);
        v.put(MediaStore.Downloads.RELATIVE_PATH, "Download/Ponte");
        Uri uri = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v);
        try (OutputStream o = getContentResolver().openOutputStream(uri)) { o.write(dados); }
        Intent abrir = new Intent(Intent.ACTION_VIEW).setDataAndType(uri, getContentResolver().getType(uri))
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        aviso("Arquivo do PC", nome + " · Download/Ponte", PendingIntent.getActivity(this, avisos, abrir, PendingIntent.FLAG_IMMUTABLE));
    }

    void aviso(String titulo, String texto, PendingIntent toque) {
        Notification n = new Notification.Builder(this, "pc").setSmallIcon(R.drawable.icone_frente)
            .setContentTitle(titulo).setContentText(texto).setContentIntent(toque).setAutoCancel(true).build();
        getSystemService(NotificationManager.class).notify(avisos++, n);
    }
}

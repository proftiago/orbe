package dev.orbe.energia;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.content.pm.ServiceInfo;
import android.os.BatteryManager;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.PowerManager;
import android.os.SystemClock;

import java.util.Locale;

// Notificação silenciosa fixa (como a do Battery Guru): corrente, potência e
// temperatura agora, e quanto a tela ligada e a desligada gastaram desde que o
// celular saiu da tomada. Para gastar o mínimo: atualiza a cada 5 s só com a
// tela ligada; com a tela apagada não roda nada (só conta o gasto quando ela
// acende de novo, pelo contador de carga da bateria).
public class Aviso extends Service {
    static final String CANAL = "aviso";
    static final int ID = 1, INTERVALO = 5000;
    final Handler h = new Handler(Looper.getMainLooper());
    BatteryManager bm;
    NotificationManager nm;
    SharedPreferences p;
    Notification.Builder nb;
    boolean ligada;

    // Contadores desde que saiu da tomada (guardados para sobreviver a reinícios do app)
    long tLigada, tDesligada, marco;      // ms
    long mahLigada, mahDesligada, cargaMarco;   // µAh

    static void iniciar(Context c) {
        try {
            c.startForegroundService(new Intent(c, Aviso.class));
        } catch (Exception ignored) {
        }
    }

    final Runnable tique = new Runnable() {
        public void run() {
            mostrar();
            if (ligada) h.postDelayed(this, INTERVALO);
        }
    };

    final BroadcastReceiver ouvinte = new BroadcastReceiver() {
        public void onReceive(Context c, Intent i) {
            switch (i.getAction()) {
                case Intent.ACTION_SCREEN_ON:
                    fecharTrecho();
                    ligada = true;
                    h.removeCallbacks(tique);
                    h.post(tique);
                    break;
                case Intent.ACTION_SCREEN_OFF:
                    fecharTrecho();
                    ligada = false;
                    h.removeCallbacks(tique);
                    mostrar();
                    break;
                case Intent.ACTION_POWER_DISCONNECTED:
                    zerar();
                    mostrar();
                    break;
                case Intent.ACTION_POWER_CONNECTED:
                    fecharTrecho();
                    mostrar();
                    break;
            }
        }
    };

    @Override
    public void onCreate() {
        super.onCreate();
        bm = getSystemService(BatteryManager.class);
        nm = getSystemService(NotificationManager.class);
        p = getSharedPreferences("aviso", MODE_PRIVATE);
        // Canal "normal" (com som) para ficar no topo, aberta, como a do Battery Guru; quem
        // impede o som é o grupo com GROUP_ALERT_SUMMARY (o mesmo truque do setSilent do AndroidX).
        // Canal sem som o sistema joga para "Silenciosas", recolhida.
        nm.deleteNotificationChannel("agora");
        nm.deleteNotificationChannel("bateria");
        NotificationChannel ch = new NotificationChannel(CANAL, "Bateria agora", NotificationManager.IMPORTANCE_DEFAULT);
        ch.setDescription("Corrente, temperatura e gasto da tela, sempre à mão");
        ch.setShowBadge(false);
        ch.enableVibration(false);
        nm.createNotificationChannel(ch);

        tLigada = p.getLong("tLigada", 0);
        tDesligada = p.getLong("tDesligada", 0);
        mahLigada = p.getLong("mahLigada", 0);
        mahDesligada = p.getLong("mahDesligada", 0);
        ligada = getSystemService(PowerManager.class).isInteractive();
        marco = SystemClock.elapsedRealtime();
        cargaMarco = carga();

        Intent abrir = new Intent(this, Energia.class).setFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        nb = new Notification.Builder(this, CANAL)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setGroup("energia")
            .setGroupAlertBehavior(Notification.GROUP_ALERT_SUMMARY)
            .setShowWhen(false)
            .setLocalOnly(true)
            .setCategory(Notification.CATEGORY_STATUS)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setColor(Energia.ROXO)
            .setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            .setContentIntent(PendingIntent.getActivity(this, 0, abrir, PendingIntent.FLAG_IMMUTABLE));

        IntentFilter f = new IntentFilter();
        f.addAction(Intent.ACTION_SCREEN_ON);
        f.addAction(Intent.ACTION_SCREEN_OFF);
        f.addAction(Intent.ACTION_POWER_CONNECTED);
        f.addAction(Intent.ACTION_POWER_DISCONNECTED);
        registerReceiver(ouvinte, f, RECEIVER_NOT_EXPORTED);
    }

    @Override
    public int onStartCommand(Intent i, int flags, int id) {
        startForeground(ID, montar(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE);
        h.removeCallbacks(tique);
        h.post(tique);
        return START_STICKY;
    }

    long carga() {
        long c = bm.getLongProperty(BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER);
        return c > 0 ? c : 0;
    }

    boolean naTomada() {
        Intent b = registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        return b != null && b.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0;
    }

    // Soma o trecho desde o último marco no balde da tela (ligada/desligada)
    void fecharTrecho() {
        long agora = SystemClock.elapsedRealtime(), c = carga();
        if (!naTomada()) {
            long dt = agora - marco, dc = Math.max(0, cargaMarco - c);
            if (ligada) { tLigada += dt; mahLigada += dc; } else { tDesligada += dt; mahDesligada += dc; }
            p.edit().putLong("tLigada", tLigada).putLong("tDesligada", tDesligada)
                .putLong("mahLigada", mahLigada).putLong("mahDesligada", mahDesligada).apply();
        }
        marco = agora;
        cargaMarco = c;
    }

    void zerar() {
        tLigada = tDesligada = mahLigada = mahDesligada = 0;
        marco = SystemClock.elapsedRealtime();
        cargaMarco = carga();
        p.edit().clear().putLong("desde", System.currentTimeMillis()).apply();
    }

    String ultimoTexto = "";

    // Só manda para a barra se algo mudou (poupa o SystemUI de redesenhar à toa)
    void mostrar() {
        Notification n = montar();
        String t = n.extras.getCharSequence(Notification.EXTRA_TITLE) + "|" + n.extras.getCharSequence(Notification.EXTRA_BIG_TEXT) + "|" + n.extras.getCharSequence(Notification.EXTRA_SUB_TEXT);
        if (t.equals(ultimoTexto)) return;
        ultimoTexto = t;
        nm.notify(ID, n);
    }

    Notification montar() {
        Intent b = registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        int nivel = b == null ? 0 : b.getIntExtra(BatteryManager.EXTRA_LEVEL, 0);
        int temp = b == null ? 0 : b.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0);
        int mv = b == null ? 0 : b.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0);
        boolean tomada = b != null && b.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0;
        long ua = bm.getLongProperty(BatteryManager.BATTERY_PROPERTY_CURRENT_NOW);
        double ma = ua / 1000.0;    // o Android dá em µA (com a carga parada fica perto de 0, não é mA)
        double w = Math.abs(ma) * mv / 1_000_000.0;
        long c = carga();
        double capacidade = nivel > 0 && c > 0 ? c / 1000.0 / (nivel / 100.0) : 6500;

        // trecho em andamento (sem gravar)
        long agora = SystemClock.elapsedRealtime(), dt = agora - marco, dc = tomada ? 0 : Math.max(0, cargaMarco - c);
        long tl = tLigada + (ligada && !tomada ? dt : 0), td = tDesligada + (!ligada && !tomada ? dt : 0);
        long ml = mahLigada + (ligada ? dc : 0), md = mahDesligada + (!ligada ? dc : 0);

        String titulo = String.format(Locale.ROOT, "Agora: %.0f mA (%s W) • %s °C", Math.abs(ma), String.format(new Locale("pt", "BR"), "%.1f", w), Analise.graus(temp));
        String l1 = "Tela ligada: " + duracao(tl) + " • " + gasto(ml, capacidade);
        String l2 = "Tela desligada: " + duracao(td) + " • " + gasto(md, capacidade)
            + (td > 30 * 60_000 ? String.format(new Locale("pt", "BR"), " • %.1f%%/h", md / 1000.0 / capacidade * 100 / (td / 3_600_000.0)) : "");
        String sub = tomada ? "⚡ " + nivel + "%" : duracao(tl + td);

        return nb.setSmallIcon(R.drawable.aviso)
            .setContentTitle(titulo)
            .setContentText(l1)
            .setSubText(sub)
            .setStyle(new Notification.BigTextStyle().bigText(l1 + "\n" + l2))
            .build();
    }

    static String gasto(long uah, double capacidade) {
        double mah = uah / 1000.0;
        return String.format(new Locale("pt", "BR"), "%.1f%% (%.0f mAh)", mah / capacidade * 100, mah);
    }

    static String duracao(long ms) {
        long s = ms / 1000, h = s / 3600, m = (s % 3600) / 60;
        if (h > 0) return h + "h " + m + "m";
        if (m > 0) return m + "m " + (s % 60) + "s";
        return (s % 60) + "s";
    }


    @Override
    public void onDestroy() {
        fecharTrecho();
        h.removeCallbacks(tique);
        try { unregisterReceiver(ouvinte); } catch (Exception ignored) { }
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent i) { return null; }

    // Liga a notificação depois de reiniciar o celular
    public static class Boot extends BroadcastReceiver {
        @Override
        public void onReceive(Context c, Intent i) { iniciar(c); }
    }
}

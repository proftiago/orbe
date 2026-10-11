package dev.orbe.ilha;

import android.app.AlarmManager;
import android.bluetooth.BluetoothClass;
import android.bluetooth.BluetoothDevice;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.hardware.camera2.CameraManager;
import android.media.AudioManager;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.NetworkRequest;
import android.os.BatteryManager;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.text.DateFormat;
import java.util.Date;

/**
 * Eventos do sistema na ilha (inspirado no PenguinOS): modo de toque, fones
 * (Bluetooth com bateria e com fio), lanterna, desbloqueio, alarme programado,
 * roteador, VPN, modo avião e carga completa. Cada grupo tem sua chave nos ajustes.
 */
final class Events {
    private final IslandService svc;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private CameraManager.TorchCallback torchCb;
    private ConnectivityManager.NetworkCallback vpnCb;
    private boolean vpnUp, full, wifiApOn;
    private long lastAlarm = -1;
    private int lastRinger = -1;

    Events(IslandService svc) { this.svc = svc; }

    private Island island() { return Hub.I.island; }
    private boolean on(String k) { return Cfg.on(svc, k); }

    // ------------------------------------------------------------ desenho
    /** Ícone à esquerda e texto (com destaque opcional) à direita. */
    void show(int icon, int color, String label, String value, int ms) {
        Island is = island();
        if (is == null) return;
        Icons.Icon i = new Icons.Icon(svc, icon, color);
        i.setLayoutParams(new LinearLayout.LayoutParams(is.px(20), is.px(20)));
        LinearLayout right = new LinearLayout(svc);
        right.setGravity(android.view.Gravity.CENTER_VERTICAL);
        boolean wide = is.compactW() >= 200;
        if (label != null && (wide || value == null)) {
            TextView l = is.text(value == null ? label : label + "  ", 13, value == null ? color : Hub.DIM, value == null, 1);
            l.setMaxWidth(is.px(wide ? 150 : 96));
            l.setEllipsize(android.text.TextUtils.TruncateAt.END);
            right.addView(l);
        }
        if (value != null) right.addView(is.text(value, 14, color, true, 1));
        is.flash(i, right, ms);
    }

    // ------------------------------------------------------------ registro
    void start() {
        IntentFilter f = new IntentFilter();
        f.addAction(AudioManager.RINGER_MODE_CHANGED_ACTION);
        f.addAction(AudioManager.ACTION_HEADSET_PLUG);
        f.addAction(BluetoothDevice.ACTION_ACL_CONNECTED);
        f.addAction(Intent.ACTION_USER_PRESENT);
        f.addAction(AlarmManager.ACTION_NEXT_ALARM_CLOCK_CHANGED);
        f.addAction("android.net.wifi.WIFI_AP_STATE_CHANGED");
        f.addAction(Intent.ACTION_AIRPLANE_MODE_CHANGED);
        f.addAction(Intent.ACTION_BATTERY_CHANGED);
        svc.registerReceiver(rx, f, Context.RECEIVER_EXPORTED);

        lastRinger = svc.getSystemService(AudioManager.class).getRingerMode();
        AlarmManager.AlarmClockInfo next = svc.getSystemService(AlarmManager.class).getNextAlarmClock();
        lastAlarm = next == null ? 0 : next.getTriggerTime();

        // Lanterna: fica na ilha enquanto estiver ligada
        try {
            CameraManager cm = svc.getSystemService(CameraManager.class);
            torchCb = new CameraManager.TorchCallback() {
                @Override public void onTorchModeChanged(String id, boolean enabled) {
                    if (enabled) {
                        if (Hub.I.torch == null) Hub.I.torch = new Hub.Torch();
                        Hub.I.torch.cameraId = id;
                    } else if (Hub.I.torch != null && id.equals(Hub.I.torch.cameraId)) {
                        Hub.I.torch = null;
                    } else return;
                    Hub.I.changed();
                }
            };
            cm.registerTorchCallback(torchCb, ui);
        } catch (Exception ignored) { }

        // VPN conectada / desconectada
        try {
            ConnectivityManager cm = svc.getSystemService(ConnectivityManager.class);
            NetworkRequest req = new NetworkRequest.Builder()
                    .addTransportType(NetworkCapabilities.TRANSPORT_VPN)
                    .removeCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
                    .build();
            vpnCb = new ConnectivityManager.NetworkCallback() {
                @Override public void onAvailable(Network n) { ui.post(() -> vpn(true)); }
                @Override public void onLost(Network n) { ui.post(() -> vpn(false)); }
            };
            cm.registerNetworkCallback(req, vpnCb);
        } catch (Exception ignored) { }
    }

    void stop() {
        try { svc.unregisterReceiver(rx); } catch (Exception ignored) { }
        try { if (torchCb != null) svc.getSystemService(CameraManager.class).unregisterTorchCallback(torchCb); } catch (Exception ignored) { }
        try { if (vpnCb != null) svc.getSystemService(ConnectivityManager.class).unregisterNetworkCallback(vpnCb); } catch (Exception ignored) { }
        ui.removeCallbacksAndMessages(null);
    }

    private final BroadcastReceiver rx = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) {
            String a = i.getAction();
            if (a == null) return;
            switch (a) {
                case AudioManager.RINGER_MODE_CHANGED_ACTION: ringer(i.getIntExtra(AudioManager.EXTRA_RINGER_MODE, -1)); break;
                case AudioManager.ACTION_HEADSET_PLUG:
                    if (!isInitialStickyBroadcast() && i.getIntExtra("state", 0) == 1 && on(Cfg.EV_AUDIO))
                        show(Icons.HEADPHONES, 0xFFFFFFFF, "Fone com fio", "Conectado", 2600);
                    break;
                case BluetoothDevice.ACTION_ACL_CONNECTED: bluetooth(i); break;
                case Intent.ACTION_USER_PRESENT:
                    if (on(Cfg.EV_UNLOCK)) show(Icons.UNLOCK, 0xFFFFFFFF, "Desbloqueado", null, 1300);
                    break;
                case AlarmManager.ACTION_NEXT_ALARM_CLOCK_CHANGED: alarm(); break;
                case "android.net.wifi.WIFI_AP_STATE_CHANGED": {
                    int st = i.getIntExtra("wifi_state", 0);          // 13 = ligado, 11 = desligado
                    boolean onNow = st == 13;
                    if ((st == 13 || st == 11) && onNow != wifiApOn) {
                        wifiApOn = onNow;
                        if (!isInitialStickyBroadcast() && on(Cfg.EV_NET))
                            show(Icons.HOTSPOT, onNow ? Hub.GREEN : Hub.DIM, "Roteador", onNow ? "Ligado" : "Desligado", 2600);
                    }
                    break;
                }
                case Intent.ACTION_AIRPLANE_MODE_CHANGED:
                    if (on(Cfg.EV_NET)) {
                        boolean air = i.getBooleanExtra("state", false);
                        show(Icons.PLANE, air ? Hub.ORANGE : Hub.DIM, "Modo avião", air ? "Ligado" : "Desligado", 2400);
                    }
                    break;
                case Intent.ACTION_BATTERY_CHANGED: battery(i); break;
            }
        }
    };

    // ------------------------------------------------------------ eventos
    private void ringer(int mode) {
        if (mode < 0 || mode == lastRinger) return;
        lastRinger = mode;
        if (!on(Cfg.EV_SOUND)) return;
        if (mode == AudioManager.RINGER_MODE_SILENT) show(Icons.BELL_OFF, Hub.RED, "Silencioso", null, 2000);
        else if (mode == AudioManager.RINGER_MODE_VIBRATE) show(Icons.VIBRATE, Hub.ORANGE, "Vibrar", null, 2000);
        else show(Icons.BELL, 0xFFFFFFFF, "Som", null, 2000);
    }

    private void bluetooth(Intent i) {
        if (!on(Cfg.EV_AUDIO)) return;
        BluetoothDevice d = i.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice.class);
        if (d == null) return;
        String name;
        try {
            BluetoothClass bc = d.getBluetoothClass();
            if (bc != null && bc.getMajorDeviceClass() != BluetoothClass.Device.Major.AUDIO_VIDEO) return;  // só fones e caixas
            name = d.getAlias();
            if (name == null) name = d.getName();
        } catch (SecurityException e) {
            name = "Fone Bluetooth";              // sem a permissão "dispositivos próximos"
        }
        final String n = name == null ? "Fone Bluetooth" : name;
        // a bateria do fone chega uns segundos depois de conectar
        ui.postDelayed(() -> {
            int level = -1;
            try {
                org.lsposed.hiddenapibypass.HiddenApiBypass.addHiddenApiExemptions("");
                level = (Integer) BluetoothDevice.class.getMethod("getBatteryLevel").invoke(d);
            } catch (Throwable ignored) { }
            int col = level < 0 ? 0xFF0A84FF : level <= 20 ? Hub.RED : Hub.GREEN;
            show(Icons.HEADPHONES, col, n, level >= 0 ? level + "%" : "Conectado", 3200);
        }, 2500);
    }

    private void alarm() {
        AlarmManager.AlarmClockInfo next = svc.getSystemService(AlarmManager.class).getNextAlarmClock();
        long t = next == null ? 0 : next.getTriggerTime();
        if (t == lastAlarm) return;
        lastAlarm = t;
        if (t == 0 || !on(Cfg.EV_ALARM)) return;
        String when = DateFormat.getTimeInstance(DateFormat.SHORT).format(new Date(t));
        long days = (t - System.currentTimeMillis()) / 86400000L;
        if (days >= 1) when = new java.text.SimpleDateFormat("EEE", java.util.Locale.getDefault()).format(new Date(t)) + " " + when;
        show(Icons.ALARM, Hub.ORANGE, "Alarme", when, 2800);
    }

    private void vpn(boolean up) {
        if (up == vpnUp) return;
        vpnUp = up;
        if (on(Cfg.EV_NET)) show(Icons.SHIELD, up ? 0xFF0A84FF : Hub.DIM, "VPN", up ? "Conectada" : "Desconectada", 2400);
    }

    private void battery(Intent i) {
        int st = i.getIntExtra(BatteryManager.EXTRA_STATUS, -1);
        boolean plugged = i.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0;
        boolean nowFull = plugged && st == BatteryManager.BATTERY_STATUS_FULL;
        if (nowFull && !full && !isStickyFirst && on(Cfg.EV_BATTERY)) {
            Island is = island();
            if (is != null) svc.charging(100, Hub.GREEN, "Carga completa");
        }
        full = nowFull;
        isStickyFirst = false;
    }
    private boolean isStickyFirst = true;
}

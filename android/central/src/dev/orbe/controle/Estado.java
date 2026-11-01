package dev.orbe.controle;

import android.accessibilityservice.AccessibilityService;
import android.app.NotificationManager;
import android.app.UiModeManager;
import android.bluetooth.BluetoothManager;
import android.content.Context;
import android.content.res.Configuration;
import android.hardware.camera2.CameraCharacteristics;
import android.hardware.camera2.CameraManager;
import android.location.LocationManager;
import android.net.wifi.WifiManager;
import android.nfc.NfcAdapter;
import android.os.Handler;
import android.os.Looper;
import android.os.PowerManager;
import android.provider.Settings;
import android.telephony.TelephonyManager;

import java.util.ArrayList;
import java.util.List;

/** Os botões da central: como ler o estado e como ligar/desligar cada um.
 *  O que um app comum não pode mudar sozinho (Wi-Fi, dados, avião…) vai pelo root. */
final class Estado {
    interface Leitura { boolean on(); }
    interface Acao { void set(boolean on, Runnable done); }

    static final class Botao {
        final String label, settings;
        final String[] icons;
        final Leitura ler;
        final Acao mudar;
        boolean on;

        Botao(String label, String settings, Leitura ler, Acao mudar, String... icons) {
            this.label = label;
            this.settings = settings;
            this.ler = ler;
            this.mudar = mudar;
            this.icons = icons;
        }

        boolean refresh() {
            try { on = ler != null && ler.on(); } catch (Exception e) { on = false; }
            return on;
        }
    }

    final Context c;
    final Botao wifi, dados;
    final List<Botao> grade = new ArrayList<>();
    private boolean torch;
    private String torchId;
    private final Handler ui = new Handler(Looper.getMainLooper());

    Estado(AccessibilityService c) {
        this.c = c;
        CameraManager cam = c.getSystemService(CameraManager.class);
        try {
            for (String id : cam.getCameraIdList()) {
                Boolean f = cam.getCameraCharacteristics(id).get(CameraCharacteristics.FLASH_INFO_AVAILABLE);
                if (Boolean.TRUE.equals(f)) { torchId = id; break; }
            }
            cam.registerTorchCallback(new CameraManager.TorchCallback() {
                @Override public void onTorchModeChanged(String id, boolean on) { if (id.equals(torchId)) torch = on; }
            }, ui);
        } catch (Exception ignored) {
        }

        wifi = new Botao(Ui.t("Wi-Fi"), Settings.ACTION_WIFI_SETTINGS,
            () -> c.getSystemService(WifiManager.class).isWifiEnabled(),
            (on, done) -> Su.run("svc wifi " + (on ? "enable" : "disable"), done),
            "ic_wifi_signal_4", "ic_qs_wifi_4", "ic_signal_wifi_4_bar", "ic_qs_wifi_disconnected");
        dados = new Botao(Ui.t("Dados móveis"), Settings.ACTION_NETWORK_OPERATOR_SETTINGS,
            () -> Settings.Global.getInt(c.getContentResolver(), "mobile_data", 1) == 1,
            (on, done) -> Su.run("svc data " + (on ? "enable" : "disable"), done),
            "ic_swap_vert", "ic_qs_data_switch_1", "ic_mobile_4_4_bar");

        grade.add(new Botao(Ui.t("Bluetooth"), Settings.ACTION_BLUETOOTH_SETTINGS,
            () -> c.getSystemService(BluetoothManager.class).getAdapter().isEnabled(),
            (on, done) -> Su.run("svc bluetooth " + (on ? "enable" : "disable"), done),
            "qs_bluetooth_icon_on", "ic_qs_bluetooth"));
        grade.add(new Botao(Ui.t("Lanterna"), null,
            () -> torch,
            (on, done) -> {
                try { cam.setTorchMode(torchId, on); torch = on; } catch (Exception ignored) { }
                ui.postDelayed(done, 150);
            },
            "qs_flashlight_icon_on", "ic_qs_flashlight"));
        NotificationManager nm = c.getSystemService(NotificationManager.class);
        grade.add(new Botao(Ui.t("Não perturbe"), "android.settings.ZEN_MODE_SETTINGS",
            () -> nm.getCurrentInterruptionFilter() > NotificationManager.INTERRUPTION_FILTER_ALL,
            (on, done) -> {
                try {
                    nm.setInterruptionFilter(on ? NotificationManager.INTERRUPTION_FILTER_PRIORITY : NotificationManager.INTERRUPTION_FILTER_ALL);
                } catch (Exception e) {
                    Su.run("cmd notification set_dnd " + (on ? "priority" : "off"), null);
                }
                ui.postDelayed(done, 250);
            },
            "qs_dnd_icon_on", "ic_qs_dnd_on"));
        grade.add(new Botao(Ui.t("Rotação"), Settings.ACTION_DISPLAY_SETTINGS,
            () -> Settings.System.getInt(c.getContentResolver(), Settings.System.ACCELEROMETER_ROTATION, 0) == 1,
            (on, done) -> {
                try {
                    Settings.System.putInt(c.getContentResolver(), Settings.System.ACCELEROMETER_ROTATION, on ? 1 : 0);
                    ui.post(done);
                } catch (Exception e) {
                    Su.run("settings put system accelerometer_rotation " + (on ? 1 : 0), done);
                }
            },
            "qs_auto_rotate_icon_on", "ic_qs_auto_rotate"));
        grade.add(new Botao(Ui.t("Modo avião"), Settings.ACTION_AIRPLANE_MODE_SETTINGS,
            () -> Settings.Global.getInt(c.getContentResolver(), Settings.Global.AIRPLANE_MODE_ON, 0) == 1,
            (on, done) -> Su.run("cmd connectivity airplane-mode " + (on ? "enable" : "disable"), () -> ui.postDelayed(done, 400)),
            "qs_airplane_icon_on", "ic_qs_airplane"));
        grade.add(new Botao(Ui.t("Localização"), Settings.ACTION_LOCATION_SOURCE_SETTINGS,
            () -> c.getSystemService(LocationManager.class).isLocationEnabled(),
            (on, done) -> Su.run("cmd location set-location-enabled " + on, done),
            "qs_location_icon_on", "ic_qs_location"));
        PowerManager pm = c.getSystemService(PowerManager.class);
        grade.add(new Botao(Ui.t("Economia"), Settings.ACTION_BATTERY_SAVER_SETTINGS,
            pm::isPowerSaveMode,
            (on, done) -> Su.run("cmd power set-mode " + (on ? 1 : 0), () -> ui.postDelayed(done, 300)),
            "qs_battery_saver_icon_on", "ic_qs_battery_saver"));
        grade.add(new Botao(Ui.t("Tema escuro"), Settings.ACTION_DISPLAY_SETTINGS,
            () -> (c.getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES,
            (on, done) -> Su.run("cmd uimode night " + (on ? "yes" : "no"), () -> ui.postDelayed(done, 300)),
            "qs_light_dark_theme_icon_on", "ic_qs_ui_mode_night"));
        grade.add(new Botao(Ui.t("Luz noturna"), "android.settings.NIGHT_DISPLAY_SETTINGS",
            () -> Settings.Secure.getInt(c.getContentResolver(), "night_display_activated", 0) == 1,
            (on, done) -> Su.run("settings put secure night_display_activated " + (on ? 1 : 0), done),
            "qs_nightlight_icon_on", "ic_qs_night_display_on"));
        NfcAdapter nfc = NfcAdapter.getDefaultAdapter(c);
        if (nfc != null) grade.add(new Botao(Ui.t("NFC"), Settings.ACTION_NFC_SETTINGS,
            nfc::isEnabled,
            (on, done) -> Su.run("svc nfc " + (on ? "enable" : "disable"), () -> ui.postDelayed(done, 300)),
            "ic_qs_nfc"));
        // Ações (sem estado): capturar a tela e bloquear
        grade.add(new Botao(Ui.t("Captura"), null, null,
            (on, done) -> ui.postDelayed(() -> c.performGlobalAction(AccessibilityService.GLOBAL_ACTION_TAKE_SCREENSHOT), 450),
            "ic_global_actions_screenshot", "ic_screenshot"));
        grade.add(new Botao(Ui.t("Bloquear"), null, null,
            (on, done) -> c.performGlobalAction(AccessibilityService.GLOBAL_ACTION_LOCK_SCREEN),
            "ic_lock_lock", "ic_lock_24dp", "ic_qs_footer_power"));
    }

    /** Ações fecham o painel; botões com estado ficam abertos. */
    static boolean isAction(Botao b) { return b.ler == null; }

    /** Nome da operadora e tipo de rede ("VIVO · 5G"). */
    String operadora() {
        TelephonyManager tm = c.getSystemService(TelephonyManager.class);
        String n = tm.getNetworkOperatorName();
        if (n == null || n.isEmpty()) return tm.getSimState() == TelephonyManager.SIM_STATE_ABSENT ? Ui.t("Sem chip") : Ui.t("Sem rede");
        n = n.toUpperCase(Ui.loc());
        try {
            String g = geracao(tm.getDataNetworkType());
            if (!g.isEmpty()) n += " · " + g;
        } catch (Exception ignored) {
        }
        return n;
    }

    private static String geracao(int t) {
        switch (t) {
            case TelephonyManager.NETWORK_TYPE_NR: return "5G";
            case TelephonyManager.NETWORK_TYPE_LTE: return "4G";
            case TelephonyManager.NETWORK_TYPE_HSPAP: case TelephonyManager.NETWORK_TYPE_HSPA:
            case TelephonyManager.NETWORK_TYPE_UMTS: return "3G";
            default: return "";
        }
    }
}

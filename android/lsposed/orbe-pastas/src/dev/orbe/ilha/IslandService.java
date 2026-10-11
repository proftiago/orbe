package dev.orbe.ilha;

import dev.orbe.pastas.R;

import android.accessibilityservice.AccessibilityService;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.res.Configuration;
import android.os.BatteryManager;
import android.view.accessibility.AccessibilityEvent;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * Serviço de acessibilidade: é o que permite desenhar a ilha por cima de tudo,
 * inclusive da barra de status. Não lê o conteúdo da tela. Também avisa
 * quando o carregador é ligado e quando a bateria fica fraca.
 */
public class IslandService extends AccessibilityService {
    private Island island;

    private final BroadcastReceiver power = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) {
            if (island == null || !Cfg.on(c, Cfg.CHARGE)) return;
            Intent b = c.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
            int level = b == null ? 0 : Math.round(100f * b.getIntExtra(BatteryManager.EXTRA_LEVEL, 0)
                    / Math.max(1, b.getIntExtra(BatteryManager.EXTRA_SCALE, 100)));
            if (Intent.ACTION_POWER_CONNECTED.equals(i.getAction())) charging(level, Hub.GREEN, "Carregando");
            else if (Intent.ACTION_BATTERY_LOW.equals(i.getAction())) charging(level, Hub.RED, "Bateria fraca");
        }
    };

    void charging(int level, int color, String label) {
        Icons.Icon bolt = new Icons.Icon(this, Icons.BOLT, color);
        bolt.setProgress(level / 100f);
        bolt.setLayoutParams(new LinearLayout.LayoutParams(island.px(22), island.px(22)));
        LinearLayout right = new LinearLayout(this);
        TextView l = island.text(label + "  ", 13, Hub.DIM, false, 1);
        TextView pct = island.text(level + "%", 14, color, true, 1);
        if (island.compactW() >= 200) right.addView(l);      // pílula estreita: só a porcentagem
        right.addView(pct);
        island.flash(bolt, right, 3200);
    }

    private final android.content.SharedPreferences.OnSharedPreferenceChangeListener prefsCb = (sp, key) -> {
        if (key != null && key.startsWith("ilha_") && island != null) {
            island.detach();
            island = new Island(this, Hub.I);
            Hub.I.island = island;
            island.attach();
        }
    };

    @Override protected void onServiceConnected() {
        android.accessibilityservice.AccessibilityServiceInfo info = getServiceInfo();
        if (info != null) {
            info.flags |= android.accessibilityservice.AccessibilityServiceInfo.FLAG_REQUEST_FILTER_KEY_EVENTS;
            setServiceInfo(info);
        }
        Cfg.prefs(this).registerOnSharedPreferenceChangeListener(prefsCb);
        Hub.I.ctx = getApplicationContext();
        island = new Island(this, Hub.I);
        Hub.I.island = island;
        island.attach();
        island.setHidden(getResources().getConfiguration().orientation == Configuration.ORIENTATION_LANDSCAPE);
        IntentFilter f = new IntentFilter();
        f.addAction(Intent.ACTION_POWER_CONNECTED);
        f.addAction(Intent.ACTION_BATTERY_LOW);
        registerReceiver(power, f, Context.RECEIVER_EXPORTED);
        registerReceiver(test, new IntentFilter("dev.orbe.ilha.TESTE"), Context.RECEIVER_NOT_EXPORTED);
    }

    /** Testes pela tela do app (MainActivity). */
    private final BroadcastReceiver test = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) {
            if (island == null) return;
            String w = i.getStringExtra("o");
            if (w != null && w.startsWith("estilo:")) {            // teste: troca o estilo
                Cfg.prefs(c).edit().putString(Cfg.STYLE, w.substring(7)).apply();
                return;
            }
            if ("carregador".equals(w)) charging(83, Hub.GREEN, "Carregando");
            else if ("musica".equals(w) && Hub.I.media != null) island.expand(Hub.I.media);
            else if ("aviso".equals(w)) island.banner(getDrawable(R.drawable.ic_launcher), null,
                    "Orbe Ilha", "É assim que as mensagens aparecem aqui em cima.", null, 4200);
        }
    };

    @Override public void onConfigurationChanged(Configuration c) {
        super.onConfigurationChanged(c);
        if (island != null) {
            island.detach();
            island.attach();       // tela girou ou mudou de tamanho: recalcula a câmera
            island.setHidden(c.orientation == Configuration.ORIENTATION_LANDSCAPE);
        }
    }

    @Override public void onAccessibilityEvent(AccessibilityEvent e) { }

    private VolumePanel volume;

    /** Botões de volume: com a tela ligada, o painel do Orbe (estilo ColorOS) assume. */
    @Override protected boolean onKeyEvent(android.view.KeyEvent e) {
        int k = e.getKeyCode();
        if (k != android.view.KeyEvent.KEYCODE_VOLUME_UP && k != android.view.KeyEvent.KEYCODE_VOLUME_DOWN) return false;
        if (!Cfg.on(this, Cfg.VOLUME)) return false;
        android.os.PowerManager pm = getSystemService(android.os.PowerManager.class);
        if (pm == null || !pm.isInteractive()) return false;           // tela desligada: comportamento normal
        android.media.AudioManager am = getSystemService(android.media.AudioManager.class);
        if (am != null && am.getMode() == android.media.AudioManager.MODE_RINGTONE) return false;   // tocando: o sistema silencia
        if (e.getAction() == android.view.KeyEvent.ACTION_DOWN) {
            if (volume == null) volume = new VolumePanel(this);
            try { volume.step(k == android.view.KeyEvent.KEYCODE_VOLUME_UP ? 1 : -1); }
            catch (Throwable t) { android.util.Log.w("OrbeVolume", t); return false; }
        }
        return true;
    }

    @Override public void onInterrupt() { }

    @Override public void onDestroy() {
        try { unregisterReceiver(power); unregisterReceiver(test); } catch (Exception ignored) { }
        if (island != null) island.detach();
        if (volume != null) volume.hide();
        Hub.I.island = null;
        super.onDestroy();
    }
}

package dev.orbe.home;

import android.graphics.Typeface;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.text.SimpleDateFormat;
import java.util.Calendar;
import java.util.Date;
import java.util.List;

/** StandBy (como no iPhone): carregando e deitado na horizontal, a tela vira um relógio grande
 *  com a agenda, o clima e a bateria. À noite fica vermelho e fraco, para não ofuscar. */
final class StandBy {
    private final Home h;
    private FrameLayout root;
    private LinearLayout box;
    private TextView time, date, next, nextWhen, weather, battery;
    private int rot;
    private long landSince, portSince;
    boolean charging;
    int level = -1;

    StandBy(Home h) { this.h = h; }

    boolean showing() { return root != null; }

    /** Sensor de gravidade (m/s²): x grande = celular de lado. */
    void sensor(float x, float y) {
        if (!Prefs.standby()) return;
        long now = System.currentTimeMillis();
        boolean land = Math.abs(x) > 7f && Math.abs(y) < 4f;
        boolean port = Math.abs(y) > 6f;
        landSince = land ? (landSince == 0 ? now : landSince) : 0;
        portSince = port ? (portSince == 0 ? now : portSince) : 0;
        if (!showing() && charging && land && now - landSince > 1500 && !h.editing) show(x > 0 ? 90 : -90);
        else if (showing() && port && now - portSince > 1000) hide();
        else if (showing() && land && (x > 0 ? 90 : -90) != rot && now - landSince > 800) { hide(); show(x > 0 ? 90 : -90); }
    }

    void power(boolean plugged, int lv) {
        charging = plugged;
        if (lv >= 0) level = lv;
        if (!plugged && showing()) hide();
        else if (showing()) tick();
    }

    void show(int rotation) {
        rot = rotation;
        int w = h.screenW, hh = h.screenH;
        root = new FrameLayout(h);
        root.setBackgroundColor(0xFF000000);
        root.setClickable(true);
        root.setOnClickListener(v -> hide());          // toque: volta para a tela de início
        // O conteúdo é montado deitado (largura = altura da tela) e girado
        box = new LinearLayout(h);
        box.setGravity(Gravity.CENTER_VERTICAL);
        box.setPadding(Ui.dp(40), Ui.dp(20), Ui.dp(40), Ui.dp(20));
        LinearLayout left = new LinearLayout(h);
        left.setOrientation(LinearLayout.VERTICAL);
        left.setGravity(Gravity.CENTER);
        time = Ui.text(h, "", 1, Ui.WHITE, 600);
        time.setSingleLine();
        // O maior tamanho que cabe na parte esquerda (60% da largura deitada) e em 55% da altura
        android.graphics.Paint pm = new android.graphics.Paint();
        pm.setTypeface(Typeface.create(Typeface.DEFAULT, 600, false));
        pm.setTextSize(100);
        pm.setLetterSpacing(-0.03f);
        float avail = (hh - Ui.dp(80)) * 1.45f / 2.45f - Ui.dp(10);
        time.setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX, Math.min(w * 0.55f, 100f * avail / pm.measureText("00:00")));
        time.setFontFeatureSettings("tnum");
        time.setLetterSpacing(-0.03f);
        left.addView(time);
        date = Ui.text(h, "", 22, 0xB3FFFFFF, 600);
        date.setGravity(Gravity.CENTER);
        left.addView(date);
        box.addView(left, new LinearLayout.LayoutParams(0, -1, 1.45f));
        LinearLayout right = new LinearLayout(h);
        right.setOrientation(LinearLayout.VERTICAL);
        right.setGravity(Gravity.CENTER_VERTICAL);
        right.setPadding(Ui.dp(28), 0, 0, 0);
        nextWhen = Ui.text(h, "", 15, 0x99FFFFFF, 700);
        nextWhen.setLetterSpacing(0.06f);
        right.addView(nextWhen);
        next = Ui.text(h, "", 26, Ui.WHITE, 700);
        next.setMaxLines(2);
        right.addView(next);
        weather = Ui.text(h, "", 22, 0xCCFFFFFF, 600);
        weather.setPadding(0, Ui.dp(22), 0, 0);
        right.addView(weather);
        battery = Ui.text(h, "", 18, 0x99FFFFFF, 600);
        battery.setPadding(0, Ui.dp(14), 0, 0);
        right.addView(battery);
        box.addView(right, new LinearLayout.LayoutParams(0, -1, 1f));
        FrameLayout.LayoutParams bl = new FrameLayout.LayoutParams(hh, w, Gravity.CENTER);
        root.addView(box, bl);
        box.setRotation(rotation);
        h.root.addView(root, new FrameLayout.LayoutParams(-1, -1));
        root.setAlpha(0f);
        root.animate().alpha(1f).setDuration(400).start();
        h.getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        // Tela inteira: some a barra de status e a de navegação
        android.view.WindowInsetsController ic = h.getWindow().getInsetsController();
        if (ic != null) {
            ic.setSystemBarsBehavior(android.view.WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
            ic.hide(android.view.WindowInsets.Type.systemBars());
            root.postDelayed(() -> { if (root != null) ic.hide(android.view.WindowInsets.Type.systemBars()); }, 300);
        }
        tick();
        Weather.refresh(h, false, this::tick);
    }

    void hide() {
        if (root == null) return;
        View r = root;
        root = null;
        h.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        android.view.WindowInsetsController ic = h.getWindow().getInsetsController();
        if (ic != null) ic.show(android.view.WindowInsets.Type.systemBars());
        r.animate().alpha(0f).setDuration(250).withEndAction(() -> h.root.removeView(r)).start();
    }

    /** A cada minuto (e quando a bateria muda). */
    void tick() {
        if (root == null) return;
        Date now = new Date();
        Calendar c = Calendar.getInstance();
        int hr = c.get(Calendar.HOUR_OF_DAY);
        boolean night = hr >= 22 || hr < 6;
        // Noite: tudo em vermelho e mais fraco (como o StandBy do iPhone)
        int ink = night ? 0xFFB3261E : Ui.WHITE, ink2 = night ? 0x99B3261E : 0xB3FFFFFF;
        time.setTextColor(ink);
        date.setTextColor(ink2);
        next.setTextColor(ink);
        nextWhen.setTextColor(ink2);
        weather.setTextColor(ink2);
        battery.setTextColor(ink2);
        box.setAlpha(night ? 0.75f : 1f);
        time.setText(new SimpleDateFormat("HH:mm", Tr.loc()).format(now));
        String d = new SimpleDateFormat(Tr.date("EEEE, d 'de' MMMM"), Tr.loc()).format(now);
        date.setText(d.substring(0, 1).toUpperCase() + d.substring(1));
        List<OrbeWidgets.Event> ev = OrbeWidgets.events(h, 4);
        OrbeWidgets.Event e = null;
        if (ev != null) for (OrbeWidgets.Event x : ev) if (!x.allDay && x.end > System.currentTimeMillis()) { e = x; break; }
        if (e != null) {
            SimpleDateFormat hm = new SimpleDateFormat("HH:mm", Tr.loc());
            boolean nowOn = e.begin <= System.currentTimeMillis();
            String when = (nowOn ? Tr.t("Agora") : OrbeWidgets.sameDay(e.begin, System.currentTimeMillis()) ? Tr.t("Hoje") : Tr.t("Amanhã"))
                + " · " + hm.format(new Date(e.begin)) + "–" + hm.format(new Date(e.end));
            nextWhen.setText(when.toUpperCase());
            next.setText(e.title == null ? Tr.t("(sem título)") : e.title);
        } else {
            nextWhen.setText(Tr.t("AGENDA"));
            next.setText(Tr.t("Nada marcado para hoje e amanhã"));
        }
        weather.setText(Weather.ok ? Weather.temp + "°  " + Weather.text(Weather.code) + (Weather.city.isEmpty() ? "" : " · " + Weather.city) : "");
        battery.setText(level >= 0 ? "⚡ " + level + "%" : "");
        time.setTypeface(Typeface.create(Typeface.DEFAULT, 600, false));
    }
}

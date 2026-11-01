package dev.orbe.controle;

import android.animation.ValueAnimator;
import android.content.ComponentName;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Outline;
import android.graphics.PixelFormat;
import android.graphics.RenderEffect;
import android.graphics.Shader;
import android.graphics.drawable.Drawable;
import android.media.AudioManager;
import android.media.MediaMetadata;
import android.media.session.MediaController;
import android.media.session.MediaSessionManager;
import android.media.session.PlaybackState;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewOutlineProvider;
import android.view.WindowManager;
import android.view.animation.DecelerateInterpolator;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** A Central de Controle: janela por cima de tudo, aberta pelo gesto do Gatilho.
 *  Cartões de Wi-Fi e dados, música, barras de brilho e volume e a grade de botões. */
final class Painel extends FrameLayout {
    private final Gatilho s;
    private final WindowManager wm;
    private final Estado estado;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final View dim;
    private final LinearLayout content;
    private WindowManager.LayoutParams lp;
    private boolean added, closing;
    private float progress;
    private ValueAnimator anim;

    private TextView clock, date, wifiSub, dadosSub;
    private View wifiCard, dadosCard;
    private final View[] tileCircles;
    private ImageView[] tileIcons;
    private Barra brilho, volume;
    private FrameLayout media;
    private MediaController controller;
    private final int cell, gap = Ui.dp(12), side = Ui.dp(18);

    Painel(Gatilho s, WindowManager wm) {
        super(s);
        this.s = s;
        this.wm = wm;
        estado = new Estado(s);
        int sw = s.getResources().getDisplayMetrics().widthPixels;
        cell = (sw - 2 * side - 3 * gap) / 4;
        tileCircles = new View[estado.grade.size()];
        tileIcons = new ImageView[estado.grade.size()];
        setFocusable(true);
        setFocusableInTouchMode(true);

        dim = new View(s);
        dim.setBackgroundColor(0x80000000);
        addView(dim, new LayoutParams(-1, -1));
        content = new LinearLayout(s);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setPadding(side, s.statusBar() + Ui.dp(14), side, 0);
        addView(content, new LayoutParams(-1, -2));
        build();
    }

    // ---------- Montagem ----------

    private void build() {
        // Cabeçalho: hora e data à esquerda, ajustes e desligar à direita
        LinearLayout head = new LinearLayout(s);
        head.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout hc = new LinearLayout(s);
        hc.setOrientation(LinearLayout.VERTICAL);
        clock = Ui.text(s, "", 44, Ui.WHITE, 300);
        date = Ui.text(s, "", 14, 0xCCFFFFFF, 500);
        date.setPadding(Ui.dp(2), Ui.dp(4), 0, 0);
        hc.addView(clock);
        hc.addView(date);
        head.addView(hc, new LinearLayout.LayoutParams(0, -2, 1));
        head.addView(roundButton(Icone.get(s, "ic_qs_footer_settings", "ic_settings"), () -> openIntent(new Intent(Settings.ACTION_SETTINGS))));
        View sp = new View(s);
        head.addView(sp, new LinearLayout.LayoutParams(Ui.dp(10), 1));
        head.addView(roundButton(Icone.get(s, "ic_qs_footer_power", "ic_lock_power_off"), () -> {
            close();
            ui.postDelayed(() -> s.performGlobalAction(android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_POWER_DIALOG), 250);
        }));
        content.addView(head);

        // Linha 1: Wi-Fi e dados móveis
        LinearLayout r1 = new LinearLayout(s);
        wifiCard = wideCard(estado.wifi, true);
        dadosCard = wideCard(estado.dados, false);
        LinearLayout.LayoutParams c1 = new LinearLayout.LayoutParams(0, Ui.dp(68), 1);
        r1.addView(wifiCard, c1);
        LinearLayout.LayoutParams c2 = new LinearLayout.LayoutParams(0, Ui.dp(68), 1);
        c2.leftMargin = gap;
        r1.addView(dadosCard, c2);
        LinearLayout.LayoutParams r1l = new LinearLayout.LayoutParams(-1, -2);
        r1l.topMargin = Ui.dp(20);
        content.addView(r1, r1l);

        // Linha 2: música (2×2) e as barras de brilho e volume (1×2 cada)
        LinearLayout r2 = new LinearLayout(s);
        int big = 2 * cell + gap;
        media = new FrameLayout(s);
        r2.addView(media, new LinearLayout.LayoutParams(big, big));
        brilho = new Barra(s, Icone.get(s, "ic_brightness_medium", "ic_brightness_full"), readBrightness());
        brilho.setListener((v, done) -> writeBrightness(v));
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(cell, big);
        bl.leftMargin = gap;
        r2.addView(brilho, bl);
        AudioManager am = s.getSystemService(AudioManager.class);
        int max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC);
        volume = new Barra(s, Icone.get(s, "ic_volume_media", "ic_audio_vol", "ic_app_volume"),
            am.getStreamVolume(AudioManager.STREAM_MUSIC) / (float) max);
        volume.setListener((v, done) -> am.setStreamVolume(AudioManager.STREAM_MUSIC, Math.round(v * max), 0));
        LinearLayout.LayoutParams vl = new LinearLayout.LayoutParams(cell, big);
        vl.leftMargin = gap;
        r2.addView(volume, vl);
        LinearLayout.LayoutParams r2l = new LinearLayout.LayoutParams(-1, -2);
        r2l.topMargin = gap;
        content.addView(r2, r2l);

        // Grade de botões redondos, 4 por linha
        LinearLayout row = null;
        for (int i = 0; i < estado.grade.size(); i++) {
            if (i % 4 == 0) {
                row = new LinearLayout(s);
                LinearLayout.LayoutParams rl = new LinearLayout.LayoutParams(-1, -2);
                rl.topMargin = Ui.dp(i == 0 ? 20 : 14);
                content.addView(row, rl);
            }
            LinearLayout.LayoutParams tl = new LinearLayout.LayoutParams(cell, -2);
            if (i % 4 > 0) tl.leftMargin = gap;
            row.addView(tile(i), tl);
        }

        // Alça embaixo: puxe para cima para fechar
        View handle = new View(s);
        handle.setBackground(Ui.rounded(0x80FFFFFF, 3));
        LinearLayout.LayoutParams hl = new LinearLayout.LayoutParams(Ui.dp(44), Ui.dp(5));
        hl.gravity = Gravity.CENTER_HORIZONTAL;
        hl.topMargin = Ui.dp(26);
        hl.bottomMargin = Ui.dp(20);
        content.addView(handle, hl);
    }

    private View roundButton(Drawable icon, Runnable r) {
        ImageView b = new ImageView(s);
        b.setImageDrawable(icon);
        b.setColorFilter(Ui.WHITE);
        b.setPadding(Ui.dp(11), Ui.dp(11), Ui.dp(11), Ui.dp(11));
        b.setBackground(Ui.glass(22));
        b.setOnClickListener(v -> { Ui.haptic(v); r.run(); });
        b.setLayoutParams(new LinearLayout.LayoutParams(Ui.dp(44), Ui.dp(44)));
        return b;
    }

    private View wideCard(Estado.Botao b, boolean isWifi) {
        LinearLayout c = new LinearLayout(s);
        c.setGravity(Gravity.CENTER_VERTICAL);
        c.setPadding(Ui.dp(14), 0, Ui.dp(10), 0);
        ImageView ic = new ImageView(s);
        ic.setImageDrawable(Icone.get(s, b.icons));
        c.addView(ic, new LinearLayout.LayoutParams(Ui.dp(24), Ui.dp(24)));
        LinearLayout tx = new LinearLayout(s);
        tx.setOrientation(LinearLayout.VERTICAL);
        tx.setPadding(Ui.dp(12), 0, 0, 0);
        TextView t = Ui.text(s, b.label, 15, Ui.WHITE, 600);
        t.setSingleLine();
        tx.addView(t);
        TextView sub = Ui.text(s, "", 12, 0xCCFFFFFF, 500);
        sub.setSingleLine();
        sub.setEllipsize(TextUtils.TruncateAt.END);
        sub.setPadding(0, Ui.dp(3), 0, 0);
        tx.addView(sub);
        c.addView(tx, new LinearLayout.LayoutParams(0, -2, 1));
        if (isWifi) wifiSub = sub; else dadosSub = sub;
        c.setTag(ic);
        c.setOnClickListener(v -> toggle(b, () -> paintCard(c, b)));
        c.setOnLongClickListener(v -> { openIntent(new Intent(b.settings)); return true; });
        return c;
    }

    private View tile(int i) {
        Estado.Botao b = estado.grade.get(i);
        LinearLayout t = new LinearLayout(s);
        t.setOrientation(LinearLayout.VERTICAL);
        t.setGravity(Gravity.CENTER_HORIZONTAL);
        FrameLayout circle = new FrameLayout(s);
        ImageView ic = new ImageView(s);
        ic.setImageDrawable(Icone.get(s, b.icons));
        int is = Ui.dp(26);
        circle.addView(ic, new LayoutParams(is, is, Gravity.CENTER));
        int d = Math.round(cell * 0.78f);
        t.addView(circle, new LinearLayout.LayoutParams(d, d));
        TextView l = Ui.text(s, b.label, 12, 0xE6FFFFFF, 500);
        l.setSingleLine();
        l.setEllipsize(TextUtils.TruncateAt.END);
        l.setGravity(Gravity.CENTER);
        l.setPadding(0, Ui.dp(7), 0, 0);
        t.addView(l, new LinearLayout.LayoutParams(-1, -2));
        tileCircles[i] = circle;
        tileIcons[i] = ic;
        circle.setOnClickListener(v -> {
            if (Estado.isAction(b)) { Ui.haptic(v); close(); b.mudar.set(true, null); return; }
            toggle(b, () -> paintTile(i));
        });
        if (b.settings != null) circle.setOnLongClickListener(v -> { openIntent(new Intent(b.settings)); return true; });
        return t;
    }

    // ---------- Estado na tela ----------

    private void toggle(Estado.Botao b, Runnable paint) {
        Ui.haptic(this);
        boolean to = !b.on;
        b.on = to;                     // mostra na hora; confirma lendo de novo depois
        paint.run();
        b.mudar.set(to, () -> ui.postDelayed(() -> { b.refresh(); paint.run(); if (b == estado.wifi || b == estado.dados) subtitles(); }, 500));
    }

    private void paintCard(View c, Estado.Botao b) {
        c.setBackground(b.on ? Ui.rounded(Ui.accent, 22) : Ui.glass(22));
        ((ImageView) c.getTag()).setColorFilter(Ui.WHITE);
    }

    private void paintTile(int i) {
        Estado.Botao b = estado.grade.get(i);
        boolean on = b.on && !Estado.isAction(b);
        android.graphics.drawable.GradientDrawable g = on ? Ui.rounded(Ui.accent, 100) : Ui.glass(100);
        tileCircles[i].setBackground(g);
        tileIcons[i].setColorFilter(Ui.WHITE);
    }

    private void refreshAll() {
        Date now = new Date();
        clock.setText(new SimpleDateFormat("HH:mm", Ui.loc()).format(now));
        String d = new SimpleDateFormat(Ui.loc().getLanguage().equals("pt") ? "EEEE, d 'de' MMMM" : "EEEE, MMMM d", Ui.loc()).format(now);
        date.setText(d.substring(0, 1).toUpperCase(Ui.loc()) + d.substring(1));
        estado.wifi.refresh();
        estado.dados.refresh();
        paintCard(wifiCard, estado.wifi);
        paintCard(dadosCard, estado.dados);
        subtitles();
        for (int i = 0; i < estado.grade.size(); i++) { estado.grade.get(i).refresh(); paintTile(i); }
        brilho.setValue(readBrightness());
        AudioManager am = s.getSystemService(AudioManager.class);
        volume.setValue(am.getStreamVolume(AudioManager.STREAM_MUSIC) / (float) am.getStreamMaxVolume(AudioManager.STREAM_MUSIC));
        fillMedia();
    }

    private void subtitles() {
        dadosSub.setText(estado.dados.on ? estado.operadora() : Ui.t("Desligado"));
        if (!estado.wifi.on) { wifiSub.setText(Ui.t("Desligado")); return; }
        wifiSub.setText(Ui.t("Ligado"));
        // O nome da rede sem pedir localização: o root pergunta ao serviço de Wi-Fi
        Su.read("cmd wifi status", out -> {
            Matcher m = Pattern.compile("connected to \"([^\"]+)\"").matcher(out);
            if (m.find() && estado.wifi.on) wifiSub.setText(m.group(1));
        });
    }

    private final Runnable tick = new Runnable() {
        @Override public void run() {
            if (!added) return;
            clock.setText(new SimpleDateFormat("HH:mm", Ui.loc()).format(new Date()));
            ui.postDelayed(this, 15_000);
        }
    };

    // ---------- Brilho ----------

    /** Curva perceptiva: metade da barra ≈ um quarto do brilho (como no sistema). */
    private float readBrightness() {
        int b = Settings.System.getInt(s.getContentResolver(), Settings.System.SCREEN_BRIGHTNESS, 128);
        return (float) Math.sqrt(Math.max(0, b - 1) / 254f);
    }

    private void writeBrightness(float v) {
        int b = 1 + Math.round(254 * v * v);
        try {
            Settings.System.putInt(s.getContentResolver(), Settings.System.SCREEN_BRIGHTNESS_MODE, Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL);
            Settings.System.putInt(s.getContentResolver(), Settings.System.SCREEN_BRIGHTNESS, b);
        } catch (Exception e) {
            Su.run("settings put system screen_brightness_mode 0; settings put system screen_brightness " + b, null);
        }
    }

    // ---------- Música ----------

    private final MediaController.Callback mediaCb = new MediaController.Callback() {
        @Override public void onPlaybackStateChanged(PlaybackState st) { fillMedia(); }
        @Override public void onMetadataChanged(MediaMetadata m) { fillMedia(); }
    };

    private MediaController pickController() {
        try {
            List<MediaController> l = s.getSystemService(MediaSessionManager.class)
                .getActiveSessions(new ComponentName(s, Midia.class));
            MediaController first = null;
            for (MediaController c : l) {
                if (c.getMetadata() == null) continue;
                if (first == null) first = c;
                PlaybackState st = c.getPlaybackState();
                if (st != null && st.getState() == PlaybackState.STATE_PLAYING) return c;
            }
            return first;
        } catch (Exception e) {
            return null;
        }
    }

    private void fillMedia() {
        MediaController c = pickController();
        if (c != controller) {
            if (controller != null) controller.unregisterCallback(mediaCb);
            controller = c;
            if (c != null) c.registerCallback(mediaCb, ui);
        }
        media.removeAllViews();
        media.setBackground(Ui.glass(26));
        media.setClipToOutline(true);
        media.setOutlineProvider(new ViewOutlineProvider() {
            @Override public void getOutline(View v, Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), Ui.dp(26)); }
        });
        MediaMetadata m = c == null ? null : c.getMetadata();
        Bitmap art = m == null ? null : m.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
        if (art == null && m != null) art = m.getBitmap(MediaMetadata.METADATA_KEY_ART);
        if (art != null) {
            // Capa desfocada no fundo, escurecida para o texto aparecer
            ImageView bg = new ImageView(s);
            bg.setScaleType(ImageView.ScaleType.CENTER_CROP);
            bg.setImageBitmap(art);
            bg.setRenderEffect(RenderEffect.createBlurEffect(Ui.dp(18), Ui.dp(18), Shader.TileMode.CLAMP));
            media.addView(bg, new LayoutParams(-1, -1));
            View scrim = new View(s);
            scrim.setBackgroundColor(0x66000000);
            media.addView(scrim, new LayoutParams(-1, -1));
        }
        LinearLayout col = new LinearLayout(s);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(Ui.dp(16), Ui.dp(16), Ui.dp(16), Ui.dp(14));
        media.addView(col, new LayoutParams(-1, -1));
        if (m == null) {
            ImageView note = new ImageView(s);
            note.setImageDrawable(Icone.get(s, "ic_media_play", "ic_music_note"));
            note.setColorFilter(0xB3FFFFFF);
            col.addView(note, new LinearLayout.LayoutParams(Ui.dp(28), Ui.dp(28)));
            View g = new View(s);
            col.addView(g, new LinearLayout.LayoutParams(1, 0, 1));
            col.addView(Ui.text(s, Ui.t("Nada tocando"), 15, Ui.WHITE, 600));
            TextView h = Ui.text(s, Ui.t("Toque num app de música"), 12, 0xB3FFFFFF, 500);
            h.setPadding(0, Ui.dp(4), 0, 0);
            col.addView(h);
            media.setOnClickListener(null);
            return;
        }
        if (art != null) {
            ImageView cover = new ImageView(s);
            cover.setScaleType(ImageView.ScaleType.CENTER_CROP);
            cover.setImageBitmap(art);
            cover.setClipToOutline(true);
            cover.setOutlineProvider(new ViewOutlineProvider() {
                @Override public void getOutline(View v, Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), Ui.dp(10)); }
            });
            col.addView(cover, new LinearLayout.LayoutParams(Ui.dp(48), Ui.dp(48)));
        }
        View g = new View(s);
        col.addView(g, new LinearLayout.LayoutParams(1, 0, 1));
        TextView title = Ui.text(s, str(m.getText(MediaMetadata.METADATA_KEY_TITLE)), 15, Ui.WHITE, 600);
        title.setSingleLine();
        title.setEllipsize(TextUtils.TruncateAt.END);
        col.addView(title);
        CharSequence ar = m.getText(MediaMetadata.METADATA_KEY_ARTIST);
        TextView artist = Ui.text(s, str(ar), 12, 0xCCFFFFFF, 500);
        artist.setSingleLine();
        artist.setEllipsize(TextUtils.TruncateAt.END);
        artist.setPadding(0, Ui.dp(3), 0, Ui.dp(10));
        col.addView(artist);
        LinearLayout ctl = new LinearLayout(s);
        ctl.setGravity(Gravity.CENTER_VERTICAL);
        PlaybackState st = c.getPlaybackState();
        boolean playing = st != null && st.getState() == PlaybackState.STATE_PLAYING;
        ctl.addView(mediaButton("ic_media_prev", () -> c.getTransportControls().skipToPrevious()), new LinearLayout.LayoutParams(0, Ui.dp(32), 1));
        ctl.addView(mediaButton(playing ? "ic_media_pause" : "ic_media_play",
            () -> { if (playing) c.getTransportControls().pause(); else c.getTransportControls().play(); }), new LinearLayout.LayoutParams(0, Ui.dp(36), 1));
        ctl.addView(mediaButton("ic_media_next", () -> c.getTransportControls().skipToNext()), new LinearLayout.LayoutParams(0, Ui.dp(32), 1));
        col.addView(ctl, new LinearLayout.LayoutParams(-1, -2));
        media.setOnClickListener(v -> {
            try { if (c.getSessionActivity() != null) { c.getSessionActivity().send(); close(); } } catch (Exception ignored) { }
        });
    }

    private View mediaButton(String icon, Runnable r) {
        ImageView b = new ImageView(s);
        b.setImageDrawable(Icone.get(s, icon));
        b.setColorFilter(Ui.WHITE);
        b.setOnClickListener(v -> { Ui.haptic(v); r.run(); });
        return b;
    }

    private static String str(CharSequence c) { return c == null ? "" : c.toString(); }

    // ---------- Janela, abrir e fechar ----------

    private void ensureAdded() {
        if (added) return;
        lp = new WindowManager.LayoutParams(-1, -1, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
                | WindowManager.LayoutParams.FLAG_BLUR_BEHIND, PixelFormat.TRANSLUCENT);
        lp.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS;
        lp.setBlurBehindRadius(0);
        lp.setFitInsetsTypes(0);
        lp.gravity = Gravity.TOP;
        setProgress(0f);
        wm.addView(this, lp);
        added = true;
        closing = false;
        refreshAll();
        ui.post(tick);
        requestFocus();
    }

    private void setProgress(float p) {
        progress = Math.max(0f, Math.min(1f, p));
        dim.setAlpha(progress);
        content.setAlpha(Math.min(1f, progress * 1.5f));
        content.setTranslationY(-(1f - progress) * Ui.dp(70));
        float sc = 0.94f + 0.06f * progress;
        content.setScaleX(sc);
        content.setScaleY(sc);
        if (added && lp != null) {
            int r = Math.round(Ui.dp(34) * progress);
            if (r != lp.getBlurBehindRadius()) { lp.setBlurBehindRadius(r); wm.updateViewLayout(this, lp); }
        }
    }

    /** Arraste vindo do Gatilho: dy em pixels desde o começo do gesto. */
    void drag(float dy) {
        if (anim != null) anim.cancel();
        ensureAdded();
        setProgress(dy / Ui.dp(260));
    }

    void release(float velocity) {
        if (!added) return;
        boolean open = velocity > Ui.dp(500) || (velocity > -Ui.dp(300) && progress > 0.3f);
        animateTo(open ? 1f : 0f);
    }

    void open() { ensureAdded(); animateTo(1f); }

    void close() { if (added && !closing) animateTo(0f); }

    boolean isOpen() { return added; }

    private void animateTo(float target) {
        if (anim != null) anim.cancel();
        closing = target == 0f;
        anim = ValueAnimator.ofFloat(progress, target);
        anim.setDuration(Math.round(260 * Math.abs(target - progress)) + 60);
        anim.setInterpolator(new DecelerateInterpolator(2f));
        anim.addUpdateListener(a -> setProgress((float) a.getAnimatedValue()));
        anim.addListener(new android.animation.AnimatorListenerAdapter() {
            private boolean cancelled;
            @Override public void onAnimationCancel(android.animation.Animator a) { cancelled = true; }
            @Override public void onAnimationEnd(android.animation.Animator a) {
                if (!cancelled && target == 0f) remove();
            }
        });
        anim.start();
    }

    void remove() {
        if (!added) return;
        added = false;
        closing = false;
        ui.removeCallbacks(tick);
        if (controller != null) { controller.unregisterCallback(mediaCb); controller = null; }
        try { wm.removeView(this); } catch (Exception ignored) { }
    }

    private void openIntent(Intent i) {
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        try { s.startActivity(i); } catch (Exception ignored) { }
        close();
    }

    // ---------- Toques fora dos botões: tocar fecha, puxar para cima fecha acompanhando o dedo ----------

    private float downY;
    private boolean draggingUp;
    private android.view.VelocityTracker vt;

    @Override public boolean onInterceptTouchEvent(MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN: downY = e.getRawY(); draggingUp = false; break;
            case MotionEvent.ACTION_MOVE:
                if (downY - e.getRawY() > Ui.dp(14)) { draggingUp = true; return true; }
                break;
        }
        return false;
    }

    @Override public boolean onTouchEvent(MotionEvent e) {
        if (vt == null) vt = android.view.VelocityTracker.obtain();
        vt.addMovement(e);
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN: downY = e.getRawY(); return true;
            case MotionEvent.ACTION_MOVE: {
                float up = downY - e.getRawY();
                if (up > Ui.dp(14)) draggingUp = true;
                if (draggingUp) { if (anim != null) anim.cancel(); setProgress(1f - up / Ui.dp(320)); }
                return true;
            }
            case MotionEvent.ACTION_UP: {
                vt.computeCurrentVelocity(1000);
                float v = vt.getYVelocity();
                vt.recycle();
                vt = null;
                if (draggingUp) animateTo(v < -Ui.dp(400) || progress < 0.75f ? 0f : 1f);
                else close();
                return true;
            }
            case MotionEvent.ACTION_CANCEL:
                if (vt != null) { vt.recycle(); vt = null; }
                animateTo(1f);
                return true;
        }
        return false;
    }

    @Override public boolean dispatchKeyEvent(KeyEvent e) {
        if (e.getKeyCode() == KeyEvent.KEYCODE_BACK) {
            if (e.getAction() == KeyEvent.ACTION_UP) close();
            return true;
        }
        return super.dispatchKeyEvent(e);
    }
}

package dev.orbe.pastas;

import android.app.Activity;
import android.app.PendingIntent;
import android.content.ComponentName;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Outline;
import android.graphics.Paint;
import android.graphics.RenderEffect;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.media.AudioManager;
import android.media.MediaMetadata;
import android.media.session.MediaController;
import android.media.session.MediaSessionManager;
import android.media.session.PlaybackState;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewOutlineProvider;
import android.view.WindowInsets;
import android.view.animation.PathInterpolator;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.util.List;

/**
 * Player do Orbe, no estilo do iPhone: abre ao tocar no cartão de música da
 * Central de Controle. Capa grande, fundo com a própria capa desfocada,
 * progresso arrastável, controles e volume. Deslize para baixo para fechar.
 */
public class PlayerActivity extends Activity {
    private float dp;
    private MediaController mc;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private ImageView bg, art;
    private TextView title, artist, pos, rem, appName;
    private Scrub progress, volume;
    private Btn play;
    private Bars bars;
    private FrameLayout root;
    private LinearLayout sheet;
    private Bitmap lastArt;
    private float downY;
    // letra
    private Lyrics.View2 lyrics;
    private TextView lyricsBtn;
    private boolean lyricsOn;
    private String lyricsKey;

    private final MediaController.Callback cb = new MediaController.Callback() {
        @Override public void onMetadataChanged(MediaMetadata m) { bind(); }
        @Override public void onPlaybackStateChanged(PlaybackState s) { bind(); }
        @Override public void onSessionDestroyed() { finish(); }
    };
    private final Runnable tick = new Runnable() {
        @Override public void run() { updateProgress(); ui.postDelayed(this, lyricsOn ? 150 : 500); }
    };

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        dp = getResources().getDisplayMetrics().density;
        setShowWhenLocked(true);
        // Janela translúcida com o fundo (o que estiver atrás) desfocado
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarColor(Color.TRANSPARENT);
        getWindow().setDecorFitsSystemWindows(false);
        getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_BLUR_BEHIND
                | android.view.WindowManager.LayoutParams.FLAG_DIM_BEHIND);
        android.view.WindowManager.LayoutParams wl = getWindow().getAttributes();
        wl.setBlurBehindRadius(px(36));
        wl.layoutInDisplayCutoutMode = android.view.WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS;
        getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS);
        wl.dimAmount = 0.28f;
        getWindow().setAttributes(wl);

        root = new FrameLayout(this);
        root.setOnClickListener(v -> close());                 // tocar fora fecha

        // O cartão de vidro (como na foto): claro, translúcido, borda clara
        sheet = new LinearLayout(this);
        sheet.setOrientation(LinearLayout.VERTICAL);
        sheet.setClickable(true);
        GradientDrawable glass = new GradientDrawable();
        glass.setCornerRadius(px(40));
        glass.setColor(0x2EFFFFFF);
        glass.setStroke(Math.max(1, px(1.3f)), 0x80FFFFFF);
        sheet.setBackground(glass);
        sheet.setPadding(px(26), px(26), px(26), px(18));
        int cardW = Math.min(getResources().getDisplayMetrics().widthPixels - px(52), px(420));
        root.addView(sheet, new FrameLayout.LayoutParams(cardW, -2, Gravity.CENTER));

        // capa
        art = new ImageView(this);
        art.setScaleType(ImageView.ScaleType.CENTER_CROP);
        art.setClipToOutline(true);
        art.setOutlineProvider(new ViewOutlineProvider() {
            @Override public void getOutline(View v, Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), px(16)); }
        });
        int side = cardW - px(52);
        FrameLayout artBox = new FrameLayout(this);
        artBox.addView(art, new FrameLayout.LayoutParams(-1, -1));
        lyrics = new Lyrics.View2(this, ms -> { if (mc != null) mc.getTransportControls().seekTo(ms); });
        lyrics.setVisibility(View.GONE);
        artBox.addView(lyrics, new FrameLayout.LayoutParams(-1, -1));
        sheet.addView(artBox, new LinearLayout.LayoutParams(side, side));

        // título (com barrinhas) e artista
        LinearLayout tr = new LinearLayout(this);
        tr.setGravity(Gravity.CENTER_VERTICAL);
        tr.setPadding(0, px(18), 0, 0);
        title = text(19, Color.WHITE, true);
        tr.addView(title, new LinearLayout.LayoutParams(0, -2, 1f));
        bars = new Bars(this);
        LinearLayout.LayoutParams bl = new LinearLayout.LayoutParams(px(26), px(14));
        bl.leftMargin = px(10);
        tr.addView(bars, bl);
        sheet.addView(tr);
        artist = text(16, 0xB3FFFFFF, false);
        sheet.addView(artist);

        // progresso
        progress = new Scrub(this, f -> {
            long d = duration();
            if (mc != null && d > 0) mc.getTransportControls().seekTo((long) (f * d));
        });
        LinearLayout.LayoutParams pl = new LinearLayout.LayoutParams(-1, px(26));
        pl.topMargin = px(16);
        sheet.addView(progress, pl);
        LinearLayout times = new LinearLayout(this);
        pos = text(12, 0x99FFFFFF, false);
        rem = text(12, 0x99FFFFFF, false);
        times.addView(pos, new LinearLayout.LayoutParams(0, -2, 1f));
        times.addView(rem);
        sheet.addView(times, new LinearLayout.LayoutParams(-1, -2));

        // controles
        LinearLayout ctl = new LinearLayout(this);
        ctl.setGravity(Gravity.CENTER);
        ctl.setPadding(0, px(18), 0, px(18));
        Btn prev = new Btn(this, Btn.PREV, () -> { if (mc != null) mc.getTransportControls().skipToPrevious(); });
        play = new Btn(this, Btn.PLAY, () -> {
            if (mc == null) return;
            if (playing()) mc.getTransportControls().pause(); else mc.getTransportControls().play();
        });
        Btn next = new Btn(this, Btn.NEXT, () -> { if (mc != null) mc.getTransportControls().skipToNext(); });
        ctl.addView(prev, new LinearLayout.LayoutParams(px(52), px(52)));
        ctl.addView(space(px(46)));
        ctl.addView(play, new LinearLayout.LayoutParams(px(58), px(58)));
        ctl.addView(space(px(46)));
        ctl.addView(next, new LinearLayout.LayoutParams(px(52), px(52)));
        sheet.addView(ctl, new LinearLayout.LayoutParams(-1, -2));

        // volume, com alto-falantes dos dois lados
        AudioManager am = getSystemService(AudioManager.class);
        LinearLayout vr = new LinearLayout(this);
        vr.setGravity(Gravity.CENTER_VERTICAL);
        vr.addView(new Speaker(this, false), new LinearLayout.LayoutParams(px(18), px(18)));
        volume = new Scrub(this, f -> am.setStreamVolume(AudioManager.STREAM_MUSIC,
                Math.round(f * am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)), 0));
        volume.setValue((float) am.getStreamVolume(AudioManager.STREAM_MUSIC) / am.getStreamMaxVolume(AudioManager.STREAM_MUSIC));
        LinearLayout.LayoutParams vl = new LinearLayout.LayoutParams(0, px(26), 1f);
        vl.leftMargin = vl.rightMargin = px(10);
        vr.addView(volume, vl);
        vr.addView(new Speaker(this, true), new LinearLayout.LayoutParams(px(18), px(18)));
        sheet.addView(vr, new LinearLayout.LayoutParams(-1, -2));

        // botão de baixo: abrir o app (pílula pequena, como o botão de transmitir da foto)
        appName = text(12.5f, 0xE6FFFFFF, true);
        appName.setGravity(Gravity.CENTER);
        appName.setPadding(px(14), px(7), px(14), px(7));
        GradientDrawable ab = new GradientDrawable();
        ab.setColor(0x33FFFFFF);
        ab.setCornerRadius(px(16));
        appName.setBackground(ab);
        appName.setOnClickListener(v -> openApp());
        lyricsBtn = text(12.5f, 0xE6FFFFFF, true);
        lyricsBtn.setText("Letra");
        lyricsBtn.setGravity(Gravity.CENTER);
        lyricsBtn.setPadding(px(14), px(7), px(14), px(7));
        lyricsBtn.setOnClickListener(v -> setLyrics(!lyricsOn, true));
        GradientDrawable lb = new GradientDrawable();
        lb.setColor(0x33FFFFFF);
        lb.setCornerRadius(px(16));
        lyricsBtn.setBackground(lb);
        LinearLayout pills = new LinearLayout(this);
        pills.setGravity(Gravity.CENTER);
        pills.addView(lyricsBtn);
        LinearLayout.LayoutParams anl = new LinearLayout.LayoutParams(-2, -2);
        anl.leftMargin = px(8);
        pills.addView(appName, anl);
        LinearLayout.LayoutParams al = new LinearLayout.LayoutParams(-1, -2);
        al.topMargin = px(14);
        sheet.addView(pills, al);

        setContentView(root);
        connect();
        if (getSharedPreferences("player", MODE_PRIVATE).getBoolean("letra", false)) setLyrics(true, false);

        // entrada: cresce com mola, como o cartão da foto
        sheet.setScaleX(0.86f);
        sheet.setScaleY(0.86f);
        sheet.setAlpha(0f);
        sheet.animate().scaleX(1f).scaleY(1f).alpha(1f).setDuration(480).setInterpolator(new PathInterpolator(0.2f, 1.25f, 0.3f, 1f)).start();
    }

    private void connect() {
        try {
            MediaSessionManager msm = getSystemService(MediaSessionManager.class);
            List<MediaController> list = msm.getActiveSessions(new ComponentName(this, dev.orbe.ilha.NotifService.class));
            for (MediaController c : list) {
                PlaybackState s = c.getPlaybackState();
                if (mc == null || (s != null && s.getState() == PlaybackState.STATE_PLAYING)) mc = c;
            }
        } catch (SecurityException e) {
            mc = null;
        }
        if (mc == null) { empty(); return; }
        mc.registerCallback(cb, ui);
        bind();
    }

    /** Nada tocando: título explicativo e botão para abrir o último app de música. */
    private void empty() {
        title.setText("Nada tocando");
        artist.setText("Abra um app de música para começar");
        art.setImageDrawable(new android.graphics.drawable.ColorDrawable(0x33FFFFFF));
        String pkg = android.provider.Settings.Secure.getString(getContentResolver(), "ax_qs_last_media_package");
        String label = "Abrir o app de música";
        try { label = "Abrir " + getPackageManager().getApplicationLabel(getPackageManager().getApplicationInfo(pkg, 0)); } catch (Exception ignored) { }
        appName.setText(label);
        appName.setOnClickListener(v -> {
            android.content.Intent i = pkg == null ? null : getPackageManager().getLaunchIntentForPackage(pkg);
            if (i != null) startActivity(i);
            finish();
        });
        play.setOnClickListener(v -> {           // tocar: manda "play" para o último app
            android.view.KeyEvent d = new android.view.KeyEvent(android.view.KeyEvent.ACTION_DOWN, android.view.KeyEvent.KEYCODE_MEDIA_PLAY);
            android.view.KeyEvent u = new android.view.KeyEvent(android.view.KeyEvent.ACTION_UP, android.view.KeyEvent.KEYCODE_MEDIA_PLAY);
            AudioManager am = getSystemService(AudioManager.class);
            am.dispatchMediaKeyEvent(d);
            am.dispatchMediaKeyEvent(u);
            ui.postDelayed(this::connect, 900);
        });
    }

    private void bind() {
        if (mc == null) return;
        MediaMetadata m = mc.getMetadata();
        if (m != null) {
            title.setText(s(m.getString(MediaMetadata.METADATA_KEY_TITLE)));
            String a = s(m.getString(MediaMetadata.METADATA_KEY_ARTIST));
            if (a.isEmpty()) a = s(m.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST));
            artist.setText(a);
            Bitmap b = m.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
            if (b == null) b = m.getBitmap(MediaMetadata.METADATA_KEY_ART);
            if (b != null && b != lastArt) {
                lastArt = b;
                art.setImageBitmap(b);
            }
        }
        if (lyricsOn) loadLyrics();
        boolean p = playing();
        play.set(p ? Btn.PAUSE : Btn.PLAY);
        if (bars != null) bars.setPlaying(p);
        // como no iPhone: a capa encolhe um pouco quando pausa
        float sc = p ? 1f : 0.92f;
        art.animate().scaleX(sc).scaleY(sc).setDuration(480).setInterpolator(new PathInterpolator(0.25f, 1.25f, 0.4f, 1f)).start();
        try {
            appName.setText("Abrir " + getPackageManager().getApplicationLabel(
                    getPackageManager().getApplicationInfo(mc.getPackageName(), 0)));
        } catch (Exception e) {
            appName.setText("Abrir o app");
        }
        updateProgress();
    }

    /** Mostra a letra no lugar da capa (com troca suave) ou volta para a capa. */
    private void setLyrics(boolean on, boolean animate) {
        lyricsOn = on;
        getSharedPreferences("player", MODE_PRIVATE).edit().putBoolean("letra", on).apply();
        GradientDrawable bg = new GradientDrawable();
        bg.setCornerRadius(px(16));
        bg.setColor(on ? 0xF2FFFFFF : 0x33FFFFFF);
        lyricsBtn.setBackground(bg);
        lyricsBtn.setTextColor(on ? 0xFF1C1C1E : 0xE6FFFFFF);
        View show = on ? lyrics : art, hide = on ? art : lyrics;
        if (on) loadLyrics();
        show.setVisibility(View.VISIBLE);
        if (animate) {
            show.setAlpha(0f);
            show.animate().alpha(1f).setDuration(260).start();
            hide.animate().alpha(0f).setDuration(200).withEndAction(() -> { hide.setVisibility(View.GONE); hide.setAlpha(1f); }).start();
        } else hide.setVisibility(View.GONE);
        ui.removeCallbacks(tick);
        ui.post(tick);
    }

    private final long openedAt = SystemClock.elapsedRealtime();
    private String testTitle() { return getIntent().getStringExtra("letra_teste_t"); }

    private void loadLyrics() {
        String t, a;
        if (testTitle() != null) {                      // teste (adb): letra de outra música
            t = testTitle();
            a = s(getIntent().getStringExtra("letra_teste_a"));
        } else {
            if (mc == null || mc.getMetadata() == null) { lyrics.setResult(null, "Nada tocando"); return; }
            MediaMetadata m = mc.getMetadata();
            t = s(m.getString(MediaMetadata.METADATA_KEY_TITLE));
            a = s(m.getString(MediaMetadata.METADATA_KEY_ARTIST));
            if (a.isEmpty()) a = s(m.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST));
        }
        String key = a + "|" + t;
        if (key.equals(lyricsKey)) return;
        lyricsKey = key;
        lyrics.setResult(null, "Procurando a letra…");
        final String k = key;
        Lyrics.find(this, t, a, testTitle() != null ? 0 : duration(), r -> {
            if (!k.equals(lyricsKey)) return;                   // a música já mudou
            lyrics.setResult(r, r == null ? "Letra não encontrada" : "");
            updateProgress();
        });
    }

    private boolean playing() {
        PlaybackState s = mc == null ? null : mc.getPlaybackState();
        return s != null && s.getState() == PlaybackState.STATE_PLAYING;
    }

    private long duration() {
        MediaMetadata m = mc == null ? null : mc.getMetadata();
        return m == null ? 0 : m.getLong(MediaMetadata.METADATA_KEY_DURATION);
    }

    private void updateProgress() {
        if (mc == null || progress.dragging) return;
        PlaybackState st = mc.getPlaybackState();
        long p = st == null ? 0 : st.getPosition();
        if (st != null && st.getState() == PlaybackState.STATE_PLAYING)
            p += (long) ((SystemClock.elapsedRealtime() - st.getLastPositionUpdateTime()) * st.getPlaybackSpeed());
        long d = duration();
        progress.setValue(d > 0 ? (float) p / d : 0);
        if (lyricsOn) {
            if (testTitle() != null) lyrics.setPosition(SystemClock.elapsedRealtime() - openedAt + 20000, 0);
            else lyrics.setPosition(p, d);
        }
        pos.setText(clock(p));
        rem.setText(d > 0 ? clock(d) : "");
    }

    private void openApp() {
        PendingIntent pi = mc == null ? null : mc.getSessionActivity();
        if (pi != null) try { pi.send(); } catch (Exception ignored) { }
        finish();
    }

    // deslizar para baixo fecha
    @Override public boolean dispatchTouchEvent(MotionEvent e) {
        if (progress.dragging || volume.dragging) return super.dispatchTouchEvent(e);
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN: downY = e.getRawY(); break;
            case MotionEvent.ACTION_MOVE: {
                float dy = e.getRawY() - downY;
                if (dy > px(16)) { sheet.setTranslationY(dy - px(16)); return true; }
                break;
            }
            case MotionEvent.ACTION_UP: case MotionEvent.ACTION_CANCEL: {
                float dy = e.getRawY() - downY;
                if (dy > px(140)) { close(); return true; }
                if (sheet.getTranslationY() != 0) {
                    sheet.animate().translationY(0).setDuration(380).setInterpolator(new PathInterpolator(0.2f, 1.2f, 0.3f, 1f)).start();
                    if (dy > px(16)) return true;
                }
                break;
            }
        }
        return super.dispatchTouchEvent(e);
    }

    private void close() {
        sheet.animate().scaleX(0.9f).scaleY(0.9f).alpha(0f).setDuration(200)
                .withEndAction(() -> { finish(); overridePendingTransition(0, android.R.anim.fade_out); }).start();
    }

    @Override protected void onResume() { super.onResume(); ui.post(tick); }
    @Override protected void onPause() { super.onPause(); ui.removeCallbacks(tick); }
    @Override protected void onDestroy() { if (mc != null) mc.unregisterCallback(cb); super.onDestroy(); }

    // ---------------------------------------------------------------- peças
    private TextView text(float sp, int color, boolean bold) {
        TextView t = new TextView(this);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setTextColor(color);
        t.setSingleLine(true);
        t.setEllipsize(TextUtils.TruncateAt.END);
        if (bold) t.setTypeface(Typeface.create(Typeface.DEFAULT, 650, false));
        return t;
    }

    private View space(int w) { View v = new View(this); v.setLayoutParams(new LinearLayout.LayoutParams(w, 1)); return v; }
    private int px(float v) { return Math.round(v * dp); }
    private static String s(CharSequence c) { return c == null ? "" : c.toString(); }
    private static String clock(long ms) {
        long sec = Math.max(0, ms / 1000);
        return sec >= 3600 ? String.format("%d:%02d:%02d", sec / 3600, sec % 3600 / 60, sec % 60) : String.format("%d:%02d", sec / 60, sec % 60);
    }

    /** Barra arrastável (progresso e volume): engrossa ao tocar, como no iPhone. */
    static final class Scrub extends View {
        interface OnSet { void set(float f); }
        private final Paint bgP = new Paint(Paint.ANTI_ALIAS_FLAG), fgP = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final OnSet onSet;
        private float value, thick = 6;
        boolean dragging;
        Scrub(Context c, OnSet onSet) {
            super(c);
            this.onSet = onSet;
            bgP.setColor(0x40FFFFFF);
            fgP.setColor(0xE6FFFFFF);
        }
        void setValue(float v) { value = Math.max(0, Math.min(1, v)); invalidate(); }
        @Override protected void onDraw(Canvas c) {
            float d = getResources().getDisplayMetrics().density;
            float h = thick * d, y = getHeight() / 2f, r = h / 2;
            c.drawRoundRect(0, y - r, getWidth(), y + r, r, r, bgP);
            c.drawRoundRect(0, y - r, Math.max(h, getWidth() * value), y + r, r, r, fgP);
        }
        @Override public boolean onTouchEvent(MotionEvent e) {
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    dragging = true;
                    getParent().requestDisallowInterceptTouchEvent(true);
                    animateThick(12);
                case MotionEvent.ACTION_MOVE:
                    setValue(e.getX() / getWidth());
                    if (onSet != null && e.getActionMasked() == MotionEvent.ACTION_MOVE && this.getTag() == null) { }
                    return true;
                case MotionEvent.ACTION_UP: case MotionEvent.ACTION_CANCEL:
                    dragging = false;
                    animateThick(6);
                    if (onSet != null) onSet.set(value);
                    return true;
            }
            return true;
        }
        private void animateThick(float to) {
            android.animation.ValueAnimator a = android.animation.ValueAnimator.ofFloat(thick, to);
            a.setDuration(220);
            a.addUpdateListener(x -> { thick = (float) x.getAnimatedValue(); invalidate(); });
            a.start();
        }
    }

    /** Barrinhas ao lado do título (dançam enquanto toca). */
    static final class Bars extends View {
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        private boolean playing;
        private final long t0 = System.currentTimeMillis();
        Bars(Context c) { super(c); p.setColor(0xCCFFFFFF); }
        void setPlaying(boolean on) { playing = on; invalidate(); }
        @Override protected void onDraw(Canvas c) {
            int n = 6;
            float w = getWidth(), h = getHeight(), bw = w / (n * 1.8f);
            float t = (System.currentTimeMillis() - t0) / 1000f;
            for (int i = 0; i < n; i++) {
                float k = playing ? (float) (0.3 + 0.7 * Math.abs(Math.sin(t * (3 + i * 0.6) + i))) : 0.35f;
                float bh = Math.max(bw, h * k), x = i * bw * 1.8f;
                c.drawRoundRect(x, (h - bh) / 2, x + bw, (h + bh) / 2, bw / 2, bw / 2, p);
            }
            if (playing && isAttachedToWindow()) postInvalidateOnAnimation();
        }
    }

    /** Alto-falante (volume baixo / alto). */
    static final class Speaker extends View {
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final boolean loud;
        Speaker(Context c, boolean loud) { super(c); this.loud = loud; p.setColor(0x99FFFFFF); }
        @Override protected void onDraw(Canvas c) {
            float s = Math.min(getWidth(), getHeight()), cy = getHeight() / 2f;
            android.graphics.Path path = new android.graphics.Path();
            path.moveTo(s * .08f, cy - s * .14f); path.lineTo(s * .26f, cy - s * .14f); path.lineTo(s * .5f, cy - s * .34f);
            path.lineTo(s * .5f, cy + s * .34f); path.lineTo(s * .26f, cy + s * .14f); path.lineTo(s * .08f, cy + s * .14f); path.close();
            p.setStyle(Paint.Style.FILL);
            c.drawPath(path, p);
            if (loud) {
                p.setStyle(Paint.Style.STROKE);
                p.setStrokeWidth(s * .08f);
                p.setStrokeCap(Paint.Cap.ROUND);
                android.graphics.RectF o = new android.graphics.RectF(s * .38f, cy - s * .3f, s * .9f, cy + s * .3f);
                c.drawArc(o, -50, 100, false, p);
            }
        }
    }

    /** Botões desenhados (anterior, tocar/pausar, próxima). */
    static final class Btn extends View {
        static final int PLAY = 0, PAUSE = 1, PREV = 2, NEXT = 3;
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        private int kind;
        Btn(Context c, int kind, Runnable r) {
            super(c);
            this.kind = kind;
            p.setColor(Color.WHITE);
            p.setStrokeJoin(Paint.Join.ROUND);
            setOnClickListener(v -> {
                v.animate().scaleX(.8f).scaleY(.8f).setDuration(90).withEndAction(() ->
                        v.animate().scaleX(1f).scaleY(1f).setDuration(320).setInterpolator(new PathInterpolator(0.3f, 1.6f, 0.4f, 1f)).start()).start();
                r.run();
            });
        }
        void set(int k) { if (kind != k) { kind = k; invalidate(); } }
        @Override protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight(), s = Math.min(w, h), cx = w / 2, cy = h / 2;
            android.graphics.Path path = new android.graphics.Path();
            p.setStyle(Paint.Style.FILL_AND_STROKE);
            p.setStrokeWidth(s * .06f);
            switch (kind) {
                case PLAY:
                    path.moveTo(cx - s * .2f, cy - s * .28f); path.lineTo(cx + s * .3f, cy); path.lineTo(cx - s * .2f, cy + s * .28f); path.close();
                    c.drawPath(path, p); break;
                case PAUSE: {
                    p.setStyle(Paint.Style.FILL);
                    float bw = s * .15f, bh = s * .52f;
                    c.drawRoundRect(cx - s * .21f, cy - bh / 2, cx - s * .21f + bw, cy + bh / 2, bw / 3, bw / 3, p);
                    c.drawRoundRect(cx + s * .06f, cy - bh / 2, cx + s * .06f + bw, cy + bh / 2, bw / 3, bw / 3, p);
                    break;
                }
                case PREV: case NEXT: {
                    float d = kind == NEXT ? 1 : -1;
                    for (int i = 0; i < 2; i++) {
                        float ox = cx + d * (i == 0 ? -s * .15f : s * .1f);
                        path.reset();
                        path.moveTo(ox - d * s * .14f, cy - s * .2f); path.lineTo(ox + d * s * .14f, cy); path.lineTo(ox - d * s * .14f, cy + s * .2f); path.close();
                        c.drawPath(path, p);
                    }
                    break;
                }
            }
        }
    }
}

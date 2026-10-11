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
    private FrameLayout root;
    private LinearLayout sheet;
    private Bitmap lastArt;
    private float downY;

    private final MediaController.Callback cb = new MediaController.Callback() {
        @Override public void onMetadataChanged(MediaMetadata m) { bind(); }
        @Override public void onPlaybackStateChanged(PlaybackState s) { bind(); }
        @Override public void onSessionDestroyed() { finish(); }
    };
    private final Runnable tick = new Runnable() {
        @Override public void run() { updateProgress(); ui.postDelayed(this, 500); }
    };

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        dp = getResources().getDisplayMetrics().density;
        setShowWhenLocked(true);
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarColor(Color.TRANSPARENT);
        getWindow().setDecorFitsSystemWindows(false);

        root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        bg = new ImageView(this);
        bg.setScaleType(ImageView.ScaleType.CENTER_CROP);
        bg.setRenderEffect(RenderEffect.createBlurEffect(90 * dp, 90 * dp, Shader.TileMode.MIRROR));
        bg.setScaleX(1.3f);
        bg.setScaleY(1.3f);
        root.addView(bg, new FrameLayout.LayoutParams(-1, -1));
        View veil = new View(this);
        veil.setBackground(new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
                new int[]{0x55000000, 0x33000000, 0x99000000}));
        root.addView(veil, new FrameLayout.LayoutParams(-1, -1));

        sheet = new LinearLayout(this);
        sheet.setOrientation(LinearLayout.VERTICAL);
        sheet.setGravity(Gravity.CENTER_HORIZONTAL);
        root.addView(sheet, new FrameLayout.LayoutParams(-1, -1));
        root.setOnApplyWindowInsetsListener((v, ins) -> {
            android.graphics.Insets i = ins.getInsets(WindowInsets.Type.systemBars());
            sheet.setPadding(px(28), i.top + px(10), px(28), i.bottom + px(18));
            return WindowInsets.CONSUMED;
        });

        // alça
        View grab = new View(this);
        GradientDrawable gd = new GradientDrawable();
        gd.setColor(0x66FFFFFF);
        gd.setCornerRadius(px(3));
        grab.setBackground(gd);
        sheet.addView(grab, new LinearLayout.LayoutParams(px(40), px(5)));

        View top = new View(this);
        sheet.addView(top, new LinearLayout.LayoutParams(1, 0, 0.6f));

        // capa
        art = new ImageView(this);
        art.setScaleType(ImageView.ScaleType.CENTER_CROP);
        art.setClipToOutline(true);
        art.setOutlineProvider(new ViewOutlineProvider() {
            @Override public void getOutline(View v, Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), px(22)); }
        });
        art.setElevation(px(24));
        int side = Math.min(getResources().getDisplayMetrics().widthPixels - px(56), px(360));
        sheet.addView(art, new LinearLayout.LayoutParams(side, side));

        View mid = new View(this);
        sheet.addView(mid, new LinearLayout.LayoutParams(1, 0, 0.5f));

        // título e artista
        LinearLayout head = new LinearLayout(this);
        head.setOrientation(LinearLayout.VERTICAL);
        title = text(22, Color.WHITE, true);
        artist = text(18, 0xB3FFFFFF, false);
        head.addView(title);
        head.addView(artist);
        sheet.addView(head, new LinearLayout.LayoutParams(-1, -2));

        // progresso
        progress = new Scrub(this, f -> {
            long d = duration();
            if (mc != null && d > 0) mc.getTransportControls().seekTo((long) (f * d));
        });
        LinearLayout.LayoutParams pl = new LinearLayout.LayoutParams(-1, px(28));
        pl.topMargin = px(22);
        sheet.addView(progress, pl);
        LinearLayout times = new LinearLayout(this);
        pos = text(12.5f, 0x99FFFFFF, false);
        rem = text(12.5f, 0x99FFFFFF, false);
        times.addView(pos, new LinearLayout.LayoutParams(0, -2, 1f));
        times.addView(rem);
        sheet.addView(times, new LinearLayout.LayoutParams(-1, -2));

        // controles
        LinearLayout ctl = new LinearLayout(this);
        ctl.setGravity(Gravity.CENTER);
        Btn prev = new Btn(this, Btn.PREV, () -> { if (mc != null) mc.getTransportControls().skipToPrevious(); });
        play = new Btn(this, Btn.PLAY, () -> {
            if (mc == null) return;
            if (playing()) mc.getTransportControls().pause(); else mc.getTransportControls().play();
        });
        Btn next = new Btn(this, Btn.NEXT, () -> { if (mc != null) mc.getTransportControls().skipToNext(); });
        ctl.addView(prev, new LinearLayout.LayoutParams(px(64), px(64)));
        ctl.addView(space(px(44)));
        ctl.addView(play, new LinearLayout.LayoutParams(px(76), px(76)));
        ctl.addView(space(px(44)));
        ctl.addView(next, new LinearLayout.LayoutParams(px(64), px(64)));
        LinearLayout.LayoutParams cl = new LinearLayout.LayoutParams(-1, 0, 1f);
        sheet.addView(ctl, cl);

        // volume
        AudioManager am = getSystemService(AudioManager.class);
        volume = new Scrub(this, f -> am.setStreamVolume(AudioManager.STREAM_MUSIC,
                Math.round(f * am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)), 0));
        volume.setValue((float) am.getStreamVolume(AudioManager.STREAM_MUSIC) / am.getStreamMaxVolume(AudioManager.STREAM_MUSIC));
        sheet.addView(volume, new LinearLayout.LayoutParams(-1, px(28)));

        // abrir o app de música
        appName = text(13.5f, 0xCCFFFFFF, true);
        appName.setGravity(Gravity.CENTER);
        appName.setPadding(px(16), px(10), px(16), px(10));
        GradientDrawable ab = new GradientDrawable();
        ab.setColor(0x26FFFFFF);
        ab.setCornerRadius(px(20));
        appName.setBackground(ab);
        appName.setOnClickListener(v -> openApp());
        LinearLayout.LayoutParams al = new LinearLayout.LayoutParams(-2, -2);
        al.topMargin = px(18);
        sheet.addView(appName, al);

        setContentView(root);
        connect();

        // entrada: sobe de baixo com mola
        sheet.setTranslationY(getResources().getDisplayMetrics().heightPixels * 0.35f);
        sheet.setAlpha(0f);
        sheet.animate().translationY(0).alpha(1f).setDuration(520).setInterpolator(new PathInterpolator(0.2f, 1.1f, 0.3f, 1f)).start();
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
                bg.setImageBitmap(b);
            }
        }
        boolean p = playing();
        play.set(p ? Btn.PAUSE : Btn.PLAY);
        // como no iPhone: a capa encolhe um pouco quando pausa
        float sc = p ? 1f : 0.86f;
        art.animate().scaleX(sc).scaleY(sc).setDuration(480).setInterpolator(new PathInterpolator(0.25f, 1.25f, 0.4f, 1f)).start();
        try {
            appName.setText("Abrir " + getPackageManager().getApplicationLabel(
                    getPackageManager().getApplicationInfo(mc.getPackageName(), 0)));
        } catch (Exception e) {
            appName.setText("Abrir o app");
        }
        updateProgress();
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
        pos.setText(clock(p));
        rem.setText(d > 0 ? "-" + clock(d - p) : "");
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
        sheet.animate().translationY(getResources().getDisplayMetrics().heightPixels).alpha(0.4f).setDuration(260)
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

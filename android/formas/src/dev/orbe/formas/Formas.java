package dev.orbe.formas;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.WallpaperManager;
import android.content.ContentValues;
import android.graphics.Bitmap;
import android.graphics.BitmapShader;
import android.graphics.BlurMaskFilter;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RadialGradient;
import android.graphics.Shader;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import java.io.OutputStream;
import java.util.Random;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

// Orbe Formas: gera papéis de parede abstratos no tamanho exato da tela.
// Toque na imagem = outro; "Estilo" troca o tipo; "Aplicar" põe na tela
// inicial, na de bloqueio, nas duas, ou salva na galeria (Pictures/Orbe).
public class Formas extends Activity {
    static final String[] ESTILOS = {"Névoa", "Ondas", "Órbitas", "Vidro", "Geometria", "Pétalas"};
    // Paletas: fundo escuro primeiro, depois as cores de destaque.
    static final int[][] PALETAS = {
        {0xFF0B0820, 0xFF8F6BFF, 0xFF3FA2FF, 0xFFB58CFF, 0xFF4A1F8A},
        {0xFF07141A, 0xFF1FD1B4, 0xFF2B7BFF, 0xFF9CF2D8, 0xFF0F5C6E},
        {0xFF1A0A0F, 0xFFFF6B5A, 0xFFFFB347, 0xFFE83E8C, 0xFF7A1F3D},
        {0xFF0E0E12, 0xFFE9E2FF, 0xFF9AA3B5, 0xFF5B6478, 0xFF2A2F3A},
        {0xFF101708, 0xFFB8E34A, 0xFF3FBF7F, 0xFFF2E86B, 0xFF24543A},
        {0xFF0A0F24, 0xFFFF5FA2, 0xFF6B7BFF, 0xFF4FE0FF, 0xFF2A1B5C},
        {0xFF14100C, 0xFFE8B07A, 0xFFC4553A, 0xFFF4E3C8, 0xFF5E3A24},
        {0xFF080706, 0xFFD4A64A, 0xFFF2D58A, 0xFF9C7A3C, 0xFF2A2218},   // dourado com preto
    };

    final ExecutorService fila = Executors.newSingleThreadExecutor();
    final Handler principal = new Handler(Looper.getMainLooper());
    final Random sorte = new Random();
    ImageView imagem;
    TextView botaoEstilo;
    Bitmap atual;
    int estilo = 0, largura, altura, ultimaPaleta = -1;

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().setDecorFitsSystemWindows(false);
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarColor(Color.TRANSPARENT);
        DisplayMetrics m = new DisplayMetrics();
        getDisplay().getRealMetrics(m);
        largura = Math.min(m.widthPixels, m.heightPixels);
        altura = Math.max(m.widthPixels, m.heightPixels);

        FrameLayout raiz = new FrameLayout(this);
        raiz.setBackgroundColor(Color.BLACK);
        imagem = new ImageView(this);
        imagem.setScaleType(ImageView.ScaleType.CENTER_CROP);
        imagem.setOnClickListener(v -> gerar());
        raiz.addView(imagem, new FrameLayout.LayoutParams(-1, -1));

        LinearLayout barra = new LinearLayout(this);
        barra.setGravity(Gravity.CENTER);
        botaoEstilo = botao("Estilo: " + ESTILOS[estilo], v -> {
            estilo = (estilo + 1) % ESTILOS.length;
            botaoEstilo.setText("Estilo: " + ESTILOS[estilo]);
            gerar();
        });
        barra.addView(botaoEstilo);
        barra.addView(botao("Novo", v -> gerar()));
        barra.addView(botao("Aplicar", v -> aplicar()));
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM);
        raiz.addView(barra, lp);
        raiz.setOnApplyWindowInsetsListener((v, ins) -> {
            int baixo = ins.getInsets(WindowInsets.Type.systemBars()).bottom;
            barra.setPadding(dp(12), dp(12), dp(12), baixo + dp(16));
            return ins;
        });
        setContentView(raiz);
        estilo = getIntent().getIntExtra("estilo", 0) % ESTILOS.length;
        botaoEstilo.setText("Estilo: " + ESTILOS[estilo]);
        gerar();
    }

    int dp(int v) { return Math.round(v * getResources().getDisplayMetrics().density); }

    TextView botao(String texto, View.OnClickListener acao) {
        TextView t = new TextView(this);
        t.setText(texto);
        t.setTextColor(Color.WHITE);
        t.setTextSize(15);
        t.setPadding(dp(18), dp(12), dp(18), dp(12));
        GradientDrawable fundo = new GradientDrawable();
        fundo.setColor(0x66000000);
        fundo.setStroke(dp(1), 0x40FFFFFF);
        fundo.setCornerRadius(dp(24));
        t.setBackground(fundo);
        t.setOnClickListener(acao);
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-2, -2);
        p.setMargins(dp(5), 0, dp(5), 0);
        t.setLayoutParams(p);
        return t;
    }

    void gerar() {
        final int e = estilo;
        final long semente = sorte.nextLong();
        int fixa = getIntent().getIntExtra("paleta", -1);
        if (fixa >= 0 && ultimaPaleta < 0) { ultimaPaleta = fixa; getIntent().removeExtra("paleta"); final int ee = e; fila.execute(() -> { Bitmap bmp = desenhar(ee, fixa, new Random(semente)); principal.post(() -> { atual = bmp; imagem.setImageBitmap(bmp); }); }); return; }
        // Sorteia a paleta sem repetir a da imagem anterior.
        int pi = sorte.nextInt(PALETAS.length - 1);
        if (pi >= ultimaPaleta && ultimaPaleta >= 0) pi++;
        ultimaPaleta = pi;
        final int paleta = pi;
        fila.execute(() -> {
            Bitmap bmp = desenhar(e, paleta, new Random(semente));
            principal.post(() -> {
                atual = bmp;
                imagem.setImageBitmap(bmp);
                aplicarDireto(bmp);
            });
        });
    }

    // Extra "aplicar" (pelo adb): 1 = tela inicial, 2 = bloqueio, 3 = as duas.
    void aplicarDireto(Bitmap bmp) {
        int a = getIntent().getIntExtra("aplicar", 0);
        if (a == 0) return;
        getIntent().removeExtra("aplicar");
        int alvo = (a & 1) != 0 ? WallpaperManager.FLAG_SYSTEM : 0;
        if ((a & 2) != 0) alvo |= WallpaperManager.FLAG_LOCK;
        final int fl = alvo;
        fila.execute(() -> {
            try { WallpaperManager.getInstance(this).setBitmap(bmp, null, true, fl); } catch (Exception ignored) {}
        });
    }

    void aplicar() {
        if (atual == null) return;
        String[] opcoes = {"Tela inicial", "Tela de bloqueio", "As duas", "Salvar na galeria"};
        new AlertDialog.Builder(this).setTitle("Aplicar").setItems(opcoes, (d, i) -> {
            final Bitmap bmp = atual;
            fila.execute(() -> {
                String msg;
                try {
                    if (i == 3) {
                        salvar(bmp);
                        msg = "Salvo em Pictures/Orbe";
                    } else {
                        int alvo = i == 0 ? WallpaperManager.FLAG_SYSTEM
                            : i == 1 ? WallpaperManager.FLAG_LOCK
                            : WallpaperManager.FLAG_SYSTEM | WallpaperManager.FLAG_LOCK;
                        WallpaperManager.getInstance(this).setBitmap(bmp, null, true, alvo);
                        msg = "Pronto: " + opcoes[i].toLowerCase();
                    }
                } catch (Exception ex) {
                    msg = "Não deu: " + ex.getMessage();
                }
                final String m = msg;
                principal.post(() -> Toast.makeText(this, m, Toast.LENGTH_SHORT).show());
            });
        }).show();
    }

    void salvar(Bitmap bmp) throws Exception {
        ContentValues v = new ContentValues();
        v.put(MediaStore.Images.Media.DISPLAY_NAME, "formas-" + System.currentTimeMillis() + ".png");
        v.put(MediaStore.Images.Media.MIME_TYPE, "image/png");
        v.put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Orbe");
        Uri uri = getContentResolver().insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, v);
        try (OutputStream o = getContentResolver().openOutputStream(uri)) {
            bmp.compress(Bitmap.CompressFormat.PNG, 100, o);
        }
    }

    // ---- desenho ----

    Bitmap desenhar(int e, int paleta, Random r) {
        int w = largura, h = altura;
        int[] pal = PALETAS[paleta];
        Bitmap bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(bmp);
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.DITHER_FLAG);

        p.setShader(new LinearGradient(0, 0, w * 0.4f, h, pal[0], misturar(pal[0], pal[4], 0.6f), Shader.TileMode.CLAMP));
        c.drawRect(0, 0, w, h, p);
        p.setShader(null);

        switch (e) {
            case 0: nevoa(c, p, pal, r, w, h, 7); break;
            case 1: nevoa(c, p, pal, r, w, h, 3); ondas(c, p, pal, r, w, h); break;
            case 2: nevoa(c, p, pal, r, w, h, 3); orbitas(c, p, pal, r, w, h); break;
            case 3: nevoa(c, p, pal, r, w, h, 5); vidro(c, p, pal, r, w, h); break;
            case 4: nevoa(c, p, pal, r, w, h, 2); geometria(c, p, pal, r, w, h); break;
            default: petalas(c, p, r, w, h); break;
        }
        grao(c, r, w, h);
        return bmp;
    }

    static int cor(int[] pal, Random r) { return pal[1 + r.nextInt(pal.length - 1)]; }

    static int alfa(int c, int a) { return (c & 0x00FFFFFF) | (a << 24); }

    static int misturar(int a, int b, float t) {
        int r = (int) (Color.red(a) + (Color.red(b) - Color.red(a)) * t);
        int g = (int) (Color.green(a) + (Color.green(b) - Color.green(a)) * t);
        int bl = (int) (Color.blue(a) + (Color.blue(b) - Color.blue(a)) * t);
        return Color.rgb(r, g, bl);
    }

    // Manchas de luz grandes e suaves (gradiente radial até transparente).
    void nevoa(Canvas c, Paint p, int[] pal, Random r, int w, int h, int n) {
        for (int i = 0; i < n; i++) {
            float x = r.nextFloat() * w, y = r.nextFloat() * h;
            float raio = w * (0.4f + r.nextFloat() * 0.45f);
            int k = cor(pal, r);
            p.setShader(new RadialGradient(x, y, raio,
                new int[]{alfa(k, 175 + r.nextInt(40)), alfa(k, 80), alfa(k, 0)},
                new float[]{0f, 0.4f, 1f}, Shader.TileMode.CLAMP));
            c.drawCircle(x, y, raio, p);
        }
        // Um ou dois focos de luz mais claros e um escurecido nas bordas:
        // dão contraste para a névoa não ficar "lavada".
        for (int i = 0; i < 1 + r.nextInt(2); i++) {
            float x = w * (0.15f + r.nextFloat() * 0.7f), y = h * (0.15f + r.nextFloat() * 0.7f);
            float raio = w * (0.2f + r.nextFloat() * 0.15f);
            int k = misturar(cor(pal, r), Color.WHITE, 0.35f);
            p.setShader(new RadialGradient(x, y, raio, alfa(k, 140), alfa(k, 0), Shader.TileMode.CLAMP));
            c.drawCircle(x, y, raio, p);
        }
        p.setShader(new RadialGradient(w / 2f, h / 2f, h * 0.75f,
            new int[]{0x00000000, alfa(pal[0], 40), alfa(pal[0], 220)}, new float[]{0f, 0.45f, 1f}, Shader.TileMode.CLAMP));
        c.drawRect(0, 0, w, h, p);
        p.setShader(null);
    }

    // Faixas onduladas sobrepostas, cada uma com degradê próprio.
    void ondas(Canvas c, Paint p, int[] pal, Random r, int w, int h) {
        int n = 4 + r.nextInt(3);
        for (int i = 0; i < n; i++) {
            float base = h * (0.3f + 0.6f * i / n) + (r.nextFloat() - 0.5f) * h * 0.08f;
            float amp = h * (0.03f + r.nextFloat() * 0.07f);
            Path path = new Path();
            path.moveTo(-10, base);
            float fase = r.nextFloat() * 6.28f, freq = 1f + r.nextFloat() * 1.5f;
            for (int x = 0; x <= w + 10; x += 8) {
                double t = (double) x / w * Math.PI * freq + fase;
                path.lineTo(x, (float) (base + Math.sin(t) * amp + Math.sin(t * 2.3 + fase) * amp * 0.35));
            }
            path.lineTo(w + 10, h + 10);
            path.lineTo(-10, h + 10);
            path.close();
            int k1 = cor(pal, r), k2 = cor(pal, r);
            p.setShader(new LinearGradient(0, base - amp, w, base + h * 0.3f,
                alfa(k1, 120 + r.nextInt(80)), alfa(misturar(k2, pal[0], 0.5f), 230), Shader.TileMode.CLAMP));
            c.drawPath(path, p);
            p.setShader(null);
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeWidth(2.5f);
            p.setColor(alfa(Color.WHITE, 40));
            c.drawPath(path, p);
            p.setStyle(Paint.Style.FILL);
        }
    }

    // Anéis finos excêntricos com um ponto de brilho, como órbitas.
    void orbitas(Canvas c, Paint p, int[] pal, Random r, int w, int h) {
        float cx = w * (0.25f + r.nextFloat() * 0.5f), cy = h * (0.3f + r.nextFloat() * 0.4f);
        int n = 10 + r.nextInt(14);
        p.setStyle(Paint.Style.STROKE);
        for (int i = 0; i < n; i++) {
            float raio = w * 0.08f + i * w * (0.035f + r.nextFloat() * 0.02f);
            float dx = (r.nextFloat() - 0.5f) * w * 0.06f, dy = (r.nextFloat() - 0.5f) * w * 0.06f;
            p.setStrokeWidth(1.5f + r.nextFloat() * 3f);
            p.setColor(alfa(i % 3 == 0 ? cor(pal, r) : Color.WHITE, 30 + r.nextInt(90)));
            c.drawCircle(cx + dx, cy + dy, raio, p);
            if (r.nextFloat() < 0.35f) {
                double ang = r.nextDouble() * Math.PI * 2;
                float px = (float) (cx + dx + Math.cos(ang) * raio), py = (float) (cy + dy + Math.sin(ang) * raio);
                p.setStyle(Paint.Style.FILL);
                int k = cor(pal, r);
                p.setShader(new RadialGradient(px, py, w * 0.05f, alfa(k, 220), alfa(k, 0), Shader.TileMode.CLAMP));
                c.drawCircle(px, py, w * 0.05f, p);
                p.setShader(null);
                p.setColor(alfa(Color.WHITE, 230));
                c.drawCircle(px, py, 5 + r.nextFloat() * 6, p);
                p.setStyle(Paint.Style.STROKE);
            }
        }
        p.setStyle(Paint.Style.FILL);
        int k = cor(pal, r);
        // Brilho central forte: halo largo na cor da paleta + núcleo branco.
        p.setShader(new RadialGradient(cx, cy, w * 0.3f, new int[]{alfa(k, 230), alfa(k, 90), alfa(k, 0)},
            new float[]{0f, 0.4f, 1f}, Shader.TileMode.CLAMP));
        c.drawCircle(cx, cy, w * 0.3f, p);
        p.setShader(new RadialGradient(cx, cy, w * 0.07f, new int[]{alfa(Color.WHITE, 255), alfa(Color.WHITE, 200), alfa(Color.WHITE, 0)},
            new float[]{0f, 0.5f, 1f}, Shader.TileMode.CLAMP));
        c.drawCircle(cx, cy, w * 0.07f, p);
        p.setShader(null);
    }

    // Formas arredondadas translúcidas com sombra e borda de luz.
    void vidro(Canvas c, Paint p, int[] pal, Random r, int w, int h) {
        int n = 3 + r.nextInt(3);
        for (int i = 0; i < n; i++) {
            float bw = w * (0.35f + r.nextFloat() * 0.45f), bh = bw * (0.6f + r.nextFloat() * 1.2f);
            float x = r.nextFloat() * (w - bw * 0.5f) - bw * 0.25f, y = r.nextFloat() * (h - bh);
            float raio = Math.min(bw, bh) * (0.2f + r.nextFloat() * 0.3f);
            c.save();
            c.rotate((r.nextFloat() - 0.5f) * 40, x + bw / 2, y + bh / 2);
            p.setMaskFilter(new BlurMaskFilter(w * 0.05f, BlurMaskFilter.Blur.NORMAL));
            p.setColor(alfa(Color.BLACK, 90));
            c.drawRoundRect(x + w * 0.02f, y + w * 0.04f, x + bw, y + bh + w * 0.03f, raio, raio, p);
            p.setMaskFilter(null);
            int k = cor(pal, r);
            p.setShader(new LinearGradient(x, y, x + bw, y + bh, alfa(Color.WHITE, 70), alfa(k, 50), Shader.TileMode.CLAMP));
            c.drawRoundRect(x, y, x + bw, y + bh, raio, raio, p);
            p.setShader(null);
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeWidth(3f);
            p.setShader(new LinearGradient(x, y, x + bw, y + bh, alfa(Color.WHITE, 160), alfa(Color.WHITE, 15), Shader.TileMode.CLAMP));
            c.drawRoundRect(x, y, x + bw, y + bh, raio, raio, p);
            p.setShader(null);
            p.setStyle(Paint.Style.FILL);
            c.restore();
        }
    }

    // Formas geométricas grandes que se sobrepõem (círculos, meias-luas,
    // triângulos, retângulos, arcos), com degradê, mais linhas e pontos finos.
    void geometria(Canvas c, Paint p, int[] pal, Random r, int w, int h) {
        int n = 4 + r.nextInt(3);
        for (int i = 0; i < n; i++) {
            float cx = w * (0.1f + r.nextFloat() * 0.8f), cy = h * (0.12f + r.nextFloat() * 0.76f);
            float t = w * (0.18f + r.nextFloat() * 0.32f);
            int k1 = cor(pal, r), k2 = cor(pal, r);
            boolean contorno = r.nextFloat() < 0.3f;
            c.save();
            c.rotate(r.nextInt(8) * 45f, cx, cy);
            if (contorno) {
                p.setStyle(Paint.Style.STROKE);
                p.setStrokeWidth(3f + r.nextFloat() * 5f);
                p.setColor(alfa(r.nextBoolean() ? Color.WHITE : k1, 120 + r.nextInt(100)));
            } else {
                p.setStyle(Paint.Style.FILL);
                p.setShader(new LinearGradient(cx - t, cy - t, cx + t, cy + t,
                    alfa(k1, 200 + r.nextInt(55)), alfa(misturar(k2, pal[0], 0.3f), 150 + r.nextInt(80)), Shader.TileMode.CLAMP));
            }
            switch (r.nextInt(5)) {
                case 0: c.drawCircle(cx, cy, t, p); break;
                case 1: c.drawArc(cx - t, cy - t, cx + t, cy + t, 0, 180, !contorno, p); break;
                case 2: {
                    Path tri = new Path();
                    tri.moveTo(cx, cy - t); tri.lineTo(cx + t * 0.95f, cy + t * 0.7f); tri.lineTo(cx - t * 0.95f, cy + t * 0.7f); tri.close();
                    c.drawPath(tri, p); break;
                }
                case 3: c.drawRoundRect(cx - t, cy - t * 0.6f, cx + t, cy + t * 0.6f, t * 0.08f, t * 0.08f, p); break;
                default: {
                    p.setStyle(Paint.Style.STROKE);
                    p.setStrokeWidth(t * (0.12f + r.nextFloat() * 0.15f));
                    c.drawArc(cx - t, cy - t, cx + t, cy + t, 0, 90 + r.nextInt(3) * 90, false, p);
                }
            }
            p.setShader(null);
            p.setStyle(Paint.Style.FILL);
            c.restore();
        }
        // Linhas finas atravessando e uma grade de pontos num canto.
        p.setStyle(Paint.Style.STROKE);
        p.setStrokeWidth(2f);
        for (int i = 0; i < 1 + r.nextInt(2); i++) {
            p.setColor(alfa(Color.WHITE, 50 + r.nextInt(60)));
            float y = r.nextFloat() * h;
            c.drawLine(-10, y, w + 10, y + (r.nextFloat() - 0.5f) * h * 0.5f, p);
        }
        p.setStyle(Paint.Style.FILL);
        p.setColor(alfa(Color.WHITE, 110));
        float gx = r.nextFloat() * w * 0.6f, gy = r.nextFloat() * h * 0.8f, passo = w * 0.04f;
        for (int a = 0; a < 6; a++) for (int b = 0; b < 6; b++) c.drawCircle(gx + a * passo, gy + b * passo, 4f, p);
    }

    // Pétalas: lâminas curvas grandes em leque, sobrepostas como papel dobrado,
    // com sombra macia embaixo e borda de luz. Paletas próprias: noite
    // (índigo com bordas prateadas-azuladas) ou dia (areia dourada com lilás).
    void petalas(Canvas c, Paint p, Random r, int w, int h) {
        boolean noite = r.nextFloat() < 0.7f;
        int[] fundo = noite ? new int[]{0xFF07081F, 0xFF161A4D} : new int[]{0xFFF3E6CC, 0xFFD8C3E6};
        int[] laminas = noite
            ? new int[]{0xFF141650, 0xFF23287A, 0xFF33379A, 0xFF4B44B0, 0xFF6656C4, 0xFF2C3A8C}
            : new int[]{0xFFE6C487, 0xFFD9AE6A, 0xFFC9A6DE, 0xFFB792D6, 0xFFF0DDB8, 0xFFE2CBEA};
        int borda = noite ? 0xFFC6D8FF : 0xFFFFFFFF;
        int sombra = noite ? 0xFF000000 : 0xFF6B4A2A;
        p.setShader(new LinearGradient(0, 0, w * 0.3f, h, fundo[0], fundo[1], Shader.TileMode.CLAMP));
        c.drawRect(0, 0, w, h, p);
        p.setShader(null);

        // centro do leque fora da tela, embaixo à esquerda ou à direita
        boolean esquerda = r.nextBoolean();
        float ox = esquerda ? -w * (0.2f + r.nextFloat() * 0.25f) : w * (1.2f + r.nextFloat() * 0.25f);
        float oy = h * (0.95f + r.nextFloat() * 0.2f);
        int n = 6 + r.nextInt(3);
        float a0 = esquerda ? -88f : -92f, passo = (esquerda ? 1 : -1) * (58f / n);
        for (int i = 0; i < n; i++) {
            float L = h * (1.05f + r.nextFloat() * 0.35f), W = w * (0.22f + r.nextFloat() * 0.18f);
            float dobra = (esquerda ? 1 : -1) * (0.9f + r.nextFloat() * 0.5f);
            Path lam = new Path();
            lam.moveTo(0, 0);
            lam.cubicTo(L * 0.3f, -W * dobra, L * 0.72f, -W * 1.15f * dobra, L, -W * 0.35f * dobra);
            lam.cubicTo(L * 0.7f, -W * 0.25f * dobra, L * 0.32f, W * 0.12f * dobra, 0, 0);
            Path borda1 = new Path();
            borda1.moveTo(0, 0);
            borda1.cubicTo(L * 0.3f, -W * dobra, L * 0.72f, -W * 1.15f * dobra, L, -W * 0.35f * dobra);
            c.save();
            c.translate(ox, oy);
            c.rotate(a0 + passo * i + (r.nextFloat() - 0.5f) * 6f);
            // sombra macia, deslocada
            p.setMaskFilter(new BlurMaskFilter(w * 0.06f, BlurMaskFilter.Blur.NORMAL));
            p.setColor(alfa(sombra, noite ? 150 : 70));
            c.save(); c.translate(w * 0.015f, w * 0.035f); c.drawPath(lam, p); c.restore();
            p.setMaskFilter(null);
            // corpo com degradê ao longo da lâmina
            int k1 = laminas[r.nextInt(laminas.length)], k2 = laminas[r.nextInt(laminas.length)];
            p.setShader(new LinearGradient(0, 0, L, -W * dobra, misturar(k1, fundo[0], 0.25f), k2, Shader.TileMode.CLAMP));
            c.drawPath(lam, p);
            // brilho suave no meio, como papel curvado pegando luz
            p.setShader(new LinearGradient(0, -W * 0.9f * dobra, 0, W * 0.2f * dobra,
                alfa(Color.WHITE, noite ? 38 : 60), alfa(Color.WHITE, 0), Shader.TileMode.CLAMP));
            c.drawPath(lam, p);
            p.setShader(null);
            // borda de luz na curva de cima
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeWidth(w * 0.004f);
            p.setShader(new LinearGradient(0, 0, L, 0, alfa(borda, 0), alfa(borda, noite ? 200 : 230), Shader.TileMode.CLAMP));
            c.drawPath(borda1, p);
            p.setShader(null);
            p.setStyle(Paint.Style.FILL);
            c.restore();
        }
    }

    // Grão fino por cima de tudo: tira o aspecto "digital" dos degradês.
    void grao(Canvas c, Random r, int w, int h) {
        int t = 256;
        int[] px = new int[t * t];
        for (int i = 0; i < px.length; i++) {
            int v = r.nextInt(256);
            px[i] = Color.argb(14, v, v, v);
        }
        Bitmap ruido = Bitmap.createBitmap(px, t, t, Bitmap.Config.ARGB_8888);
        Paint p = new Paint();
        p.setShader(new BitmapShader(ruido, Shader.TileMode.REPEAT, Shader.TileMode.REPEAT));
        c.drawRect(0, 0, w, h, p);
    }
}

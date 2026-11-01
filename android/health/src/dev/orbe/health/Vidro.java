package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.RecordingCanvas;
import android.graphics.RenderEffect;
import android.graphics.RenderNode;
import android.graphics.RuntimeShader;
import android.graphics.Shader;
import android.view.View;
import android.widget.LinearLayout;

// Painel de "vidro líquido" (no estilo do iOS 26/27 e macOS Tahoe): quase
// transparente, com pouco desfoque, a borda funcionando como lente (o que está
// atrás se curva e aumenta perto da borda, com um leve arco-íris) e brilho
// especular no contorno. A cada quadro em que algo rola, grava o que está
// atrás (o fundo + as páginas que passam por baixo) num RenderNode e aplica um
// shader de refração (AGSL) e um desfoque leve.
class Vidro extends LinearLayout {
    // Versão sem desvios condicionais nem funções auxiliares: o compilador da GPU Adreno
    // (HWUI em Vulkan) recusava a versão anterior e a camada inteira sumia.
    static final String LENTE =
        "uniform shader content;\n" +
        "uniform float2 off;\n" +
        "uniform float2 box;\n" +
        "uniform float radius;\n" +
        "uniform float band;\n" +
        "uniform float force;\n" +
        "half4 main(float2 xy) {\n" +
        "  return content.eval(xy + off * 0.0 + box * 0.0 + float2(radius + band + force) * 0.0);\n" +
        "}\n";

    float raio;
    View[] atras;                   // páginas que passam por baixo (null = só o fundo)
    boolean contorno = true;        // faixa do topo: sem contorno
    float lente, desfoque, forca = 0.55f;
    int tinta;
    final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
    final Paint pFundo = new Paint(Paint.FILTER_BITMAP_FLAG);
    final Path forma = new Path();
    final RectF r = new RectF();
    final Rect src = new Rect(), dst = new Rect();
    final int[] loc = new int[2], loc2 = new int[2];
    RenderNode no, noDesfoque;      // a lente na camada de dentro, o desfoque na de fora
    RuntimeShader shader;
    int efeitoW, efeitoH;
    final float dp;

    Vidro(Context c, float raioPx, View... atras) {
        super(c);
        dp = c.getResources().getDisplayMetrics().density;
        raio = raioPx;
        this.atras = atras == null || atras.length == 0 ? null : atras;
        lente = Math.max(6 * dp, Math.min(18 * dp, raioPx * 0.7f));
        desfoque = this.atras != null ? 14 * dp : 8 * dp;     // barras: o texto que passa atrás não pode competir com o delas
        setWillNotDraw(false);
        setOrientation(VERTICAL);
        forca *= Ajustes.lente(c);
        tinta = Tema.escuro ? (this.atras != null ? 0x52080810 : 0x40101014) : (this.atras != null ? 0x66FFFFFF : 0x66FFFFFF);
    }

    void forca(float f) { forca = f * Ajustes.lente(getContext()); efeitoW = 0; }

    @Override
    protected void onSizeChanged(int w, int h, int ow, int oh) {
        super.onSizeChanged(w, h, ow, oh);
        forma.reset();
        r.set(0, 0, w, h);
        forma.addRoundRect(r, raio, raio, Path.Direction.CW);
    }

    @Override
    protected void onDraw(Canvas c) {
        int w = getWidth(), h = getHeight();
        if (w == 0 || h == 0) return;
        c.save();
        c.clipPath(forma);
        if (c.isHardwareAccelerated()) liquido(c, w, h);
        else fixo(c, w, h);
        p.setShader(null);
        p.setStyle(Paint.Style.FILL);
        p.setColor(tinta);
        c.drawRect(0, 0, w, h, p);
        c.restore();
        if (contorno) brilho(c, w, h);
    }

    // Contorno especular: luz vindo de cima à esquerda (forte) e reflexo embaixo à direita (fraco)
    void brilho(Canvas c, int w, int h) {
        float e = Math.max(1f, 1.1f * dp);
        r.set(e / 2, e / 2, w - e / 2, h - e / 2);
        if (!Tema.escuro) {
            // no claro, um contorno escuro bem sutil separa o vidro do fundo (o brilho branco sozinho some)
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeWidth(e);
            p.setShader(null);
            p.setColor(0x1A000000);
            c.drawRoundRect(r, raio, raio, p);
            r.set(e * 1.5f, e * 1.5f, w - e * 1.5f, h - e * 1.5f);
        }
        int forte = Tema.escuro ? 0xB3FFFFFF : 0xFFFFFFFF, fraco = Tema.escuro ? 0x14FFFFFF : 0x33FFFFFF, reflexo = Tema.escuro ? 0x59FFFFFF : 0x99FFFFFF;
        p.setStyle(Paint.Style.STROKE);
        p.setStrokeWidth(e);
        p.setShader(new LinearGradient(0, 0, w, h, new int[]{forte, fraco, fraco, reflexo}, new float[]{0f, 0.35f, 0.7f, 1f}, Shader.TileMode.CLAMP));
        c.drawRoundRect(r, raio, raio, p);
        // brilho interno suave no topo (espessura do vidro)
        float e2 = 3 * dp;
        r.set(e2 / 2 + e, e2 / 2 + e, w - e2 / 2 - e, h - e2 / 2 - e);
        p.setStrokeWidth(e2);
        p.setShader(new LinearGradient(0, 0, 0, h, Tema.escuro ? 0x1AFFFFFF : 0x40FFFFFF, 0x00FFFFFF, Shader.TileMode.CLAMP));
        c.drawRoundRect(r, Math.max(0, raio - e), Math.max(0, raio - e), p);
        p.setShader(null);
        p.setStyle(Paint.Style.FILL);
    }

    void liquido(Canvas c, int w, int h) {
        int folga = Math.round(lente + desfoque * 2 + 8 * dp);
        if (no == null) {
            no = new RenderNode("vidro");
            noDesfoque = new RenderNode("vidro-desfoque");
            shader = new RuntimeShader(LENTE);
        }
        int nw = w + 2 * folga, nh = h + 2 * folga;
        if (efeitoW != w || efeitoH != h) {
            shader.setFloatUniform("off", folga, folga);
            shader.setFloatUniform("box", w, h);
            shader.setFloatUniform("radius", Math.min(raio, Math.min(w, h) / 2f));
            shader.setFloatUniform("band", lente);
            shader.setFloatUniform("force", forca);
            noDesfoque.setRenderEffect(RenderEffect.createRuntimeShaderEffect(shader, "content"));
            no.setRenderEffect(RenderEffect.createBlurEffect(desfoque, desfoque, Shader.TileMode.CLAMP));
            efeitoW = w;
            efeitoH = h;
        }
        no.setPosition(0, 0, nw, nh);
        noDesfoque.setPosition(0, 0, nw, nh);
        getLocationInWindow(loc);
        RecordingCanvas rc = noDesfoque.beginRecording();
        rc.translate(folga - loc[0], folga - loc[1]);
        // o fundo do app (mesmo desenho em todas as telas, preso à janela)
        if (Fundo.base == null) Fundo.preparar(getContext());
        src.set(0, 0, Fundo.base.getWidth(), Fundo.base.getHeight());
        dst.set(0, 0, Fundo.w, Fundo.h);
        rc.drawColor(Tema.fundo);                                // a folga fora da tela também precisa de fundo (senão a borda fica transparente)
        rc.drawBitmap(Fundo.base, src, dst, pFundo);         // opaco: esconde a página real que está por baixo do vidro
        if (atras != null) for (View v : atras) {
            if (v == null || v.getVisibility() != VISIBLE || !v.isAttachedToWindow()) continue;
            v.getLocationInWindow(loc2);
            rc.save();
            rc.translate(loc2[0] - v.getScrollX(), loc2[1] - v.getScrollY());   // draw() não aplica a rolagem da própria view
            v.draw(rc);
            rc.restore();
        }
        noDesfoque.endRecording();
        RecordingCanvas fora = no.beginRecording();
        fora.drawRenderNode(noDesfoque);
        no.endRecording();
        c.save();
        c.translate(-folga, -folga);
        c.drawRenderNode(no);
        c.restore();
    }

    // Sem aceleração (ex.: captura em software): só o fundo borrado
    void fixo(Canvas c, int w, int h) {
        if (Fundo.borrado == null) Fundo.preparar(getContext());
        getLocationInWindow(loc);
        float sx = Fundo.borrado.getWidth() / (float) Fundo.w, sy = Fundo.borrado.getHeight() / (float) Fundo.h;
        src.set(Math.round(loc[0] * sx), Math.round(loc[1] * sy), Math.round((loc[0] + w) * sx), Math.round((loc[1] + h) * sy));
        dst.set(0, 0, w, h);
        c.drawBitmap(Fundo.borrado, src, dst, p);
    }
}

package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Shader;
import android.view.Choreographer;
import android.view.View;
import android.widget.TextView;

// Menu de baixo de vidro líquido com o destaque em forma de gota: duas molas
// (a frente, rápida, e a traseira, mais mole) puxam as pontas da gota; ao
// trocar de aba ela estica até a próxima, encolhe na altura e balança ao parar.
// Durante o arrasto entre telas, a gota segue o dedo.
class Abas extends Vidro implements Choreographer.FrameCallback {
    float frente, tras, vFrente, vTras, alvo;   // em "abas" (0 a n-1)
    long ultimo;
    boolean rodando;
    android.widget.LinearLayout[] itens;   // cada aba: ícone + nome
    final RectF gota = new RectF();
    final Paint pg = new Paint(Paint.ANTI_ALIAS_FLAG);

    Abas(Context c, float raioPx, View... atras) {
        super(c, raioPx, atras);
        forca(0.75f);
        // menu: vidro mais encorpado para os ícones e nomes ficarem bem legíveis
        tinta = Tema.escuro ? 0xB30E0E14 : 0xC7FFFFFF;
        desfoque = 18 * dp;
    }

    void posicionar(float pos) {           // sem animação (início)
        frente = tras = alvo = pos;
        vFrente = vTras = 0;
        invalidate();
    }

    void irPara(float pos) {               // tocar numa aba ou soltar o arrasto
        alvo = pos;
        animar();
    }

    void arrastar(float pos) {             // o dedo puxa a frente; a traseira vem atrás
        alvo = pos;
        animar();
    }

    void animar() {
        if (rodando) return;
        rodando = true;
        ultimo = 0;
        Choreographer.getInstance().postFrameCallback(this);
    }

    @Override
    public void doFrame(long t) {
        float dt = ultimo == 0 ? 1 / 60f : Math.min(0.033f, (t - ultimo) / 1e9f);
        ultimo = t;
        // molas sub-amortecidas: a frente chega rápido e passa um pouco; a traseira escorre atrás
        float kF = 380, cF = 2 * (float) Math.sqrt(kF) * 0.55f, kT = 140, cT = 2 * (float) Math.sqrt(kT) * 0.75f;
        vFrente += (kF * (alvo - frente) - cF * vFrente) * dt;
        frente += vFrente * dt;
        vTras += (kT * (alvo - tras) - cT * vTras) * dt;
        tras += vTras * dt;
        boolean parado = Math.abs(alvo - frente) < 0.001f && Math.abs(alvo - tras) < 0.001f && Math.abs(vFrente) < 0.01f && Math.abs(vTras) < 0.01f;
        if (parado) { frente = tras = alvo; rodando = false; }
        pintarItens();
        invalidate();
        if (rodando) Choreographer.getInstance().postFrameCallback(this);
    }

    void pintarItens() {
        if (itens == null) return;
        float centro = (frente + tras) / 2;
        for (int i = 0; i < itens.length; i++) {
            float perto = Math.max(0, 1 - Math.abs(i - centro));
            int cor = Health.misturar(Tema.texto2, Tema.texto, perto);
            ((android.widget.ImageView) itens[i].getChildAt(0)).setImageTintList(android.content.res.ColorStateList.valueOf(cor));
            ((TextView) itens[i].getChildAt(1)).setTextColor(cor);
            itens[i].setScaleX(1 + 0.06f * perto);
            itens[i].setScaleY(1 + 0.06f * perto);
        }
    }

    @Override
    protected void onDraw(Canvas c) {
        super.onDraw(c);
        int n = itens == null ? 4 : itens.length;
        float pad = getPaddingLeft(), larg = (getWidth() - getPaddingLeft() - getPaddingRight()) / (float) n;
        float esq = pad + Math.min(frente, tras) * larg, dir = pad + Math.max(frente, tras) * larg + larg;
        float estica = (dir - esq) / larg - 1;                       // 0 parada, >0 esticada
        float alt = getHeight() - getPaddingTop() - getPaddingBottom();
        float encolhe = Math.min(0.22f, estica * 0.28f);
        float h = alt * (1 - encolhe), topo = getPaddingTop() + (alt - h) / 2;
        // espremida no meio do caminho e mais gorda nas pontas: desenhada como duas gotas unidas
        gota.set(esq + 2 * dp, topo, dir - 2 * dp, topo + h);
        float rr = h / 2;
        pg.setStyle(Paint.Style.FILL);
        pg.setShader(new LinearGradient(0, gota.top, 0, gota.bottom,
            Tema.escuro ? 0x38FFFFFF : 0x1F000000, Tema.escuro ? 0x14FFFFFF : 0x0D000000, Shader.TileMode.CLAMP));
        c.drawRoundRect(gota, rr, rr, pg);
        // brilho especular da gota
        pg.setStyle(Paint.Style.STROKE);
        pg.setStrokeWidth(Math.max(1f, dp));
        pg.setShader(new LinearGradient(gota.left, gota.top, gota.right, gota.bottom,
            new int[]{Tema.escuro ? 0xCCFFFFFF : 0xFFFFFFFF, 0x1AFFFFFF, Tema.escuro ? 0x66FFFFFF : 0xB3FFFFFF}, new float[]{0, 0.5f, 1}, Shader.TileMode.CLAMP));
        c.drawRoundRect(gota, rr, rr, pg);
        pg.setShader(null);
    }
}

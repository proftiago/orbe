package dev.orbe.health;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RadialGradient;
import android.graphics.RuntimeShader;
import android.graphics.Shader;
import android.view.View;

// A esfera de luz do Pulsr ("Halo", Orb.metal, licença MIT) portada para AGSL: faixas de luz
// ondulando dentro de um volume brilhante, sem contorno, pulsando como um coração (~52 bpm).
// Fica nas telas de detalhe no lugar do anel, com o número no meio. Sem o shader, um degradê.
class Esfera extends View {
    static final String AGSL =
        "uniform float2 tamanho; uniform float tempo; uniform float batida; uniform float espalhar;\n" +
        "layout(color) uniform half4 c0; layout(color) uniform half4 c1; layout(color) uniform half4 c2; layout(color) uniform half4 c3;\n" +
        "float faixa(float2 q, float t, float amp, float fr, float sp, float ph, float th) {\n" +
        "  float x = q.x;\n" +
        "  float env = pow(clamp(1.0 - x * x, 0.0, 1.0), 1.35);\n" +
        "  float y0 = env * (amp * sin(fr * x + t * sp + ph) + amp * 0.38 * sin(fr * 2.1 * x - t * sp * 1.35 + ph * 1.7));\n" +
        "  float h = th * (0.6 + 0.4 * sin(1.3 * x + t * 0.75 + ph)) * env + 0.012;\n" +
        "  float d = (q.y - y0) / h;\n" +
        "  float crista = exp(-d * d * 1.5);\n" +
        "  float baixo = q.y < y0 ? exp((q.y - y0) / (h * 3.2 + 0.03)) * 0.42 : 0.0;\n" +
        "  return (crista + baixo) * env;\n" +
        "}\n" +
        "half4 main(float2 pos) {\n" +
        "  float2 p = (pos / tamanho * 2.0 - 1.0) * 1.8;\n" +
        "  p.y = -p.y;\n" +
        "  float t = tempo;\n" +
        "  float r = length(p);\n" +
        "  float rc = min(r, 1.0);\n" +
        "  float2 q = p * (1.0 + 0.22 * rc * rc);\n" +
        "  float3 C0 = float3(c0.rgb), C1 = float3(c1.rgb), C2 = float3(c2.rgb), C3 = float3(c3.rgb);\n" +
        "  float amp = 0.24 * (0.75 + 0.3 * batida);\n" +
        "  float3 L = C0 * faixa(q, t, amp, 2.3, 0.85, 0.0, 0.15) + C1 * faixa(q, t, amp * 0.85, 2.9, -0.7, 1.9, 0.13)\n" +
        "          + C2 * faixa(q, t, amp * 1.1, 1.9, 0.52, 3.7, 0.11) + C3 * faixa(q, t, amp * 0.65, 3.4, 1.05, 5.2, 0.075) * 0.7;\n" +
        "  float3 F = float3(0.0);\n" +
        "  for (int k = 0; k < 3; k++) {\n" +
        "    float fk = float(k);\n" +
        "    float2 c = float2(0.42 * sin(t * 0.29 + fk * 2.1), 0.26 * cos(t * 0.25 + fk * 1.7) - 0.04);\n" +
        "    float3 ck = k == 0 ? C0 : (k == 1 ? C1 : C2);\n" +
        "    F += ck * exp(-dot(q - c, q - c) * 2.2);\n" +
        "  }\n" +
        "  L += F * 0.08;\n" +
        "  float lum = dot(L, float3(0.3333));\n" +
        "  L += float3(1.0) * smoothstep(1.15, 2.6, lum) * 0.55;\n" +
        "  L *= 0.78 + 0.36 * batida;\n" +
        "  float m = 1.0 - smoothstep(0.8075, 1.35, r);\n" +
        "  float3 tinta = (C0 + C1 + C2) * 0.3333;\n" +
        "  float ang = atan(p.y, p.x);\n" +
        "  float3 espectro = 0.55 + 0.45 * cos(6.2831 * (float3(0.0, 0.33, 0.67) + ang * 0.32 + t * 0.03));\n" +
        "  float lado = exp(-pow(p.y * 2.2, 2.0));\n" +
        "  float vol = pow(clamp(1.0 - r / 1.1225, 0.0, 1.0), 1.15) * (0.75 - 0.25 * p.y);\n" +
        "  L += mix(tinta, float3(1.0), 0.15) * vol * 0.22;\n" +
        "  L += mix(espectro, tinta, 0.4) * exp(-pow((r - 0.96) / 0.11, 2.0)) * 0.38 * (0.35 + 0.65 * lado) * (0.8 + 0.4 * batida);\n" +
        "  float brilho = exp(-pow(max(r - 0.15, 0.0) / espalhar, 1.6)) * (1.0 - smoothstep(1.4, 1.8, r));\n" +
        "  float gA = brilho * 0.30 * (0.7 + 0.5 * batida);\n" +
        "  float3 luz = L * m;\n" +
        "  float lA = clamp(max(max(luz.r, luz.g), luz.b), 0.0, 1.0);\n" +
        "  float3 col = luz + tinta * gA * (1.0 - lA);\n" +
        "  float a = lA + gA * (1.0 - lA);\n" +
        "  return half4(half3(min(col, float3(1.0))), half(clamp(a, 0.0, 1.0)));\n" +
        "}\n";

    // Cores de cada nota (as do Pulsr); a recuperação muda pela faixa
    static int[] paleta(String tipo, int valor) {
        switch (tipo) {
            case "recuperacao":
                if (valor >= 0 && valor < 34) return new int[]{0xFF4D6A, 0xFF8A3D, 0xB44BFF, 0xFF2D9B};
                if (valor >= 0 && valor < 67) return new int[]{0xFFD84D, 0xFF8A3D, 0xFF5FA2, 0x7B6CFF};
                return new int[]{0x2FD4FF, 0x2EF2A0, 0x7B6CFF, 0xFFB25B};
            case "sono": return new int[]{0x8C7BFF, 0x5AD8FF, 0xC08BFF, 0x3D5BFF};
            case "esforco": return new int[]{0x2FD4FF, 0x3D6BFF, 0x00F0FF, 0x9C7BFF};
            default: return new int[]{0x3D7BFF, 0xFF4FD8, 0x2FE6FF, 0xFF8A1F};
        }
    }

    RuntimeShader shader;
    final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG), txt = new Paint(Paint.ANTI_ALIAS_FLAG);
    final int[] cores;
    String numero = "—", legenda;
    final long inicio = System.nanoTime();
    long ultimo;
    final boolean semMovimento;

    Esfera(Context c, String tipo, int valor) {
        super(c);
        cores = paleta(tipo, valor);
        semMovimento = android.provider.Settings.Global.getFloat(c.getContentResolver(), android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f;
        try {
            shader = new RuntimeShader(AGSL);
            for (int i = 0; i < 4; i++) {
                int x = cores[i];
                shader.setColorUniform("c" + i, android.graphics.Color.valueOf(((x >> 16) & 0xFF) / 255f, ((x >> 8) & 0xFF) / 255f, (x & 0xFF) / 255f));
            }
            shader.setFloatUniform("espalhar", 0.6f * 1.0f);
        } catch (Throwable e) {
            shader = null;   // sem AGSL: o degradê de reserva
        }
        txt.setTextAlign(Paint.Align.CENTER);
        txt.setColor(0xFFFFFFFF);
    }

    // Batida dupla ("tum-tum") a ~52 bpm, como no Pulsr
    static float batida(double t) {
        double periodo = 60.0 / 52.0, ph = t % periodo;
        return (float) Math.min(1, g(ph, 0, 0.07) + g(ph, periodo, 0.07) + 0.55 * g(ph, 0.3, 0.08));
    }

    static double g(double x, double c, double w) { return Math.exp(-Math.pow((x - c) / w, 2)); }

    @Override protected void onDraw(Canvas g) {
        float w = getWidth(), h = getHeight(), dp = getResources().getDisplayMetrics().density;
        double t = semMovimento ? 2.2 : (System.nanoTime() - inicio) / 1e9;
        if (shader != null) {
            shader.setFloatUniform("tamanho", w, h);
            shader.setFloatUniform("tempo", (float) (t % 3600));
            shader.setFloatUniform("batida", semMovimento ? 0 : batida(t));
            p.setShader(shader);
        } else if (p.getShader() == null) {
            int a = 0xFF000000 | cores[0], b = 0xFF000000 | cores[2];
            p.setShader(new RadialGradient(w / 2, h / 2, Math.min(w, h) / 2,
                new int[]{Tema.comAlfa(a, 230), Tema.comAlfa(b, 150), 0x00000000}, new float[]{0f, 0.45f, 1f}, Shader.TileMode.CLAMP));
        }
        g.drawRect(0, 0, w, h, p);
        // o número fino no meio, como no Pulsr
        txt.setTypeface(Tema.fFino);
        txt.setTextSize(Math.min(w, h) * 0.2f);
        txt.setShadowLayer(8 * dp, 0, 0, 0x66000000);
        float cy = h / 2 + txt.getTextSize() * 0.32f;
        g.drawText(numero, w / 2, cy, txt);
        if (legenda != null) {
            txt.setTypeface(android.graphics.Typeface.MONOSPACE);
            txt.setTextSize(11 * dp);
            txt.setLetterSpacing(0.12f);
            g.drawText(legenda, w / 2, cy + 22 * dp, txt);
            txt.setLetterSpacing(0);
        }
        if (shader != null && !semMovimento && isShown()) {
            long agora = System.nanoTime();
            // até 30 quadros por segundo
            postInvalidateDelayed(Math.max(0, 33 - (agora - ultimo) / 1_000_000));
            ultimo = agora;
        }
    }
}

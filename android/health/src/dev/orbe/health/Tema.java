package dev.orbe.health;

import android.content.Context;
import android.content.res.Configuration;
import android.graphics.Typeface;

// Cores e fontes do app: sempre escuro, com degradê azul-ardósia, cartões grafite e uma
// cor para cada nota. A recuperação muda de cor pela faixa. Fonte: Geist (a do Pulsr).
final class Tema {
    static boolean escuro;
    static int fundo, fundoTopo, cartao, linha, texto, texto2, texto3, trilho, botao, textoBotao;
    static final int ESFORCO = 0xFF1E9BEA, RECUPERACAO = 0xFF19E34F, SONO = 0xFF7FA6C2, ENERGIA = 0xFFFFC233,
        VERMELHO = 0xFFFF453A, AZUL = 0xFF2F80FF;
    // Fases do sono
    static final int ACORDADO = 0xFFFF8A80, REM = 0xFF6FB8FF, LEVE = 0xFF8C7CFF, PROFUNDO = 0xFF4B3BC4;
    static Typeface fNormal = Typeface.DEFAULT, fMedio = Typeface.DEFAULT, fSemi = Typeface.DEFAULT_BOLD, fNumero = Typeface.DEFAULT_BOLD, fNumeroM = Typeface.DEFAULT_BOLD, fForte = Typeface.DEFAULT_BOLD, fFino = Typeface.DEFAULT;

    static void iniciar(Context c) {
        escuro = true;
        fundo = 0xFF0D1114; fundoTopo = 0xFF273642; cartao = 0xFF1F262C; linha = 0x17FFFFFF;
        texto = 0xFFF5F7F8; texto2 = 0xB8E9EEF2; texto3 = 0x80E9EEF2; trilho = 0x24FFFFFF;
        botao = 0xFFF5F7F8; textoBotao = 0xFF0D1114;
        try {
            fNormal = c.getResources().getFont(R.font.geist_regular);
            fMedio = c.getResources().getFont(R.font.geist_medium);
            fSemi = c.getResources().getFont(R.font.geist_semibold);
            fForte = c.getResources().getFont(R.font.geist_bold);
            fNumero = c.getResources().getFont(R.font.geist_semibold);
            fNumeroM = c.getResources().getFont(R.font.geist_medium);
            fFino = c.getResources().getFont(R.font.geist_light);
        } catch (Exception ignored) {
        }
    }

    // Texto colorido sobre fundo claro: escurece a cor para manter o contraste (amarelo e laranja somem no branco)
    static int tinta(int cor) {
        if (escuro) return cor;
        int r = (cor >> 16) & 0xFF, g = (cor >> 8) & 0xFF, b = cor & 0xFF;
        return 0xFF000000 | ((int) (r * 0.62) << 16) | ((int) (g * 0.62) << 8) | (int) (b * 0.62);
    }

    // Verde, amarelo ou vermelho pela faixa da recuperação
    static int corRecuperacao(int v) { return v < 0 ? trilho : v >= 67 ? RECUPERACAO : v >= 34 ? 0xFFFFDE1A : 0xFFFF3B30; }

    static int comAlfa(int cor, int alfa) { return (cor & 0x00FFFFFF) | (alfa << 24); }
}

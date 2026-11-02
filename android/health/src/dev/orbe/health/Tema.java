package dev.orbe.health;

import android.content.Context;
import android.content.res.Configuration;
import android.graphics.Typeface;

// Cores e fontes do app, no estilo do Bevel: fundo cinza-azulado bem pálido,
// cartões brancos e texto quase preto no claro; no escuro, fundo preto e
// cartões cinza-grafite. Uma cor fixa para cada nota. Fonte: Inter.
final class Tema {
    static boolean escuro;
    static int fundo, fundoTopo, cartao, linha, texto, texto2, texto3, trilho, botao, textoBotao;
    static final int ESFORCO = 0xFFFF9F2E, RECUPERACAO = 0xFF34C759, SONO = 0xFF5B5BF0, ENERGIA = 0xFFFFC233,
        VERMELHO = 0xFFFF453A, AZUL = 0xFF2F80FF;
    // Fases do sono
    static final int ACORDADO = 0xFFFF8A80, REM = 0xFF6FB8FF, LEVE = 0xFF8C7CFF, PROFUNDO = 0xFF4B3BC4;
    static Typeface fNormal = Typeface.DEFAULT, fMedio = Typeface.DEFAULT, fSemi = Typeface.DEFAULT_BOLD, fForte = Typeface.DEFAULT_BOLD;

    static void iniciar(Context c) {
        int t = Ajustes.tema(c);
        escuro = t == 2 || (t == 0 && (c.getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES);
        if (escuro) {
            fundo = 0xFF000000; fundoTopo = 0xFF0E1018; cartao = 0xFF1C1C1F; linha = 0x17FFFFFF;
            texto = 0xFFF5F5F7; texto2 = 0xB3F5F5F7; texto3 = 0x80F5F5F7; trilho = 0x24FFFFFF;
            botao = 0xFFF5F5F7; textoBotao = 0xFF0B0B0D;
        } else {
            fundo = 0xFFF2F3F7; fundoTopo = 0xFFE6EBF7; cartao = 0xFFFFFFFF; linha = 0x0F000000;
            texto = 0xFF16161A; texto2 = 0xA316161A; texto3 = 0x7316161A; trilho = 0xFFECEDF1;
            botao = 0xFF16161A; textoBotao = 0xFFFFFFFF;
        }
        try {
            fNormal = c.getResources().getFont(R.font.inter_regular);
            fMedio = c.getResources().getFont(R.font.inter_medium);
            fSemi = c.getResources().getFont(R.font.inter_semibold);
            fForte = c.getResources().getFont(R.font.inter_bold);
        } catch (Exception ignored) {
        }
    }

    // Texto colorido sobre fundo claro: escurece a cor para manter o contraste (amarelo e laranja somem no branco)
    static int tinta(int cor) {
        if (escuro) return cor;
        int r = (cor >> 16) & 0xFF, g = (cor >> 8) & 0xFF, b = cor & 0xFF;
        return 0xFF000000 | ((int) (r * 0.62) << 16) | ((int) (g * 0.62) << 8) | (int) (b * 0.62);
    }

    static int comAlfa(int cor, int alfa) { return (cor & 0x00FFFFFF) | (alfa << 24); }
}

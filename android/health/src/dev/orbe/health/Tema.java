package dev.orbe.health;

import android.content.Context;
import android.content.res.Configuration;

// Cores do app. Segue o tema do sistema (claro/escuro), com cartões
// arredondados sobre fundo liso e uma cor fixa para cada nota.
final class Tema {
    static boolean escuro;
    static int fundo, cartao, linha, texto, texto2, texto3, trilho, botao, textoBotao;
    static final int ESFORCO = 0xFFFF7A3D, RECUPERACAO = 0xFF2FCB7E, SONO = 0xFF7C6CF7, ENERGIA = 0xFFF5B83D,
        VERMELHO = 0xFFFF5A5F, AZUL = 0xFF4DA3FF;
    // Fases do sono
    static final int ACORDADO = 0xFFFF8A80, REM = 0xFF6FB8FF, LEVE = 0xFF8C7CFF, PROFUNDO = 0xFF4B3BC4;

    static void iniciar(Context c) {
        int t = Ajustes.tema(c);
        escuro = t == 2 || (t == 0 && (c.getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES);
        if (escuro) {
            fundo = 0xFF0B0B0D; cartao = 0xFF1A1A1E; linha = 0x14FFFFFF;
            texto = 0xFFF5F5F7; texto2 = 0xB3F5F5F7; texto3 = 0x73F5F5F7; trilho = 0x1FFFFFFF;
            botao = 0xFFF5F5F7; textoBotao = 0xFF0B0B0D;
        } else {
            fundo = 0xFFF2F2F6; cartao = 0xFFFFFFFF; linha = 0x12000000;
            texto = 0xFF111114; texto2 = 0x99111114; texto3 = 0x66111114; trilho = 0x14000000;
            botao = 0xFF111114; textoBotao = 0xFFFFFFFF;
        }
    }

    static int comAlfa(int cor, int alfa) { return (cor & 0x00FFFFFF) | (alfa << 24); }
}

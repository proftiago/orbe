package dev.orbe.health;

import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.YearMonth;
import java.util.List;

// Orbe Intelligence: a IA (Claude, pela API da Anthropic) que explica o dia
// e lê fotos de refeições. Recebe só os números já calculados pelo app e é
// proibida de inventar. A chave fica em files/anthropic.key, dentro do app
// (colocada pelo PC). Cada chamada soma o gasto do mês (prefs "gasto").
class IA {
    static final String MODELO = "claude-sonnet-5-5", MODELO_LEVE = "claude-haiku-5-5";
    // US$ por milhão de tokens (entrada, saída)
    static double[] preco(String modelo) { return modelo.equals(MODELO_LEVE) ? new double[]{0.10, 0.50} : new double[]{2.0, 10.0}; }
    static final String REGRAS = "Você é o Orbe Intelligence, o coach de saúde do app Orbe Health. Fala português do Brasil, "
        + "em tom direto e caloroso, como um treinador que conhece a pessoa.\n"
        + "Regras:\n"
        + "1. Use SOMENTE os números do JSON 'dados'. Nunca invente valores, médias ou tendências que não estejam lá.\n"
        + "2. Toda afirmação sobre o corpo precisa citar o número que a sustenta (ex.: 'HRV 20 ms, abaixo da sua média de 27').\n"
        + "3. Se um dado faltar, diga que ele não chegou em vez de supor.\n"
        + "4. Se 'aprendendo' for true, avise em meia frase que as comparações ainda usam poucos dias.\n"
        + "5. Recomendações práticas e específicas para hoje (treino, descanso, sono, horários), levando em conta a agenda.\n"
        + "6. Não faça diagnóstico médico. Se algo parecer fora do normal por vários dias, sugira procurar um médico.\n"
        + "7. Sem markdown pesado: frases curtas, no máximo um título em negrito por parágrafo.";

    static final String PLANO_CHAT = "\n\nPlano de treino: se a pessoa pedir para MUDAR o plano de treino (ou contar algo que obriga a mudar: lesão, viagem, gripe, "
        + "falta de tempo, novo horário) e existir 'plano_de_treino' nos dados, responda normalmente e termine com um bloco exatamente assim:\n"
        + "```ajustar_plano\n{\"o_que_mudou\": \"<o pedido em uma frase>\"}\n```\n"
        + "Se ela pedir para CRIAR um plano e não houver 'plano_de_treino', termine com:\n"
        + "```criar_plano\n{\"objetivo\": \"<meta>\", \"semanas\": <4, 6, 8 ou 12>, \"dias\": <2 a 6>, \"limitacoes\": \"<ou vazio>\", \"preferencias\": \"<ou vazio>\"}\n```\n"
        + "O app mostra um botão para a pessoa confirmar; não diga que já mudou. Use o bloco só quando ela pedir ou concordar com a mudança.";

    static final String GRAFICOS = "\n\nGráficos e tabelas: quando ajudarem a pessoa a enxergar uma tendência ou comparação (e só então), "
        + "use os dados de 'historico_30_dias' e inclua, em linhas próprias, um bloco assim:\n"
        + "```grafico\n{\"tipo\":\"linha\" ou \"barras\",\"titulo\":\"...\",\"unidade\":\"ms\",\"rotulos\":[\"01/10\",...],\"valores\":[20.1,...]}\n```\n"
        + "ou\n```tabela\n{\"titulo\":\"...\",\"colunas\":[\"Dia\",\"HRV\"],\"linhas\":[[\"01/10\",\"20\"],...]}\n```\n"
        + "Dia sem dado: null no gráfico e \"—\" na tabela (não escreva a palavra null para a pessoa). "
        + "No máximo 2 blocos por resposta, sempre com uma frase explicando o que mostram.";

    final Context ctx;

    IA(Context c) { ctx = c; }

    // ---- memória de longo prazo (files/memoria.txt): metas, preferências, rotina, restrições ----

    static String memoria(Context c) {
        try {
            File f = new File(c.getFilesDir(), "memoria.txt");
            return f.exists() ? new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8).trim() : "";
        } catch (Exception e) {
            return "";
        }
    }

    static void salvarMemoria(Context c, String m) {
        try { Files.write(new File(c.getFilesDir(), "memoria.txt").toPath(), m.trim().getBytes(StandardCharsets.UTF_8)); } catch (Exception ignored) { }
    }

    // As regras + o que a IA já sabe sobre a pessoa
    String sistema() {
        String m = memoria(ctx);
        return REGRAS + "\n\nFale do esforço sempre na escala de 0 a 21 (hoje_notas e a meta já vêm assim; os campos \"esf\" do histórico vêm de 0 a 100: multiplique por 0,21) e do estresse na escala de 0 a 3." + (m.isEmpty() ? "" : "\n\nO que você já sabe sobre a pessoa (memória de conversas anteriores; use quando for útil):\n" + m) + I18n.idiomaIA();
    }

    // Depois de cada conversa: o modelo leve decide se há algo durável para lembrar (barato: ~US$ 0,0003)
    void atualizarMemoria(String pergunta, String resposta) throws Exception {
        String atual = memoria(ctx);
        JSONObject esquema = new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("mudou").put("memoria"))
            .put("properties", new JSONObject().put("mudou", new JSONObject().put("type", "boolean"))
                .put("memoria", new JSONObject().put("type", "string")));
        JSONArray msgs = new JSONArray().put(msg("user", "Memória atual:\n" + (atual.isEmpty() ? "(vazia)" : atual)
            + "\n\nÚltima conversa:\nPessoa: " + pergunta + "\nCoach: " + resposta
            + "\n\nSe a PESSOA revelou algo durável sobre si (metas, preferências, rotina, horários, restrições, lesões, condições de saúde, gostos de treino ou comida), "
            + "devolva a memória atualizada em tópicos curtos começando com '- ' (no máximo 15, mesclando e removendo o que ficou velho) e mudou=true. "
            + "Se não houver nada novo e durável, devolva a memória atual igual e mudou=false. Nunca guarde números do dia."));
        JSONObject r = new JSONObject(texto(chamar(MODELO_LEVE, "Você mantém a memória de longo prazo de um coach de saúde.", msgs, 600, formato(esquema))));
        if (r.optBoolean("mudou")) salvarMemoria(ctx, r.optString("memoria"));
    }

    // Plano de treino ou alimentar da semana, com eventos para a agenda
    JSONObject plano(String tipo, String preferencias, JSONObject dados) throws Exception {
        JSONObject ev = new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("titulo").put("data").put("inicio").put("duracao_min").put("descricao"))
            .put("properties", new JSONObject()
                .put("titulo", new JSONObject().put("type", "string"))
                .put("data", new JSONObject().put("type", "string"))
                .put("inicio", new JSONObject().put("type", "string"))
                .put("duracao_min", new JSONObject().put("type", "integer"))
                .put("descricao", new JSONObject().put("type", "string")));
        JSONObject esquema = new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("titulo").put("resumo").put("eventos"))
            .put("properties", new JSONObject()
                .put("titulo", new JSONObject().put("type", "string"))
                .put("resumo", new JSONObject().put("type", "string"))
                .put("eventos", new JSONObject().put("type", "array").put("items", ev)));
        java.time.LocalDate hoje = java.time.LocalDate.now();
        StringBuilder dias = new StringBuilder();
        String[] nomes = {"seg", "ter", "qua", "qui", "sex", "sáb", "dom"};
        for (int i = 1; i <= 7; i++) { java.time.LocalDate d = hoje.plusDays(i); dias.append(nomes[d.getDayOfWeek().getValue() - 1]).append(' ').append(d).append("; "); }
        String pedido = tipo.equals("cardio")
            ? "Monte um plano de CARDIO para os próximos 7 dias (" + dias + "). Um evento por sessão, com horário e duração, e na descrição as etapas "
                + "com a ZONA de batimento (zona 1 a 5) e a faixa de bpm de cada uma (use a frequência de repouso e a máxima estimada pela idade). "
                + "Priorize zona 2 para chegar a uns 150 min na semana, com no máximo 1 sessão intensa se a recuperação permitir. Inclua dias de descanso sem evento."
            : tipo.equals("treino")
            ? "Monte um plano de TREINO para os próximos 7 dias (" + dias + "). Um evento por sessão, com horário, duração e na descrição os exercícios "
                + "(séries × repetições ou tempo e intensidade/zona). Respeite a recuperação de hoje, o histórico e a memória. Inclua dias de descanso sem evento."
            : "Monte um plano ALIMENTAR para os próximos 7 dias (" + dias + "), respeitando as metas de calorias e proteína de 'alimentacao_hoje.metas'. "
                + "Um evento por dia às 07:00 com duração 15 e título 'Cardápio: <prato principal>', e na descrição café, almoço, lanche e jantar com porções "
                + "caseiras e calorias aproximadas. Comida brasileira simples e barata.";
        JSONArray msgs = new JSONArray().put(msg("user", "dados = " + dados + "\n\nPreferências da pessoa: " + (preferencias.isEmpty() ? "(nenhuma)" : preferencias)
            + "\n\n" + pedido + " Datas no formato AAAA-MM-DD e horário HH:MM. 'resumo' explica o plano em até 3 frases."));
        return new JSONObject(texto(chamar(MODELO, sistema(), msgs, 4000, formato(esquema))));
    }

    // Plano de treino de várias semanas (novo ou reajuste), com um treino por dia de treino
    JSONObject planoTreino(JSONObject pedido, JSONObject atual, JSONObject dados) throws Exception {
        JSONObject tr = new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("data").put("nome").put("tipo").put("duracao_min").put("descricao"))
            .put("properties", new JSONObject()
                .put("data", new JSONObject().put("type", "string"))
                .put("nome", new JSONObject().put("type", "string"))
                .put("tipo", new JSONObject().put("type", "string").put("enum", new JSONArray().put("forca").put("cardio")))
                .put("duracao_min", new JSONObject().put("type", "integer"))
                .put("descricao", new JSONObject().put("type", "string")));
        JSONObject sem = new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("numero").put("foco").put("treinos"))
            .put("properties", new JSONObject()
                .put("numero", new JSONObject().put("type", "integer"))
                .put("foco", new JSONObject().put("type", "string"))
                .put("treinos", new JSONObject().put("type", "array").put("items", tr)));
        JSONObject esquema = new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("titulo").put("meta").put("resumo").put("semanas"))
            .put("properties", new JSONObject()
                .put("titulo", new JSONObject().put("type", "string"))
                .put("meta", new JSONObject().put("type", "string"))
                .put("resumo", new JSONObject().put("type", "string"))
                .put("semanas", new JSONObject().put("type", "array").put("items", sem)));
        int semanas = Math.max(1, Math.min(12, pedido.optInt("semanas_total", 6)));
        java.time.LocalDate ini = java.time.LocalDate.now(Dia.FUSO).plusDays(1);
        String[] nomes = {"seg", "ter", "qua", "qui", "sex", "sáb", "dom"};
        StringBuilder datas = new StringBuilder();
        for (int s = 0; s < semanas; s++) {
            datas.append("Semana ").append(s + 1).append(": ");
            for (int i = 0; i < 7; i++) {
                java.time.LocalDate d = ini.plusDays(s * 7L + i);
                datas.append(nomes[d.getDayOfWeek().getValue() - 1]).append(' ').append(d).append(i < 6 ? ", " : "\n");
            }
        }
        StringBuilder rotinas = new StringBuilder("Rotinas de força salvas no app: ");
        JSONArray rot = Musculacao.rotinas(ctx);
        for (int i = 0; i < rot.length(); i++) rotinas.append(rot.optJSONObject(i).optString("nome")).append("; ");
        rotinas.append("\nRotinas de cardio do app: ");
        for (String[] r : Cardio.ROTINAS) rotinas.append(r[0]).append("; ");
        String pedidoTxt = (atual == null ? "Monte um PLANO DE TREINO com meta." : "REAJUSTE o plano de treino da pessoa a partir de amanhã, mantendo a meta. Situação do plano atual: " + atual + ".")
            + "\nPedido da pessoa: " + pedido
            + "\n\nDatas disponíveis (comece amanhã):\n" + datas
            + "\n" + rotinas
            + "\n\nRegras: exatamente " + semanas + " semanas, numeradas de 1 a " + semanas + ", com " + pedido.optInt("dias_semana", 3)
            + " treinos por semana (um por dia, com dia de descanso entre treinos pesados; respeite as preferências de dias e horários). "
            + "Progressão gradual (volume ou intensidade sobe aos poucos; se tiver 6 semanas ou mais, a penúltima ou a última é mais leve para recuperar). "
            + "Respeite as limitações, a recuperação de hoje, o histórico e a memória. Use o nome de uma rotina do app quando ela servir. "
            + "Na 'descricao' de cada treino: os exercícios com séries × repetições e carga sugerida, ou as etapas do cardio com a ZONA (1 a 5) e a faixa de bpm "
            + "(use a frequência de repouso e a máxima estimada pela idade). 'foco' resume a semana em até 8 palavras. 'titulo' tem até 4 palavras. "
            + "'meta' diz o resultado esperado ao final em uma frase. 'resumo' explica a lógica do plano em até 3 frases. Datas no formato AAAA-MM-DD, só as da lista.";
        JSONArray msgs = new JSONArray().put(msg("user", "dados = " + dados + "\n\n" + pedidoTxt));
        return new JSONObject(texto(chamar(MODELO, sistema(), msgs, 12000, formato(esquema))));
    }

    // Chat, resumos e frase da manhã: no modo econômico dos Ajustes, o modelo leve
    String conversa() { return Ajustes.iaEconomica(ctx) ? MODELO_LEVE : MODELO; }

    // Sem chave ou com a IA desligada nos Ajustes, o app segue sem IA
    String chave() {
        if (!Ajustes.iaAtiva(ctx)) return null;
        return chaveInstalada();
    }

    String chaveInstalada() {
        try {
            File f = new File(ctx.getFilesDir(), "anthropic.key");
            return f.exists() ? new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8).trim() : null;
        } catch (Exception e) {
            return null;
        }
    }

    // Tira o que muda a toda hora (esforço, estresse, passos, calorias): estes textos ficam guardados
    // e o número ficaria velho perto do anel, que está sempre atualizado. Os treinos já feitos ficam.
    static JSONObject semValoresDoMomento(JSONObject d) {
        d.remove("alimentacao_hoje");     // as refeições entram ao longo do dia
        JSONObject n = d.optJSONObject("notas_0a100");
        if (n != null) for (String k : new String[]{"esforco_0_a_21", "estresse_medio_0_a_3", "estresse_agora_0_a_3", "calorias_gastas_ate_agora", "energia"}) n.remove(k);
        JSONObject a = d.optJSONObject("atividade_hoje");
        if (a != null) for (String k : new String[]{"passos", "fc_max_hoje", "min_estresse_alto", "min_zonas_1a5"}) a.remove(k);
        return d;
    }

    static final String SEM_MOMENTO = " Este texto fica guardado durante o dia: não cite o esforço, o estresse, os passos nem as calorias de agora, e não diga o que a pessoa comeu ou deixou de registrar. Fale da meta de esforço do dia, sem dizer quanto já foi feito.";

    // Resumo do dia (3 parágrafos curtos)
    String resumo(JSONObject dados) throws Exception {
        semValoresDoMomento(dados);
        JSONArray msgs = new JSONArray();
        msgs.put(msg("user", "dados = " + dados + "\n\nEscreva o resumo de hoje assim: na PRIMEIRA linha, um título curto (até 6 palavras) que começa "
            + "resume o dia, sem emoji (ex.: \"Sono forte, treino leve\"); depois, em UM parágrafo de até 70 palavras: como o corpo acordou "
            + "(recuperação e sono), o que fazer hoje (esforço ideal, treino ou descanso, considerando a agenda) e uma coisa para esta noite. Sem markdown." + SEM_MOMENTO));
        return texto(chamar(conversa(), sistema(), msgs, 800, null));
    }

    // A perspectiva do dia: o que o corpo está dizendo e o que fazer hoje
    JSONObject perspectiva(JSONObject dados) throws Exception {
        semValoresDoMomento(dados);
        JSONObject txt = new JSONObject().put("type", "string");
        JSONObject item = new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("tema").put("titulo").put("texto"))
            .put("properties", new JSONObject()
                .put("tema", new JSONObject().put("type", "string").put("enum", new JSONArray().put("sistema_nervoso").put("sono").put("estresse_carga")))
                .put("titulo", txt).put("texto", txt));
        JSONObject rec = new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("titulo").put("texto"))
            .put("properties", new JSONObject().put("titulo", txt).put("texto", txt));
        JSONObject esquema = new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("saudacao").put("titulo").put("foco").put("insights").put("recomendacoes").put("perguntas"))
            .put("properties", new JSONObject()
                .put("saudacao", txt).put("titulo", txt).put("foco", txt)
                .put("insights", new JSONObject().put("type", "array").put("items", item))
                .put("recomendacoes", new JSONObject().put("type", "array").put("items", rec))
                .put("perguntas", new JSONObject().put("type", "array").put("items", txt)));
        JSONArray msgs = new JSONArray().put(msg("user", "dados = " + dados + "\n\nEscreva a perspectiva de hoje, para a pessoa ler ao acordar e usar no dia. Interprete: diga o que os números significam e o que muda hoje, em vez de só repetir os números.\n"
            + "- saudacao: uma frase curta de bom dia, citando o dia da semana.\n"
            + "- titulo: até 6 palavras, resume o dia.\n"
            + "- foco: a coisa mais importante de hoje, em uma frase de até 25 palavras, com um número.\n"
            + "- insights: exatamente 3, nesta ordem: sistema_nervoso (HRV, repouso e recuperação contra a média), sono (duração, regularidade do horário e dívida; não suponha que a pessoa dorme à noite, use os horários dos dados), estresse_carga (estresse e esforço dos dias anteriores em 'ultimos_14_dias', que não traz o dia de hoje). Cada um com título de até 5 palavras e texto de até 45 palavras, citando os números e dizendo o que isso significa para hoje. Se o estresse alto coincidir com treino, diga que pode ser o treino.\n"
            + "- recomendacoes: de 2 a 4 ações específicas para hoje, cada uma com título curto no imperativo e texto de até 25 palavras dizendo quando e por quê: o treino ou a atividade, considerando a agenda; a hora de deitar, usando 'sono_esta_noite' nos dados; e um hábito, se 'efeitos_do_diario' mostrar algo útil. Para atividades, use 'atividades_sugeridas' e nunca passe dos minutos indicados; se 'chega_a_meta' for false, diga até onde ela leva o esforço e que sozinha não alcança a meta.\n"
            + "- perguntas: 2 perguntas curtas, em primeira pessoa, que a pessoa poderia fazer ao coach para se aprofundar.\n"
            + "Sem emoji e sem markdown." + SEM_MOMENTO));
        return new JSONObject(texto(chamar(conversa(), sistema(), msgs, 1800, formato(esquema))));
    }

    // Uma frase para a notificação da manhã
    String frase(JSONObject dados) throws Exception {
        JSONArray msgs = new JSONArray();
        msgs.put(msg("user", "dados = " + dados + "\n\nEm UMA frase de até 22 palavras, diga como o corpo acordou e o principal conselho para hoje. Cite um número."));
        return texto(chamar(conversa(), sistema(), msgs, 200, null));
    }

    // Conversa: histórico [pergunta, resposta, pergunta, …] com os dados de hoje como contexto
    String responder(JSONObject dados, List<String[]> historico, String pergunta) throws Exception {
        JSONArray msgs = new JSONArray();
        boolean primeira = true;
        for (String[] h : historico) {
            msgs.put(msg("user", primeira ? "dados = " + dados + "\n\n" + h[0] : h[0]));
            msgs.put(msg("assistant", h[1]));
            primeira = false;
        }
        msgs.put(msg("user", primeira ? "dados = " + dados + "\n\n" + pergunta : pergunta));
        return texto(chamar(conversa(), sistema() + GRAFICOS + PLANO_CHAT, msgs, 2000, null));
    }

    // Esquema de uma refeição: itens, calorias, macros e micronutrientes aproximados
    static JSONObject esquemaRefeicao() throws Exception {
        JSONObject item = new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("nome").put("porcao").put("kcal"))
            .put("properties", new JSONObject()
                .put("nome", new JSONObject().put("type", "string"))
                .put("porcao", new JSONObject().put("type", "string"))
                .put("kcal", new JSONObject().put("type", "number")));
        JSONObject num = new JSONObject().put("type", "number");
        return new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("prato").put("itens").put("kcal").put("proteina_g").put("carbo_g").put("gordura_g")
                .put("fibra_g").put("sodio_mg").put("acucar_g").put("ultraprocessado").put("confianca"))
            .put("properties", new JSONObject()
                .put("prato", new JSONObject().put("type", "string"))
                .put("itens", new JSONObject().put("type", "array").put("items", item))
                .put("kcal", num).put("proteina_g", num).put("carbo_g", num).put("gordura_g", num)
                .put("fibra_g", num).put("sodio_mg", num).put("acucar_g", num)
                .put("ultraprocessado", new JSONObject().put("type", "boolean"))
                .put("confianca", new JSONObject().put("type", "string").put("enum", new JSONArray().put("baixa").put("media").put("alta"))));
    }

    static final String NUTRI = "Você é nutricionista e estima refeições com cuidado e realismo, pensando em pratos e porções brasileiras. "
        + "Responda em português do Brasil. Inclua fibras, sódio (mg) e açúcar estimados, e marque ultraprocessado se a maior parte das calorias vier "
        + "de produtos ultraprocessados (refrigerante, biscoito recheado, salgadinho, embutidos, fast food).";

    // Foto de refeição (ou de rótulo/embalagem) → itens, calorias, macros e micros
    JSONObject refeicao(String jpegBase64, String nota) throws Exception {
        JSONArray conteudo = new JSONArray();
        conteudo.put(new JSONObject().put("type", "image").put("source", new JSONObject()
            .put("type", "base64").put("media_type", "image/jpeg").put("data", jpegBase64)));
        conteudo.put(new JSONObject().put("type", "text").put("text",
            "Estime esta refeição: nome curto do prato, cada item com porção em medida caseira e gramas, calorias, e os totais. "
                + "Se for a foto de uma embalagem ou rótulo, use a tabela nutricional para uma porção. Se não der para ver bem, use confiança baixa."
                + (nota == null || nota.isEmpty() ? "" : " Detalhe dito pela pessoa: " + nota)));
        JSONArray msgs = new JSONArray().put(new JSONObject().put("role", "user").put("content", conteudo));
        return new JSONObject(texto(chamar(MODELO, NUTRI + I18n.idiomaIA(), msgs, 1200, formato(esquemaRefeicao()))));
    }

    // "Comi um pão com ovo e café com leite" → mesma estrutura da foto
    JSONObject refeicaoTexto(String descricao) throws Exception {
        JSONArray msgs = new JSONArray().put(msg("user", "Estime esta refeição descrita pela pessoa: \"" + descricao
            + "\". Se faltar a quantidade, use uma porção comum. Itens com porção em medida caseira e gramas."));
        return new JSONObject(texto(chamar(MODELO, NUTRI + I18n.idiomaIA(), msgs, 1200, formato(esquemaRefeicao()))));
    }

    // Transforma o relato do dia em respostas do diário; só o que a pessoa disse de forma clara
    JSONObject diarioTexto(String relato, String habitos) throws Exception {
        JSONObject esquema = new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("respostas"))
            .put("properties", new JSONObject().put("respostas", new JSONObject().put("type", "array").put("items",
                new JSONObject().put("type", "object").put("additionalProperties", false)
                    .put("required", new JSONArray().put("id").put("resposta"))
                    .put("properties", new JSONObject().put("id", new JSONObject().put("type", "string"))
                        .put("resposta", new JSONObject().put("type", "string").put("enum", new JSONArray().put("sim").put("nao")))))));
        JSONArray msgs = new JSONArray().put(msg("user", "Hábitos (id = pergunta):\n" + habitos + "\n\nRelato da pessoa: \"" + relato
            + "\"\n\nResponda só os hábitos que o relato afirma ou nega com clareza. Não deduza nem invente; deixe de fora os outros."));
        return new JSONObject(texto(chamar(MODELO_LEVE, "Você transforma um relato do dia em respostas de um diário de hábitos.", msgs, 800, formato(esquema))));
    }

    // Lê os números de um código de barras numa foto (só quando o leitor do app não conseguiu); modelo leve
    String numerosDoCodigo(String jpegBase64) throws Exception {
        JSONArray conteudo = new JSONArray();
        conteudo.put(new JSONObject().put("type", "image").put("source", new JSONObject()
            .put("type", "base64").put("media_type", "image/jpeg").put("data", jpegBase64)));
        conteudo.put(new JSONObject().put("type", "text").put("text",
            "Leia os números impressos embaixo do código de barras (EAN-13 ou UPC). Responda só os dígitos; vazio se não houver código."));
        JSONObject esquema = new JSONObject().put("type", "object").put("additionalProperties", false)
            .put("required", new JSONArray().put("codigo"))
            .put("properties", new JSONObject().put("codigo", new JSONObject().put("type", "string")));
        JSONArray msgs = new JSONArray().put(new JSONObject().put("role", "user").put("content", conteudo));
        return new JSONObject(texto(chamar(MODELO_LEVE, "Você lê códigos de barras em fotos.", msgs, 100, formato(esquema)))).optString("codigo").replaceAll("\\D", "");
    }

    static JSONObject formato(JSONObject esquema) throws Exception {
        return new JSONObject().put("format", new JSONObject().put("type", "json_schema").put("schema", esquema));
    }

    static JSONObject msg(String papel, String texto) throws Exception {
        return new JSONObject().put("role", papel).put("content", texto);
    }

    static String texto(JSONObject resp) throws Exception {
        JSONArray partes = resp.getJSONArray("content");
        StringBuilder b = new StringBuilder();
        for (int i = 0; i < partes.length(); i++) {
            JSONObject p = partes.getJSONObject(i);
            if ("text".equals(p.optString("type"))) b.append(p.getString("text"));
        }
        return b.toString().trim();
    }

    JSONObject chamar(String modelo, String sistema, JSONArray msgs, int max, JSONObject outputConfig) throws Exception {
        String k = chave();
        if (k == null) throw new IllegalStateException("sem chave");
        JSONObject corpo = new JSONObject();
        corpo.put("model", modelo);
        corpo.put("max_tokens", max);
        // Sem raciocínio estendido: as contas já vêm prontas do app e a resposta sai mais rápida
        // (pensando, o Sonnet gastava todo o limite e não sobrava texto). O Haiku aceita "disabled".
        corpo.put("thinking", new JSONObject().put("type", modelo.equals(MODELO_LEVE) ? "disabled" : "between_tools"));
        corpo.put("system", sistema);
        corpo.put("messages", msgs);
        if (outputConfig != null) corpo.put("output_config", outputConfig);
        HttpURLConnection c = (HttpURLConnection) new URL("https://api.anthropic.com/v1/messages").openConnection();
        c.setRequestMethod("POST");
        c.setConnectTimeout(15000);
        c.setReadTimeout(max > 4000 ? 240000 : 90000);   // planos longos demoram mais
        c.setDoOutput(true);
        c.setRequestProperty("content-type", "application/json");
        c.setRequestProperty("anthropic-version", "2023-06-01");
        c.setRequestProperty("x-api-key", k);
        try (OutputStream o = c.getOutputStream()) {
            o.write(corpo.toString().getBytes(StandardCharsets.UTF_8));
        }
        int status = c.getResponseCode();
        String resp = ler(status < 400 ? c.getInputStream() : c.getErrorStream());
        if (status >= 400) throw new IllegalStateException("API " + status + ": " + resp);
        JSONObject r = new JSONObject(resp);
        anotarGasto(r.optJSONObject("usage"), preco(modelo));
        return r;
    }

    // Soma o custo da chamada no mês corrente
    void anotarGasto(JSONObject u, double[] preco) {
        if (u == null) return;
        double us = u.optLong("input_tokens") / 1e6 * preco[0] + u.optLong("output_tokens") / 1e6 * preco[1];
        SharedPreferences p = ctx.getSharedPreferences("gasto", Context.MODE_PRIVATE);
        String mes = YearMonth.now().toString();
        if (!mes.equals(p.getString("mes", ""))) p.edit().putString("mes", mes).putFloat("us", 0).putInt("chamadas", 0).apply();
        p.edit().putFloat("us", p.getFloat("us", 0) + (float) us).putInt("chamadas", p.getInt("chamadas", 0) + 1).apply();
    }

    static String gastoMes(Context c) {
        SharedPreferences p = c.getSharedPreferences("gasto", Context.MODE_PRIVATE);
        boolean en = I18n.ingles;
        if (!YearMonth.now().toString().equals(p.getString("mes", ""))) return en ? "US$ 0.00 this month" : "US$ 0,00 este mês";
        float us = p.getFloat("us", 0);
        int n = p.getInt("chamadas", 0);
        if (en) return (us < 0.01f ? "less than US$ 0.01" : String.format(Dados.BR, "US$ %.2f", us)) + " this month · " + n + (n == 1 ? " call" : " calls");
        return (us < 0.01f ? "menos de US$ 0,01" : String.format(Dados.BR, "US$ %.2f", us)) + " este mês · " + n + (n == 1 ? " chamada" : " chamadas");
    }

    static String ler(InputStream in) throws Exception {
        if (in == null) return "";
        ByteArrayOutputStream b = new ByteArrayOutputStream();
        byte[] buf = new byte[8192];
        int n;
        while ((n = in.read(buf)) > 0) b.write(buf, 0, n);
        return b.toString("UTF-8");
    }
}

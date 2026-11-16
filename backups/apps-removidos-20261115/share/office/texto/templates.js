// Modelos do "Novo" e folhas de rosto do Inserir. O {{nome}} vira o nome do usuário
// e {{data}} a data de hoje.
"use strict";

const LINES = n => Array.from({ length: n }, () => '<p class="line"><br></p>').join("");

const HEADER_PROVA = `
<table class="grid"><tbody>
<tr><td colspan="3"><p class="nospace"><b>Escola:</b> </p></td><td><p class="nospace"><b>Data:</b> ___/___/______</p></td></tr>
<tr><td colspan="2"><p class="nospace"><b>Aluno(a):</b> </p></td><td><p class="nospace"><b>Turma:</b> </p></td><td><p class="nospace"><b>Nº:</b> </p></td></tr>
<tr><td colspan="2"><p class="nospace"><b>Professor(a):</b> {{nome}}</p></td><td><p class="nospace"><b>Disciplina:</b> </p></td><td style="background-color: #f2f2f2"><p class="nospace"><b>Nota:</b> </p></td></tr>
</tbody></table>`;

const TEMPLATES = [
    {
        id: "blank", name: "Documento em branco",
        html: "<p><br></p>",
    },
    {
        id: "prova", name: "Prova",
        html: HEADER_PROVA + `
<p class="title" style="text-align: center; font-size: 22pt; margin-top: 10pt">Avaliação de </p>
<p style="text-align: center"><i>Leia com atenção antes de responder. Use caneta azul ou preta.</i></p>
<h2>Questão 1 <span style="font-size: 11pt; color: #595959">(2,0 pontos)</span></h2>
<p>Enunciado da questão.</p>
<p class="nospace">a) </p><p class="nospace">b) </p><p class="nospace">c) </p><p>d) </p>
<h2>Questão 2 <span style="font-size: 11pt; color: #595959">(2,0 pontos)</span></h2>
<p>Enunciado da questão.</p>${LINES(4)}<p><br></p>
<h2>Questão 3 <span style="font-size: 11pt; color: #595959">(2,0 pontos)</span></h2>
<p>Complete as lacunas:</p>
<ol><li>________________________</li><li>________________________</li><li>________________________</li></ol>
<h2>Questão 4 <span style="font-size: 11pt; color: #595959">(4,0 pontos)</span></h2>
<p>Produção de texto.</p>${LINES(8)}
<p style="text-align: center; margin-top: 18pt"><b>Boa prova!</b></p>`,
        settings: { margins: { top: 1.5, bottom: 1.5, left: 2, right: 2 } },
    },
    {
        id: "atividade", name: "Lista de atividades",
        html: HEADER_PROVA.replace("<b>Nota:</b>", "<b>Visto:</b>") + `
<p class="title" style="text-align: center; font-size: 22pt; margin-top: 10pt">Atividades</p>
<p class="subtitle" style="text-align: center">Tema da aula</p>
<h2>1. Leia o texto</h2>
<p style="text-align: justify">Cole aqui o texto de apoio.</p>
<h2>2. Responda</h2>
<ol><li>Pergunta um?</li></ol>${LINES(2)}
<ol start="2"><li>Pergunta dois?</li></ol>${LINES(2)}
<h2>3. Verdadeiro (V) ou falso (F)</h2>
<p class="nospace">(   ) Afirmação um.</p><p class="nospace">(   ) Afirmação dois.</p><p>(   ) Afirmação três.</p>`,
        settings: { margins: { top: 1.5, bottom: 1.5, left: 2, right: 2 } },
    },
    {
        id: "apostila", name: "Apostila",
        html: `
<p style="text-align: center; margin-top: 140pt; font-size: 14pt; color: #595959; letter-spacing: 3px">APOSTILA</p>
<p class="title" style="text-align: center; font-size: 40pt">Título da Apostila</p>
<p class="subtitle" style="text-align: center">Turma · Disciplina</p>
<p style="text-align: center; margin-top: 200pt">Prof. {{nome}}</p>
<p style="text-align: center; color: #595959">{{ano}}</p>
<div class="page-break" contenteditable="false"></div>
<h1>Unidade 1 · Introdução</h1>
<p style="text-align: justify">Explique o conteúdo aqui. Use <b>negrito</b> para os conceitos mais importantes.</p>
<table class="grid"><tbody><tr><td style="background-color: #fff2cc"><p class="nospace"><b>💡 Dica:</b> uma observação importante para o aluno.</p></td></tr></tbody></table>
<h2>Exemplos</h2>
<ul><li>Exemplo um</li><li>Exemplo dois</li></ul>
<h2>Exercícios</h2>
<ol><li>Primeiro exercício.</li><li>Segundo exercício.</li></ol>`,
    },
    {
        id: "plano", name: "Plano de aula",
        html: `
<p class="title">Plano de Aula</p>
<table class="grid"><tbody>
<tr><td style="background-color: #f2f2f2; width: 30%"><p class="nospace"><b>Professor(a)</b></p></td><td><p class="nospace">{{nome}}</p></td></tr>
<tr><td style="background-color: #f2f2f2"><p class="nospace"><b>Turma / Série</b></p></td><td><p class="nospace"><br></p></td></tr>
<tr><td style="background-color: #f2f2f2"><p class="nospace"><b>Data</b></p></td><td><p class="nospace">{{data}}</p></td></tr>
<tr><td style="background-color: #f2f2f2"><p class="nospace"><b>Duração</b></p></td><td><p class="nospace">50 minutos</p></td></tr>
<tr><td style="background-color: #f2f2f2"><p class="nospace"><b>Tema</b></p></td><td><p class="nospace"><br></p></td></tr>
</tbody></table>
<h2>Objetivos</h2><ul><li>Ao final da aula, o aluno será capaz de…</li></ul>
<h2>Conteúdo</h2><ul><li><br></li></ul>
<h2>Metodologia</h2>
<ol><li><b>Aquecimento (5 min):</b> </li><li><b>Apresentação (15 min):</b> </li><li><b>Prática (20 min):</b> </li><li><b>Fechamento (10 min):</b> </li></ol>
<h2>Recursos</h2><ul><li>Quadro, projetor, apostila</li></ul>
<h2>Avaliação</h2><p>Como a aprendizagem será verificada.</p>`,
    },
    {
        id: "carta", name: "Carta",
        html: `
<p style="text-align: right">Rio de Janeiro, {{data}}.</p>
<p><br></p>
<p>Prezado(a) Senhor(a),</p>
<p style="text-align: justify; text-indent: 1.25cm">Escreva aqui o texto da carta.</p>
<p><br></p>
<p>Atenciosamente,</p>
<p><br></p>
<p class="nospace">{{nome}}</p>`,
    },
    {
        id: "relatorio", name: "Relatório",
        html: `
<p class="title">Título do Relatório</p>
<p class="subtitle">{{nome}} · {{data}}</p>
<h1>Resumo</h1><p style="text-align: justify">Um parágrafo com o resumo do que foi feito.</p>
<h1>Introdução</h1><p style="text-align: justify"><br></p>
<h1>Desenvolvimento</h1><p style="text-align: justify"><br></p>
<h1>Conclusão</h1><p style="text-align: justify"><br></p>`,
    },
];

// Folhas de rosto (Inserir › Folha de Rosto): entram no começo do documento
const COVERS = [
    {
        id: "abnt", name: "Trabalho escolar (ABNT)",
        html: `
<p style="text-align: center"><b>NOME DA ESCOLA</b></p>
<p style="text-align: center">{{nome}}</p>
<p style="text-align: center; margin-top: 180pt; font-size: 16pt"><b>TÍTULO DO TRABALHO</b></p>
<p style="text-align: center">Subtítulo</p>
<p style="text-align: center; margin-top: 240pt">Cidade</p>
<p style="text-align: center">{{ano}}</p>
<div class="page-break" contenteditable="false"></div>`,
    },
    {
        id: "moderna", name: "Moderna",
        html: `
<p style="margin-top: 200pt; font-size: 12pt; letter-spacing: 3px; color: #0f4761"><b>RELATÓRIO</b></p>
<p class="title" style="font-size: 44pt">Título do documento</p>
<p class="subtitle">Uma linha sobre o que é este documento</p>
<p style="margin-top: 160pt"><b>{{nome}}</b></p>
<p style="color: #595959">{{data}}</p>
<div class="page-break" contenteditable="false"></div>`,
    },
    {
        id: "apostila", name: "Apostila",
        html: `
<p style="text-align: center; margin-top: 140pt; font-size: 14pt; color: #595959; letter-spacing: 3px">APOSTILA</p>
<p class="title" style="text-align: center; font-size: 40pt">Título da Apostila</p>
<p class="subtitle" style="text-align: center">Turma · Disciplina</p>
<p style="text-align: center; margin-top: 200pt">Prof. {{nome}}</p>
<p style="text-align: center; color: #595959">{{ano}}</p>
<div class="page-break" contenteditable="false"></div>`,
    },
];

function fillTemplate(html, user) {
    const d = new Date();
    const data = d.toLocaleDateString("pt-BR", { day: "numeric", month: "long", year: "numeric" });
    return html.replace(/\{\{nome\}\}/g, user || "").replace(/\{\{data\}\}/g, data)
        .replace(/\{\{ano\}\}/g, String(d.getFullYear()));
}

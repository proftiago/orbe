"""IA do Orbe Correio: resumo de conversas e rascunho de resposta (API do Claude).

A chave fica em ~/.config/orbe/anthropic.key (a mesma dos outros apps do Orbe).
Cada uso é cobrado por token na conta da Anthropic; por isso só roda quando você
pede (atalhos no app), nunca sozinho.
"""
import os

import anthropic

KEY = os.path.expanduser("~/.config/orbe/anthropic.key")
MODEL = "claude-opus-5-5"

SYSTEM_RESUMO = (
    "Você resume conversas de e-mail para o Professor Tiago, professor de inglês da Fast Fluent. "
    "Responda em português do Brasil, em no máximo 4 linhas curtas: quem quer o quê, o que já foi "
    "combinado e o que falta ele fazer. Sem introdução, sem markdown."
)
SYSTEM_RASCUNHO = (
    "Você escreve respostas de e-mail em nome do Professor Tiago (professor de inglês, Fast Fluent). "
    "Tom: simpático, direto, sem formalidade exagerada; frases curtas. Escreva no idioma da conversa. "
    "Devolva só o corpo do e-mail (sem assunto, sem markdown), terminando com 'Abraço,\\nTiago' "
    "a menos que a conversa peça outra despedida. Não invente fatos, preços ou datas: se faltar "
    "informação, deixe [entre colchetes] para ele completar."
)


def _client():
    key = open(KEY).read().strip()
    return anthropic.Anthropic(api_key=key, timeout=120.0)


def _thread_text(messages, limit=60000):
    parts = []
    for m in messages:
        parts.append(f"De: {m.get('from')} <{m.get('fromAddr')}>\nData: {m.get('date')}\n\n{(m.get('text') or '').strip()}")
    text = "\n\n-----\n\n".join(parts)
    return text[-limit:]


def _ask(system, user, effort):
    client = _client()
    kwargs = dict(
        model=MODEL,
        max_tokens=16000,
        system=system,
        output_config={"effort": effort},
        messages=[{"role": "user", "content": user}],
    )
    try:
        resp = client.beta.messages.create(betas=["server-side-fallback-2026-07-01"], fallbacks="default", **kwargs)
    except TypeError:
        resp = client.messages.create(**kwargs)
    if resp.stop_reason == "refusal":
        raise RuntimeError("a IA recusou este pedido")
    return "".join(b.text for b in resp.content if b.type == "text").strip()


def resumir(messages):
    return _ask(SYSTEM_RESUMO, "Resuma esta conversa:\n\n" + _thread_text(messages), "low")


def rascunhar(messages, instrucao="", rascunho_atual=""):
    pedido = "Conversa:\n\n" + _thread_text(messages) if messages else "(e-mail novo, sem conversa anterior)"
    if instrucao:
        pedido += "\n\nO que o Tiago quer dizer: " + instrucao
    if rascunho_atual:
        pedido += "\n\nRascunho atual dele (melhore mantendo a ideia):\n" + rascunho_atual
    return _ask(SYSTEM_RASCUNHO, pedido, "medium")

/**
 * A cobrança de um cliente, do link ao pagamento.
 *
 * A linha do mês sabia responder uma pergunta só: pagou ou não
 * pagou. Falta a de antes, que é a que dá trabalho todo mês: já
 * mandei o link para essa pessoa? Sem isso o jeito de saber era
 * abrir a conversa de cada cliente, um por um.
 *
 * Funções PURAS: o "hoje" entra por parâmetro e as datas são lidas
 * como texto, nunca com `new Date(string)`, que o JavaScript entende
 * como UTC e em Boa Vista (UTC-4) devolve o dia anterior.
 */

import { situacaoDoLancamento } from "@/lib/financeiro/vencimento";

const MES_CURTO = [
  "jan", "fev", "mar", "abr", "mai", "jun",
  "jul", "ago", "set", "out", "nov", "dez",
];

/**
 * A data local de um carimbo do banco, em "AAAA-MM-DD".
 *
 * `link_sent_at` é timestamptz: o banco devolve em UTC. Cortar os
 * dez primeiros caracteres parece funcionar e erra todo fim de
 * noite: marcar às 21h de uma terça em Boa Vista (UTC-4) grava 01h
 * de quarta em UTC, e a tela diria quarta. Uma data só, já vencida,
 * lida um dia adiante.
 *
 * Data pura ("2026-12-20") passa direto: ela não tem hora para
 * converter, e convertê-la seria inventar uma.
 */
export function dataLocal(iso: string | null): string | null {
  if (!iso) return null;
  if (!iso.includes("T")) return iso.slice(0, 10);

  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return null;
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/Boa_Vista",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(d);
}

/**
 * O carimbo a gravar quando a pessoa DIGITA uma data no formulário.
 *
 * Meio-dia de Boa Vista de propósito: a data escolhida continua
 * sendo aquela em qualquer leitura, e não vira a véspera ou o dia
 * seguinte por causa de meia dúzia de horas de fuso.
 */
export function carimboDaData(data: string | null): string | null {
  const t = data?.trim();
  return t ? `${t}T12:00:00-04:00` : null;
}

/**
 * A data em três caracteres e meio: "20/dez".
 *
 * A conta de um mês vence no mês seguinte, então a data quase nunca
 * é do mês que a tela nomeou, e "20/12/2026" por extenso fazia cada
 * linha ocupar duas.
 */
export function dataCurta(iso: string | null): string {
  const local = dataLocal(iso);
  if (!local) return "sem data";
  const dia = Number(local.slice(8, 10));
  const mes = MES_CURTO[Number(local.slice(5, 7)) - 1];
  if (!mes || !dia) return "sem data";
  return `${dia}/${mes}`;
}

/** O que uma linha precisa ter para a gente falar da cobrança dela. */
export interface LinhaDeCobranca {
  status: string;
  due_date: string | null;
  paid_date: string | null;
  link_sent_at: string | null;
}

/** O link já foi enviado para esse cliente? */
export function linkFoiEnviado(l: Pick<LinhaDeCobranca, "link_sent_at">): boolean {
  return Boolean(l.link_sent_at);
}

export type EstadoDaData = "pago" | "vencido" | "a vencer" | "sem data";

/**
 * A data que a linha escreve, e em que estado ela está.
 *
 * A data aparece SEMPRE, que foi o pedido: enquanto não pagou, a do
 * vencimento; depois de pago, a do pagamento. Antes, a linha paga
 * não mostrava data nenhuma, e aí não dava para conferir se o
 * dinheiro caiu no dia combinado ou duas semanas depois.
 *
 * Quem venceu sai separado para a tela poder pintar de vermelho, que
 * é o único alarme desta lista.
 */
export function dataDaCobranca(
  l: LinhaDeCobranca,
  hoje: string,
): { estado: EstadoDaData; texto: string } {
  if (l.status === "Pago") {
    /* Pago sem data de pagamento existe: veio da planilha assim, ou
       alguém marcou e a data não foi junto. Cai no vencimento, que é
       a melhor informação que a linha tem, em vez de mentir uma data
       ou não escrever nada. */
    const quando = l.paid_date ?? l.due_date;
    return { estado: "pago", texto: quando ? `pago ${dataCurta(quando)}` : "pago" };
  }

  if (!l.due_date) return { estado: "sem data", texto: "sem data" };

  const vencido = situacaoDoLancamento(l, hoje) === "Vencido";
  return {
    estado: vencido ? "vencido" : "a vencer",
    texto: `${vencido ? "venceu" : "vence"} ${dataCurta(l.due_date)}`,
  };
}

/**
 * Quantas receitas do mês ainda não tiveram o link enviado.
 *
 * É o número que diz se a cobrança do mês já saiu ou não, e ele não
 * existia: uma cobrança que não foi mandada não aparecia em lugar
 * nenhum até virar atraso.
 */
export function receitasSemLink(
  linhas: (LinhaDeCobranca & { kind: string })[],
): number {
  return linhas.filter(
    (l) => l.kind === "Receita" && l.status !== "Pago" && !linkFoiEnviado(l),
  ).length;
}

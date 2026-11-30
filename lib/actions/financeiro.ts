"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { dataVencimento } from "@/lib/financeiro/meses";
import { paraNumero } from "@/lib/financeiro/valores";
import {
  categoriaFormSchema,
  configuracaoFinanceiraSchema,
  lancamentoFormSchema,
  recorrenciaFormSchema,
  type CategoriaFormValues,
  type ConfiguracaoFinanceiraValues,
  type LancamentoFormValues,
  type RecorrenciaFormValues,
} from "@/lib/validation/financeiro";
import type { FinancialEntryInsert, FinancialStatus } from "@/types";
import {
  conferirPlano,
  type ItemConferido,
} from "@/lib/financeiro/contas-fixas";
import { carimboDaData } from "@/lib/financeiro/cobranca";

/** Um item do plano já conferido, com o nome da categoria para a tela. */
export interface ItemConferidoNaTela extends ItemConferido {
  categoria: string | null;
}

export interface ActionResult {
  ok: boolean;
  error?: string;
  /** Erros por campo (chave = nome do campo). */
  fieldErrors?: Record<string, string>;
  id?: string;
}

/** Extrai o primeiro erro de cada campo do resultado do Zod. */
function primeirosErros(
  fieldErrors: Record<string, string[] | undefined>,
): Record<string, string> {
  const saida: Record<string, string> = {};
  for (const [campo, mensagens] of Object.entries(fieldErrors)) {
    if (mensagens && mensagens.length > 0) saida[campo] = mensagens[0];
  }
  return saida;
}

/** Converte string vazia em null. */
function limpar(v?: string | null): string | null {
  const t = v?.trim();
  return t ? t : null;
}

/** Revalida todas as telas que leem os mesmos números. */
function revalidarFinanceiro() {
  revalidatePath("/interno/financeiro");
  revalidatePath("/interno/financeiro/lancamentos");
  revalidatePath("/interno/financeiro/fluxo-caixa");
  revalidatePath("/interno/financeiro/resumo-anual");
  revalidatePath("/interno/financeiro/recorrencias");
}

// -------------------------------------------------------------
// Lançamentos
// -------------------------------------------------------------

/**
 * Monta a linha do banco a partir do formulário.
 * Regra: um lançamento "Pago" sem data de pagamento assume o vencimento
 * (ou nada, se também não houver), evita registro pago sem data.
 */
function normalizarLancamento(values: LancamentoFormValues): FinancialEntryInsert {
  const vencimento = limpar(values.due_date);
  const pagamento = limpar(values.paid_date);
  return {
    reference_month: values.reference_month,
    kind: values.kind,
    category_id: values.category_id,
    client_id: limpar(values.client_id),
    team_member_id: limpar(values.team_member_id),
    description: values.description.trim(),
    amount: paraNumero(values.amount) ?? 0,
    status: values.status,
    due_date: vencimento,
    paid_date: values.status === "Pago" ? (pagamento ?? vencimento) : null,
    /* Despesa nunca tem link: se alguém trocar o tipo de um
       lançamento que já tinha um, o carimbo sai junto, em vez de
       ficar pendurado num lugar onde a tela nem mostra. */
    link_sent_at:
      values.kind === "Receita" ? carimboDaData(values.link_sent_at ?? null) : null,
    payment_method: limpar(values.payment_method),
    notes: limpar(values.notes),
  };
}

/** Cria um lançamento. */
export async function criarLancamentoAction(
  input: LancamentoFormValues,
): Promise<ActionResult> {
  const parsed = lancamentoFormSchema.safeParse(input);
  if (!parsed.success) {
    return {
      ok: false,
      error: "Verifique os campos destacados.",
      fieldErrors: primeirosErros(parsed.error.flatten().fieldErrors),
    };
  }

  const supabase = createClient();
  const { data, error } = await supabase
    .from("financial_entries")
    .insert(normalizarLancamento(parsed.data))
    .select("id")
    .single();

  if (error || !data) {
    return { ok: false, error: "Não foi possível salvar o lançamento." };
  }

  revalidarFinanceiro();
  return { ok: true, id: data.id };
}

/** Atualiza um lançamento existente. */
export async function atualizarLancamentoAction(
  id: string,
  input: LancamentoFormValues,
): Promise<ActionResult> {
  const parsed = lancamentoFormSchema.safeParse(input);
  if (!parsed.success) {
    return {
      ok: false,
      error: "Verifique os campos destacados.",
      fieldErrors: primeirosErros(parsed.error.flatten().fieldErrors),
    };
  }

  const supabase = createClient();
  const { error } = await supabase
    .from("financial_entries")
    .update(normalizarLancamento(parsed.data))
    .eq("id", id);

  if (error) {
    return { ok: false, error: "Não foi possível atualizar o lançamento." };
  }

  revalidarFinanceiro();
  return { ok: true, id };
}

/**
 * Alterna o status entre "Pago" e "Pendente" (o clique de "dar baixa").
 * Ao marcar como pago, registra a data de hoje quando ainda não há uma.
 */
export async function definirStatusLancamentoAction(
  id: string,
  status: FinancialStatus,
): Promise<ActionResult> {
  const supabase = createClient();

  const { data: atual } = await supabase
    .from("financial_entries")
    .select("due_date, paid_date")
    .eq("id", id)
    .maybeSingle();

  const hoje = new Date();
  const hojeISO = `${hoje.getFullYear()}-${String(hoje.getMonth() + 1).padStart(2, "0")}-${String(hoje.getDate()).padStart(2, "0")}`;

  const { error } = await supabase
    .from("financial_entries")
    .update({
      status,
      paid_date: status === "Pago" ? (atual?.paid_date ?? hojeISO) : null,
    })
    .eq("id", id);

  if (error) return { ok: false, error: "Não foi possível atualizar o status." };

  revalidarFinanceiro();
  return { ok: true, id };
}

/**
 * Marca e desmarca "link de pagamento enviado".
 *
 * Existe separada da `atualizarLancamentoAction` pelo mesmo motivo
 * da baixa rápida: a Fran desce a lista do mês marcando, e abrir o
 * formulário inteiro para mexer num campo seriam quatro cliques por
 * cliente, oito clientes por mês.
 *
 * Grava a HORA, não um "sim". A data responde também "faz quanto
 * tempo que eu mandei e essa pessoa não pagou", e um booleano não
 * responde. Desmarcar volta para nulo: foi engano, não existe.
 *
 * Marcar de novo o que já está marcado NÃO reescreve a hora, do
 * mesmo jeito que dar baixa não reescreve a data do pagamento: a
 * hora que vale é a da primeira vez, que é quando o link saiu.
 */
export async function definirLinkEnviadoAction(
  id: string,
  enviado: boolean,
): Promise<ActionResult> {
  const supabase = createClient();

  const { data: atual } = await supabase
    .from("financial_entries")
    .select("kind, link_sent_at")
    .eq("id", id)
    .maybeSingle();

  /* Despesa não tem link para mandar: quem manda a cobrança é o
     outro lado. A tela não oferece a caixinha, e aqui a regra fica
     escrita, para o dia em que alguém chamar esta ação de outro
     lugar. */
  if (atual && atual.kind !== "Receita") {
    return { ok: false, error: "Só receita tem link de pagamento." };
  }

  const { error } = await supabase
    .from("financial_entries")
    .update({
      link_sent_at: enviado
        ? (atual?.link_sent_at ?? new Date().toISOString())
        : null,
    })
    .eq("id", id);

  if (error) {
    return { ok: false, error: "Não foi possível atualizar o link." };
  }

  revalidarFinanceiro();
  return { ok: true, id };
}

/**
 * Muda SÓ o valor de um lançamento.
 *
 * As ferramentas são cobradas em dólar e mudam de preço todo mês: o
 * Claude foi R$ 612,77 em outubro, R$ 572,00 na fatura e R$ 454,10 em
 * novembro. Corrigir isso abrindo o formulário inteiro é quatro
 * cliques por item, oito itens por mês. A Fran escolheu: "editar o
 * valor na própria linha".
 *
 * Por isso esta ação existe separada da `atualizarLancamentoAction`:
 * ela não toca em mais nada do lançamento.
 */
export async function definirValorLancamentoAction(
  id: string,
  valor: string,
): Promise<ActionResult> {
  const numero = paraNumero(valor);
  if (numero === null || numero < 0) {
    return { ok: false, error: "Valor inválido." };
  }

  const supabase = createClient();
  const { error } = await supabase
    .from("financial_entries")
    .update({ amount: numero })
    .eq("id", id);

  if (error) return { ok: false, error: "Não foi possível mudar o valor." };

  revalidarFinanceiro();
  return { ok: true, id };
}

/** Exclui um lançamento. */
export async function excluirLancamentoAction(id: string): Promise<ActionResult> {
  const supabase = createClient();
  const { error } = await supabase.from("financial_entries").delete().eq("id", id);
  if (error) return { ok: false, error: "Não foi possível excluir o lançamento." };
  revalidarFinanceiro();
  return { ok: true };
}

// -------------------------------------------------------------
// Recorrências
// -------------------------------------------------------------

function normalizarRecorrencia(values: RecorrenciaFormValues) {
  const dia = values.due_day?.trim();
  return {
    description: values.description.trim(),
    kind: values.kind,
    category_id: values.category_id,
    client_id: limpar(values.client_id),
    amount: paraNumero(values.amount) ?? 0,
    due_day: dia ? Number(dia) : null,
    start_month: values.start_month,
    end_month: limpar(values.end_month),
    active: values.active,
    notes: limpar(values.notes),
  };
}

/** Cria uma recorrência (mensalidade ou custo fixo). */
export async function criarRecorrenciaAction(
  input: RecorrenciaFormValues,
): Promise<ActionResult> {
  const parsed = recorrenciaFormSchema.safeParse(input);
  if (!parsed.success) {
    return {
      ok: false,
      error: "Verifique os campos destacados.",
      fieldErrors: primeirosErros(parsed.error.flatten().fieldErrors),
    };
  }

  const supabase = createClient();
  const { data, error } = await supabase
    .from("financial_recurrences")
    .insert(normalizarRecorrencia(parsed.data))
    .select("id")
    .single();

  if (error || !data) {
    return { ok: false, error: "Não foi possível salvar a recorrência." };
  }

  revalidarFinanceiro();
  return { ok: true, id: data.id };
}

/** Atualiza uma recorrência. */
export async function atualizarRecorrenciaAction(
  id: string,
  input: RecorrenciaFormValues,
): Promise<ActionResult> {
  const parsed = recorrenciaFormSchema.safeParse(input);
  if (!parsed.success) {
    return {
      ok: false,
      error: "Verifique os campos destacados.",
      fieldErrors: primeirosErros(parsed.error.flatten().fieldErrors),
    };
  }

  const supabase = createClient();
  const { error } = await supabase
    .from("financial_recurrences")
    .update(normalizarRecorrencia(parsed.data))
    .eq("id", id);

  if (error) return { ok: false, error: "Não foi possível atualizar a recorrência." };

  revalidarFinanceiro();
  return { ok: true, id };
}

/** Ativa/desativa uma recorrência (não exclui histórico já gerado). */
export async function definirAtivaRecorrenciaAction(
  id: string,
  ativa: boolean,
): Promise<ActionResult> {
  const supabase = createClient();
  const { error } = await supabase
    .from("financial_recurrences")
    .update({ active: ativa })
    .eq("id", id);
  if (error) return { ok: false, error: "Não foi possível atualizar a recorrência." };
  revalidarFinanceiro();
  return { ok: true, id };
}

/** Exclui uma recorrência; os lançamentos já gerados permanecem. */
export async function excluirRecorrenciaAction(id: string): Promise<ActionResult> {
  const supabase = createClient();
  const { error } = await supabase.from("financial_recurrences").delete().eq("id", id);
  if (error) return { ok: false, error: "Não foi possível excluir a recorrência." };
  revalidarFinanceiro();
  return { ok: true };
}

/**
 * Gera os lançamentos do mês a partir das recorrências ativas.
 *
 * Substitui o trabalho de recriar, todo mês, a mesma lista de mensalidades
 * e custos fixos. É seguro clicar mais de uma vez: o par
 * (recurrence_id, reference_month) é único no banco, então nada duplica.
 */
/**
 * A lista de conferência do plano fixo.
 *
 * Do documento da Favie: "antes de criar os lançamentos, mostrar a
 * lista para vocês conferirem". Esta função só LÊ, quem grava é a
 * `gerarLancamentosDoMesAction`, com o que a pessoa deixou marcado.
 */
export async function previaDasContasFixasAction(mes: string): Promise<
  ActionResult & { itens?: ItemConferidoNaTela[] }
> {
  const supabase = createClient();

  const { data: recorrencias, error } = await supabase
    .from("financial_recurrences")
    .select("*, category:financial_categories(id, name)")
    .eq("active", true)
    .lte("start_month", mes);

  if (error) return { ok: false, error: "Não foi possível ler as contas fixas." };

  const vigentes = (recorrencias ?? []).filter(
    (r) => !r.end_month || r.end_month >= mes,
  );
  if (vigentes.length === 0) {
    return { ok: false, error: "Nenhuma conta fixa para este mês." };
  }

  const { data: existentes } = await supabase
    .from("financial_entries")
    .select("description, category_id, kind, amount, recurrence_id")
    .eq("reference_month", mes);

  const conferidos = conferirPlano(
    vigentes.map((r) => ({
      id: r.id as string,
      description: r.description as string,
      categoryId: (r.category_id as string | null) ?? null,
      kind: r.kind as string,
      amount: Number(r.amount),
    })),
    (existentes ?? []).map((l) => ({
      description: (l.description as string) ?? "",
      categoryId: (l.category_id as string | null) ?? null,
      kind: l.kind as string,
      amount: Number(l.amount),
      recurrenceId: (l.recurrence_id as string | null) ?? null,
    })),
  );

  const nomeDaCategoria = new Map(
    vigentes.map((r) => [
      r.id as string,
      ((r.category as { name?: string } | null)?.name ?? null) as string | null,
    ]),
  );

  return {
    ok: true,
    itens: conferidos.map((c) => ({
      ...c,
      categoria: nomeDaCategoria.get(c.id) ?? null,
    })),
  };
}

/**
 * Gera os lançamentos do plano fixo que a pessoa deixou marcados.
 *
 * Antes isto gerava TUDO que faltava, sem perguntar. Agora recebe a
 * escolha da tela: quais itens e com que valor. O valor vem de lá
 * porque ferramenta muda de preço com o dólar, e corrigir depois,
 * um por um, eram quatro cliques por item.
 *
 * Mesmo com a conferência na tela, a trava do banco continua: uma
 * recorrência gera no máximo um lançamento por mês. Se a pessoa
 * marcar um item que já gerou, o banco recusa, e é isso que a gente
 * quer, porque a tela pode estar velha se as duas mexerem juntas.
 */
export async function gerarLancamentosDoMesAction(
  mes: string,
  escolha?: { id: string; amount: number }[],
): Promise<ActionResult & { criados?: number; jaExistiam?: number }> {
  const supabase = createClient();

  const { data: recorrencias, error } = await supabase
    .from("financial_recurrences")
    .select("*")
    .eq("active", true)
    .lte("start_month", mes);

  if (error) return { ok: false, error: "Não foi possível ler as contas fixas." };

  const vigentes = (recorrencias ?? []).filter(
    (r) => !r.end_month || r.end_month >= mes,
  );
  if (vigentes.length === 0) {
    return { ok: false, error: "Nenhuma conta fixa para este mês." };
  }

  const { data: existentes } = await supabase
    .from("financial_entries")
    .select("recurrence_id")
    .eq("reference_month", mes)
    .not("recurrence_id", "is", null);

  const jaGeradas = new Set((existentes ?? []).map((l) => l.recurrence_id));

  /* Sem escolha explícita, vale a regra antiga: gera o que falta.
     É o caminho de quem chamou a action de outro lugar. */
  const pedidos = escolha
    ? new Map(escolha.map((e) => [e.id, Number(e.amount)]))
    : new Map(vigentes.filter((r) => !jaGeradas.has(r.id)).map((r) => [r.id as string, Number(r.amount)]));

  const pendentes = vigentes.filter(
    (r) => pedidos.has(r.id) && !jaGeradas.has(r.id),
  );

  if (pendentes.length === 0) {
    return { ok: true, criados: 0, jaExistiam: vigentes.length };
  }

  const novos: FinancialEntryInsert[] = pendentes.map((r) => ({
    reference_month: mes,
    kind: r.kind,
    category_id: r.category_id,
    client_id: r.client_id,
    description: r.description,
    /* O valor da TELA, não o do plano: é onde a pessoa acabou de
       corrigir o preço da ferramenta. Um valor inválido cai no do
       plano, para não gravar zero por engano de digitação. */
    amount: Number.isFinite(pedidos.get(r.id)!) && pedidos.get(r.id)! > 0
      ? pedidos.get(r.id)!
      : Number(r.amount),
    status: "Pendente" as const,
    due_date: dataVencimento(mes, r.due_day, r.vencimento_meses ?? 1),
    paid_date: null,
    /* Nasce sem link enviado, inclusive a mensalidade do cliente: o
       mês acabou de ser preparado, ninguém mandou nada ainda. É o
       que faz a coluna da esquerda ser a lista do que falta
       cobrar. */
    link_sent_at: null,
    payment_method: null,
    notes: r.notes,
    recurrence_id: r.id,
    // O pró-labore gerado já nasce com o dono certo.
    team_member_id: r.team_member_id,
  }));

  const { error: erroInsert } = await supabase.from("financial_entries").insert(novos);
  if (erroInsert) {
    return { ok: false, error: "Não foi possível gerar os lançamentos." };
  }

  revalidarFinanceiro();
  return {
    ok: true,
    criados: novos.length,
    jaExistiam: vigentes.length - novos.length,
  };
}

// -------------------------------------------------------------
// Categorias e configuração
// -------------------------------------------------------------

/** Cria uma categoria. */
export async function criarCategoriaAction(
  input: CategoriaFormValues,
): Promise<ActionResult> {
  const parsed = categoriaFormSchema.safeParse(input);
  if (!parsed.success) {
    return {
      ok: false,
      error: "Verifique os campos destacados.",
      fieldErrors: primeirosErros(parsed.error.flatten().fieldErrors),
    };
  }

  const ordem = parsed.data.sort_order?.trim();
  const supabase = createClient();
  const { data, error } = await supabase
    .from("financial_categories")
    .insert({
      name: parsed.data.name.trim(),
      kind: parsed.data.kind,
      sort_order: ordem ? Number(ordem) : 500,
      active: parsed.data.active,
    })
    .select("id")
    .single();

  if (error || !data) {
    return { ok: false, error: "Não foi possível salvar a categoria (o nome já existe?)." };
  }

  revalidarFinanceiro();
  revalidatePath("/interno/financeiro/categorias");
  return { ok: true, id: data.id };
}

/** Ativa/desativa uma categoria (categoria usada nunca é excluída). */
export async function definirAtivaCategoriaAction(
  id: string,
  ativa: boolean,
): Promise<ActionResult> {
  const supabase = createClient();
  const { error } = await supabase
    .from("financial_categories")
    .update({ active: ativa })
    .eq("id", id);
  if (error) return { ok: false, error: "Não foi possível atualizar a categoria." };
  revalidarFinanceiro();
  revalidatePath("/interno/financeiro/categorias");
  return { ok: true, id };
}

/** Salva o saldo inicial e o mês de partida da série. */
export async function salvarConfiguracaoFinanceiraAction(
  input: ConfiguracaoFinanceiraValues,
): Promise<ActionResult> {
  const parsed = configuracaoFinanceiraSchema.safeParse(input);
  if (!parsed.success) {
    return {
      ok: false,
      error: "Verifique os campos destacados.",
      fieldErrors: primeirosErros(parsed.error.flatten().fieldErrors),
    };
  }

  const supabase = createClient();
  const { error } = await supabase.from("financial_settings").upsert({
    id: true,
    opening_balance: paraNumero(parsed.data.opening_balance) ?? 0,
    opening_month: parsed.data.opening_month,
    annual_revenue_goal:
      parsed.data.annual_revenue_goal === ""
        ? null
        : paraNumero(parsed.data.annual_revenue_goal),
  });

  if (error) return { ok: false, error: "Não foi possível salvar a configuração." };

  revalidarFinanceiro();
  revalidatePath("/interno/financeiro/categorias");
  return { ok: true };
}

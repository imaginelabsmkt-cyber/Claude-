/**
 * Prévia visual do Painel do mês.
 *
 * Não é teste: não afirma nada. Monta a folha com os lançamentos de
 * novembro/2026 da planilha para a gente olhar se as duas colunas
 * ficam legíveis com o mês cheio.
 */
import { describe, it, vi } from "vitest";

// A folha do mês tem o botão de dar baixa, que é componente de cliente
// e chama `useRouter`. Fora do app o roteador não existe e o render
// estático quebra. Aqui ele vira um nada, porque a prévia é sobre o
// DESENHO, não sobre a navegação.
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: () => {}, push: () => {} }),
  usePathname: () => "/interno/financeiro",
  useSearchParams: () => new URLSearchParams(),
}));
import { renderToStaticMarkup } from "react-dom/server";
import { writeFileSync } from "node:fs";
import { AreaHeader } from "@/components/interno/area-header";
import { FinanceTabs } from "@/components/financeiro/finance-tabs";
import { MonthActions } from "@/components/financeiro/month-actions";
import { MonthNav } from "@/components/financeiro/month-nav";
import { ResumoDoMes } from "@/components/financeiro/resumo-do-mes";
import { FechamentoDoMes } from "@/components/financeiro/fechamento-do-mes";
import { FolhaDoMes } from "@/components/financeiro/folha-do-mes";
import { ConferirContasFixas } from "@/components/financeiro/conferir-contas-fixas";
import { montarFolha, partirPorSituacao } from "@/lib/financeiro/folha";
import { situacaoDoLancamento } from "@/lib/financeiro/vencimento";
import type { LancamentoFolha } from "@/lib/financeiro/folha";


const HOJE = "2026-11-10";
const FERRAMENTAS = "Assinaturas e ferramentas digitais";

function r(
  description: string,
  amount: number,
  status: string,
  cliente: string,
  vence: string,
  link?: string | null,
): LancamentoFolha {
  return {
    id: "r-" + description,
    description,
    kind: "Receita",
    amount,
    status,
    // A receita vence no PRÓPRIO mês: "as entradas dos clientes das
    // receitas de novembro vencem em novembro". Menos a Malukies, no
    // mês seguinte.
    due_date: vence || null,
    /* Pago na prévia mostra a data do pagamento: é o caso novo da
       tela, e sem ele a prévia não mostra o que mudou. */
    paid_date: status === "Pago" ? vence || null : null,
    link_sent_at: link ?? null,
    categoria: "Mensalidades / clientes recorrentes",
    cliente,
  };
}

function d(
  description: string,
  amount: number,
  status: string,
  categoria: string,
  dia = 20,
): LancamentoFolha {
  return {
    id: "d-" + description,
    description,
    kind: "Despesa",
    amount,
    status,
    // A conta de novembro vence em dezembro: pró-labore dia 10, o
    // cartão das assinaturas e o DAS dia 20.
    due_date: `2026-12-${String(dia).padStart(2, "0")}`,
    paid_date: status === "Pago" ? `2026-12-${String(dia).padStart(2, "0")}` : null,
    link_sent_at: null,
    categoria,
    cliente: null,
  };
}

/**
 * Aba Novembro/2026 da planilha do Drive, linha por linha, já com o
 * que a Fran corrigiu: sem Captions, sem Contabilidade / MEI, Canva
 * em R$ 35,00 e a Salte entrando.
 *
 * Faltam aqui as três receitas de R$ 2.000,00 que estão na planilha
 * sem nome na coluna A (linhas 16, 17 e 18).
 */
const MES: LancamentoFolha[] = [
  r("Mensalidade Studio Bambu", 1300, "Pendente", "Studio Bambu", "2026-11-25", "2026-11-03T13:20:00-04:00"),
  r("Mensalidade Dra. Hemilayne", 2000, "Pendente", "Dra. Hemilayne", "2026-11-10"),
  r("Mensalidade Kiku Sushi", 2200, "Pendente", "Kiku Sushi", "2026-11-10", "2026-11-02T09:05:00-04:00"),
  r("Mensalidade Laura Chioquetta", 1550, "Pago", "Laura Chioquetta", "2026-11-25"),
  r("Mensalidade Izabela Schipitoski (1ª parcela)", 900, "Pago", "Izabela Schipitoski", "2026-11-10"),
  r("Mensalidade Izabela Schipitoski (2ª parcela)", 900, "Pendente", "Izabela Schipitoski", "2026-11-25", "2026-11-02T09:07:00-04:00"),
  r("Mensalidade Malukies Cookies & Co", 2600, "Pendente", "Malukies Cookies & Co", "2026-12-10"),
  r("Mensalidade Natural Concept", 1700, "Pago", "Natural Concept", "2026-11-25"),
  r("Mensalidade Salte", 1300, "Pendente", "Salte", ""),
  d("Pró-labore Fran", 6500, "Pendente", "Pró-labore (sócias)", 10),
  d("Pró-labore Vitória", 6500, "Pendente", "Pró-labore (sócias)", 10),
  d("Claude Max", 454.1, "Pendente", FERRAMENTAS),
  d("ChatGPT Plus", 119.9, "Pendente", FERRAMENTAS),
  d("Adobe", 95, "Pendente", FERRAMENTAS),
  d("Adobe Premiere", 65, "Pendente", FERRAMENTAS),
  d("iCloud Fran", 66.9, "Pago", FERRAMENTAS),
  d("iCloud Vitória", 66.9, "Pago", FERRAMENTAS),
  d("Canva", 35, "Pago", FERRAMENTAS),
  d("ElevenLabs", 33.57, "Pendente", FERRAMENTAS),
  d("CapCut", 32.9, "Pendente", FERRAMENTAS),
  d("DAS do Simples Nacional", 86.05, "Pendente", "DAS - Simples Nacional"),
];

const SALDO_INICIAL = 11923.38;

function Tela() {
  const venceu = (l: { due_date: string | null; status: string }) =>
    situacaoDoLancamento(l, HOJE) === "Vencido";
  const partes = {
    entrou: partirPorSituacao(montarFolha(MES, "Receita"), venceu),
    saiu: partirPorSituacao(montarFolha(MES, "Despesa"), venceu),
  };

  // Como a planilha soma: o mês inteiro, caído ou não.
  const resultado = partes.entrou.total - partes.saiu.total;
  return (
    <>
      <AreaHeader titulo="Financeiro" acao={<MonthNav mes="2026-11" />} />

      <FinanceTabs />

      <div className="mb-6">
        <MonthActions mes="2026-11" recorrenciasPendentes={3} />
      </div>

      <div className="mb-6">
        <ResumoDoMes
          saldoInicial={SALDO_INICIAL}
          variacao="+2,1% contra o mês anterior"
          entrou={partes.entrou}
          saiu={partes.saiu}
        />
      </div>

      <div className="mb-6">
        <FolhaDoMes mes="2026-11" hoje={HOJE} lancamentos={MES} />
      </div>

      {/* A conferência do plano fixo, aberta, para olhar o desenho.
          Na tela de verdade ela só aparece ao clicar no botão. */}
      <ConferirContasFixas
        mes="2026-11"
        processando={false}
        aoGerar={() => {}}
        aoCancelar={() => {}}
        itens={[
          { id: "a", description: "Pró-labore Fran", categoria: "Pró-labore (sócias)", kind: "Despesa", amount: 6500, categoryId: "c1", marcado: true, jaLancado: null },
          { id: "b", description: "Pró-labore Vitória", categoria: "Pró-labore (sócias)", kind: "Despesa", amount: 6500, categoryId: "c1", marcado: true, jaLancado: null },
          { id: "c", description: "Claude Max", categoria: FERRAMENTAS, kind: "Despesa", amount: 454.1, categoryId: "c2", marcado: false, jaLancado: "gerado" },
          { id: "d", description: "Canva", categoria: FERRAMENTAS, kind: "Despesa", amount: 35, categoryId: "c2", marcado: false, jaLancado: "mesma descrição" },
          { id: "e", description: "ElevenLabs", categoria: FERRAMENTAS, kind: "Despesa", amount: 33.57, categoryId: "c2", marcado: true, jaLancado: null },
          { id: "f", description: "DAS do Simples Nacional", categoria: "DAS - Simples Nacional", kind: "Despesa", amount: 86.05, categoryId: "c3", marcado: true, jaLancado: null },
        ]}
      />

      <FechamentoDoMes
        mes="2026-11"
        rotulo="Novembro/2026"
        entrou={partes.entrou}
        saiu={partes.saiu}
        emAberto={MES.filter((l) => l.status !== "Pago").length}
        resultado={resultado}
        saldoFinal={SALDO_INICIAL + resultado}
      />
    </>
  );
}

describe("prévia", () => {
  it("escreve o HTML do Painel do mês", () => {
    writeFileSync(
      process.env.SAIDA_MES!,
      `<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<link rel="stylesheet" href="app.css"></head>
<body data-area="financeiro"><div class="mx-auto max-w-5xl px-4 py-8 sm:px-6">${renderToStaticMarkup(
        <Tela />,
      )}</div></body></html>`,
    );
  });
});

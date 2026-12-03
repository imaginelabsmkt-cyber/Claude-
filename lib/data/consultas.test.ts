import { beforeEach, describe, expect, it, vi } from "vitest";
import { mesAtual } from "@/lib/financeiro/meses";

/**
 * Nenhuma tela pode pedir a MESMA consulta duas vezes.
 *
 * O Dashboard abria com trinta e uma consultas, e dez delas eram
 * iguais byte a byte: a configuração do financeiro lida quatro
 * vezes, as categorias três, a lista de lançamentos com os joins
 * três, os clientes duas, as oportunidades com proposta e cliente
 * duas. Cada tela monta o que precisa sem saber o que a vizinha já
 * pediu, e ninguém notava porque o resultado estava certo: só
 * demorava mais.
 *
 * Este teste conta as consultas de verdade, com um cliente Supabase
 * falso que registra a chamada inteira (tabela, select, filtros,
 * ordem) e devolve vazio. Se alguém voltar a pedir a mesma coisa
 * duas vezes na mesma tela, ele falha dizendo qual é.
 */

const consultas: string[] = [];

/* Construtor de consulta falso: qualquer método encadeado devolve
   ele mesmo, e o await resolve vazio. Serve só para CONTAR. */
function builder(tabela: string) {
  const passos: string[] = [];
  const alvo: Record<string, unknown> = {};
  const p: unknown = new Proxy(alvo, {
    get(_t, prop) {
      if (prop === "then") {
        consultas.push(`${tabela} ${passos.join(" ")}`);
        return (res: (v: unknown) => void) =>
          Promise.resolve({ data: [], count: 0, error: null }).then(res);
      }
      return (...args: unknown[]) => {
        passos.push(
          `${String(prop)}(${args.map((a) => JSON.stringify(a)).join(",")})`,
        );
        return p;
      };
    },
  });
  return p;
}

/* Em produção quem memoriza é o cache() do React, e ele só funciona
   DENTRO de um render de Server Component: fora dele repassa a
   chamada, então aqui ele seria um nada. Entra um equivalente com a
   mesma vida útil, uma requisição, que é o que acontece no render de
   cada tela. */
vi.mock("@/lib/uma-vez", () => ({
  umaVezPorRequisicao: <A extends unknown[], R>(fn: (...a: A) => R) => {
    const guardado = new Map<string, R>();
    return (...a: A): R => {
      const chave = a.map((x) => JSON.stringify(x) ?? "undefined").join("|");
      if (!guardado.has(chave)) guardado.set(chave, fn(...a));
      return guardado.get(chave)!;
    };
  },
}));

vi.mock("@/lib/supabase/server", () => ({
  createClient: () => ({ from: (t: string) => builder(t) }),
}));
vi.mock("next/headers", () => ({
  cookies: () => ({ getAll: () => [], set: () => {} }),
}));

/**
 * Roda o que a tela roda e devolve as consultas que saíram.
 *
 * `allSettled` porque com dado falso alguma conta estoura no meio, e
 * o que interessa aqui é quantas consultas SAÍRAM, não o resultado.
 */
async function consultasDe(telas: Promise<unknown>[]): Promise<string[]> {
  await Promise.allSettled(telas);
  return [...consultas];
}

function repetidas(lista: string[]): [string, number][] {
  const porConsulta = new Map<string, number>();
  for (const c of lista) porConsulta.set(c, (porConsulta.get(c) ?? 0) + 1);
  return [...porConsulta.entries()].filter(([, n]) => n > 1);
}

/* O mês que as telas usam, e não um escrito à mão.
 *
 * Era "2026-11", igual ao mês em que o teste nasceu, e passou a
 * falhar sozinho em dezembro: `obterProjecao` lê a carteira de
 * `mesAtual()`, então com um mês diferente aqui as duas leituras
 * tinham chaves diferentes e a consulta de clientes, que não depende
 * de mês, saía duas vezes. O defeito era do teste; as telas sempre
 * passaram `mesAtual()`, que é justamente o que ele precisa imitar
 * para valer alguma coisa. */
const MES = mesAtual();

/* Sem isto, o módulo (e com ele o cache) sobrevive de um teste para o
   outro, e a segunda tela em diante não dispararia consulta nenhuma:
   os testes passariam sem medir nada. */
beforeEach(() => {
  vi.resetModules();
  consultas.length = 0;
});

describe("cada tela pede cada consulta uma vez só", () => {
  it("Dashboard", async () => {
    const { obterPainelInterno } = await import("@/lib/data/interno");
    const { obterProjecao } = await import("@/lib/data/metas");
    const { listarDemandas } = await import("@/lib/data/demandas");

    consultas.length = 0;
    const saiu = await consultasDe([
      obterPainelInterno(MES),
      obterProjecao(),
      listarDemandas(),
    ]);

    expect(repetidas(saiu)).toEqual([]);
    /* A trava: trinta e uma antes. O número pode cair, e se subir é
       porque alguém pôs consulta nova na tela mais usada do sistema,
       e aí vale olhar. */
    expect(saiu.length).toBeLessThanOrEqual(23);
  });

  it("Metas", async () => {
    const { obterProjecao } = await import("@/lib/data/metas");
    consultas.length = 0;
    const saiu = await consultasDe([obterProjecao()]);
    expect(saiu.length).toBeGreaterThan(0);
    expect(repetidas(saiu)).toEqual([]);
  });

  it("Comercial, funil", async () => {
    const { listarEncerrados, listarLeads, obterCarteira } = await import(
      "@/lib/data/comercial"
    );
    const { ETAPAS_ABERTAS } = await import("@/lib/comercial/etapas");
    const { obterProjecao } = await import("@/lib/data/metas");

    consultas.length = 0;
    const saiu = await consultasDe([
      listarLeads(ETAPAS_ABERTAS),
      listarEncerrados(6),
      obterCarteira(MES),
      obterProjecao(),
    ]);
    expect(saiu.length).toBeGreaterThan(0);
    expect(repetidas(saiu)).toEqual([]);
  });

  it("Administrativo, clientes", async () => {
    const { listarContratosDeCliente } = await import("@/lib/data/contratos");
    const { listarClientesFinanceiro, receitaPorClienteNoAno } = await import(
      "@/lib/data/financeiro"
    );
    const { obterCarteira } = await import("@/lib/data/comercial");
    const { obterProjecao } = await import("@/lib/data/metas");

    consultas.length = 0;
    const saiu = await consultasDe([
      listarContratosDeCliente(),
      listarClientesFinanceiro(),
      obterCarteira(MES),
      receitaPorClienteNoAno(2026),
      obterProjecao(),
    ]);
    expect(saiu.length).toBeGreaterThan(0);
    expect(repetidas(saiu)).toEqual([]);
  });

  it("Fila de trabalho", async () => {
    const { listarAtividades, listarLeads } = await import(
      "@/lib/data/comercial"
    );
    const { listarLancamentos } = await import("@/lib/data/financeiro");
    const { listarDemandas, listarResponsaveis } = await import(
      "@/lib/data/demandas"
    );
    const { ETAPAS_ABERTAS } = await import("@/lib/comercial/etapas");

    consultas.length = 0;
    const saiu = await consultasDe([
      listarAtividades({ abertas: true }),
      listarLeads(ETAPAS_ABERTAS),
      listarLancamentos({ mes: MES }),
      listarDemandas(),
      listarResponsaveis(),
    ]);
    expect(saiu.length).toBeGreaterThan(0);
    expect(repetidas(saiu)).toEqual([]);
  });
});

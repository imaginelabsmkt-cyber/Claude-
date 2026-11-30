import { describe, it, expect } from "vitest";
import {
  agruparPorCategoria,
  agruparPorCliente,
  arredondar,
  dividirSeguro,
  encadearMeses,
  resumirMes,
  somar,
  variacao,
} from "@/lib/financeiro/calculo";
import {
  dataVencimento,
  deslocarMes,
  intervaloMeses,
  mesValido,
  montarMes,
  rotuloMes,
  rotuloMesCurto,
} from "@/lib/financeiro/meses";
import type { FinancialEntry } from "@/types";

/** Cria um lançamento completo, permitindo sobrescrever campos. */
function lancamento(over: Partial<FinancialEntry> = {}): FinancialEntry {
  return {
    id: "e1",
    reference_month: "2026-04",
    kind: "Receita",
    category_id: "cat-mensalidade",
    client_id: null,
    description: "Lançamento teste",
    amount: 100,
    status: "Pago",
    due_date: null,
    paid_date: null,
    payment_method: null,
    notes: null,
    link_sent_at: null,
    recurrence_id: null,
    team_member_id: null,
    created_at: "2026-04-01T12:00:00Z",
    updated_at: "2026-04-01T12:00:00Z",
    ...over,
  };
}

describe("meses", () => {
  it("valida o formato YYYY-MM", () => {
    expect(mesValido("2026-04")).toBe(true);
    expect(mesValido("2026-13")).toBe(false);
    expect(mesValido("2026-4")).toBe(false);
    expect(mesValido("abril")).toBe(false);
  });

  it("desloca meses atravessando a virada do ano", () => {
    expect(deslocarMes("2026-12", 1)).toBe("2027-01");
    expect(deslocarMes("2026-01", -1)).toBe("2025-12");
    expect(deslocarMes("2026-04", 9)).toBe("2027-01");
  });

  it("normaliza mês fora do intervalo ao montar", () => {
    expect(montarMes(2026, 13)).toBe("2027-01");
    expect(montarMes(2026, 0)).toBe("2025-12");
  });

  it("gera o intervalo de meses da planilha (Abril a Dezembro)", () => {
    const meses = intervaloMeses("2026-04", "2026-12");
    expect(meses).toHaveLength(9);
    expect(meses[0]).toBe("2026-04");
    expect(meses[8]).toBe("2026-12");
  });

  it("devolve intervalo vazio quando invertido ou inválido", () => {
    expect(intervaloMeses("2026-12", "2026-04")).toEqual([]);
    expect(intervaloMeses("2026-99", "2026-12")).toEqual([]);
  });

  it("formata rótulos em pt-BR", () => {
    expect(rotuloMesCurto("2026-04")).toBe("Abr/26");
    expect(rotuloMes("2026-12")).toBe("Dezembro/2026");
  });

  it("ajusta o vencimento para o último dia quando o dia não existe", () => {
    // O vencimento cai no mês SEGUINTE ao da competência: "as contas de
    // outubro eu fecho em novembro, e assim sucessivamente".
    expect(dataVencimento("2026-04", 10)).toBe("2026-05-10");
    expect(dataVencimento("2026-10", 10)).toBe("2026-11-10");
    // Dia que não existe no mês do pagamento cai no último dia dele.
    expect(dataVencimento("2026-03", 31)).toBe("2026-04-30");
    expect(dataVencimento("2026-01", 30)).toBe("2026-02-28");
    // Vira o ano junto.
    expect(dataVencimento("2026-12", 5)).toBe("2027-01-05");
    expect(dataVencimento("2026-04", null)).toBeNull();
  });

  it("aceita quem paga ANTECIPADO, como o Studio Bambu", () => {
    // "O Bambu pagou setembro e outubro todo dia 25. Eles pagam
    // antecipado: eles pagam o próximo mês." Então a mensalidade de
    // novembro vence no dia 25 de OUTUBRO.
    expect(dataVencimento("2026-11", 25, -1)).toBe("2026-10-25");
    expect(dataVencimento("2026-01", 25, -1)).toBe("2025-12-25");
    // Dentro do próprio mês, se um dia aparecer alguém assim.
    expect(dataVencimento("2026-11", 5, 0)).toBe("2026-11-05");
    // Dia que não existe no mês do pagamento continua caindo no último.
    expect(dataVencimento("2026-03", 31, -1)).toBe("2026-02-28");
    expect(dataVencimento("2026-11", null, -1)).toBeNull();
  });
});

describe("arredondamento", () => {
  it("mantém a soma em centavos exatos", () => {
    expect(somar([0.1, 0.2])).toBe(0.3);
    expect(arredondar(159.905)).toBe(159.91);
    expect(somar([304.76, 159.9, 86.05])).toBe(550.71);
  });

  it("protege a divisão por zero (equivalente ao IFERROR)", () => {
    expect(dividirSeguro(100, 0)).toBe(0);
    expect(dividirSeguro(50, 200)).toBe(0.25);
  });
});

describe("resumirMes", () => {
  it("soma TUDO que foi lançado, e marca à parte o que já caiu", () => {
    const lancamentos = [
      lancamento({ id: "1", amount: 2000, status: "Pago" }),
      lancamento({ id: "2", amount: 1550, status: "Pendente" }),
      lancamento({
        id: "3",
        kind: "Despesa",
        category_id: "cat-prolabore",
        amount: 6500,
        status: "Pago",
      }),
      lancamento({
        id: "4",
        kind: "Despesa",
        category_id: "cat-prolabore",
        amount: 500,
        status: "Pendente",
      }),
    ];

    const r = resumirMes("2026-04", lancamentos, 1000);

    // Como na planilha: o TOTAL do mês é tudo que está lançado.
    expect(r.receitas).toBe(3550);
    expect(r.despesas).toBe(7000);
    expect(r.resultado).toBe(-3450);
    expect(r.saldoFinal).toBe(-2450);

    // O status é marcação: diz o que já caiu e o que falta.
    expect(r.recebido).toBe(2000);
    expect(r.pago).toBe(6500);
    expect(r.aReceber).toBe(1550);
    expect(r.aPagar).toBe(500);

    expect(r.quantidade).toBe(4);
  });

  it("ignora lançamentos de outros meses", () => {
    const lancamentos = [
      lancamento({ id: "1", reference_month: "2026-04", amount: 500 }),
      lancamento({ id: "2", reference_month: "2026-05", amount: 900 }),
    ];
    expect(resumirMes("2026-04", lancamentos, 0).receitas).toBe(500);
    expect(resumirMes("2026-05", lancamentos, 0).receitas).toBe(900);
  });

  it("zera a margem quando não há receita (sem divisão por zero)", () => {
    const r = resumirMes("2026-04", [lancamento({ kind: "Despesa", amount: 300 })], 0);
    expect(r.margem).toBe(0);
    expect(r.resultado).toBe(-300);
  });

  it("calcula a margem líquida como resultado/receita", () => {
    const r = resumirMes(
      "2026-04",
      [
        lancamento({ id: "1", amount: 10000 }),
        lancamento({ id: "2", kind: "Despesa", amount: 7500 }),
      ],
      0,
    );
    expect(r.receitas).toBe(10000);
    expect(r.margem).toBeCloseTo(0.25, 10);
  });
});

describe("encadearMeses", () => {
  it("usa o saldo final de um mês como saldo inicial do seguinte", () => {
    const lancamentos = [
      lancamento({ id: "1", reference_month: "2026-04", amount: 5000 }),
      lancamento({
        id: "2",
        reference_month: "2026-04",
        kind: "Despesa",
        amount: 3000,
      }),
      lancamento({ id: "3", reference_month: "2026-05", amount: 4000 }),
      lancamento({
        id: "4",
        reference_month: "2026-05",
        kind: "Despesa",
        amount: 1000,
      }),
    ];

    const serie = encadearMeses(["2026-04", "2026-05", "2026-06"], lancamentos, 500);

    expect(serie[0].saldoInicial).toBe(500);
    expect(serie[0].saldoFinal).toBe(2500); // 500 + (5000 - 3000)
    expect(serie[1].saldoInicial).toBe(2500);
    expect(serie[1].saldoFinal).toBe(5500); // 2500 + (4000 - 1000)
    // Mês sem lançamento não perde o saldo acumulado.
    expect(serie[2].saldoInicial).toBe(5500);
    expect(serie[2].saldoFinal).toBe(5500);
    expect(serie[2].resultado).toBe(0);
  });

  it("pendência entra no saldo acumulado, como na planilha", () => {
    const serie = encadearMeses(
      ["2026-04", "2026-05"],
      [
        lancamento({ id: "1", reference_month: "2026-04", amount: 1000, status: "Pendente" }),
        lancamento({ id: "2", reference_month: "2026-05", amount: 2000, status: "Pago" }),
      ],
      0,
    );
    // A planilha da Fran soma o mês inteiro e encadeia por ele: a
    // Malukies de outubro está "Pendente" e mesmo assim entra no
    // TOTAL RECEITAS e no Saldo Acumulado. O status fica em
    // `aReceber`, dizendo o que ainda não caiu.
    expect(serie[0].saldoFinal).toBe(1000);
    expect(serie[0].recebido).toBe(0);
    expect(serie[0].aReceber).toBe(1000);
    expect(serie[1].saldoInicial).toBe(1000);
    expect(serie[1].saldoFinal).toBe(3000);
  });
});

describe("agrupamentos", () => {
  const meta = new Map([
    ["cat-mensalidade", { nome: "Mensalidades", kind: "Receita" as const, ordem: 10 }],
    ["cat-avulso", { nome: "Projetos avulsos", kind: "Receita" as const, ordem: 20 }],
  ]);

  it("soma realizado e pendente por categoria, na ordem configurada", () => {
    const grupos = agruparPorCategoria(
      [
        lancamento({ id: "1", category_id: "cat-avulso", amount: 1000, status: "Pago" }),
        lancamento({ id: "2", category_id: "cat-mensalidade", amount: 2000, status: "Pago" }),
        lancamento({
          id: "3",
          category_id: "cat-mensalidade",
          amount: 1550,
          status: "Pendente",
        }),
      ],
      meta,
    );

    expect(grupos.map((g) => g.nome)).toEqual(["Mensalidades", "Projetos avulsos"]);
    expect(grupos[0].realizado).toBe(2000);
    expect(grupos[0].pendente).toBe(1550);
    expect(grupos[0].previsto).toBe(3550);
    expect(grupos[0].quantidade).toBe(2);
  });

  it("classifica categoria desconhecida como 'Sem categoria'", () => {
    const grupos = agruparPorCategoria([lancamento({ category_id: "sumiu" })], meta);
    expect(grupos[0].nome).toBe("Sem categoria");
  });

  it("ranqueia clientes por faturamento e ignora despesas", () => {
    const nomes = new Map([
      ["cli-1", "Kiku Sushi"],
      ["cli-2", "Osteo&Fit"],
    ]);
    const ranking = agruparPorCliente(
      [
        lancamento({ id: "1", client_id: "cli-1", amount: 2200, status: "Pago" }),
        lancamento({ id: "2", client_id: "cli-2", amount: 2000, status: "Pago" }),
        lancamento({ id: "3", client_id: "cli-2", amount: 500, status: "Pendente" }),
        lancamento({ id: "4", client_id: null, amount: 300, status: "Pago" }),
        lancamento({ id: "5", client_id: "cli-1", kind: "Despesa", amount: 9000 }),
      ],
      nomes,
    );

    expect(ranking.map((c) => c.nome)).toEqual(["Osteo&Fit", "Kiku Sushi", "Sem cliente"]);
    expect(ranking[0].total).toBe(2500);
    expect(ranking[0].pendente).toBe(500);
    expect(ranking[1].total).toBe(2200);
  });
});

describe("variacao", () => {
  it("compara com o mês anterior", () => {
    expect(variacao(1200, 1000)).toBeCloseTo(0.2, 10);
    expect(variacao(800, 1000)).toBeCloseTo(-0.2, 10);
  });

  it("devolve null quando não há base de comparação", () => {
    expect(variacao(1000, 0)).toBeNull();
  });
});

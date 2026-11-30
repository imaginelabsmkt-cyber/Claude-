import { describe, expect, it } from "vitest";
import {
  carimboDaData,
  dataCurta,
  dataLocal,
  dataDaCobranca,
  linkFoiEnviado,
  receitasSemLink,
} from "@/lib/financeiro/cobranca";

const HOJE = "2026-12-10";

function linha(over: Partial<Parameters<typeof dataDaCobranca>[0]> = {}) {
  return {
    status: "Pendente",
    due_date: "2026-12-20",
    paid_date: null,
    link_sent_at: null,
    ...over,
  };
}

describe("a data em três caracteres e meio", () => {
  it("escreve dia e mês", () => {
    expect(dataCurta("2026-12-20")).toBe("20/dez");
    expect(dataCurta("2026-01-05")).toBe("5/jan");
  });

  it("lê o carimbo do banco no fuso de Boa Vista, não em UTC", () => {
    /* 03h15 de 20/dez em UTC são 23h15 de 19/dez em Boa Vista: quem
       marcou, marcou na terça à noite. Cortar os dez primeiros
       caracteres diria quarta, e a data apareceria um dia adiante
       toda vez que alguém mexesse no sistema depois das oito. */
    expect(dataCurta("2026-12-20T03:15:00+00:00")).toBe("19/dez");
    expect(dataLocal("2026-12-20T03:15:00+00:00")).toBe("2026-12-19");
  });

  it("data pura passa direto, sem fuso para converter", () => {
    expect(dataLocal("2026-12-20")).toBe("2026-12-20");
  });

  it("sem data não inventa data", () => {
    expect(dataCurta(null)).toBe("sem data");
    expect(dataCurta("")).toBe("sem data");
  });
});

describe("o link foi enviado?", () => {
  it("nulo é não enviado", () => {
    expect(linkFoiEnviado({ link_sent_at: null })).toBe(false);
  });

  it("com carimbo é enviado", () => {
    expect(linkFoiEnviado({ link_sent_at: "2026-12-01T10:00:00-04:00" })).toBe(
      true,
    );
  });
});

describe("a data que a linha escreve", () => {
  it("a vencer escreve o vencimento", () => {
    expect(dataDaCobranca(linha(), HOJE)).toEqual({
      estado: "a vencer",
      texto: "vence 20/dez",
    });
  });

  it("vencido escreve o vencimento, e o estado separa para pintar", () => {
    expect(dataDaCobranca(linha({ due_date: "2026-12-05" }), HOJE)).toEqual({
      estado: "vencido",
      texto: "venceu 5/dez",
    });
  });

  it("pago escreve a data do PAGAMENTO, não a do vencimento", () => {
    /* É a diferença que a tela não mostrava: pago em dia e pago com
       duas semanas de atraso ficavam iguais, os dois sem data
       nenhuma. */
    expect(
      dataDaCobranca(
        linha({ status: "Pago", due_date: "2026-12-05", paid_date: "2026-12-19" }),
        HOJE,
      ),
    ).toEqual({ estado: "pago", texto: "pago 19/dez" });
  });

  it("pago sem data de pagamento cai no vencimento em vez de mentir", () => {
    expect(
      dataDaCobranca(linha({ status: "Pago", paid_date: null }), HOJE),
    ).toEqual({ estado: "pago", texto: "pago 20/dez" });
  });

  it("pago sem data nenhuma escreve só pago", () => {
    expect(
      dataDaCobranca(
        linha({ status: "Pago", due_date: null, paid_date: null }),
        HOJE,
      ),
    ).toEqual({ estado: "pago", texto: "pago" });
  });

  it("sem vencimento e em aberto diz sem data", () => {
    expect(dataDaCobranca(linha({ due_date: null }), HOJE)).toEqual({
      estado: "sem data",
      texto: "sem data",
    });
  });

  it("vencer HOJE ainda não é vencido", () => {
    expect(dataDaCobranca(linha({ due_date: HOJE }), HOJE).estado).toBe(
      "a vencer",
    );
  });
});

describe("quantas cobranças ainda não saíram", () => {
  it("conta só receita em aberto e sem link", () => {
    const linhas = [
      { ...linha(), kind: "Receita" },
      { ...linha({ link_sent_at: "2026-12-01T10:00:00-04:00" }), kind: "Receita" },
      /* Despesa não tem link para mandar: quem manda a cobrança é o
         outro lado. */
      { ...linha(), kind: "Despesa" },
      /* Já pagou: cobrar de novo seria constrangedor. */
      { ...linha({ status: "Pago" }), kind: "Receita" },
    ];
    expect(receitasSemLink(linhas)).toBe(1);
  });

  it("mês sem receita nenhuma não tem cobrança pendente", () => {
    expect(receitasSemLink([])).toBe(0);
  });
});

describe("o carimbo de uma data digitada", () => {
  it("grava ao meio-dia de Boa Vista, para a data não virar a véspera", () => {
    expect(carimboDaData("2026-12-01")).toBe("2026-12-01T12:00:00-04:00");
    /* E volta sendo o mesmo dia, que é o que importa. */
    expect(dataLocal(carimboDaData("2026-12-01"))).toBe("2026-12-01");
  });

  it("campo vazio é nulo, não uma data inventada", () => {
    expect(carimboDaData("")).toBeNull();
    expect(carimboDaData(null)).toBeNull();
    expect(carimboDaData("   ")).toBeNull();
  });
});

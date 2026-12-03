import { describe, expect, it } from "vitest";
import { textoDaExclusao } from "@/components/comercial/excluir-lead";

/**
 * O que a confirmação diz antes de apagar.
 *
 * O banco apaga atividades, propostas e a linha do tempo EM CASCATA,
 * e quem clica não tem como saber disso. Uma oportunidade com meses
 * de conversa registrada some inteira, então o tamanho do que vai
 * junto tem que estar escrito ANTES, não descoberto depois.
 */
const base = {
  nome: "Dra. Ana Gessyca",
  atividades: 0,
  propostas: 0,
  virouCliente: false,
};

describe("o aviso da exclusão", () => {
  it("diz o nome e que não dá para desfazer", () => {
    const t = textoDaExclusao(base);
    expect(t).toContain('"Dra. Ana Gessyca"');
    expect(t).toContain("não dá para desfazer");
  });

  it("sem atividade nem proposta, não promete cascata nenhuma", () => {
    expect(textoDaExclusao(base)).not.toContain("junto");
  });

  it("conta atividades e propostas, no plural certo", () => {
    expect(
      textoDaExclusao({ ...base, atividades: 3, propostas: 2 }),
    ).toContain("Vão junto 3 atividades e 2 propostas, e a linha do tempo.");
  });

  it("um item só fica no singular, verbo inclusive", () => {
    expect(textoDaExclusao({ ...base, propostas: 1 })).toContain(
      "Vai junto 1 proposta",
    );
    expect(textoDaExclusao({ ...base, atividades: 1 })).toContain(
      "Vai junto 1 atividade",
    );
  });

  it("uma de cada ainda é plural: são duas coisas indo junto", () => {
    expect(
      textoDaExclusao({ ...base, atividades: 1, propostas: 1 }),
    ).toContain("Vão junto 1 atividade e 1 proposta");
  });

  it("só cita o que existe", () => {
    const t = textoDaExclusao({ ...base, atividades: 4 });
    expect(t).toContain("4 atividades");
    expect(t).not.toContain("proposta");
  });

  it("quem já virou cliente é avisado de que o cliente fica", () => {
    /* `client_id` é "on delete set null": apagar a oportunidade não
       encosta em quem já é cliente. Sem essa frase, a dúvida trava o
       clique de quem tem contrato em dia com a pessoa. */
    const t = textoDaExclusao({ ...base, virouCliente: true });
    expect(t).toContain("O cliente e o contrato continuam");
  });

  it("quem não virou cliente não lê sobre contrato nenhum", () => {
    expect(textoDaExclusao(base)).not.toContain("contrato");
  });
});

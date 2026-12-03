"use client";

import { useState, useTransition } from "react";
import { useRouter } from "next/navigation";
import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import { excluirLeadAction } from "@/lib/actions/comercial";
import { toast } from "@/lib/ui/toast";

interface ExcluirLeadProps {
  id: string;
  nome: string;
  /** Quantas atividades estão presas a esta oportunidade. */
  atividades: number;
  /** Quantas propostas estão presas a esta oportunidade. */
  propostas: number;
  /** A oportunidade já virou cliente (tem `client_id`). */
  virouCliente: boolean;
}

/** "3 atividades", "1 proposta". */
function contar(quantas: number, singular: string, plural: string): string {
  return `${quantas} ${quantas === 1 ? singular : plural}`;
}

/**
 * O que a confirmação diz antes de apagar.
 *
 * Função à parte porque é a única regra aqui, e é a que importa: o
 * banco apaga atividades, propostas e a linha do tempo EM CASCATA, e
 * quem clica não tem como saber disso. Uma oportunidade com oito
 * meses de conversa registrada some inteira, e a confirmação precisa
 * dizer o tamanho do que vai junto antes, não depois.
 */
export function textoDaExclusao({
  nome,
  atividades,
  propostas,
  virouCliente,
}: Omit<ExcluirLeadProps, "id">): string {
  const partes = [`"${nome}" sai do comercial, e isso não dá para desfazer.`];

  const junto: string[] = [];
  if (atividades > 0) junto.push(contar(atividades, "atividade", "atividades"));
  if (propostas > 0) junto.push(contar(propostas, "proposta", "propostas"));

  if (junto.length > 0) {
    /* "Vai" quando é um item só de um tipo só. Concordância aqui não
       é capricho: a frase é o último aviso antes de um apagar que
       não volta, e frase torta faz a pessoa reler em vez de ler. */
    const uma = junto.length === 1 && atividades + propostas === 1;
    partes.push(
      `${uma ? "Vai" : "Vão"} junto ${junto.join(" e ")}, e a linha do tempo.`,
    );
  }

  if (virouCliente) {
    /* O `client_id` do lead é "on delete set null" do lado do
       cliente: apagar a oportunidade não encosta em quem já é
       cliente. Dizer isso evita a dúvida que trava o clique. */
    partes.push("O cliente e o contrato continuam: sai só a oportunidade.");
  }

  return partes.join(" ");
}

/**
 * Excluir uma oportunidade, a partir da ficha dela.
 *
 * A ação existia desde o começo e nenhuma tela chamava: dava para
 * encerrar como perdida, reabrir e editar, mas uma oportunidade
 * criada errada (nome trocado, duplicada) ficava no funil para
 * sempre.
 *
 * Fica no fim da página e separado do resto, pelo mesmo motivo do
 * excluir do lançamento: botão que apaga de vez não pode morar perto
 * do que se clica todo dia.
 */
export function ExcluirLead({
  id,
  nome,
  atividades,
  propostas,
  virouCliente,
}: ExcluirLeadProps) {
  const router = useRouter();
  const [perguntando, setPerguntando] = useState(false);
  const [processando, iniciar] = useTransition();

  function confirmar() {
    iniciar(async () => {
      const r = await excluirLeadAction(id);
      if (!r.ok) {
        toast.erro(r.error ?? "Não foi possível excluir.");
        return;
      }
      setPerguntando(false);
      toast.sucesso("Oportunidade excluída.");
      router.push("/interno/comercial/leads");
      router.refresh();
    });
  }

  return (
    <>
      <div className="mt-8 flex justify-end border-t border-gray-200 pt-4">
        <button
          type="button"
          onClick={() => setPerguntando(true)}
          disabled={processando}
          className="rounded-lg px-3 py-2 text-sm font-medium text-alerta hover:bg-alerta-soft disabled:opacity-50"
        >
          Excluir oportunidade
        </button>
      </div>

      <ConfirmDialog
        aberto={perguntando}
        titulo="Excluir a oportunidade?"
        descricao={textoDaExclusao({ nome, atividades, propostas, virouCliente })}
        textoConfirmar="Excluir"
        varianteConfirmar="perigo"
        carregando={processando}
        aoConfirmar={confirmar}
        aoCancelar={() => setPerguntando(false)}
      />
    </>
  );
}

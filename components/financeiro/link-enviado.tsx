"use client";

import { useTransition } from "react";
import { useRouter } from "next/navigation";
import { definirLinkEnviadoAction } from "@/lib/actions/financeiro";
import { toast } from "@/lib/ui/toast";

interface LinkEnviadoProps {
  id: string;
  enviado: boolean;
  /** Para o leitor de tela saber de qual linha é o check. */
  descricao: string;
}

/**
 * O CHECK de "link de pagamento enviado", na linha da receita.
 *
 * Vem ANTES do check de pago porque é o que acontece antes: primeiro
 * manda o link, depois a pessoa paga. A ordem na tela é a ordem do
 * mês, e assim a coluna da esquerda desmarcada é a lista do que
 * ainda falta mandar.
 *
 * Caixinha, e não botão, pelo mesmo motivo da baixa rápida: a Fran
 * desce a lista marcando. Botão com texto obriga a ler cada um.
 *
 * Só em receita. Despesa não tem link para mandar.
 */
export function LinkEnviado({ id, enviado, descricao }: LinkEnviadoProps) {
  const router = useRouter();
  const [processando, iniciar] = useTransition();

  function alternar() {
    iniciar(async () => {
      const r = await definirLinkEnviadoAction(id, !enviado);
      if (!r.ok) {
        toast.erro(r.error ?? "Não foi possível atualizar.");
        return;
      }
      router.refresh();
    });
  }

  return (
    <label
      className="flex cursor-pointer items-center justify-center"
      title={enviado ? "Desmarcar o link" : "Marcar o link como enviado"}
    >
      <input
        type="checkbox"
        checked={enviado}
        onChange={alternar}
        disabled={processando}
        /* Cor diferente da baixa: verde quer dizer dinheiro na conta,
           e link enviado não é dinheiro na conta. São duas caixinhas
           coladas, e a cor é o que impede de ler uma pela outra. */
        className="h-[18px] w-[18px] cursor-pointer rounded border-gray-300 accent-blue-700 disabled:opacity-50"
      />
      <span className="sr-only">
        {enviado
          ? `Desmarcar o link de ${descricao}`
          : `Marcar link de ${descricao} como enviado`}
      </span>
    </label>
  );
}

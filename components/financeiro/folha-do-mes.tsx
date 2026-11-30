import Link from "next/link";
import {
  montarFolha,
  totalDaFolha,
  type GrupoFolha,
  type LancamentoFolha,
} from "@/lib/financeiro/folha";
import { BaixaRapida } from "@/components/financeiro/baixa-rapida";
import { LinkEnviado } from "@/components/financeiro/link-enviado";
import { ValorEditavel } from "@/components/financeiro/valor-editavel";
import { Situacao } from "@/components/financeiro/situacao";
import { dataDaCobranca, linkFoiEnviado } from "@/lib/financeiro/cobranca";
import { clienteSeFizerFalta, semRepetirOGrupo } from "@/lib/financeiro/nomes";
import { formatarMoeda } from "@/lib/utils";
import type { FinancialKind } from "@/types";

interface ColunaProps {
  titulo: string;
  mes: string;
  /** Data de hoje em "YYYY-MM-DD", calculada no servidor. */
  hoje: string;
  grupos: GrupoFolha[];
  vazio: string;
  /**
   * Este lado tem link de pagamento para mandar (só as receitas).
   * Despesa não tem: quem manda a cobrança é o outro lado.
   */
  cobranca?: boolean;
}

/** Um lado da folha: tudo que entrou, ou tudo que saiu. */
function Coluna({ titulo, mes, hoje, grupos, vazio, cobranca }: ColunaProps) {
  const total = totalDaFolha(grupos);

  return (
    <section className="overflow-hidden rounded-2xl border border-gray-200 bg-white shadow-sm">
      <header className="border-b border-gray-200 px-4 py-2.5">
        <h3 className="text-base font-bold text-gray-900">{titulo}</h3>
      </header>

      {/* As duas caixinhas ficam coladas e fazem a mesma pergunta de
          dois jeitos: uma diz que a cobrança saiu, a outra que o
          dinheiro entrou. Sem a palavra em cima de cada coluna,
          marcar uma pela outra é questão de tempo.

          A legenda fica EM CIMA DAS CAIXINHAS, com a mesma largura
          delas, e não no canto do cabeçalho: palavra longe da coluna
          que ela nomeia não nomeia nada. */}
      {cobranca && grupos.length > 0 ? (
        <div className="flex gap-x-3 px-4 pb-1 pt-2">
          <span className="w-9 text-center text-[10px] font-bold uppercase tracking-wider text-gray-500">
            Link
          </span>
          <span className="w-9 text-center text-[10px] font-bold uppercase tracking-wider text-gray-500">
            Pago
          </span>
        </div>
      ) : null}

      {grupos.length === 0 ? (
        <p className="px-4 py-8 text-center text-sm text-gray-500">{vazio}</p>
      ) : (
        <div className="divide-y divide-gray-200">
          {grupos.map((g) => (
            <div key={g.categoria}>
              {/* TODA categoria escreve seu nome e seu total, mesmo
                  com um lançamento só.
                  Antes o subtítulo sumia quando o grupo tinha uma
                  linha, e aí essa linha solta ficava embaixo do grupo
                  anterior parecendo parte dele: o DAS aparecia debaixo
                  de "ASSINATURAS E FERRAMENTAS" como se fosse mais uma
                  assinatura. Separar grupo é a função desta barra; ela
                  não pode faltar justo onde a linha está mais sozinha. */}
              <div className="flex items-baseline justify-between gap-3 bg-gray-50 px-4 py-1.5">
                <h4 className="text-[11px] font-bold uppercase tracking-wider text-gray-600">
                  {g.categoria}
                </h4>
                <span className="shrink-0 text-sm font-bold tabular-nums text-gray-900">
                  {formatarMoeda(g.total)}
                </span>
              </div>
              <ul className="divide-y divide-gray-100">
                {g.linhas.map((x) => {
                  /* O nome perde a palavra que o cabeçalho do grupo
                     acabou de dizer: "Mensalidade Kiku Sushi" debaixo
                     de MENSALIDADES vira "Kiku Sushi". Vale para toda
                     linha, inclusive a única do grupo, porque agora o
                     cabeçalho também aparece lá. `semRepetirOGrupo` só
                     corta quando tem certeza e nunca devolve vazio. */
                  const nome = semRepetirOGrupo(x.description, g.categoria);
                  const cliente = clienteSeFizerFalta(nome, x.cliente);

                  return (
                    <li
                      key={x.id}
                      className="flex flex-wrap items-center gap-x-3 gap-y-0.5 px-4 py-2"
                    >
                      {/* Largura fixa nos dois: é ela que põe cada
                          caixinha debaixo da sua palavra. */}
                      {cobranca ? (
                        <span className="flex w-9 shrink-0 justify-center">
                          <LinkEnviado
                            id={x.id}
                            enviado={linkFoiEnviado(x)}
                            descricao={nome}
                          />
                        </span>
                      ) : null}

                      <span className="flex w-9 shrink-0 justify-center">
                        <BaixaRapida
                          id={x.id}
                          pago={x.pago}
                          descricao={x.description}
                        />
                      </span>

                      <span className="min-w-0 flex-1 basis-40 text-sm text-gray-900">
                        {nome}
                        {cliente ? (
                          <span className="text-gray-500"> · {cliente}</span>
                        ) : null}
                      </span>
                      {/* Valor, prazo e Editar andam juntos: no
                        celular eles descem para a segunda linha de uma
                        vez, em vez de espremer o nome do cliente em
                        três linhas de duas palavras. */}
                      <span className="ml-auto flex shrink-0 items-center gap-x-3">
                      {/* O valor se edita aqui mesmo: as ferramentas
                        mudam de preço todo mês com o dólar, e abrir o
                        formulário inteiro para trocar um número eram
                        quatro cliques por item. */}
                      <span className="shrink-0">
                        <ValorEditavel
                          id={x.id}
                          valor={x.amount}
                          descricao={x.description}
                        />
                      </span>
                      {/* A DATA APARECE SEMPRE. Antes a linha paga
                        não mostrava data nenhuma, e aí pago no dia e
                        pago com duas semanas de atraso ficavam
                        iguais. Agora é "vence 20/dez" enquanto não
                        pagou e "pago 19/dez" depois.

                        Etiqueta vermelha é alarme, e alarme que toca
                        em toda linha ninguém escuta: ela fica só no
                        que venceu. */}
                      <span className="min-w-[4.5rem] shrink-0 text-right">
                        {(() => {
                          const d = dataDaCobranca(x, hoje);
                          return d.estado === "vencido" ? (
                            <Situacao estado="Vencido" texto={d.texto} />
                          ) : (
                            <span
                              className={
                                "text-xs tabular-nums " +
                                (d.estado === "pago"
                                  ? "text-green-700"
                                  : "text-gray-500")
                              }
                            >
                              {d.texto}
                            </span>
                          );
                        })()}
                      </span>

                      {/* "Não tem onde eu clicar e ajustar." Tinha: o
                        nome era link. Mas link que só se revela ao
                        passar o mouse não existe para quem está no
                        celular, e não existia para ela. Agora a
                        palavra está escrita. */}
                      <Link
                        href={`/interno/financeiro/lancamentos/${x.id}/editar`}
                        className="shrink-0 rounded px-1.5 py-0.5 text-xs font-medium text-gray-500 hover:bg-gray-100 hover:text-gray-900"
                      >
                        Editar
                      </Link>
                      </span>
                    </li>
                  );
                })}
              </ul>
            </div>
          ))}
        </div>
      )}

      {/* O total no FIM da lista, como a linha "TOTAL RECEITAS" da
          planilha, só quando a coluna tem MAIS DE UMA categoria.
          Com uma só, o total do grupo e o total da coluna são o mesmo
          número em duas linhas coladas, e a Fran lia duas vezes
          procurando a diferença entre eles. */}
      {grupos.length > 1 ? (
        <footer className="flex items-baseline justify-between gap-3 border-t border-gray-200 bg-gray-50 px-4 py-2.5">
          <span className="text-[11px] font-bold uppercase tracking-wider text-gray-600">
            Total {titulo.toLowerCase()}
          </span>
          <span className="text-lg font-bold tabular-nums text-gray-900">
            {formatarMoeda(total)}
          </span>
        </footer>
      ) : null}
    </section>
  );
}

interface FolhaDoMesProps {
  lancamentos: LancamentoFolha[];
  mes: string;
  /** Data de hoje em "YYYY-MM-DD", calculada no servidor. */
  hoje: string;
}

/**
 * A folha do mês, no formato da aba mensal da planilha da Fran.
 *
 * Entrou de um lado, saiu do outro, cada um agrupado por categoria com
 * o total do grupo, e o status de cada linha. É o formato que ela já lê
 * sem aprender nada, e é o que a tela não mostrava: antes aqui só
 * apareciam as PENDÊNCIAS, então o mês inteiro ficava invisível e a
 * pergunta "no que foi que o dinheiro saiu este mês" não tinha resposta
 * nesta tela.
 */
export function FolhaDoMes({ lancamentos, mes, hoje }: FolhaDoMesProps) {
  const lado = (kind: FinancialKind) => montarFolha(lancamentos, kind);

  return (
    <div className="grid items-start gap-4 lg:grid-cols-2">
      <Coluna
        titulo="Receitas"
        mes={mes}
        hoje={hoje}
        grupos={lado("Receita")}
        vazio="Nenhuma receita lançada neste mês."
        cobranca
      />
      <Coluna
        titulo="Despesas"
        mes={mes}
        hoje={hoje}
        grupos={lado("Despesa")}
        vazio="Nenhuma despesa lançada neste mês."
      />
    </div>
  );
}

#!/usr/bin/env bash
# Junta os SQL pendentes num arquivo só, na ordem certa.
#
# A Fran tinha quatro arquivos para rodar e rodou nenhum ou alguns,
# por isso outubro ficou agrupado e o Captions continuou em novembro.
# Um arquivo só resolve: ela abre o SQL Editor, cola, roda.
#
#   bash scripts/montar-atualizar.sh
set -euo pipefail
cd "$(dirname "$0")/.."

ORDEM=(
  00_colunas_novas
  ajustar_planilha_novembro
  vencimentos_por_cliente
  meta_de_faturamento
  detalhar_historico
  antecipado_e_fatura_outubro
  destravar_fixos
  vencimento_das_receitas
  funil_da_reuniao
  comercial_historico_e_atividades
  salte_e_clientes_repetidos
  comercial_do_prototipo
  juntar_salte
  metas
  videos_por_cliente
  demandas_internas
  oportunidades_em_negociacao
  link_de_pagamento
)

{
  cat <<'CAB'
-- =============================================================
-- ATUALIZAR O SISTEMA, rode este arquivo, só ele
--
-- GERADO por scripts/montar-atualizar.sh. Não editar à mão: mexa
-- nos arquivos de origem e rode o script de novo.
--
-- Junta, na ordem certa, tudo que ainda falta aplicar no banco:
--
--   0. 00_colunas_novas, as colunas que o sistema passou a precisar.
--      Vem primeiro porque os blocos seguintes usam elas.
--   1. ajustar_planilha_novembro, tira o Captions e a
--      Contabilidade / MEI, põe o Canva em R$ 35,00, entra a Salte,
--      e acerta o dia do pró-labore (10) e do cartão (20).
--   2. vencimentos_por_cliente, o dia de cada cliente.
--   3. meta_de_faturamento, cria o campo da meta do ano.
--   4. detalhar_historico, abre os meses passados item por item,
--      no lugar das linhas-bloco e do "A CLASSIFICAR".
--   5. antecipado_e_fatura_outubro, o Studio Bambu paga adiantado,
--      a Salte fica sem dia até fechar o contrato, e a fatura do
--      cartão de outubro entra com o que faltava.
--   6. destravar_fixos, as recorrências passam a valer desde o
--      começo da série, cada lançamento passado se liga à sua
--      recorrência (é o que faz aparecer a caixinha de pago nos
--      meses anteriores), o Softbox duplicado sai e a "segunda
--      cobrança do Adobe" vira "Adobe Premiere".
--   7. vencimento_das_receitas, receita vence no próprio mês, menos
--      a Malukies, que vence no seguinte.
--   8. funil_da_reuniao, o funil ganha "Reunião marcada", a proposta
--      passa a ser APRESENTADA (não enviada) e entra o canal
--      "Tráfego pago".
--   9. comercial_historico_e_atividades, o comercial passa a guardar
--      cada mudança de etapa (com data) e ganha as atividades:
--      tarefa, reunião, ligação e WhatsApp presas ao cliente.
--  10. salte_e_clientes_repetidos, apaga a cópia órfã de cliente
--      repetido por nome e registra a Salte no funil como ganha.
-- 11. comercial_do_prototipo, temperatura do lead e as origens que
--      faltavam, vindas do protótipo que a Vitória montou.
--  12. juntar_salte, a "Salte" e o "Studio Salte" são o mesmo
--      estúdio. Passa tudo para um e apaga a duplicata.
--  13. metas, as premissas, as contratações e o ritmo de entrada
--      da projeção. O videomaker já entra em março/27.
--  14. videos_por_cliente, quantos vídeos cada contrato tem por
--      mês, que é o que dimensiona editor e videomaker.
--  15. demandas_internas, as tarefas da empresa que não são de
--      cliente nem de lead, e as duas primeiras já cadastradas.
--  16. oportunidades_em_negociacao, as quatro que estavam só na
--      planilha. Nenhuma entra como fechada.
--  17. link_de_pagamento, a coluna que guarda quando o link de
--      pagamento foi enviado ao cliente.
--
-- COMO RODAR
--
--   Supabase > SQL Editor > New query > colar tudo > Run.
--
-- Pode rodar quantas vezes quiser: nada aqui mexe no que já está
-- certo, e nada toca no que já foi pago.
-- =============================================================

CAB
  for nome in "${ORDEM[@]}"; do
    echo ""
    echo "-- ============================================================="
    echo "-- $nome"
    echo "-- ============================================================="
    # tira o cabeçalho de comentário de cada arquivo: ele já está acima
    awk 'BEGIN{corpo=0} /^[^-]/{corpo=1} corpo{print}' "supabase/$nome.sql"
  done
} > supabase/ATUALIZAR.sql

echo "supabase/ATUALIZAR.sql: $(wc -l < supabase/ATUALIZAR.sql) linhas"

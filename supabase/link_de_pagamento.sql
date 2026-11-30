-- =============================================================
-- Quando o link de pagamento foi enviado
--
-- A Fran acompanha a cobrança de cada cliente, e a linha do mês só
-- sabia responder uma pergunta: pagou ou não pagou. Falta a de
-- antes, que é a que dá trabalho todo mês: já mandei o link para
-- essa pessoa?
--
-- Sem isso, o jeito de saber era abrir a conversa de cada cliente,
-- um por um, e no meio do mês ninguém lembra em quem parou. Uma
-- cobrança que não saiu não aparece em lugar nenhum: ela só vira
-- problema no dia do vencimento.
--
-- É HORA, não é "sim ou não". A coluna guarda QUANDO o link saiu,
-- porque a data responde também "faz quanto tempo que eu mandei e
-- essa pessoa não pagou", e um booleano não responde. Nulo quer
-- dizer que não foi enviado.
--
-- Vale só para receita. Despesa não tem link para mandar: quem
-- manda a cobrança é o outro lado.
--
-- Idempotente.
-- =============================================================

alter table public.financial_entries
  add column if not exists link_sent_at timestamptz;

comment on column public.financial_entries.link_sent_at is
  'Quando o link de pagamento foi enviado ao cliente. Null = não foi. Só faz sentido em Receita.';

-- O índice é parcial de propósito: a pergunta é sempre "o que ainda
-- não foi enviado", e quem já foi não precisa ser varrido.
create index if not exists idx_financial_entries_sem_link
  on public.financial_entries (reference_month)
  where kind = 'Receita' and link_sent_at is null;

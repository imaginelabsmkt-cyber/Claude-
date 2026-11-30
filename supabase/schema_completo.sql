-- =============================================================
-- FAVIE, SCHEMA COMPLETO (arquivo único)
--
-- Junta as 33 migrations na ordem correta, para você colar UMA VEZ
-- no SQL Editor do Supabase em vez de rodar uma a uma.
--
-- É seguro rodar mais de uma vez: todas as partes são idempotentes.
-- Se parar no meio por algum motivo, pode rodar tudo de novo.
--
-- Gerado a partir de supabase/migrations/, não edite este arquivo à
-- mão: mexa na migration correspondente e rode
-- `node scripts/gerar-schema.mjs`.
-- =============================================================


-- =============================================================
-- [01/33] 20260714120000_initial_schema.sql
-- =============================================================

-- =============================================================
-- Migration inicial, Sistema de Gestão de Produção de Conteúdo
-- Agência de social media
--
-- Ordem de criação (evita erros de dependência):
--   1. Extensões
--   2. Tipos ENUM
--   3. Tabelas (na ordem das chaves estrangeiras)
--   4. Índices
--   5. Funções
--   6. Triggers
--   7. Row Level Security (RLS) + políticas
--
-- Convenção: nomes de tabelas/colunas em snake_case (inglês), compatível
-- com o padrão do Supabase/Postgres.
-- =============================================================

-- -------------------------------------------------------------
-- 1. Extensões
-- -------------------------------------------------------------
create extension if not exists pgcrypto; -- gen_random_uuid()

-- -------------------------------------------------------------
-- 2. Tipos ENUM
-- (guardados em blocos DO para permitir reexecução sem erro)
-- -------------------------------------------------------------

-- Papéis de usuário
do $$
begin
  if not exists (select 1 from pg_type where typname = 'user_role') then
    create type user_role as enum ('planner', 'producer', 'admin');
  end if;
end
$$;

-- Status do conteúdo (pipeline de produção)
do $$
begin
  if not exists (select 1 from pg_type where typname = 'content_status') then
    create type content_status as enum (
      'Planejamento',
      'Roteiro pronto',
      'Aguardando gravação',
      'Gravado',
      'Fila de edição',
      'Em edição',
      'Revisão interna',
      'Aprovação do cliente',
      'Ajustes',
      'Aprovado',
      'Agendado',
      'Publicado',
      'Pausado',
      'Cancelado'
    );
  end if;
end
$$;

-- Prioridade do conteúdo
do $$
begin
  if not exists (select 1 from pg_type where typname = 'content_priority') then
    create type content_priority as enum ('Urgente', 'Alta', 'Média', 'Baixa');
  end if;
end
$$;

-- -------------------------------------------------------------
-- 3. Tabelas
-- -------------------------------------------------------------

-- 3.1 profiles, perfil do usuário (1:1 com auth.users)
create table if not exists public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  name        text not null,
  email       text not null unique,
  role        user_role not null default 'producer',
  avatar_url  text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

comment on table public.profiles is 'Perfis de usuário; id espelha auth.users.';

-- 3.2 clients, clientes atendidos pela agência
create table if not exists public.clients (
  id            uuid primary key default gen_random_uuid(),
  name          text not null,
  active        boolean not null default true,
  color         text,    -- cor de identificação (hex), ex.: #4f46e5
  niche         text,    -- nicho do cliente, ex.: "Dentista"
  monthly_goal  integer, -- meta de conteúdos por mês (opcional)
  notes         text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

comment on table public.clients is 'Clientes da agência.';

-- 3.3 contents, entidade central (pauta/roteiro + pipeline)
create table if not exists public.contents (
  id                     uuid primary key default gen_random_uuid(),
  client_id              uuid not null references public.clients (id) on delete restrict,

  -- Identificação / planejamento
  title                  text not null,
  description            text,
  format                 text,          -- ex.: Reel, Carrossel, Story
  content_pillar         text,          -- pilar de conteúdo
  objective              text,          -- objetivo da postagem
  status                 content_status not null default 'Planejamento',
  priority               content_priority not null default 'Média',

  -- Datas de planejamento
  reference_month        text,          -- mês de referência, ex.: "2026-07"
  planned_week           integer,       -- semana planejada (1-5)
  planned_date           date,          -- data planejada de publicação
  actual_post_date       date,          -- data real da publicação

  -- Gravação
  requires_recording     boolean not null default false,
  recording_date         date,
  recording_time         text,
  recording_location     text,
  participants           text[] not null default '{}',
  outfit                 text,          -- figurino/vestuário
  required_materials     text[] not null default '{}',

  -- Responsáveis (referenciam profiles)
  planner_id             uuid references public.profiles (id) on delete set null,
  recorder_id            uuid references public.profiles (id) on delete set null,
  editor_id              uuid references public.profiles (id) on delete set null,
  publisher_id           uuid references public.profiles (id) on delete set null,

  -- Prazos
  script_deadline        date,
  recording_deadline     date,
  editing_deadline       date,

  -- Conteúdo rico (vindo do planejamento)
  script                 text,          -- roteiro completo
  caption                text,          -- legenda do post

  -- Arquivos / links
  reference_url          text,
  script_url             text,
  raw_files_url          text,
  edited_file_url        text,
  published_url          text,

  -- Controle
  notes                  text,
  revision_count         integer not null default 0,
  editing_queue_position integer,
  is_fixed_date          boolean not null default false,
  is_campaign            boolean not null default false,

  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now()
);

comment on table public.contents is 'Conteúdos: entidade central do pipeline de produção.';

-- 3.4 content_history, histórico de mudanças de campos do conteúdo
create table if not exists public.content_history (
  id            uuid primary key default gen_random_uuid(),
  content_id    uuid not null references public.contents (id) on delete cascade,
  user_id       uuid references public.profiles (id) on delete set null,
  field_changed text not null,
  old_value     text,
  new_value     text,
  created_at    timestamptz not null default now()
);

comment on table public.content_history is 'Auditoria de alterações em campos de contents.';

-- 3.5 comments, comentários em um conteúdo
create table if not exists public.comments (
  id         uuid primary key default gen_random_uuid(),
  content_id uuid not null references public.contents (id) on delete cascade,
  user_id    uuid references public.profiles (id) on delete set null,
  comment    text not null,
  created_at timestamptz not null default now()
);

comment on table public.comments is 'Comentários de colaboração em um conteúdo.';

-- -------------------------------------------------------------
-- 4. Índices (chaves estrangeiras e campos usados em filtros)
-- -------------------------------------------------------------
create index if not exists idx_clients_active            on public.clients (active);

create index if not exists idx_contents_client_id        on public.contents (client_id);
create index if not exists idx_contents_status           on public.contents (status);
create index if not exists idx_contents_priority         on public.contents (priority);
create index if not exists idx_contents_planned_date     on public.contents (planned_date);
create index if not exists idx_contents_reference_month  on public.contents (reference_month);
create index if not exists idx_contents_planner_id       on public.contents (planner_id);
create index if not exists idx_contents_recorder_id      on public.contents (recorder_id);
create index if not exists idx_contents_editor_id        on public.contents (editor_id);
create index if not exists idx_contents_publisher_id     on public.contents (publisher_id);

create index if not exists idx_content_history_content_id on public.content_history (content_id);
create index if not exists idx_content_history_user_id    on public.content_history (user_id);

create index if not exists idx_comments_content_id       on public.comments (content_id);
create index if not exists idx_comments_user_id          on public.comments (user_id);

-- -------------------------------------------------------------
-- 5. Funções
-- -------------------------------------------------------------

-- 5.1 Atualiza automaticamente o campo updated_at
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- 5.2 Cria um profile automaticamente quando um usuário é criado no Auth.
--     Lê name/role de raw_user_meta_data; role inválido cai para 'producer'.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_role user_role;
begin
  begin
    v_role := (new.raw_user_meta_data ->> 'role')::user_role;
  exception when others then
    v_role := 'producer';
  end;

  insert into public.profiles (id, name, email, role)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'name', split_part(new.email, '@', 1)),
    new.email,
    coalesce(v_role, 'producer')
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

-- -------------------------------------------------------------
-- 6. Triggers
-- -------------------------------------------------------------

-- 6.1 updated_at
drop trigger if exists trg_profiles_updated_at on public.profiles;
create trigger trg_profiles_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

drop trigger if exists trg_clients_updated_at on public.clients;
create trigger trg_clients_updated_at
  before update on public.clients
  for each row execute function public.set_updated_at();

drop trigger if exists trg_contents_updated_at on public.contents;
create trigger trg_contents_updated_at
  before update on public.contents
  for each row execute function public.set_updated_at();

-- 6.2 Criação automática de profile no signup
drop trigger if exists trg_on_auth_user_created on auth.users;
create trigger trg_on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- -------------------------------------------------------------
-- 7. Row Level Security (RLS) + políticas
--
-- Regra do MVP: todo usuário AUTENTICADO pode visualizar e editar
-- todos os registros do sistema. Refinamentos por papel virão depois.
-- -------------------------------------------------------------

alter table public.profiles        enable row level security;
alter table public.clients         enable row level security;
alter table public.contents        enable row level security;
alter table public.content_history enable row level security;
alter table public.comments        enable row level security;

-- profiles
drop policy if exists "profiles_all_authenticated" on public.profiles;
create policy "profiles_all_authenticated"
  on public.profiles for all
  to authenticated
  using (true)
  with check (true);

-- clients
drop policy if exists "clients_all_authenticated" on public.clients;
create policy "clients_all_authenticated"
  on public.clients for all
  to authenticated
  using (true)
  with check (true);

-- contents
drop policy if exists "contents_all_authenticated" on public.contents;
create policy "contents_all_authenticated"
  on public.contents for all
  to authenticated
  using (true)
  with check (true);

-- content_history
drop policy if exists "content_history_all_authenticated" on public.content_history;
create policy "content_history_all_authenticated"
  on public.content_history for all
  to authenticated
  using (true)
  with check (true);

-- comments
drop policy if exists "comments_all_authenticated" on public.comments;
create policy "comments_all_authenticated"
  on public.comments for all
  to authenticated
  using (true)
  with check (true);


-- =============================================================
-- [02/33] 20260715120000_client_niche_monthly_goal.sql
-- =============================================================

-- =============================================================
-- Atualização do cadastro de clientes
-- - Adiciona: niche (nicho) e monthly_goal (meta de conteúdos por mês)
-- - Remove: posting_frequency (medição por semana foi substituída pela
--   meta mensal + contagem real de conteúdos)
-- Idempotente: pode rodar sem erro mesmo se reexecutada.
-- =============================================================

alter table public.clients add column if not exists niche text;
alter table public.clients add column if not exists monthly_goal integer;
alter table public.clients drop column if exists posting_frequency;


-- =============================================================
-- [03/33] 20260715130000_content_script_caption.sql
-- =============================================================

-- =============================================================
-- Conteúdos: campos de roteiro e legenda
-- - script:  roteiro completo (cenas/falas/stories), vindo do planejamento
-- - caption: legenda do post
-- Idempotente.
-- =============================================================

alter table public.contents add column if not exists script text;
alter table public.contents add column if not exists caption text;


-- =============================================================
-- [04/33] 20260715140000_content_reference_url.sql
-- =============================================================

-- =============================================================
-- Conteúdos: link de referência (Instagram/TikTok)
-- Usado como inspiração na hora de gravar/editar. Vem do planejamento
-- (campo "REFERÊNCIA:" / "LINK:").
-- Idempotente.
-- =============================================================

alter table public.contents add column if not exists reference_url text;


-- =============================================================
-- [05/33] 20260716120000_hardening_rls.sql
-- =============================================================

-- =============================================================
-- Endurecimento de segurança (RLS + signup)
--
-- Contexto: as policies iniciais eram "for all to authenticated using(true)",
-- o que permitia a um usuário autenticado alterar QUALQUER perfil (inclusive
-- o papel) e apagar/editar o histórico e comentários de outros. Esta migração
-- restringe esses três pontos sem mudar o comportamento do app.
-- Idempotente.
-- =============================================================

-- -------------------------------------------------------------
-- 1. profiles: ver todos, mas editar só o próprio; papel imutável
-- -------------------------------------------------------------
drop policy if exists "profiles_all_authenticated" on public.profiles;

drop policy if exists "profiles_select_authenticated" on public.profiles;
create policy "profiles_select_authenticated"
  on public.profiles for select
  to authenticated
  using (true);

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
  on public.profiles for update
  to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

-- Impede que o usuário altere o próprio papel/e-mail via update comum.
-- Só protege quando quem atualiza é um usuário autenticado (app). O seed e a
-- administração via service_role/SQL (auth.uid() nulo) continuam livres para
-- ajustar papéis.
create or replace function public.protect_profile_fields()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null then
    new.role := old.role;
    new.email := old.email;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_profiles_protect on public.profiles;
create trigger trg_profiles_protect
  before update on public.profiles
  for each row execute function public.protect_profile_fields();

-- -------------------------------------------------------------
-- 2. content_history: somente inserir e ler (auditoria imutável)
-- -------------------------------------------------------------
drop policy if exists "content_history_all_authenticated" on public.content_history;

drop policy if exists "content_history_select_authenticated" on public.content_history;
create policy "content_history_select_authenticated"
  on public.content_history for select
  to authenticated
  using (true);

drop policy if exists "content_history_insert_authenticated" on public.content_history;
create policy "content_history_insert_authenticated"
  on public.content_history for insert
  to authenticated
  with check (true);
-- (sem policy de update/delete => update/delete negados)

-- -------------------------------------------------------------
-- 3. comments: ler/criar todos; editar/apagar só os próprios
-- -------------------------------------------------------------
drop policy if exists "comments_all_authenticated" on public.comments;

drop policy if exists "comments_select_authenticated" on public.comments;
create policy "comments_select_authenticated"
  on public.comments for select
  to authenticated
  using (true);

drop policy if exists "comments_insert_authenticated" on public.comments;
create policy "comments_insert_authenticated"
  on public.comments for insert
  to authenticated
  with check (true);

drop policy if exists "comments_update_own" on public.comments;
create policy "comments_update_own"
  on public.comments for update
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists "comments_delete_own" on public.comments;
create policy "comments_delete_own"
  on public.comments for delete
  to authenticated
  using (user_id = auth.uid());

-- -------------------------------------------------------------
-- 4. Signup: nunca aceitar 'role' vindo do metadata (evita virar admin)
-- -------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, name, email, role)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'name', split_part(new.email, '@', 1)),
    new.email,
    'producer' -- papel padrão; ajuste manualmente para planner/admin quando necessário
  )
  on conflict (id) do nothing;

  return new;
end;
$$;


-- =============================================================
-- [06/33] 20260717120000_content_recording_time.sql
-- =============================================================

-- =============================================================
-- Conteúdos: horário da gravação (HH:MM)
-- A data já existe (recording_date); a hora permite agendar "terça às 9h"
-- e virar tarefa/evento no Google Agenda no horário certo.
-- Idempotente.
-- =============================================================

alter table public.contents add column if not exists recording_time text;


-- =============================================================
-- [07/33] 20260718120000_google_integration.sql
-- =============================================================

-- =============================================================
-- Integração com o Google (Agenda + Tarefas)
-- - google_accounts: guarda a conexão de cada usuário (refresh token).
-- - google_sync: mapeia conteúdo -> id do evento/tarefa criado no Google,
--   por usuário, para poder atualizar/remover depois.
-- Também adiciona colunas de rastreio no conteúdo (redundância barata).
-- Idempotente.
-- =============================================================

create extension if not exists pgcrypto;

-- Conexão do usuário com o Google (só o próprio dono vê/mexe).
create table if not exists public.google_accounts (
  user_id       uuid primary key references auth.users(id) on delete cascade,
  email         text,
  refresh_token text not null,
  scope         text,
  connected_at  timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

alter table public.google_accounts enable row level security;

drop policy if exists "google_accounts_own" on public.google_accounts;
create policy "google_accounts_own"
  on public.google_accounts for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- Mapeamento conteúdo -> evento/tarefa no Google (por usuário).
create table if not exists public.google_sync (
  id          uuid primary key default gen_random_uuid(),
  content_id  uuid not null references public.contents(id) on delete cascade,
  user_id     uuid not null references auth.users(id) on delete cascade,
  kind        text not null, -- 'event' (gravação) ou 'task' (edição)
  external_id text not null,
  updated_at  timestamptz not null default now(),
  unique (content_id, user_id, kind)
);

alter table public.google_sync enable row level security;

drop policy if exists "google_sync_own" on public.google_sync;
create policy "google_sync_own"
  on public.google_sync for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());


-- =============================================================
-- [08/33] 20260719120000_plannings.sql
-- =============================================================

-- =============================================================
-- Planejamentos: gestão da CRIAÇÃO do planejamento mensal por cliente
-- (marcar reunião -> reunião -> criação -> envio -> aprovação).
-- Um registro por cliente por mês.
-- Idempotente.
-- =============================================================

create extension if not exists pgcrypto;

create table if not exists public.plannings (
  id                uuid primary key default gen_random_uuid(),
  client_id         uuid not null references public.clients(id) on delete cascade,
  reference_month   text not null, -- "YYYY-MM"
  status            text not null default 'Marcar reunião',
  meeting_date      date,
  meeting_time      text,          -- "HH:MM" (opcional)
  delivery_deadline date,
  notes             text,          -- anotações da reunião
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  unique (client_id, reference_month)
);

alter table public.plannings enable row level security;

-- Dados compartilhados entre as usuárias (mesma filosofia de clients/contents).
drop policy if exists "plannings_all_authenticated" on public.plannings;
create policy "plannings_all_authenticated"
  on public.plannings for all
  to authenticated
  using (true)
  with check (true);

drop trigger if exists trg_plannings_updated_at on public.plannings;
create trigger trg_plannings_updated_at
  before update on public.plannings
  for each row execute function public.set_updated_at();


-- =============================================================
-- [09/33] 20260720120000_planning_google_sync.sql
-- =============================================================

-- =============================================================
-- Mapeamento planejamento -> evento/tarefa no Google (por usuário).
-- Reunião do planejamento = evento; prazo de entrega = tarefa.
-- Idempotente.
-- =============================================================

create extension if not exists pgcrypto;

create table if not exists public.planning_google_sync (
  id          uuid primary key default gen_random_uuid(),
  planning_id uuid not null references public.plannings(id) on delete cascade,
  user_id     uuid not null references auth.users(id) on delete cascade,
  kind        text not null, -- 'event' (reunião) ou 'task' (prazo de entrega)
  external_id text not null,
  updated_at  timestamptz not null default now(),
  unique (planning_id, user_id, kind)
);

alter table public.planning_google_sync enable row level security;

drop policy if exists "planning_google_sync_own" on public.planning_google_sync;
create policy "planning_google_sync_own"
  on public.planning_google_sync for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());


-- =============================================================
-- [10/33] 20260721120000_planning_situation.sql
-- =============================================================

-- Situação MANUAL do planejamento (marcada pela planejadora, não automática).
-- Ex.: Pendente, Entregue, Atrasado, Reagendado.
alter table public.plannings
  add column if not exists situation text;


-- =============================================================
-- [11/33] 20260722120000_google_calendars.sql
-- =============================================================

-- Calendários próprios da agência dentro da conta Google de cada usuário.
-- Guardamos o ID de cada calendário (criado sob demanda) para rotear os
-- eventos: Reuniões, Produção (gravações/fotos) e Postagens.
alter table public.google_accounts
  add column if not exists cal_reunioes text,
  add column if not exists cal_producao text,
  add column if not exists cal_postagens text;


-- =============================================================
-- [12/33] 20260723120000_content_cover_source.sql
-- =============================================================

-- Vincula uma CAPA (arte) ao vídeo de origem, para gerar a demanda de capa
-- automaticamente quando o vídeo é editado (e evitar capas duplicadas).
alter table public.contents
  add column if not exists cover_source_id uuid references public.contents(id) on delete set null;

create index if not exists idx_contents_cover_source
  on public.contents(cover_source_id);


-- =============================================================
-- [13/33] 20260724120000_client_files.sql
-- =============================================================

-- =============================================================
-- Central de arquivos por cliente
--
-- Guarda os arquivos (briefings, referências, contratos, artes, etc.) de
-- cada cliente centralizados na ficha dele. O binário fica no Storage
-- (bucket privado "client-files"); esta tabela guarda os metadados
-- (nome original, caminho, tamanho, quem enviou).
--
-- Idempotente, pode rodar novamente sem erro.
-- =============================================================

-- -------------------------------------------------------------
-- 1. Tabela de metadados
-- -------------------------------------------------------------
create table if not exists public.client_files (
  id          uuid primary key default gen_random_uuid(),
  client_id   uuid not null references public.clients (id) on delete cascade,
  name        text not null,
  path        text not null unique,
  size_bytes  bigint,
  mime_type   text,
  uploaded_by uuid references public.profiles (id) on delete set null,
  created_at  timestamptz not null default now()
);

comment on table public.client_files is
  'Arquivos centralizados por cliente (metadados; binário no bucket client-files do Storage).';

create index if not exists idx_client_files_client_id
  on public.client_files (client_id);

alter table public.client_files enable row level security;

drop policy if exists "client_files_all_authenticated" on public.client_files;
create policy "client_files_all_authenticated"
  on public.client_files for all
  to authenticated
  using (true)
  with check (true);

-- -------------------------------------------------------------
-- 2. Bucket de armazenamento (privado)
-- -------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('client-files', 'client-files', false)
on conflict (id) do nothing;

-- -------------------------------------------------------------
-- 3. Policies do Storage para o bucket client-files
--    (time pequeno e confiável: qualquer usuário autenticado acessa)
-- -------------------------------------------------------------
drop policy if exists "client_files_objects_select" on storage.objects;
create policy "client_files_objects_select"
  on storage.objects for select
  to authenticated
  using (bucket_id = 'client-files');

drop policy if exists "client_files_objects_insert" on storage.objects;
create policy "client_files_objects_insert"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'client-files');

drop policy if exists "client_files_objects_update" on storage.objects;
create policy "client_files_objects_update"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'client-files')
  with check (bucket_id = 'client-files');

drop policy if exists "client_files_objects_delete" on storage.objects;
create policy "client_files_objects_delete"
  on storage.objects for delete
  to authenticated
  using (bucket_id = 'client-files');


-- =============================================================
-- [14/33] 20260725120000_client_onboarding_reports.sql
-- =============================================================

-- =============================================================
-- Onboard (DNA) e Relatórios do cliente
--
-- - client_onboarding: 1 linha por cliente com o "DNA" (informações
--   principais + direção do conteúdo). Guardado como JSONB para o formulário
--   poder evoluir sem novas migrações.
-- - client_reports: relatórios mensais/quinzenais enviados pela Vitória
--   (arquivo no bucket client-files) + metadados para visualização.
--
-- Idempotente.
-- =============================================================

-- -------------------------------------------------------------
-- 1. Onboarding (DNA do cliente)
-- -------------------------------------------------------------
create table if not exists public.client_onboarding (
  client_id  uuid primary key references public.clients (id) on delete cascade,
  data       jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

comment on table public.client_onboarding is
  'DNA / onboarding do cliente (informações principais e direção do conteúdo).';

alter table public.client_onboarding enable row level security;

drop policy if exists "client_onboarding_all_authenticated" on public.client_onboarding;
create policy "client_onboarding_all_authenticated"
  on public.client_onboarding for all
  to authenticated
  using (true)
  with check (true);

drop trigger if exists trg_client_onboarding_updated_at on public.client_onboarding;
create trigger trg_client_onboarding_updated_at
  before update on public.client_onboarding
  for each row execute function public.set_updated_at();

-- -------------------------------------------------------------
-- 2. Relatórios do cliente
-- -------------------------------------------------------------
create table if not exists public.client_reports (
  id              uuid primary key default gen_random_uuid(),
  client_id       uuid not null references public.clients (id) on delete cascade,
  reference_month text,
  title           text,
  path            text,
  file_name       text,
  size_bytes      bigint,
  mime_type       text,
  notes           text,
  uploaded_by     uuid references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now()
);

comment on table public.client_reports is
  'Relatórios (mensais/quinzenais) por cliente. Arquivo no bucket client-files.';

create index if not exists idx_client_reports_client_id
  on public.client_reports (client_id);

alter table public.client_reports enable row level security;

drop policy if exists "client_reports_all_authenticated" on public.client_reports;
create policy "client_reports_all_authenticated"
  on public.client_reports for all
  to authenticated
  using (true)
  with check (true);

-- Reaproveita o bucket "client-files" (criado na migração de arquivos). Se
-- ainda não existir, cria aqui também (idempotente).
insert into storage.buckets (id, name, public)
values ('client-files', 'client-files', false)
on conflict (id) do nothing;


-- =============================================================
-- [15/33] 20260726120000_client_diagnostics.sql
-- =============================================================

-- =============================================================
-- Diagnóstico do cliente
--
-- O diagnóstico é a análise profunda (Instagram, concorrência, plano) feita
-- no início/pontualmente, diferente do relatório recorrente. É guardado
-- como HTML (documento visual, auto-contido) e renderizado dentro da ficha
-- do cliente para nunca se perder.
--
-- Idempotente.
-- =============================================================

create table if not exists public.client_diagnostics (
  id          uuid primary key default gen_random_uuid(),
  client_id   uuid not null references public.clients (id) on delete cascade,
  title       text,
  html        text not null,
  created_at  timestamptz not null default now(),
  uploaded_by uuid references public.profiles (id) on delete set null
);

comment on table public.client_diagnostics is
  'Diagnósticos (HTML visual) por cliente: análise profunda, distinta do relatório.';

create index if not exists idx_client_diagnostics_client_id
  on public.client_diagnostics (client_id);

alter table public.client_diagnostics enable row level security;

drop policy if exists "client_diagnostics_all_authenticated" on public.client_diagnostics;
create policy "client_diagnostics_all_authenticated"
  on public.client_diagnostics for all
  to authenticated
  using (true)
  with check (true);


-- =============================================================
-- [16/33] 20260727120000_report_analysis.sql
-- =============================================================

-- =============================================================
-- Análise do relatório gerada por IA
--
-- Guarda o resumo "mastigado" (JSON) que a IA produz a partir do relatório,
-- para não reprocessar toda vez. Idempotente.
-- =============================================================

alter table public.client_reports
  add column if not exists analysis text;


-- =============================================================
-- [17/33] 20260908120000_financeiro.sql
-- =============================================================

-- =============================================================
-- Módulo Financeiro, fluxo de caixa da agência
--
-- Espelha a planilha "Fluxo de Caixa Imagine Labs 2026":
--   * cada mês tem um saldo inicial (= saldo final do mês anterior);
--   * lançamentos de RECEITA e DESPESA classificados por categoria;
--   * status "Pago" (realizado) ou "Pendente" (a receber / a pagar);
--   * resultado líquido = receitas - despesas realizadas;
--   * saldo final = saldo inicial + resultado líquido.
--
-- As mensalidades recorrentes (mesmo cliente, mesmo valor, todo mês)
-- viram REGRAS em financial_recurrences e geram lançamentos do mês
-- com um clique, em vez de serem redigitadas a cada aba.
--
-- Idempotente (pode ser reexecutada).
-- =============================================================

create extension if not exists pgcrypto;

-- -------------------------------------------------------------
-- 1. Tipos ENUM
-- -------------------------------------------------------------

-- Natureza do lançamento
do $$
begin
  if not exists (select 1 from pg_type where typname = 'financial_kind') then
    create type financial_kind as enum ('Receita', 'Despesa');
  end if;
end
$$;

-- Situação do lançamento (igual à coluna "Status" da planilha)
do $$
begin
  if not exists (select 1 from pg_type where typname = 'financial_status') then
    create type financial_status as enum ('Pago', 'Pendente');
  end if;
end
$$;

-- -------------------------------------------------------------
-- 2. Tabelas
-- -------------------------------------------------------------

-- 2.1 Configurações do módulo (linha única).
--     O saldo inicial é o caixa no primeiro mês da série; a partir dele
--     todos os meses seguintes são encadeados automaticamente.
create table if not exists public.financial_settings (
  id              boolean primary key default true check (id),
  opening_balance numeric(14, 2) not null default 0,
  opening_month   text not null default '2026-04', -- "YYYY-MM"
  updated_at      timestamptz not null default now()
);

insert into public.financial_settings (id)
values (true)
on conflict (id) do nothing;

-- 2.2 Categorias (as linhas de agrupamento do "Resumo Anual").
create table if not exists public.financial_categories (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  kind       financial_kind not null,
  sort_order integer not null default 0,
  active     boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (kind, name)
);

-- 2.3 Recorrências (mensalidades e custos fixos que se repetem todo mês).
create table if not exists public.financial_recurrences (
  id           uuid primary key default gen_random_uuid(),
  description  text not null,
  kind         financial_kind not null,
  category_id  uuid not null references public.financial_categories(id) on delete restrict,
  client_id    uuid references public.clients(id) on delete set null,
  amount       numeric(12, 2) not null check (amount >= 0),
  due_day      integer check (due_day between 1 and 31),
  start_month  text not null,  -- "YYYY-MM"
  end_month    text,           -- "YYYY-MM" (null = sem fim previsto)
  active       boolean not null default true,
  notes        text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

-- 2.4 Lançamentos (as linhas das abas mensais).
create table if not exists public.financial_entries (
  id              uuid primary key default gen_random_uuid(),
  reference_month text not null,  -- "YYYY-MM" (mês de competência)
  kind            financial_kind not null,
  category_id     uuid not null references public.financial_categories(id) on delete restrict,
  client_id       uuid references public.clients(id) on delete set null,
  description     text not null,
  amount          numeric(12, 2) not null check (amount >= 0),
  status          financial_status not null default 'Pendente',
  due_date        date,
  paid_date       date,
  payment_method  text,
  notes           text,
  -- Origem: preenchido quando o lançamento nasceu de uma recorrência.
  -- O par (recurrence_id, reference_month) é único para que "gerar o mês"
  -- possa ser clicado mais de uma vez sem duplicar nada.
  recurrence_id   uuid references public.financial_recurrences(id) on delete set null,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (recurrence_id, reference_month)
);

-- -------------------------------------------------------------
-- 3. Índices (consultas sempre partem do mês de competência)
-- -------------------------------------------------------------
create index if not exists idx_financial_entries_month
  on public.financial_entries (reference_month);
create index if not exists idx_financial_entries_month_kind
  on public.financial_entries (reference_month, kind);
create index if not exists idx_financial_entries_category
  on public.financial_entries (category_id);
create index if not exists idx_financial_entries_client
  on public.financial_entries (client_id);
create index if not exists idx_financial_entries_status
  on public.financial_entries (status);
create index if not exists idx_financial_recurrences_active
  on public.financial_recurrences (active);

-- -------------------------------------------------------------
-- 4. Triggers de updated_at (função criada na migration inicial)
-- -------------------------------------------------------------
drop trigger if exists trg_financial_settings_updated_at on public.financial_settings;
create trigger trg_financial_settings_updated_at
  before update on public.financial_settings
  for each row execute function public.set_updated_at();

drop trigger if exists trg_financial_categories_updated_at on public.financial_categories;
create trigger trg_financial_categories_updated_at
  before update on public.financial_categories
  for each row execute function public.set_updated_at();

drop trigger if exists trg_financial_recurrences_updated_at on public.financial_recurrences;
create trigger trg_financial_recurrences_updated_at
  before update on public.financial_recurrences
  for each row execute function public.set_updated_at();

drop trigger if exists trg_financial_entries_updated_at on public.financial_entries;
create trigger trg_financial_entries_updated_at
  before update on public.financial_entries
  for each row execute function public.set_updated_at();

-- -------------------------------------------------------------
-- 5. Row Level Security
-- (mesma filosofia das demais tabelas: dado compartilhado entre as sócias)
-- -------------------------------------------------------------
alter table public.financial_settings    enable row level security;
alter table public.financial_categories  enable row level security;
alter table public.financial_recurrences enable row level security;
alter table public.financial_entries     enable row level security;

drop policy if exists "financial_settings_all_authenticated" on public.financial_settings;
create policy "financial_settings_all_authenticated"
  on public.financial_settings for all
  to authenticated using (true) with check (true);

drop policy if exists "financial_categories_all_authenticated" on public.financial_categories;
create policy "financial_categories_all_authenticated"
  on public.financial_categories for all
  to authenticated using (true) with check (true);

drop policy if exists "financial_recurrences_all_authenticated" on public.financial_recurrences;
create policy "financial_recurrences_all_authenticated"
  on public.financial_recurrences for all
  to authenticated using (true) with check (true);

drop policy if exists "financial_entries_all_authenticated" on public.financial_entries;
create policy "financial_entries_all_authenticated"
  on public.financial_entries for all
  to authenticated using (true) with check (true);

-- -------------------------------------------------------------
-- 6. Categorias padrão (as mesmas linhas do "Resumo Anual" da planilha)
-- -------------------------------------------------------------
insert into public.financial_categories (name, kind, sort_order) values
  ('Mensalidades / clientes recorrentes', 'Receita', 10),
  ('Projetos avulsos',                    'Receita', 20),
  ('Produtos / cursos',                   'Receita', 30),
  ('Outras receitas',                     'Receita', 40),
  ('Pró-labore (sócias)',                 'Despesa', 10),
  ('Freelancers / colaboradores',         'Despesa', 20),
  ('Tráfego pago (gestão)',               'Despesa', 30),
  ('Telefone / internet',                 'Despesa', 40),
  ('Transporte / deslocamento',           'Despesa', 50),
  ('Contabilidade / MEI',                 'Despesa', 60),
  ('DAS - Simples Nacional',              'Despesa', 70),
  ('Equipamentos',                        'Despesa', 80),
  ('Assinaturas e ferramentas digitais',  'Despesa', 90),
  ('Outros custos operacionais',          'Despesa', 100)
on conflict (kind, name) do nothing;


-- =============================================================
-- [18/33] 20260921120000_comercial.sql
-- =============================================================

-- =============================================================
-- Comercial, funil de oportunidades e propostas
--
-- Fecha o ciclo que faltava: um lead entra pelo funil, recebe uma
-- proposta e, quando é ganho, VIRA CLIENTE E MENSALIDADE de uma vez,
-- sem ninguém redigitar nada no financeiro.
--
-- O que NÃO existe aqui, de propósito:
--
--   * Tabela de contratos. Um contrato é cliente + valor mensal +
--     vigência, e isso já é exatamente uma linha de
--     `financial_recurrences` (client_id, amount, start_month,
--     end_month). Criar outra tabela seria manter dois valores para
--     a mesma mensalidade. O "contrato vence em X dias" sai do
--     `end_month` da recorrência.
--   * Tabela de clientes do comercial. O cliente é `public.clients`,
--     o mesmo do sistema de demandas.
--
-- Idempotente.
-- =============================================================

create extension if not exists pgcrypto;

-- -------------------------------------------------------------
-- 1. Tipos ENUM
-- -------------------------------------------------------------

-- Etapas do funil. "Fechado" e "Perdido" encerram a oportunidade.
do $$
begin
  if not exists (select 1 from pg_type where typname = 'lead_stage') then
    create type lead_stage as enum (
      'Contato feito',
      'Diagnóstico',
      'Proposta enviada',
      'Negociação',
      'Fechado',
      'Perdido'
    );
  end if;
end
$$;

do $$
begin
  if not exists (select 1 from pg_type where typname = 'proposal_status') then
    create type proposal_status as enum (
      'Rascunho',
      'Enviada',
      'Aceita',
      'Recusada'
    );
  end if;
end
$$;

-- -------------------------------------------------------------
-- 2. Tabelas
-- -------------------------------------------------------------

-- 2.1 Oportunidades do funil.
create table if not exists public.commercial_leads (
  id                 uuid primary key default gen_random_uuid(),
  name               text not null,
  contact_name       text,
  contact_email      text,
  contact_phone      text,
  -- Como chegou até a agência (indicação, Instagram, etc).
  source             text,
  stage              lead_stage not null default 'Contato feito',
  -- Quanto se espera faturar por mês com este cliente.
  estimated_monthly  numeric(12, 2) not null default 0 check (estimated_monthly >= 0),
  notes              text,
  -- Preenchido quando o lead é ganho: aponta para o cliente criado.
  client_id          uuid references public.clients(id) on delete set null,
  -- Preenchido quando é perdido.
  lost_reason        text,
  -- Quando entrou na etapa atual, alimenta o "X dias parado".
  stage_changed_at   timestamptz not null default now(),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);

-- 2.2 Propostas enviadas a uma oportunidade.
--     Mais de uma por lead é normal (a segunda versão depois da
--     negociação), por isso é tabela e não campo.
create table if not exists public.commercial_proposals (
  id             uuid primary key default gen_random_uuid(),
  lead_id        uuid not null references public.commercial_leads(id) on delete cascade,
  status         proposal_status not null default 'Rascunho',
  -- Valor recorrente proposto; é ele que vira a mensalidade se aceita.
  monthly_amount numeric(12, 2) not null default 0 check (monthly_amount >= 0),
  -- Valor de entrada/setup, cobrado uma vez (opcional).
  setup_amount   numeric(12, 2) not null default 0 check (setup_amount >= 0),
  -- O que está incluso (ex.: "8 conteúdos/mês, 1 gravação").
  scope          text,
  -- Quantidade de conteúdos por mês, vira a meta do cliente.
  monthly_goal   integer check (monthly_goal is null or monthly_goal >= 0),
  sent_at        date,
  valid_until    date,
  notes          text,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

-- -------------------------------------------------------------
-- 3. Índices
-- -------------------------------------------------------------
create index if not exists idx_leads_stage on public.commercial_leads (stage);
create index if not exists idx_leads_client on public.commercial_leads (client_id);
create index if not exists idx_proposals_lead on public.commercial_proposals (lead_id);
create index if not exists idx_proposals_status on public.commercial_proposals (status);

-- -------------------------------------------------------------
-- 4. Triggers
-- -------------------------------------------------------------
drop trigger if exists trg_leads_updated_at on public.commercial_leads;
create trigger trg_leads_updated_at
  before update on public.commercial_leads
  for each row execute function public.set_updated_at();

drop trigger if exists trg_proposals_updated_at on public.commercial_proposals;
create trigger trg_proposals_updated_at
  before update on public.commercial_proposals
  for each row execute function public.set_updated_at();

-- 4.1 Carimba a data quando a etapa muda, é o relógio do "parado há
--     N dias". Fica no banco para valer mesmo se a etapa for mudada
--     fora da tela do funil.
create or replace function public.marcar_mudanca_etapa()
returns trigger
language plpgsql
as $$
begin
  if new.stage is distinct from old.stage then
    new.stage_changed_at = now();
  end if;
  return new;
end;
$$;

drop trigger if exists trg_leads_stage_changed on public.commercial_leads;
create trigger trg_leads_stage_changed
  before update on public.commercial_leads
  for each row execute function public.marcar_mudanca_etapa();

-- -------------------------------------------------------------
-- 5. Row Level Security (mesma filosofia das demais tabelas)
-- -------------------------------------------------------------
alter table public.commercial_leads     enable row level security;
alter table public.commercial_proposals enable row level security;

drop policy if exists "commercial_leads_all_authenticated" on public.commercial_leads;
create policy "commercial_leads_all_authenticated"
  on public.commercial_leads for all
  to authenticated using (true) with check (true);

drop policy if exists "commercial_proposals_all_authenticated" on public.commercial_proposals;
create policy "commercial_proposals_all_authenticated"
  on public.commercial_proposals for all
  to authenticated using (true) with check (true);


-- =============================================================
-- [19/33] 20260922120000_empresa.sql
-- =============================================================

-- =============================================================
-- Empresa, documentos e obrigações com prazo
--
-- Duas lacunas do sistema interno:
--
--   1. DOCUMENTOS. Contrato assinado, cartão CNPJ, alvará, nota fiscal.
--      Documento de CLIENTE já tem lugar (`client_files`), aqui só se
--      acrescenta o TIPO, para dar para achar "os contratos". Documento
--      da EMPRESA (que não é de nenhum cliente) ganha `company_files`.
--
--   2. OBRIGAÇÕES COM PRAZO PRÓPRIO. DAS e contabilidade já vêm do
--      financeiro, porque são despesas. Mas há prazo que não é despesa:
--      a declaração anual do Simples, a renovação do alvará. Essas
--      viram `company_obligations`, com a periodicidade, e cada período
--      cumprido é registrado em `obligation_completions`.
--
-- Idempotente.
-- =============================================================

create extension if not exists pgcrypto;

-- -------------------------------------------------------------
-- 1. Tipo do documento de cliente
--    Coluna nova em `client_files` em vez de tabela nova: o arquivo do
--    contrato do Kiku Sushi é um arquivo do Kiku Sushi, e continua
--    aparecendo na ficha dele. O tipo só torna possível filtrar.
-- -------------------------------------------------------------
alter table public.client_files
  add column if not exists kind text not null default 'Outro';

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'client_files_kind_check'
  ) then
    alter table public.client_files
      add constraint client_files_kind_check check (
        kind in ('Contrato', 'Proposta', 'Briefing', 'Referência', 'Arte', 'Nota fiscal', 'Outro')
      );
  end if;
end
$$;

create index if not exists idx_client_files_kind on public.client_files (kind);

-- -------------------------------------------------------------
-- 2. Documentos da empresa
--    Binário no bucket privado "company-files"; aqui só os metadados.
-- -------------------------------------------------------------
create table if not exists public.company_files (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  path        text not null unique,
  kind        text not null default 'Outro',
  size_bytes  bigint,
  mime_type   text,
  notes       text,
  uploaded_by uuid references public.profiles (id) on delete set null,
  created_at  timestamptz not null default now(),
  constraint company_files_kind_check check (
    kind in ('Contrato social', 'CNPJ', 'Alvará', 'Certidão', 'Imposto',
             'Contabilidade', 'Seguro', 'Outro')
  )
);

comment on table public.company_files is
  'Documentos da empresa (metadados; binário no bucket company-files do Storage).';

create index if not exists idx_company_files_kind on public.company_files (kind);

insert into storage.buckets (id, name, public)
values ('company-files', 'company-files', false)
on conflict (id) do nothing;

drop policy if exists "company_files_objects_select" on storage.objects;
create policy "company_files_objects_select"
  on storage.objects for select
  to authenticated using (bucket_id = 'company-files');

drop policy if exists "company_files_objects_insert" on storage.objects;
create policy "company_files_objects_insert"
  on storage.objects for insert
  to authenticated with check (bucket_id = 'company-files');

drop policy if exists "company_files_objects_delete" on storage.objects;
create policy "company_files_objects_delete"
  on storage.objects for delete
  to authenticated using (bucket_id = 'company-files');

-- -------------------------------------------------------------
-- 3. Obrigações com prazo próprio
-- -------------------------------------------------------------

-- Periodicidade da obrigação.
do $$
begin
  if not exists (select 1 from pg_type where typname = 'obligation_cadence') then
    create type obligation_cadence as enum ('Mensal', 'Trimestral', 'Anual', 'Única');
  end if;
end
$$;

create table if not exists public.company_obligations (
  id          uuid primary key default gen_random_uuid(),
  title       text not null,
  -- Qual área do sistema interno cuida disso ('contabil' ou 'administrativo').
  area        text not null default 'contabil',
  cadence     obligation_cadence not null default 'Mensal',
  -- Dia do vencimento (1-31). Dia que não existe no mês cai no último.
  due_day     integer check (due_day between 1 and 31),
  -- Mês do vencimento (1-12): usado por Anual e como âncora do Trimestral.
  due_month   integer check (due_month between 1 and 12),
  -- Data exata, só para a periodicidade "Única".
  due_date    date,
  -- Quantos dias antes o aviso deve aparecer no Início.
  alert_days  integer not null default 7 check (alert_days >= 0),
  notes       text,
  active      boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint company_obligations_area_check
    check (area in ('contabil', 'administrativo')),
  -- Coerência: "Única" exige data; as periódicas exigem dia.
  constraint company_obligations_prazo_check check (
    (cadence = 'Única' and due_date is not null)
    or (cadence <> 'Única' and due_day is not null)
  ),
  -- Anual precisa saber em qual mês.
  constraint company_obligations_anual_check check (
    cadence <> 'Anual' or due_month is not null
  )
);

comment on table public.company_obligations is
  'Prazos que não são despesa (declaração anual, alvará). Despesa com prazo vive no financeiro.';

create index if not exists idx_obligations_active on public.company_obligations (active);
create index if not exists idx_obligations_area on public.company_obligations (area);

-- 3.1 Cada período cumprido. A chave do período é texto porque varia com
--     a periodicidade: "2026-09" (mensal/trimestral), "2026" (anual),
--     "unica" (uma vez só).
create table if not exists public.obligation_completions (
  id            uuid primary key default gen_random_uuid(),
  obligation_id uuid not null references public.company_obligations(id) on delete cascade,
  period        text not null,
  completed_at  date not null default current_date,
  notes         text,
  created_at    timestamptz not null default now(),
  unique (obligation_id, period)
);

comment on table public.obligation_completions is
  'Um registro por período cumprido. A unicidade impede marcar duas vezes o mesmo período.';

create index if not exists idx_completions_obligation
  on public.obligation_completions (obligation_id);

-- -------------------------------------------------------------
-- 4. Triggers
-- -------------------------------------------------------------
drop trigger if exists trg_obligations_updated_at on public.company_obligations;
create trigger trg_obligations_updated_at
  before update on public.company_obligations
  for each row execute function public.set_updated_at();

-- -------------------------------------------------------------
-- 5. Row Level Security
-- -------------------------------------------------------------
alter table public.company_files            enable row level security;
alter table public.company_obligations      enable row level security;
alter table public.obligation_completions   enable row level security;

drop policy if exists "company_files_all_authenticated" on public.company_files;
create policy "company_files_all_authenticated"
  on public.company_files for all
  to authenticated using (true) with check (true);

drop policy if exists "company_obligations_all_authenticated" on public.company_obligations;
create policy "company_obligations_all_authenticated"
  on public.company_obligations for all
  to authenticated using (true) with check (true);

drop policy if exists "obligation_completions_all_authenticated" on public.obligation_completions;
create policy "obligation_completions_all_authenticated"
  on public.obligation_completions for all
  to authenticated using (true) with check (true);

-- -------------------------------------------------------------
-- 6. Obrigações que toda MEI/Simples tem (só se a tabela estiver vazia)
-- -------------------------------------------------------------
insert into public.company_obligations (title, area, cadence, due_day, due_month, alert_days, notes)
select * from (values
  ('Declaração anual do Simples (DEFIS)', 'contabil', 'Anual'::obligation_cadence, 31, 3, 30,
   'Prazo até 31 de março, referente ao ano anterior.'),
  ('Conferir DAS do mês com o contador', 'contabil', 'Mensal'::obligation_cadence, 15, null, 3,
   'Antes do vencimento dia 20.')
) as novas(title, area, cadence, due_day, due_month, alert_days, notes)
where not exists (select 1 from public.company_obligations);


-- =============================================================
-- [20/33] 20260923120000_pessoas.sql
-- =============================================================

-- =============================================================
-- Pessoas, quem trabalha na agência e quanto custa
--
-- Até aqui a área "Pessoas" era só um recorte do financeiro: mostrava
-- o total de pró-labore, mas não sabia QUEM. Esta migration cria o
-- cadastro das pessoas e liga cada pagamento a uma delas.
--
-- Por que uma tabela nova, se já existe `profiles`?
--   `profiles` é quem faz LOGIN no sistema (hoje, Fran e Vitória).
--   `team_members` é quem RECEBE dinheiro da agência, o que inclui
--   freelancers que nunca vão ter login. São coisas diferentes, e a
--   ligação opcional `profile_id` junta as duas quando é a mesma pessoa.
--
-- O quanto cada um custa continua saindo do financeiro: a coluna nova
-- em `financial_entries` só diz a quem aquele lançamento se refere.
--
-- Idempotente.
-- =============================================================

create extension if not exists pgcrypto;

-- -------------------------------------------------------------
-- 1. Tipo de vínculo
-- -------------------------------------------------------------
do $$
begin
  if not exists (select 1 from pg_type where typname = 'team_kind') then
    create type team_kind as enum ('Sócia', 'Freelancer', 'Prestador');
  end if;
end
$$;

-- -------------------------------------------------------------
-- 2. Cadastro de pessoas
-- -------------------------------------------------------------
create table if not exists public.team_members (
  id           uuid primary key default gen_random_uuid(),
  name         text not null,
  kind         team_kind not null default 'Freelancer',
  -- O que a pessoa faz (edição, design, tráfego...).
  role         text,
  -- Quem faz login no sistema, quando for a mesma pessoa.
  profile_id   uuid references public.profiles(id) on delete set null,
  -- Valor de referência: pró-labore mensal ou diária/cachê do freela.
  default_rate numeric(12, 2) check (default_rate is null or default_rate >= 0),
  contact      text,
  -- Chave PIX ou dado de pagamento. Não é segredo de sistema, é dado
  -- de cadastro, mas fica atrás do login como todo o resto.
  payment_info text,
  notes        text,
  active       boolean not null default true,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (name)
);

comment on table public.team_members is
  'Quem recebe dinheiro da agência. Diferente de profiles, que é quem faz login.';

create index if not exists idx_team_members_active on public.team_members (active);

-- -------------------------------------------------------------
-- 3. A quem o lançamento se refere
--    Nullable: lançamento de pessoas antigo (ou de outra natureza)
--    continua válido sem apontar para ninguém.
-- -------------------------------------------------------------
alter table public.financial_entries
  add column if not exists team_member_id uuid
  references public.team_members(id) on delete set null;

create index if not exists idx_financial_entries_team_member
  on public.financial_entries (team_member_id);

-- A recorrência do pró-labore também aponta para a pessoa, para que os
-- lançamentos gerados todo mês já nasçam com o dono certo.
alter table public.financial_recurrences
  add column if not exists team_member_id uuid
  references public.team_members(id) on delete set null;

-- -------------------------------------------------------------
-- 4. Triggers
-- -------------------------------------------------------------
drop trigger if exists trg_team_members_updated_at on public.team_members;
create trigger trg_team_members_updated_at
  before update on public.team_members
  for each row execute function public.set_updated_at();

-- -------------------------------------------------------------
-- 5. Row Level Security
-- -------------------------------------------------------------
alter table public.team_members enable row level security;

drop policy if exists "team_members_all_authenticated" on public.team_members;
create policy "team_members_all_authenticated"
  on public.team_members for all
  to authenticated using (true) with check (true);

-- -------------------------------------------------------------
-- 6. As duas sócias, e a ligação com o pró-labore que já existe
-- -------------------------------------------------------------
insert into public.team_members (name, kind, role)
select * from (values
  ('Fran',    'Sócia'::team_kind, 'Produção e financeiro'),
  ('Vitória', 'Sócia'::team_kind, 'Planejamento e comercial')
) as novas(name, kind, role)
where not exists (select 1 from public.team_members);

-- Liga o que já existe: "Pró-labore Fran" -> a pessoa Fran.
update public.financial_entries e
   set team_member_id = t.id
  from public.team_members t
 where e.team_member_id is null
   and e.description = 'Pró-labore ' || t.name;

update public.financial_recurrences r
   set team_member_id = t.id
  from public.team_members t
 where r.team_member_id is null
   and r.description = 'Pró-labore ' || t.name;


-- =============================================================
-- [21/33] 20260924120000_seguranca.sql
-- =============================================================

-- =============================================================
-- Segurança, só conta LIBERADA enxerga o sistema
--
-- O PROBLEMA QUE ISTO RESOLVE
--
-- A chave "anon" do Supabase é pública por natureza: ela vai no
-- JavaScript que o navegador baixa, e qualquer pessoa consegue lê-la.
-- Com ela, dá para chamar a API de cadastro do Supabase diretamente,
-- mesmo o sistema não tendo tela de cadastro nenhuma.
--
-- E o que acontecia depois: o trigger `handle_new_user` criava um
-- profile para o novo usuário, e as 23 policies com `using (true)`
-- liberavam TUDO para qualquer autenticado, fluxo de caixa, carteira
-- de clientes, contratos, chaves PIX, documentos da empresa.
--
-- Ou seja: um estranho que criasse conta lia (e escrevia) a empresa
-- inteira.
--
-- A SOLUÇÃO
--
-- Uma conta passa a valer só depois de LIBERADA por quem já está
-- dentro. `profiles.approved` começa em `false`, e todas as policies
-- passam a exigir que o usuário esteja liberado. Quem se cadastrar
-- sozinho continua criando um profile, mas não enxerga nada.
--
-- Isso é defesa em profundidade: mesmo que o cadastro fique aberto nas
-- configurações do Supabase, a conta nasce inerte.
--
-- Idempotente.
-- =============================================================

-- -------------------------------------------------------------
-- 1. A marca de conta liberada
-- -------------------------------------------------------------
alter table public.profiles
  add column if not exists approved boolean not null default false;

comment on column public.profiles.approved is
  'Conta liberada para usar o sistema. Nasce false; liberar é ato de quem já está dentro.';

-- Quem JÁ existe foi cadastrado à mão por vocês, então está liberado.
-- Roda uma vez só: depois disso, conta nova nasce bloqueada.
update public.profiles set approved = true where approved = false;

-- -------------------------------------------------------------
-- 2. A função que as policies consultam
--
--    `security definer` é essencial: a função lê `profiles` por fora
--    do RLS. Sem isso, uma policy de `profiles` que chamasse esta
--    função entraria em recursão infinita.
-- -------------------------------------------------------------
create or replace function public.usuario_aprovado()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and approved
  );
$$;

comment on function public.usuario_aprovado() is
  'A conta autenticada está liberada? Usada por todas as policies.';

revoke all on function public.usuario_aprovado() from public, anon;
grant execute on function public.usuario_aprovado() to authenticated;

-- -------------------------------------------------------------
-- 3. Ninguém se libera sozinho
--
--    O Supabase concede UPDATE na tabela inteira para `authenticated`.
--    Revogar coluna a coluna não adianta enquanto o grant de tabela
--    existir, então revoga-se a tabela e devolve-se só o que o app
--    realmente edita (o nome do perfil, em /configuracoes).
--
--    Sem isto, um usuário bloqueado se marcaria `approved = true`, ou
--    se promoveria a `admin`.
-- -------------------------------------------------------------
revoke update on public.profiles from authenticated, anon;
grant update (name, avatar_url) on public.profiles to authenticated;

-- Criar e apagar perfil é do trigger de signup, não do usuário.
revoke insert, delete on public.profiles from authenticated, anon;

-- -------------------------------------------------------------
-- 4. Policies: tudo passa a exigir conta liberada
-- -------------------------------------------------------------

-- 4.1 profiles, você sempre lê a si mesmo (senão nem a tela de
--     "conta não liberada" saberia seu nome); ver os colegas exige
--     estar liberado.
drop policy if exists "profiles_select_authenticated" on public.profiles;
-- Também o nome novo: sem este drop, rodar a migration duas vezes
-- falha com "policy already exists", e o guia de deploy manda rodar
-- de novo se algo parar no meio.
drop policy if exists "profiles_select_liberado" on public.profiles;
create policy "profiles_select_liberado"
  on public.profiles for select
  to authenticated
  using (id = auth.uid() or public.usuario_aprovado());

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
  on public.profiles for update
  to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

-- 4.2 As demais tabelas: acesso total para quem está liberado, nada
--     para quem não está.
do $$
declare
  t text;
  tabelas text[] := array[
    'clients', 'contents', 'comments',
    'plannings', 'client_files', 'client_onboarding',
    'client_reports', 'client_diagnostics',
    'financial_settings', 'financial_categories',
    'financial_recurrences', 'financial_entries',
    'commercial_leads', 'commercial_proposals',
    'company_files', 'company_obligations', 'obligation_completions',
    'team_members'
  ];
begin
  foreach t in array tabelas loop
    -- Só age sobre o que existe, para a migration não depender da ordem.
    if to_regclass('public.' || t) is null then
      continue;
    end if;

    execute format('alter table public.%I enable row level security', t);

    -- Derruba as policies antigas desta tabela, sejam quais forem.
    execute (
      select coalesce(string_agg(
        format('drop policy if exists %I on public.%I;', policyname, t), ' '), '')
      from pg_policies where schemaname = 'public' and tablename = t
    );

    execute format(
      'create policy %I on public.%I for all to authenticated '
      || 'using (public.usuario_aprovado()) with check (public.usuario_aprovado())',
      t || '_liberado', t);
  end loop;
end
$$;

-- 4.3 content_history é AUDITORIA: escreve e lê, nunca edita nem apaga.
--     Sem policy de update/delete, o banco nega os dois.
drop policy if exists "content_history_select_authenticated" on public.content_history;
drop policy if exists "content_history_insert_authenticated" on public.content_history;
drop policy if exists "content_history_liberado" on public.content_history;
drop policy if exists "content_history_select_liberado" on public.content_history;
drop policy if exists "content_history_insert_liberado" on public.content_history;

create policy "content_history_select_liberado"
  on public.content_history for select
  to authenticated
  using (public.usuario_aprovado());

create policy "content_history_insert_liberado"
  on public.content_history for insert
  to authenticated
  with check (public.usuario_aprovado());

-- 4.4 Integrações do Google continuam sendo de cada um, e agora
--     também exigem conta liberada.
drop policy if exists "google_accounts_own" on public.google_accounts;
create policy "google_accounts_own"
  on public.google_accounts for all
  to authenticated
  using (user_id = auth.uid() and public.usuario_aprovado())
  with check (user_id = auth.uid() and public.usuario_aprovado());

drop policy if exists "google_sync_own" on public.google_sync;
create policy "google_sync_own"
  on public.google_sync for all
  to authenticated
  using (user_id = auth.uid() and public.usuario_aprovado())
  with check (user_id = auth.uid() and public.usuario_aprovado());

drop policy if exists "planning_google_sync_own" on public.planning_google_sync;
create policy "planning_google_sync_own"
  on public.planning_google_sync for all
  to authenticated
  using (user_id = auth.uid() and public.usuario_aprovado())
  with check (user_id = auth.uid() and public.usuario_aprovado());

-- -------------------------------------------------------------
-- 5. Arquivos: os dois buckets também exigem conta liberada
--    (contratos, notas e documentos da empresa estão neles)
-- -------------------------------------------------------------
do $$
declare
  b text;
  buckets text[] := array['client-files', 'company-files'];
begin
  foreach b in array buckets loop
    execute format('drop policy if exists %I on storage.objects', b || '_select');
    execute format('drop policy if exists %I on storage.objects', b || '_insert');
    execute format('drop policy if exists %I on storage.objects', b || '_update');
    execute format('drop policy if exists %I on storage.objects', b || '_delete');

    execute format(
      'create policy %I on storage.objects for select to authenticated '
      || 'using (bucket_id = %L and public.usuario_aprovado())',
      b || '_select', b);
    execute format(
      'create policy %I on storage.objects for insert to authenticated '
      || 'with check (bucket_id = %L and public.usuario_aprovado())',
      b || '_insert', b);
    execute format(
      'create policy %I on storage.objects for delete to authenticated '
      || 'using (bucket_id = %L and public.usuario_aprovado())',
      b || '_delete', b);
  end loop;
end
$$;

-- As policies antigas dos buckets, que só olhavam o bucket_id.
drop policy if exists "client_files_objects_select" on storage.objects;
drop policy if exists "client_files_objects_insert" on storage.objects;
drop policy if exists "client_files_objects_update" on storage.objects;
drop policy if exists "client_files_objects_delete" on storage.objects;
drop policy if exists "company_files_objects_select" on storage.objects;
drop policy if exists "company_files_objects_insert" on storage.objects;
drop policy if exists "company_files_objects_delete" on storage.objects;

-- =============================================================
-- COMO LIBERAR UMA CONTA
--
--   update public.profiles set approved = true
--    where email = 'pessoa@exemplo.com';
--
-- E para ver quem está esperando:
--
--   select email, name, created_at from public.profiles
--    where not approved order by created_at;
-- =============================================================


-- =============================================================
-- [22/33] 20261011120000_pessoal.sql
-- =============================================================

-- =============================================================
-- Gastos pessoais, uma aba por pessoa, privada de verdade
--
-- O PEDIDO
--
-- "Quero que cada uma tenha uma aba própria para controlar os
--  próprios gastos, mas eu não vou ter acesso à dela e ela não vai
--  ter acesso à minha."
--
-- POR QUE ISTO É DIFERENTE DE TUDO O QUE EXISTE AQUI
--
-- Todas as outras tabelas do sistema interno têm a mesma policy:
-- `using (public.usuario_aprovado())`. Isso é correto para a EMPRESA
--, as duas sócias precisam ver o mesmo caixa, a mesma carteira, os
-- mesmos contratos. Mas é exatamente o que NÃO pode valer aqui.
--
-- Então estas duas tabelas seguem o padrão das `google_*`:
-- `user_id = auth.uid()`. Cada linha pertence a um login, e o banco
--, não a tela, é quem garante que a outra pessoa não a vê. Mesmo
-- que alguém chame a API do Supabase direto, por fora do sistema,
-- com a chave anon que é pública: o Postgres devolve zero linhas.
--
-- Três camadas, todas no banco:
--   1. `default auth.uid()`, a linha nasce sua, sem o app precisar
--      informar nada;
--   2. `using (user_id = auth.uid())`, você só LÊ o que é seu;
--   3. `with check (user_id = auth.uid())`, você não consegue
--      GRAVAR uma linha no nome de outra pessoa, nem transferir uma
--      linha sua para ela.
--
-- E continua valendo o `usuario_aprovado()`: conta não liberada não
-- vê nem os próprios gastos.
--
-- O LIMITE HONESTO DESTA PROTEÇÃO
--
-- Ela vale para quem entra pelo sistema, com login. Quem tem acesso
-- ao PAINEL do Supabase (ou à chave `service_role`) passa por cima
-- de qualquer RLS, é o dono do banco. Como as duas sócias dividem
-- o mesmo projeto Supabase, as duas são donas do banco. Privacidade
-- aqui é entre as telas, não contra o administrador.
--
-- Idempotente.
-- =============================================================

-- -------------------------------------------------------------
-- 1. O plano fixo de cada uma (aluguel, academia, assinaturas)
--
--    Mesma ideia das recorrências da empresa: cadastra uma vez,
--    vira lançamento de qualquer mês com um clique.
-- -------------------------------------------------------------
create table if not exists public.personal_recurrences (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null default auth.uid()
                 references auth.users(id) on delete cascade,
  kind         financial_kind not null default 'Despesa',
  category     text not null,
  description  text not null,
  amount       numeric(12, 2) not null check (amount >= 0),
  -- Dia do vencimento (1..31). O dia 31 em fevereiro cai no último dia.
  due_day      smallint check (due_day between 1 and 31),
  start_month  text not null,            -- "YYYY-MM"
  end_month    text,                     -- "YYYY-MM" ou null (sem fim)
  active       boolean not null default true,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

-- -------------------------------------------------------------
-- 2. Os lançamentos do mês
-- -------------------------------------------------------------
create table if not exists public.personal_entries (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null default auth.uid()
                    references auth.users(id) on delete cascade,
  reference_month text not null,          -- "YYYY-MM"
  kind            financial_kind not null default 'Despesa',
  category        text not null,
  description     text not null,
  amount          numeric(12, 2) not null check (amount >= 0),
  entry_date      date,
  -- Diferente da empresa: aqui o normal é lançar o que JÁ aconteceu,
  -- então nasce pago. Desmarcar é para a conta que ainda vai vencer.
  paid            boolean not null default true,
  notes           text,
  -- Origem, quando nasceu do plano fixo. O par com o mês é único,
  -- então "gerar os fixos" pode ser clicado à vontade sem duplicar.
  recurrence_id   uuid references public.personal_recurrences(id) on delete set null,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (recurrence_id, reference_month)
);

comment on table public.personal_entries is
  'Gastos e receitas pessoais. PRIVADO por user_id: nunca compartilhado.';
comment on table public.personal_recurrences is
  'Contas fixas pessoais. PRIVADO por user_id: nunca compartilhado.';

-- -------------------------------------------------------------
-- 3. Índices, a consulta sempre parte de (quem, qual mês)
-- -------------------------------------------------------------
create index if not exists idx_personal_entries_user_month
  on public.personal_entries (user_id, reference_month);
create index if not exists idx_personal_recurrences_user_active
  on public.personal_recurrences (user_id, active);

-- -------------------------------------------------------------
-- 4. updated_at (função da migration inicial)
-- -------------------------------------------------------------
drop trigger if exists trg_personal_entries_updated_at on public.personal_entries;
create trigger trg_personal_entries_updated_at
  before update on public.personal_entries
  for each row execute function public.set_updated_at();

drop trigger if exists trg_personal_recurrences_updated_at on public.personal_recurrences;
create trigger trg_personal_recurrences_updated_at
  before update on public.personal_recurrences
  for each row execute function public.set_updated_at();

-- -------------------------------------------------------------
-- 5. RLS, o coração deste arquivo
-- -------------------------------------------------------------
alter table public.personal_entries enable row level security;
alter table public.personal_recurrences enable row level security;

drop policy if exists "personal_entries_own" on public.personal_entries;
create policy "personal_entries_own"
  on public.personal_entries for all
  to authenticated
  using (user_id = auth.uid() and public.usuario_aprovado())
  with check (user_id = auth.uid() and public.usuario_aprovado());

drop policy if exists "personal_recurrences_own" on public.personal_recurrences;
create policy "personal_recurrences_own"
  on public.personal_recurrences for all
  to authenticated
  using (user_id = auth.uid() and public.usuario_aprovado())
  with check (user_id = auth.uid() and public.usuario_aprovado());

-- Ninguém anônimo chega aqui.
revoke all on public.personal_entries from anon;
revoke all on public.personal_recurrences from anon;

-- -------------------------------------------------------------
-- 6. Quem sou eu na equipe
--
--    `team_members.profile_id` já existia (migration de Pessoas) mas
--    nunca era preenchido. Preencher permite a aba pessoal mostrar
--    "você recebeu X de pró-labore neste mês" lendo o financeiro da
--    empresa, em vez de a pessoa redigitar o próprio salário.
--
--    A função deixa alguém se identificar, só a si mesma, e só numa
--    pessoa que ainda não tem dono. Reivindicar a pessoa da outra
--    sócia é bloqueado.
-- -------------------------------------------------------------
create or replace function public.vincular_me_a_pessoa(pessoa uuid)
returns void
language plpgsql
security invoker
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Sem sessão.';
  end if;

  if not public.usuario_aprovado() then
    raise exception 'Conta não liberada.';
  end if;

  -- Solta o vínculo anterior desta conta (trocar de pessoa é permitido).
  update public.team_members
     set profile_id = null
   where profile_id = auth.uid()
     and id <> pessoa;

  update public.team_members
     set profile_id = auth.uid()
   where id = pessoa
     and (profile_id is null or profile_id = auth.uid());

  if not found then
    raise exception 'Essa pessoa já está ligada a outro login.';
  end if;
end;
$$;

revoke all on function public.vincular_me_a_pessoa(uuid) from anon;
grant execute on function public.vincular_me_a_pessoa(uuid) to authenticated;


-- =============================================================
-- [23/33] 20261109120000_prospeccao.sql
-- =============================================================

-- =============================================================
-- Prospecção, de onde vem cada oportunidade
--
-- A Vitória trabalha a captação por CANAL (social selling,
-- indicação, eventos, parcerias). Até aqui o funil sabia em que
-- etapa cada oportunidade está, mas não de onde ela veio, então
-- não dava para responder a única pergunta que decide onde investir
-- tempo: "qual canal realmente vira cliente?".
--
-- Uma coluna resolve. Nada de tabela nova: canal é um atributo da
-- oportunidade, não uma entidade.
--
-- Idempotente.
-- =============================================================

do $$
begin
  if not exists (select 1 from pg_type where typname = 'lead_channel') then
    create type lead_channel as enum (
      'Social selling',
      'Indicação',
      'Evento',
      'Parceria',
      'Outro'
    );
  end if;
end
$$;

alter table public.commercial_leads
  add column if not exists channel lead_channel not null default 'Outro';

comment on column public.commercial_leads.channel is
  'Canal de prospecção de onde a oportunidade veio.';

-- A consulta da tela de prospecção parte sempre de (canal, etapa).
create index if not exists idx_commercial_leads_channel
  on public.commercial_leads (channel, stage);

-- -------------------------------------------------------------
-- 2. Até onde a oportunidade chegou
--
-- O funil precisa responder "de 40 contatos, quantos chegaram à
-- proposta?". Só com a etapa ATUAL isso é impossível: uma
-- oportunidade perdida na negociação vira "Perdido" e some do funil
-- inteiro, como se nunca tivesse passado por lugar nenhum. O funil
-- ficaria otimista justamente onde dói.
--
-- `max_stage` guarda a etapa mais avançada já alcançada. O gatilho
-- que já existia (marcar_mudanca_etapa) passa a mantê-la: ela só
-- anda para a frente, nunca para trás.
--
-- 'Fechado' e 'Perdido' não são "mais avançados" que 'Negociação'
-- para este fim, são as saídas. Fechado avança (é o fim bom do
-- funil); Perdido não mexe, preservando o último degrau real.
-- -------------------------------------------------------------
alter table public.commercial_leads
  add column if not exists max_stage lead_stage not null default 'Contato feito';

comment on column public.commercial_leads.max_stage is
  'Etapa mais avançada já alcançada. Só avança. Alimenta o funil acumulado.';

create or replace function public.posicao_da_etapa(e lead_stage)
returns int
language sql
immutable
as $$
  /* Compara e::text, e não o enum direto, de propósito.
     Rótulo de enum some quando uma migration posterior renomeia a
     etapa, e aí recompilar esta função num banco já migrado quebra
     com "invalid input value for enum lead_stage". Texto é texto em
     qualquer versão do enum. */
  select case e::text
    when 'Contato feito'    then 1
    when 'Diagnóstico'      then 2
    when 'Proposta enviada' then 3
    when 'Negociação'       then 4
    when 'Fechado'          then 5
    else 0                                  -- Perdido: não é degrau
  end;
$$;

create or replace function public.marcar_mudanca_etapa()
returns trigger
language plpgsql
as $$
begin
  if new.stage is distinct from old.stage then
    new.stage_changed_at = now();
  end if;

  -- max_stage só anda para a frente.
  if public.posicao_da_etapa(new.stage)
     > public.posicao_da_etapa(new.max_stage) then
    new.max_stage = new.stage;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_leads_stage_changed on public.commercial_leads;
create trigger trg_leads_stage_changed
  before update on public.commercial_leads
  for each row execute function public.marcar_mudanca_etapa();

-- Na inserção, a etapa inicial já é a máxima.
create or replace function public.definir_etapa_maxima_inicial()
returns trigger
language plpgsql
as $$
begin
  if public.posicao_da_etapa(new.stage) > 0 then
    new.max_stage = new.stage;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_leads_max_stage_insert on public.commercial_leads;
create trigger trg_leads_max_stage_insert
  before insert on public.commercial_leads
  for each row execute function public.definir_etapa_maxima_inicial();

-- Para as oportunidades que já existem: a etapa atual é o que se sabe.
update public.commercial_leads
   set max_stage = stage
 where public.posicao_da_etapa(stage) > public.posicao_da_etapa(max_stage);

-- -------------------------------------------------------------
-- 3. Aproveita o que já estava escrito em `source`
--
-- Antes desta migration o único registro de origem era `source`, um
-- texto escolhido numa lista ("Indicação", "Instagram", "Evento"...).
-- Em vez de jogar fora, mapeia para o canal e deixa o texto original
-- no lugar, ele passa a ser o detalhe ("quem indicou", "qual
-- evento"), que o canal não guarda.
-- -------------------------------------------------------------
update public.commercial_leads
   set channel = case
         when source ilike 'indica%'                      then 'Indicação'
         when source ilike 'evento%'                      then 'Evento'
         when source ilike 'instagram%'
           or source ilike 'prospec%'                     then 'Social selling'
         when source ilike 'parceri%'                     then 'Parceria'
         else 'Outro'
       end::lead_channel
 where channel = 'Outro'
   and source is not null;


-- =============================================================
-- [24/33] 20261109130000_contratos.sql
-- =============================================================

-- =============================================================
-- Contratos de cliente, a entidade que faltava
--
-- O ERRO QUE ISTO CORRIGE
--
-- Até aqui, "contrato" era duas coisas espalhadas e nenhuma delas
-- era um contrato:
--
--   1. o ARQUIVO assinado, um `client_files` marcado como 'Contrato';
--   2. o VALOR, uma linha de `financial_recurrences`.
--
-- Ou seja: o sistema sabia quanto o cliente paga e tinha o PDF, mas
-- não sabia desde quando ele é cliente, até quando o contrato vale, o
-- que está no escopo, nem quando reajustar. A Fran pediu exatamente
-- isso: "cada cliente tem o seu contrato, o seu tempo de contrato, os
-- seus dados, que às vezes a gente precisa acessar rápido".
--
-- Eu tinha feito contrato = recorrência para não duplicar dado. Foi
-- troca errada: economizou uma tabela e custou a informação toda.
--
-- COMO FICA
--
-- O contrato é a entidade; a recorrência é a COBRANÇA que ele gera.
-- `recurrence_id` liga as duas, e continua existindo um valor só:
-- quem manda no quanto é o contrato, e a recorrência é o braço dele
-- dentro do financeiro.
--
-- Idempotente.
-- =============================================================

do $$
begin
  if not exists (select 1 from pg_type where typname = 'contract_status') then
    create type contract_status as enum ('Ativo', 'Pausado', 'Encerrado');
  end if;
end
$$;

create table if not exists public.client_contracts (
  id             uuid primary key default gen_random_uuid(),
  client_id      uuid not null references public.clients(id) on delete cascade,
  status         contract_status not null default 'Ativo',
  -- Quanto o cliente paga por mês, por este contrato.
  monthly_amount numeric(12, 2) not null default 0 check (monthly_amount >= 0),
  -- O que está incluído. Texto livre de propósito: escopo de agência
  -- não cabe em lista fechada, e engessar aqui só faria escrever
  -- "outros" o tempo todo.
  scope          text,
  start_date     date not null,
  -- Null = sem data de fim combinada (vigência indeterminada).
  end_date       date,
  -- Índice de reajuste, quando houver: 'IPCA', 'IGP-M'...
  readjust_index text,
  -- Quando foi reajustado pela última vez. Null = nunca.
  last_readjust  date,
  signed_at      date,
  notes          text,
  -- A cobrança que este contrato gera no financeiro.
  recurrence_id  uuid references public.financial_recurrences(id) on delete set null,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  check (end_date is null or end_date >= start_date)
);

comment on table public.client_contracts is
  'Contrato do cliente: vigência, escopo e reajuste. A cobrança que ele gera vive em financial_recurrences.';

create index if not exists idx_client_contracts_client
  on public.client_contracts (client_id);
create index if not exists idx_client_contracts_status
  on public.client_contracts (status, end_date);

drop trigger if exists trg_client_contracts_updated_at on public.client_contracts;
create trigger trg_client_contracts_updated_at
  before update on public.client_contracts
  for each row execute function public.set_updated_at();

-- Dado da empresa: as duas sócias veem o mesmo, desde que liberadas.
alter table public.client_contracts enable row level security;

drop policy if exists "client_contracts_liberado" on public.client_contracts;
create policy "client_contracts_liberado"
  on public.client_contracts for all
  to authenticated
  using (public.usuario_aprovado())
  with check (public.usuario_aprovado());

revoke all on public.client_contracts from anon;

-- -------------------------------------------------------------
-- Aproveita o que já existe
--
-- Cada mensalidade ativa no financeiro vira um contrato, com o valor
-- e o início que ela já tinha. Vigência, escopo e reajuste ficam em
-- branco, para serem preenchidos uma vez, por cliente. É melhor do
-- que começar do zero: o valor e a data de início já estão certos.
-- -------------------------------------------------------------
insert into public.client_contracts
  (client_id, status, monthly_amount, start_date, end_date, recurrence_id)
select r.client_id,
       'Ativo',
       r.amount,
       (r.start_month || '-01')::date,
       case when r.end_month is null then null
            else (date_trunc('month', (r.end_month || '-01')::date)
                  + interval '1 month - 1 day')::date end,
       r.id
  from public.financial_recurrences r
 where r.kind = 'Receita'
   and r.active
   and r.client_id is not null
   and not exists (
     select 1 from public.client_contracts c where c.recurrence_id = r.id
   );


-- =============================================================
-- [25/33] 20261126100000_colunas_novas.sql
-- =============================================================

-- =============================================================
-- AS COLUNAS NOVAS, isto roda ANTES de tudo
--
-- Por que existe este arquivo: o ATUALIZAR.sql quebrou na máquina da
-- Fran com "column r.vencimento_meses does not exist". A coluna era
-- criada no quinto bloco e usada no segundo.
--
-- Aqui ficam todas as colunas que o sistema passou a precisar, no
-- começo da fila. `add column if not exists` é seguro de repetir e
-- não mexe em nada que já exista.
-- =============================================================

-- Quantos meses depois da competência a conta vence. +1 é o normal
-- ("as contas de outubro eu fecho em novembro"); -1 é quem paga
-- antecipado (o Studio Bambu paga novembro no dia 25 de outubro).
alter table public.financial_recurrences
  add column if not exists vencimento_meses smallint not null default 1;

comment on column public.financial_recurrences.vencimento_meses is
  'Quantos meses depois da competência a conta vence. +1 é o normal; -1 é quem paga antecipado (Studio Bambu).';

-- Meta de faturamento do ano, em reais. Null = sem meta.
alter table public.financial_settings
  add column if not exists annual_revenue_goal numeric(14, 2);

comment on column public.financial_settings.annual_revenue_goal is
  'Meta de faturamento do ano, em reais. Null = sem meta.';


-- =============================================================
-- [26/33] 20261126101000_meta_de_faturamento.sql
-- =============================================================

-- =============================================================
-- META DE FATURAMENTO DO ANO
--
-- Guarda quanto a Favie quer faturar no ano. Fica em branco até
-- alguém preencher em Financeiro > Configurações, e então aparece
-- no Dashboard: quanto já veio, quanto falta e quanto por mês.
--
--   Supabase > SQL Editor > New query > colar > Run.
--
-- Pode rodar quantas vezes quiser.
-- =============================================================

alter table public.financial_settings
  add column if not exists annual_revenue_goal numeric(14, 2);

comment on column public.financial_settings.annual_revenue_goal is
  'Meta de faturamento do ano, em reais. Null = sem meta.';


-- =============================================================
-- [27/33] 20261126102000_funil_da_reuniao.sql
-- =============================================================

-- -------------------------------------------------------------
-- O funil como a agência vende de verdade
--
-- A Fran: "não faz sentido a gente ter um diagnóstico e proposta e
-- não ter a reunião marcada, porque a gente não envia a proposta, a
-- gente já apresenta a proposta na primeira reunião. O diagnóstico a
-- gente faz justamente antes de encontrar o cliente."
--
-- Então o funil era este, e estava errado no meio:
--
--   Contato feito -> Diagnóstico -> Proposta ENVIADA -> Negociação
--
-- e passa a ser:
--
--   Contato feito -> Diagnóstico -> Reunião marcada
--                 -> Proposta APRESENTADA -> Negociação -> Fechado
--
-- "Reunião marcada" é o degrau que faltava: dá para ver quem tem
-- reunião combinada que ainda não aconteceu, separado de quem já viu
-- a proposta. E "enviada" sai do vocabulário: a proposta é
-- apresentada na reunião, não mandada depois.
--
-- Também entra "Tráfego pago" na lista de canais, faltava, e é por
-- onde parte dos clientes chega.
--
-- NADA SE PERDE: as oportunidades que estavam em "Proposta enviada"
-- continuam onde estavam, com o nome novo (é renomear o valor do
-- enum, não trocar de valor).
-- -------------------------------------------------------------

-- 1. O degrau novo, no lugar certo da ordem.
alter type lead_stage add value if not exists 'Reunião marcada'
  before 'Proposta enviada';

-- 2. "Proposta enviada" vira "Proposta apresentada".
--    `rename value` não é idempotente, então pergunta antes.
do $$
begin
  if exists (
    select 1 from pg_enum e join pg_type t on t.oid = e.enumtypid
     where t.typname = 'lead_stage' and e.enumlabel = 'Proposta enviada'
  ) then
    alter type lead_stage rename value 'Proposta enviada' to 'Proposta apresentada';
  end if;
end
$$;

-- 3. A proposta também não é mais "Enviada": é "Apresentada".
do $$
begin
  if exists (
    select 1 from pg_enum e join pg_type t on t.oid = e.enumtypid
     where t.typname = 'proposal_status' and e.enumlabel = 'Enviada'
  ) then
    alter type proposal_status rename value 'Enviada' to 'Apresentada';
  end if;
end
$$;

-- 4. O canal que faltava.
alter type lead_channel add value if not exists 'Tráfego pago' after 'Social selling';

-- 5. A posição de cada etapa, com o degrau novo.
--
--    Compara `e::text`, e não o literal do enum, de propósito: um
--    valor recém-criado por `add value` não pode ser resolvido como
--    literal na mesma transação, e o SQL Editor do Supabase roda
--    tudo numa transação só. Em texto, funciona na primeira passada.
create or replace function public.posicao_da_etapa(e lead_stage)
returns int
language sql
immutable
as $$
  select case e::text
    when 'Contato feito'        then 1
    when 'Diagnóstico'          then 2
    when 'Reunião marcada'      then 3
    when 'Proposta apresentada' then 4
    when 'Negociação'           then 5
    when 'Fechado'              then 6
    else 0                                  -- Perdido: não é degrau
  end;
$$;

-- 6. A data da reunião.
--
--    "Reunião marcada" sem data é só uma palavra: não dá para saber
--    quem tem reunião esta semana nem quem tem reunião que já passou
--    e ninguém mexeu.
alter table public.commercial_leads
  add column if not exists meeting_at timestamptz;

comment on column public.commercial_leads.meeting_at is
  'Quando é a reunião de apresentação. Usado na etapa "Reunião marcada".';


-- =============================================================
-- [28/33] 20261126103000_comercial_historico_e_atividades.sql
-- =============================================================

-- -------------------------------------------------------------
-- O comercial ganha MEMÓRIA e AGENDA
--
-- Vem do raio-X do Zoho CRM que a Vitória fez. Duas lições de lá:
--
--   "Datas gravadas desde o primeiro dia. Data de criação, data de
--    cada mudança de etapa e última atividade são o que permite
--    calcular tempo de ciclo e conversão depois."
--
--   "Atividade é tudo o que alguém precisa fazer com um cliente, e
--    toda atividade fica presa a um registro. O que não pode faltar é
--    o vínculo com o cliente e o alerta de atraso."
--
-- O sistema guardava só `stage_changed_at`: QUANDO entrou na etapa de
-- agora. Tudo antes disso era jogado fora a cada movimento, então não
-- havia como responder "quanto tempo leva do primeiro contato ao
-- sim?", que é a conta que diz se o comercial está melhorando.
-- -------------------------------------------------------------

-- 1. HISTÓRICO DE ETAPAS -------------------------------------------
create table if not exists public.commercial_stage_history (
  id          uuid primary key default gen_random_uuid(),
  lead_id     uuid not null references public.commercial_leads(id) on delete cascade,
  -- Nula na primeira linha: a oportunidade nasceu nesta etapa.
  de          lead_stage,
  para        lead_stage not null,
  em          timestamptz not null default now(),
  created_at  timestamptz not null default now()
);

comment on table public.commercial_stage_history is
  'Cada mudança de etapa de uma oportunidade, com data. É o que permite medir tempo de ciclo.';

create index if not exists idx_stage_history_lead
  on public.commercial_stage_history (lead_id, em);

-- O gatilho que já marcava `stage_changed_at` passa a gravar a linha.
create or replace function public.marcar_mudanca_etapa()
returns trigger
language plpgsql
as $$
begin
  if new.stage is distinct from old.stage then
    new.stage_changed_at = now();
    insert into public.commercial_stage_history (lead_id, de, para, em)
    values (new.id, old.stage, new.stage, now());
  end if;
  return new;
end;
$$;

drop trigger if exists trg_leads_stage_changed on public.commercial_leads;
create trigger trg_leads_stage_changed
  before update on public.commercial_leads
  for each row execute function public.marcar_mudanca_etapa();

-- E a primeira linha, de quando a oportunidade nasce.
create or replace function public.nascer_na_etapa()
returns trigger
language plpgsql
as $$
begin
  insert into public.commercial_stage_history (lead_id, de, para, em)
  values (new.id, null, new.stage, coalesce(new.created_at, now()));
  return new;
end;
$$;

drop trigger if exists trg_leads_nasceu on public.commercial_leads;
create trigger trg_leads_nasceu
  after insert on public.commercial_leads
  for each row execute function public.nascer_na_etapa();

-- As oportunidades que já existiam ganham a linha de nascimento, para
-- a linha do tempo não começar no vazio. Só quem ainda não tem.
insert into public.commercial_stage_history (lead_id, de, para, em)
select l.id, null, l.stage, coalesce(l.created_at, now())
  from public.commercial_leads l
 where not exists (
   select 1 from public.commercial_stage_history h where h.lead_id = l.id
 );

-- 2. ATIVIDADES ----------------------------------------------------
do $$
begin
  if not exists (select 1 from pg_type where typname = 'activity_kind') then
    create type activity_kind as enum (
      'Tarefa',
      'Reunião',
      'Ligação',
      'WhatsApp'
    );
  end if;
end
$$;

create table if not exists public.commercial_activities (
  id           uuid primary key default gen_random_uuid(),
  kind         activity_kind not null default 'Tarefa',
  subject      text not null,
  -- A atividade se prende a uma oportunidade OU a um cliente. Uma das
  -- duas, nunca nenhuma: atividade solta não aparece em ficha nenhuma
  -- e vira lista de recado sem dono.
  lead_id      uuid references public.commercial_leads(id) on delete cascade,
  client_id    uuid references public.clients(id) on delete cascade,
  due_at       timestamptz,
  done_at      timestamptz,
  notes        text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  constraint commercial_activities_tem_dono
    check (lead_id is not null or client_id is not null)
);

comment on table public.commercial_activities is
  'Tarefas, reuniões, ligações e WhatsApp presos a uma oportunidade ou a um cliente.';

create index if not exists idx_atividades_abertas
  on public.commercial_activities (due_at)
  where done_at is null;

create index if not exists idx_atividades_lead
  on public.commercial_activities (lead_id);

create index if not exists idx_atividades_cliente
  on public.commercial_activities (client_id);

drop trigger if exists trg_atividades_updated on public.commercial_activities;
create trigger trg_atividades_updated
  before update on public.commercial_activities
  for each row execute function public.set_updated_at();

-- 3. RLS, igual ao resto ------------------------------------------
alter table public.commercial_stage_history enable row level security;
alter table public.commercial_activities    enable row level security;

drop policy if exists "stage_history_all_authenticated" on public.commercial_stage_history;
create policy "stage_history_all_authenticated"
  on public.commercial_stage_history for all
  to authenticated using (true) with check (true);

drop policy if exists "atividades_all_authenticated" on public.commercial_activities;
create policy "atividades_all_authenticated"
  on public.commercial_activities for all
  to authenticated using (true) with check (true);


-- =============================================================
-- [29/33] 20261126120000_demandas_internas.sql
-- =============================================================

-- =============================================================
-- Demandas internas: as tarefas que não são de ninguém de fora
--
-- A Fran: "eu queria adicionar um sistema de demandas também
-- administrativo: tarefas avulsas da empresa que não são de cliente
-- nem de lead."
--
-- POR QUE UMA TABELA NOVA, E NÃO UMA DAS QUE JÁ EXISTEM
--
--   commercial_activities  tem a trava `commercial_activities_tem_dono`,
--                          que obriga lead_id OU client_id. Uma tarefa
--                          da empresa não tem nenhum dos dois. Afrouxar
--                          a trava deixaria entrar atividade órfã de
--                          cliente por engano, que é justamente o que
--                          ela protege.
--
--   company_obligations    é prazo contábil que se repete (DAS, DEFIS),
--                          e mora na tela de Impostos. "Pesquisar cartão
--                          de crédito com milhas" não é obrigação e não
--                          se repete.
--
-- A ÁREA DÁ A COR. O valor casa com os ids de `lib/interno/areas.ts`,
-- então a demanda aparece na fila com a mesma tarja das outras linhas,
-- e dá para varrer a tela de olho sem ler de onde cada coisa vem.
--
-- RESPONSÁVEL NULO QUER DIZER "AS DUAS". Não é ausência de dado: é a
-- resposta mais comum numa empresa de duas sócias, e obrigar a
-- escolher uma faria escolher errado.
--
-- Idempotente.
-- =============================================================

do $$
begin
  if not exists (select 1 from pg_type where typname = 'company_task_area') then
    create type company_task_area as enum (
      'administrativo',
      'comercial',
      'financeiro'
    );
  end if;
end
$$;

create table if not exists public.company_tasks (
  id          uuid primary key default gen_random_uuid(),
  title       text not null check (btrim(title) <> '' and length(title) <= 140),
  area        company_task_area not null default 'administrativo',
  -- Null = as duas.
  assigned_to uuid references public.profiles(id) on delete set null,
  due_date    date,
  notes       text,
  -- Quando foi concluída. Null = ainda aberta.
  done_at     timestamptz,
  created_by  uuid references public.profiles(id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

comment on table public.company_tasks is
  'Demandas internas da empresa: tarefas que não são de cliente nem de lead.';
comment on column public.company_tasks.assigned_to is
  'Responsável. Null quer dizer "as duas", que é o caso mais comum.';
comment on column public.company_tasks.done_at is
  'Quando foi concluída. Null = aberta. Desfazer a conclusão é voltar para null.';

-- A fila lê por prazo, e separa aberta de concluída. O índice parcial
-- cobre as abertas, que são as que a tela busca a cada carregamento.
create index if not exists idx_company_tasks_abertas
  on public.company_tasks (due_date)
  where done_at is null;
create index if not exists idx_company_tasks_done
  on public.company_tasks (done_at desc)
  where done_at is not null;

drop trigger if exists trg_company_tasks_updated_at on public.company_tasks;
create trigger trg_company_tasks_updated_at
  before update on public.company_tasks
  for each row execute function public.set_updated_at();

-- Dado da empresa: as duas sócias veem o mesmo, desde que liberadas.
alter table public.company_tasks enable row level security;

drop policy if exists "company_tasks_liberado" on public.company_tasks;
create policy "company_tasks_liberado"
  on public.company_tasks for all
  to authenticated
  using (public.usuario_aprovado())
  with check (public.usuario_aprovado());

revoke all on public.company_tasks from anon;

-- -------------------------------------------------------------
-- As demandas que já estão decididas
--
-- Entram pelo TÍTULO: se já existir uma com o mesmo, não duplica.
-- Assim o arquivo pode rodar quantas vezes for preciso, e o que as
-- duas editarem na tela não é desfeito na rodada seguinte.
-- -------------------------------------------------------------
insert into public.company_tasks (title, area, assigned_to, due_date, notes)
select
  'Pesquisar cartão de crédito com milhas',
  'financeiro'::company_task_area,
  (select id from public.profiles
    where lower(btrim(name)) like 'fran%' order by created_at limit 1),
  date '2026-12-15',
  'vamos usar muito as milhas em 2027 e queremos começar a acumular agora'
where not exists (
  select 1 from public.company_tasks
   where lower(btrim(title)) = lower('Pesquisar cartão de crédito com milhas')
);

-- "Eu quero que em final de dezembro, pode ser ali dia 20 de
-- dezembro, a Vitória refaça todos os contratos de todos os clientes
-- para começar um ano, e eu quero que os contratos sejam de um ano."
insert into public.company_tasks (title, area, assigned_to, due_date, notes)
select
  'Refazer os contratos de todos os clientes, com vigência de 1 ano',
  'administrativo'::company_task_area,
  (select id from public.profiles
    where lower(btrim(name)) like 'vit%' order by created_at limit 1),
  date '2026-12-20',
  'Começar 2027 com todos os contratos novos e de um ano. Depois de refazer, atualizar a vigência de cada um em Administrativo > Clientes.'
where not exists (
  select 1 from public.company_tasks
   where lower(btrim(title)) = lower('Refazer os contratos de todos os clientes, com vigência de 1 ano')
);


-- =============================================================
-- [30/33] 20261126130000_comercial_do_prototipo.sql
-- =============================================================

-- -------------------------------------------------------------
-- O comercial do protótipo da Vitória
--
-- Ela montou um comercial inteiro funcionando (telas Hoje, Funil,
-- Leads e clientes, Painel de canais e Como funciona) e a Fran mandou
-- o link. O que entra aqui é o que o nosso não tinha e não briga com
-- o que já existe.
--
-- O FUNIL NÃO MUDA. O protótipo tem sete etapas abertas; o nosso tem
-- cinco, escolhidas pela Fran anteontem. Mexer nisso pela terceira vez
-- em três dias, sem ela pedir, é o que ela já me chamou atenção:
-- "mudou um negócio que eu nem falei pra tu mudar".
-- -------------------------------------------------------------

-- 1. TEMPERATURA ---------------------------------------------------
--
--    Direto das definições que ela escreveu:
--      Quente, veio pedindo ajuda: indicação, procurou a FAVIE,
--               pediu valores ou respondeu rápido querendo reunião.
--      Morno, tem interesse, conversa, mas ainda não tem urgência
--               ou está comparando.
--      Frio , a FAVIE foi atrás: social selling, lista, evento sem
--               conversa longa. Ainda não demonstrou interesse.
--
--    É a informação que diz ONDE GASTAR A PRÓXIMA HORA, e o sistema
--    não tinha nada parecido: dois leads de R$ 2.500 pareciam iguais.
do $$
begin
  if not exists (select 1 from pg_type where typname = 'lead_temperature') then
    create type lead_temperature as enum ('Quente', 'Morno', 'Frio');
  end if;
end
$$;

alter table public.commercial_leads
  add column if not exists temperature lead_temperature;

comment on column public.commercial_leads.temperature is
  'Quente: veio pedindo ajuda. Morno: interesse sem urgência. Frio: a agência foi atrás.';

-- 2. AS ORIGENS QUE FALTAVAM ---------------------------------------
--
--    O protótipo tem nove; o nosso tinha seis. Instagram orgânico,
--    grupos de WhatsApp e visita presencial são três jeitos de
--    chegar cliente que ficavam todos em "Outro", e "Outro" não
--    responde em que canal vale gastar a próxima hora.
alter type lead_channel add value if not exists 'Instagram orgânico' after 'Tráfego pago';
alter type lead_channel add value if not exists 'Grupos e WhatsApp'  after 'Evento';
alter type lead_channel add value if not exists 'Visita presencial'  after 'Parceria';

-- 3. AS ETAPAS DO PROTÓTIPO ----------------------------------------
--
--    O protótipo da Vitória tem sete etapas abertas; o nosso tinha
--    cinco. A diferença que importa é o começo: "Novo lead" (chegou e
--    ninguém falou com ele), "Primeiro contato" (mensagem enviada,
--    esperando resposta) e "Em conversa" (respondeu, mas ainda não
--    marcou reunião) eram tudo uma coisa só aqui, e são três
--    situações com ações completamente diferentes.
--
--    MAS NÃO É CÓPIA. Copiar ao pé da letra desfaria duas correções
--    que a Fran deu em voz alta:
--
--      "A gente não envia a proposta, a gente já apresenta na
--       primeira reunião."     -> continua "Proposta apresentada",
--                                 e não "Proposta enviada" como no
--                                 protótipo.
--
--      "O diagnóstico a gente faz justamente antes de encontrar o
--       cliente."              -> "Diagnóstico" fica, embora o
--                                 protótipo não tenha a etapa.
--
--    E "Reunião feita" do protótipo não entra: na reunião a proposta
--    é apresentada, então as duas são o mesmo momento. Ficam sete
--    etapas abertas, o mesmo número do protótipo.
--
--        Novo lead -> Primeiro contato -> Em conversa -> Diagnóstico
--        -> Reunião marcada -> Proposta apresentada -> Negociação
--        -> Fechado / Perdido

-- "Contato feito" vira "Primeiro contato": é a mesma coisa, com o
-- nome que diz o que está acontecendo (esperando resposta).
do $$
begin
  if exists (
    select 1 from pg_enum e join pg_type t on t.oid = e.enumtypid
     where t.typname = 'lead_stage' and e.enumlabel = 'Contato feito'
  ) then
    alter type lead_stage rename value 'Contato feito' to 'Primeiro contato';
  end if;
end
$$;

alter type lead_stage add value if not exists 'Novo lead'   before 'Primeiro contato';
alter type lead_stage add value if not exists 'Em conversa' after  'Primeiro contato';

-- A posição de cada etapa, de novo. Compara `e::text` pelo mesmo
-- motivo de sempre: valor recém-criado não pode ser resolvido como
-- literal na mesma transação, e o SQL Editor roda tudo numa só.
create or replace function public.posicao_da_etapa(e lead_stage)
returns int
language sql
immutable
as $$
  select case e::text
    when 'Novo lead'            then 1
    when 'Primeiro contato'     then 2
    when 'Em conversa'          then 3
    when 'Diagnóstico'          then 4
    when 'Reunião marcada'      then 5
    when 'Proposta apresentada' then 6
    when 'Negociação'           then 7
    when 'Fechado'              then 8
    else 0                                  -- Perdido: não é degrau
  end;
$$;

-- 4. PRÓXIMO CONTATO -----------------------------------------------
--
--    É o motor da tela "Hoje" do protótipo: toda etapa aberta tem uma
--    data de próximo contato, e quem passou da data aparece em
--    vermelho. O nosso tinha só o "parado há N dias", que é alarme
--    DEPOIS do fato, não existia o compromisso marcado.
alter table public.commercial_leads
  add column if not exists next_contact_on date;

comment on column public.commercial_leads.next_contact_on is
  'Quando falar com este lead de novo. Sugerido pela etapa ao mover.';

create index if not exists idx_leads_proximo_contato
  on public.commercial_leads (next_contact_on)
  where stage not in ('Fechado', 'Perdido');

-- Quem já está no funil e nunca teve data ganha uma, pela etapa:
-- sem isso a fila nasce vazia e a tela não prova que funciona.
update public.commercial_leads
   set next_contact_on = (current_date + case stage::text
         when 'Novo lead'            then 0
         when 'Primeiro contato'     then 1
         when 'Em conversa'          then 2
         when 'Diagnóstico'          then 3
         when 'Reunião marcada'      then 0
         when 'Proposta apresentada' then 2
         when 'Negociação'           then 3
         else 0 end)
 where next_contact_on is null
   and stage not in ('Fechado', 'Perdido');

-- O PADRÃO DA COLUNA NÃO MUDA AQUI, de propósito.
--
-- `alter column stage set default 'Novo lead'` usa o valor recém
-- criado como literal, e o Postgres recusa isso na mesma transação:
--
--     ERROR: unsafe use of new value "Novo lead" of enum type
--
-- O SQL Editor do Supabase roda o arquivo inteiro numa transação só,
-- então o arquivo quebraria na cara dela, foi o que aconteceu no meu
-- teste, e é o mesmo erro que já quebrou uma vez. O padrão só vale
-- para quem insere direto no banco; o sistema sempre manda a etapa, e
-- a instalação do zero já nasce com o padrão certo.

-- 5. MOTIVO DA PERDA EM LISTA --------------------------------------
--
--    Era texto livre, e eu normalizava na hora de somar, tirando
--    acento, ponto final e maiúscula, para "Achou caro", "achou
--    caro" e "achou caro." virarem o mesmo motivo. Funciona até
--    alguém escrever "preço alto", e aí a conta mente.
--
--    A lista é a do protótipo. Continua existindo o texto livre, na
--    observação, para o caso que não cabe em nenhuma delas.
do $$
begin
  if not exists (select 1 from pg_type where typname = 'lost_reason_kind') then
    create type lost_reason_kind as enum (
      'Sem resposta',
      'Achou caro',
      'Fechou com outra agência',
      'Não é o momento',
      'Fora do perfil',
      'Outro'
    );
  end if;
end
$$;

alter table public.commercial_leads
  add column if not exists lost_reason_kind lost_reason_kind;

comment on column public.commercial_leads.lost_reason_kind is
  'O motivo da perda, da lista. O texto livre fica em lost_reason.';

-- O que já estava escrito à mão entra na lista onde dá para ter
-- certeza. O que não casar fica sem categoria e com o texto
-- preservado, chutar a categoria de uma perda é pior do que não ter.
update public.commercial_leads
   set lost_reason_kind = case
         when lost_reason ilike '%sem resposta%'  then 'Sem resposta'
         when lost_reason ilike '%sumiu%'         then 'Sem resposta'
         when lost_reason ilike '%caro%'          then 'Achou caro'
         when lost_reason ilike '%preç%'          then 'Achou caro'
         when lost_reason ilike '%concorren%'     then 'Fechou com outra agência'
         when lost_reason ilike '%outra agência%' then 'Fechou com outra agência'
         when lost_reason ilike '%momento%'       then 'Não é o momento'
         when lost_reason ilike '%perfil%'        then 'Fora do perfil'
       end::lost_reason_kind
 where stage = 'Perdido'
   and lost_reason_kind is null
   and lost_reason is not null;

-- 6. INVESTIMENTO POR CANAL ----------------------------------------
--
--    A maior falta do nosso Painel de canais: ele dizia quantos
--    fecharam por canal, e NÃO quanto cada canal custou. Sem o custo,
--    "indicação converte 50%" e "tráfego converte 8%" parecem a
--    mesma informação, quando um é de graça e o outro consome
--    R$ 500 por mês.
--
--    O protótipo da Vitória lança o gasto por mês e por origem, e
--    calcula custo por cliente (investido ÷ fechados) e retorno em
--    12 meses (receita mensal × 12 ÷ investido).
create table if not exists public.commercial_investments (
  id          uuid primary key default gen_random_uuid(),
  -- Competência, "YYYY-MM", como no resto do sistema.
  mes         text not null check (mes ~ '^\d{4}-(0[1-9]|1[0-2])$'),
  channel     lead_channel not null,
  amount      numeric(12, 2) not null check (amount >= 0),
  notes       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

comment on table public.commercial_investments is
  'Quanto foi investido em cada canal, por mês: tráfego, ingresso de evento, comissão de parceiro, bônus de indicação.';

create index if not exists idx_investimentos_mes
  on public.commercial_investments (mes, channel);

drop trigger if exists trg_investimentos_updated on public.commercial_investments;
create trigger trg_investimentos_updated
  before update on public.commercial_investments
  for each row execute function public.set_updated_at();

alter table public.commercial_investments enable row level security;

drop policy if exists "investimentos_all_authenticated" on public.commercial_investments;
create policy "investimentos_all_authenticated"
  on public.commercial_investments for all
  to authenticated using (true) with check (true);


-- =============================================================
-- [31/33] 20261126140000_metas.sql
-- =============================================================

-- =============================================================
-- METAS: as premissas e as contratações da projeção
--
-- A Fran: "eu quero adicionar uma aba de metas no nosso sistema (...)
-- e eu quero que tudo se integre, o financeiro, o administrativo,
-- tudo se integre para a gente conseguir ficar sempre analisando
-- essas projeções."
--
-- O QUE NÃO ENTRA AQUI, DE PROPÓSITO:
--
--   clientes de hoje e faturamento recorrente  -> da carteira
--   custo fixo                                 -> das contas fixas
--   oportunidades em negociação                -> do funil
--
-- Isso tudo o sistema já sabe, e a planilha tinha que digitar à mão.
-- É o "se integre" do pedido: a projeção lê o que já existe e guarda
-- só o que é PALPITE, quanto vai custar um editor, quando entra a
-- CS, quanto se quer guardar por mês.
--
-- Pode rodar quantas vezes quiser.
-- =============================================================

-- -------------------------------------------------------------
-- 1. Premissas: linha única, como o financial_settings
-- -------------------------------------------------------------
create table if not exists public.growth_assumptions (
  id boolean primary key default true check (id),
  -- Quanto vale um cliente novo, e quanto trabalho ele dá.
  ticket_novo        numeric(14, 2) not null default 2000,
  videos_por_cliente numeric(6, 2)  not null default 4,
  -- O editor é pago por vídeo, não por mês: tem teto de produção.
  --
  -- Estes dois ficaram por compatibilidade: o valor e o teto de cada
  -- pessoa agora moram na contratação dela, onde dá para saber de
  -- quem são.
  videos_do_editor   integer        not null default 50,
  preco_por_video    numeric(14, 2) not null default 50,
  -- Imposto. `imposto_fixo` é o palpite de vocês; `imposto_percentual`
  -- é a 1ª faixa do Anexo III do Simples, para comparar.
  imposto_fixo       numeric(14, 2) not null default 600,
  contador_mensal    numeric(14, 2) not null default 0,
  das_do_mei         numeric(14, 2) not null default 86.05,
  imposto_percentual numeric(6, 4)  not null default 0.06,
  -- A saída do MEI custa uma vez e muda o imposto daí para a frente.
  custo_saida_do_mei numeric(14, 2) not null default 2000,
  mes_saida_do_mei   text           not null default '2027-01',
  -- Encargos sobre salário CLT: 13º, férias com 1/3, FGTS. Em PJ, 0.
  encargos_clt       numeric(6, 4)  not null default 0.40,
  -- A meta.
  guardar_por_mes    numeric(14, 2) not null default 8500,
  meta_guardada      numeric(14, 2) not null default 50000,
  mes_da_meta        text           not null default '2027-06',
  clientes_na_projecao integer      not null default 20,

  updated_at timestamptz not null default now()
);

insert into public.growth_assumptions (id) values (true)
on conflict (id) do nothing;

comment on table public.growth_assumptions is
  'Os palpites da projeção. O que o sistema já sabe (carteira, custo fixo, funil) NÃO mora aqui.';

-- -------------------------------------------------------------
-- 2. Contratações
-- -------------------------------------------------------------
-- -------------------------------------------------------------
-- 2. Contratações
--
-- CINCO FORMAS DE PAGAR, e elas mudam a conta de jeitos diferentes:
--
--   mensal              salário igual todo mês (a CS, única CLT)
--   por_video_editado   o editor: valor por vídeo, com teto
--   por_video_gravado   o videomaker: valor por vídeo GRAVADO
--   por_cliente         a social media: valor por cliente atendido
--   uma_vez             o advogado: custo único, num mês só
--
-- GRAVADO E EDITADO SÃO CONTAS SEPARADAS. Videomaker grava, editor
-- edita, e o mesmo vídeo passa pelos dois. Na primeira versão eu
-- tinha os dois como "por vídeo" e a conta pagaria duas vezes pela
-- mesma coisa.
--
-- O VALOR E O TETO MORAM NA CONTRATAÇÃO, não nas premissas. O editor
-- edita 50 a R$ 50; o videomaker grava 45 a R$ 60; a social media
-- atende 10 a R$ 200. São três pares de números, e cada um pertence
-- a uma pessoa: nas premissas viravam seis campos soltos que ninguém
-- sabe de quem são.
--
-- `pay_kind` é TEXTO com lista fechada, e não enum, de propósito: o
-- Postgres não deixa usar um valor de enum recém-criado como literal
-- na mesma transação, e esta lista ainda vai crescer. Com texto e
-- check, acrescentar uma forma nova é uma linha.
-- -------------------------------------------------------------
create table if not exists public.growth_hires (
  id         uuid primary key default gen_random_uuid(),
  role       text not null,
  pay_kind   text not null default 'mensal',

  -- Para 'mensal' e 'uma_vez': o valor. Nas outras, fica em branco e
  -- a conta usa `unit_rate` vezes as unidades do mês.
  monthly_cost numeric(14, 2),

  -- Para as formas por unidade: quanto vale cada uma e quantas no
  -- máximo por mês. O que passar do teto continua com as sócias.
  unit_rate  numeric(14, 2),
  unit_cap   numeric(10, 2),

  -- 'YYYY-MM' do primeiro mês em que a pessoa custa dinheiro.
  -- Para 'uma_vez', é o único mês em que ela custa.
  start_month text not null,

  -- Entra na conta? Desmarcar simula adiar a contratação sem apagar.
  active     boolean not null default true,

  -- Encargos CLT por cima do salário. Por demanda: false.
  clt        boolean not null default true,

  notes      text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Quem já tinha a tabela com o enum antigo: converte para texto.
do $$
begin
  if exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'growth_hires'
       and column_name = 'pay_kind' and udt_name = 'hire_pay_kind'
  ) then
    alter table public.growth_hires
      alter column pay_kind drop default,
      alter column pay_kind type text using pay_kind::text,
      alter column pay_kind set default 'mensal';
    update public.growth_hires set pay_kind = 'por_video_editado'
     where pay_kind = 'por_video';
  end if;
end $$;

alter table public.growth_hires
  add column if not exists unit_rate numeric(14, 2),
  add column if not exists unit_cap  numeric(10, 2);

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'growth_hires_pay_kind_ok'
  ) then
    alter table public.growth_hires
      add constraint growth_hires_pay_kind_ok check (pay_kind in (
        'mensal', 'por_video_editado', 'por_video_gravado',
        'por_cliente', 'uma_vez'
      ));
  end if;
end $$;

create index if not exists idx_growth_hires_start
  on public.growth_hires (start_month);

-- -------------------------------------------------------------
-- 3. Quantos clientes novos entram em cada mês
-- -------------------------------------------------------------
create table if not exists public.growth_months (
  reference_month text primary key,     -- 'YYYY-MM'
  novos_clientes  integer not null default 0,
  updated_at      timestamptz not null default now()
);

comment on table public.growth_months is
  'O ritmo de entrada da projeção: quantos clientes novos em cada mês.';

-- -------------------------------------------------------------
-- 4. RLS, no mesmo padrão do resto
-- -------------------------------------------------------------
alter table public.growth_assumptions enable row level security;
alter table public.growth_hires       enable row level security;
alter table public.growth_months      enable row level security;

do $$
begin
  if not exists (select 1 from pg_policies
                  where tablename = 'growth_assumptions'
                    and policyname = 'growth_assumptions_all_authenticated') then
    create policy "growth_assumptions_all_authenticated"
      on public.growth_assumptions for all to authenticated
      using (true) with check (true);
  end if;

  if not exists (select 1 from pg_policies
                  where tablename = 'growth_hires'
                    and policyname = 'growth_hires_all_authenticated') then
    create policy "growth_hires_all_authenticated"
      on public.growth_hires for all to authenticated
      using (true) with check (true);
  end if;

  if not exists (select 1 from pg_policies
                  where tablename = 'growth_months'
                    and policyname = 'growth_months_all_authenticated') then
    create policy "growth_months_all_authenticated"
      on public.growth_months for all to authenticated
      using (true) with check (true);
  end if;
end $$;

-- -------------------------------------------------------------
-- 5. As contratações que já estão decididas
--
-- A Fran: "uma projeção que a gente já tem que adicionar aí para
-- março do ano que vem é a contratação de uma pessoa, um videomaker,
-- para a gente já ter uma pessoa que acompanha as gravações, para a
-- gente conseguir já fazer uma transição."
--
-- O videomaker entra em março/27. As outras três vêm da planilha da
-- Vitória, e as datas saem do mês a mês que ela montou.
--
-- Entram só se a tabela estiver vazia: depois disso, quem manda é o
-- que as duas mexeram na tela.
-- -------------------------------------------------------------
insert into public.growth_hires
  (role, pay_kind, monthly_cost, unit_rate, unit_cap, start_month, clt, notes)
select * from (values
  ('Editor', 'por_video_editado', null::numeric, 50::numeric, 50::numeric,
   '2027-03', false,
   'Por demanda. Edita até 50 vídeos por mês; o que passar fica com a Fran.'),

  -- "Uma pessoa que acompanha as gravações, para a gente conseguir
  -- fazer uma transição." Grava, não edita: o mesmo vídeo passa
  -- pelos dois, e somar os dois na mesma conta pagaria duas vezes.
  ('Videomaker', 'por_video_gravado', null::numeric, 60::numeric, 45::numeric,
   '2027-03', false,
   'Por demanda. Grava até 45 vídeos por mês; o resto a Fran grava. Cerca de 1h por vídeo.'),

  ('Social media', 'por_cliente', null::numeric, 200::numeric, 10::numeric,
   '2027-05', false,
   'Por demanda. Planejamento, roteiros, legendas e carrosséis de até 10 clientes.'),

  ('CS', 'mensal', 2000::numeric, null::numeric, null::numeric,
   '2027-04', true,
   'Única contratação CLT. Atendimento, aprovações e relatórios.'),

  -- Custo de uma vez, num mês só. Um mês antes das contratações de
  -- março, para os contratos estarem prontos quando a equipe entrar.
  ('Advogado', 'uma_vez', 3000::numeric, null::numeric, null::numeric,
   '2027-02', false,
   'Revisão de 3 contratos a R$ 1.000: modelo PJ por demanda, contrato CLT da CS e modelo dos clientes. Não é custo mensal.')
) as t(role, pay_kind, monthly_cost, unit_rate, unit_cap, start_month, clt, notes)
where not exists (select 1 from public.growth_hires);

-- -------------------------------------------------------------
-- O ritmo de entrada NÃO é semeado, e isso é de propósito.
--
-- A planilha tinha 12 clientes até maio, digitados mês a mês. A
-- Fran: "essa projeção aqui, eu acho que eu já quero que seja
-- automático, de acordo com o comercial, com o financeiro, com a
-- administrativa, com tudo."
--
-- Então o ritmo passou a ser CALCULADO: o sistema procura o menor
-- número de clientes por mês que chega na meta guardada, com o
-- ticket do funil e as contas fixas de cada mês. A tabela segue
-- existindo para forçar um mês específico quando houver motivo
-- (férias, um mês que a gente sabe que não entra ninguém), e
-- enquanto estiver vazia quem manda é a conta.
--
-- O delete abaixo tira as seis linhas da planilha de quem rodou a
-- versão anterior deste arquivo. Só elas, e só se ninguém tiver
-- mexido: um ritmo escrito à mão depois disso é decisão das duas e
-- não se apaga.
-- -------------------------------------------------------------
delete from public.growth_months
 where (reference_month, novos_clientes) in (
   ('2027-01', 4), ('2027-02', 2), ('2027-03', 2),
   ('2027-04', 2), ('2027-05', 2), ('2027-06', 0)
 );


-- =============================================================
-- [32/33] 20261126150000_videos_por_cliente.sql
-- =============================================================

-- =============================================================
-- Quantos vídeos cada cliente tem no contrato
--
-- A projeção precisa saber quantos vídeos saem por mês hoje, para
-- somar os dos clientes novos em cima. Na planilha da Vitória isso
-- era uma coluna digitada à mão ("Vídeos no contrato"), com uma
-- observação do lado em quase todas as linhas.
--
-- NÃO É O `monthly_goal` QUE JÁ EXISTE. Aquele é meta de CONTEÚDOS,
-- e os dois não são a mesma coisa: o contrato do Kiku Sushi fala em
-- "até 16 conteúdos (vídeo, foto e carrossel)" sem dizer quantos
-- vídeos; o do Studio Bambu fala em "4 Reels e 1 sessão de fotos".
-- Somar conteúdo com vídeo daria um número que não serve para
-- dimensionar editor nem videomaker, que é para o que ele existe.
--
-- Fica em branco onde o contrato não diz. Em branco quer dizer "não
-- sei", e a tela escreve isso, diferente de zero, que quer dizer
-- "nenhum".
-- =============================================================

alter table public.clients
  add column if not exists monthly_videos integer;

comment on column public.clients.monthly_videos is
  'Vídeos por mês no contrato. Null = o contrato não diz. Diferente de monthly_goal, que é meta de conteúdos.';

-- Os contratos que a Vitória leu no Drive, em 26/11/2026.
-- Só preenche quem ainda está em branco: depois disso quem manda é
-- o que as duas ajustarem na tela.
do $$
declare
  r record;
begin
  for r in
    select * from (values
      ('Dra. Hemilayne',        6),
      ('Izabela Schipitoski',   5),
      ('Laura Chioquetta',      4),
      ('Malukies Cookies & Co', 4),
      ('Studio Bambu',          4),
      ('Studio Salte',          4)
    ) as t(nome, videos)
  loop
    update public.clients
       set monthly_videos = r.videos
     where lower(btrim(name)) = lower(r.nome)
       and monthly_videos is null;
  end loop;
end $$;

-- Kiku Sushi e Natural Concept ficam em branco de propósito: o
-- contrato do Kiku não separa vídeo de carrossel, e o da Natural
-- Concept está sem quantidade nenhuma. A tela cobra os dois.


-- =============================================================
-- [33/33] 20261130120000_link_de_pagamento.sql
-- =============================================================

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

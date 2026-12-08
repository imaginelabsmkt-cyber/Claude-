-- =============================================================
-- Fotos de referência por CONTEÚDO
--
-- Cada conteúdo pode ter várias imagens de referência (o visual que inspira
-- o post/gravação). Os arquivos ficam no bucket "client-files" do Storage;
-- aqui guardamos o vínculo (path + metadados). Vale tanto pro upload manual
-- quanto pras imagens extraídas do .docx na importação.
-- =============================================================

create table if not exists public.content_images (
  id          uuid primary key default gen_random_uuid(),
  content_id  uuid not null references public.contents (id) on delete cascade,
  path        text not null,            -- caminho no bucket client-files
  file_name   text,
  size_bytes  bigint,
  mime_type   text,
  position    integer not null default 0,
  uploaded_by uuid references auth.users (id),
  created_at  timestamptz not null default now()
);

create index if not exists content_images_content_idx
  on public.content_images (content_id, position);

comment on table public.content_images is
  'Fotos de referência de cada conteúdo (upload manual ou extraídas do .docx).';

alter table public.content_images enable row level security;
drop policy if exists "content_images_all" on public.content_images;
create policy "content_images_all" on public.content_images
  for all to authenticated using (true) with check (true);

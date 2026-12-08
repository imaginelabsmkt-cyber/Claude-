import "server-only";
import type { SupabaseClient } from "@supabase/supabase-js";
import { createClient } from "@/lib/supabase/server";
import type { Database } from "@/types";

type SB = SupabaseClient<Database>;

/** Bucket do Storage onde ficam as fotos (o mesmo dos arquivos do cliente). */
export const BUCKET_IMAGENS = "client-files";

export interface ImagemConteudo {
  id: string;
  url: string; // link assinado (temporário) pra exibir
  name: string;
}

/** Fotos de referência de VÁRIOS conteúdos de uma vez (com link assinado). */
export async function imagensPorConteudo(
  sb: SB,
  contentIds: string[],
): Promise<Map<string, ImagemConteudo[]>> {
  const mapa = new Map<string, ImagemConteudo[]>();
  const ids = [...new Set(contentIds)].filter(Boolean);
  if (ids.length === 0) return mapa;

  const { data } = await sb
    .from("content_images")
    .select("id, content_id, path, file_name, position, created_at")
    .in("content_id", ids)
    .order("position", { ascending: true })
    .order("created_at", { ascending: true });

  for (const r of data ?? []) {
    const { data: s } = await sb.storage
      .from(BUCKET_IMAGENS)
      .createSignedUrl(r.path, 60 * 60);
    if (!s?.signedUrl) continue;
    const arr = mapa.get(r.content_id) ?? [];
    arr.push({ id: r.id, url: s.signedUrl, name: r.file_name ?? "Foto" });
    mapa.set(r.content_id, arr);
  }
  return mapa;
}

/** Fotos de referência de UM conteúdo (pro painel interno). */
export async function listarImagensConteudo(
  contentId: string,
): Promise<ImagemConteudo[]> {
  const sb = createClient();
  const mapa = await imagensPorConteudo(sb, [contentId]);
  return mapa.get(contentId) ?? [];
}

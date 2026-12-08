"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { usuarioAtualId } from "@/lib/auth";

export interface ImagemResult {
  ok: boolean;
  error?: string;
}

const BUCKET = "client-files";

/**
 * Registra uma foto de referência já enviada pro Storage (o upload acontece no
 * navegador, igual aos outros arquivos). Guarda o vínculo com o conteúdo.
 */
export async function registrarImagemConteudoAction(input: {
  contentId: string;
  path: string;
  fileName?: string | null;
  sizeBytes?: number | null;
  mimeType?: string | null;
}): Promise<ImagemResult> {
  const userId = await usuarioAtualId();
  if (!userId) return { ok: false, error: "Sessão expirada. Entre novamente." };
  if (!input?.contentId || !input?.path) {
    return { ok: false, error: "Dados inválidos." };
  }
  const supabase = createClient();
  // position = próxima da fila
  const { count } = await supabase
    .from("content_images")
    .select("id", { count: "exact", head: true })
    .eq("content_id", input.contentId);
  const { error } = await supabase.from("content_images").insert({
    content_id: input.contentId,
    path: input.path,
    file_name: input.fileName?.slice(0, 200) ?? null,
    size_bytes: input.sizeBytes ?? null,
    mime_type: input.mimeType ?? null,
    position: count ?? 0,
    uploaded_by: userId,
  });
  if (error) return { ok: false, error: "Não foi possível salvar a foto." };
  revalidatePath(`/conteudos/${input.contentId}`);
  return { ok: true };
}

/** Remove uma foto de referência (apaga do Storage e o vínculo). */
export async function removerImagemConteudoAction(
  id: string,
): Promise<ImagemResult> {
  if (!(await usuarioAtualId())) {
    return { ok: false, error: "Sessão expirada. Entre novamente." };
  }
  if (!id) return { ok: false, error: "Dados inválidos." };
  const supabase = createClient();
  const { data: img } = await supabase
    .from("content_images")
    .select("content_id, path")
    .eq("id", id)
    .maybeSingle();
  if (img?.path) {
    await supabase.storage.from(BUCKET).remove([img.path]);
  }
  const { error } = await supabase.from("content_images").delete().eq("id", id);
  if (error) return { ok: false, error: "Não foi possível remover." };
  if (img?.content_id) revalidatePath(`/conteudos/${img.content_id}`);
  return { ok: true };
}

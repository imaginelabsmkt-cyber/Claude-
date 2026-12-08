"use client";

import { useRef, useState } from "react";
import Image from "next/image";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { toast } from "@/lib/ui/toast";
import { Icon } from "@/components/ui/icon";
import {
  registrarImagemConteudoAction,
  removerImagemConteudoAction,
} from "@/lib/actions/content-images";
import type { ImagemConteudo } from "@/lib/data/content-images";

const BUCKET = "client-files";
const LIMITE_MB = 15;

function nomeSeguro(nome: string): string {
  return nome
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .replace(/[^a-zA-Z0-9._-]/g, "_")
    .slice(-80);
}

/**
 * Fotos de referência de um conteúdo. Sobe pro Storage (no navegador, igual aos
 * outros arquivos) e guarda o vínculo. O cliente vê essas fotos no painel dele.
 */
export function ContentImages({
  contentId,
  clientId,
  imagens,
}: {
  contentId: string;
  clientId: string;
  imagens: ImagemConteudo[];
}) {
  const router = useRouter();
  const supabase = createClient();
  const inputRef = useRef<HTMLInputElement>(null);
  const [enviando, setEnviando] = useState(false);
  const [removendo, setRemovendo] = useState<string | null>(null);

  const enviar = async (files: FileList) => {
    setEnviando(true);
    let erro = false;
    for (const file of Array.from(files)) {
      if (!file.type.startsWith("image/")) {
        toast.erro(`"${file.name}" não é uma imagem.`);
        erro = true;
        continue;
      }
      if (file.size > LIMITE_MB * 1024 * 1024) {
        toast.erro(`"${file.name}" passa de ${LIMITE_MB} MB.`);
        erro = true;
        continue;
      }
      const path = `${clientId}/conteudos/${contentId}/${crypto.randomUUID()}-${nomeSeguro(file.name)}`;
      const { error: upErr } = await supabase.storage
        .from(BUCKET)
        .upload(path, file, { upsert: false });
      if (upErr) {
        toast.erro(
          /bucket|not found/i.test(upErr.message)
            ? "Armazenamento ainda não ativado. Rode a migração no Supabase."
            : `Não foi possível enviar "${file.name}".`,
        );
        erro = true;
        continue;
      }
      const r = await registrarImagemConteudoAction({
        contentId,
        path,
        fileName: file.name,
        sizeBytes: file.size,
        mimeType: file.type || null,
      });
      if (!r.ok) {
        await supabase.storage.from(BUCKET).remove([path]);
        toast.erro(r.error ?? "Não foi possível salvar a foto.");
        erro = true;
      }
    }
    setEnviando(false);
    if (!erro) toast.sucesso("Fotos adicionadas");
    router.refresh();
  };

  const remover = async (id: string) => {
    if (!window.confirm("Remover esta foto de referência?")) return;
    setRemovendo(id);
    const r = await removerImagemConteudoAction(id);
    setRemovendo(null);
    if (!r.ok) {
      toast.erro(r.error ?? "Não foi possível remover.");
      return;
    }
    router.refresh();
  };

  return (
    <div className="mt-6">
      <div className="mb-2 flex flex-wrap items-center justify-between gap-2">
        <h2 className="text-sm font-semibold text-gray-900">
          Fotos de referência
          <span className="ml-2 rounded-full bg-gray-100 px-2 py-0.5 text-xs font-medium text-gray-600">
            {imagens.length}
          </span>
        </h2>
        <button
          type="button"
          onClick={() => inputRef.current?.click()}
          disabled={enviando}
          className="inline-flex items-center gap-1.5 rounded-lg bg-brand-600 px-3 py-1.5 text-xs font-semibold text-white hover:bg-brand-700 disabled:opacity-60"
        >
          <Icon nome="upload" className="h-3.5 w-3.5" />
          {enviando ? "Enviando…" : "Adicionar fotos"}
        </button>
        <input
          ref={inputRef}
          type="file"
          accept="image/*"
          multiple
          className="hidden"
          onChange={(e) => {
            if (e.target.files?.length) enviar(e.target.files);
            e.target.value = "";
          }}
        />
      </div>
      <p className="mb-2 text-[11px] text-gray-400">
        O visual que inspira este conteúdo. O cliente também vê essas fotos no
        painel dele.
      </p>

      {imagens.length === 0 ? (
        <div className="rounded-xl border border-dashed border-gray-200 bg-gray-50 px-4 py-6 text-center text-xs text-gray-400">
          Nenhuma foto ainda. Toque em “Adicionar fotos”.
        </div>
      ) : (
        <div className="grid grid-cols-3 gap-2 sm:grid-cols-4 md:grid-cols-5">
          {imagens.map((img) => (
            <div
              key={img.id}
              className="group relative aspect-square overflow-hidden rounded-lg border border-gray-200 bg-gray-100"
            >
              <a href={img.url} target="_blank" rel="noopener noreferrer">
                <Image
                  src={img.url}
                  alt={img.name}
                  fill
                  sizes="160px"
                  className="object-cover transition-transform group-hover:scale-105"
                  unoptimized
                />
              </a>
              <button
                type="button"
                onClick={() => remover(img.id)}
                disabled={removendo === img.id}
                title="Remover"
                className="absolute right-1 top-1 rounded-full bg-black/55 px-1.5 py-0.5 text-xs font-bold text-white opacity-0 transition-opacity hover:bg-red-600 group-hover:opacity-100 disabled:opacity-60"
              >
                ✕
              </button>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}

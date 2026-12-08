import { notFound } from "next/navigation";
import type { ReactNode } from "react";
import { PageHeader } from "@/components/layout/page-header";
import { VoltarLink } from "@/components/shared/voltar-link";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { QuickStatus } from "@/components/contents/quick-status";
import { QuickPriority } from "@/components/contents/quick-priority";
import {
  getContent,
  listProfiles,
  indexarPerfis,
  listHistorico,
  listComentarios,
} from "@/lib/data/contents";
import { obterCliente } from "@/lib/data/clients";
import { getAuthContext } from "@/lib/auth";
import { HistoryTimeline } from "@/components/conteudos/history-timeline";
import { CommentsSection } from "@/components/conteudos/comments-section";
import { ContentActions } from "@/components/contents/content-actions";
import { ContentScriptPanel } from "@/components/contents/content-script-panel";
import {
  ProductionStages,
  PostagemStage,
} from "@/components/contents/production-stages";
import { CoverPanel } from "@/components/contents/cover-panel";
import { PlanejamentoDatas } from "@/components/contents/planejamento-datas";
import { ContentImages } from "@/components/contents/content-images";
import { listarImagensConteudo } from "@/lib/data/content-images";
import {
  proximaAcao,
  responsavelAtual,
  prazoPrincipal,
  estaAtrasado,
  entregaEmAlerta,
  ehCapa,
  ehArte,
} from "@/lib/rules/contents";
import { rotuloAcao } from "@/lib/ui/rotulos-arte";
import { formatarData } from "@/lib/utils";

export const dynamic = "force-dynamic";

interface PageProps {
  params: { id: string };
}

function Item({ rotulo, children }: { rotulo: string; children: ReactNode }) {
  return (
    <div>
      <p className="text-xs uppercase tracking-wide text-gray-500">{rotulo}</p>
      <div className="mt-1 text-sm text-gray-800">{children}</div>
    </div>
  );
}

/** Página individual do conteúdo. */
export default async function ConteudoPage({ params }: PageProps) {
  const conteudo = await getContent(params.id);
  if (!conteudo) notFound();

  const [cliente, perfis, historico, comentarios, ctx, imagens] =
    await Promise.all([
      obterCliente(conteudo.client_id),
      listProfiles(),
      listHistorico(conteudo.id),
      listComentarios(conteudo.id),
      getAuthContext(),
      listarImagensConteudo(conteudo.id),
    ]);
  const { porId, planner, producer } = indexarPerfis(perfis);
  const nomePorId = new Map(perfis.map((p) => [p.id, p.name]));
  const comentariosView = comentarios.map((c) => ({
    ...c,
    autor: c.user_id ? (nomePorId.get(c.user_id) ?? "Usuário") : "Usuário",
  }));
  const responsavel = responsavelAtual(conteudo, {
    planner,
    producer,
    publisherName: conteudo.publisher_id
      ? (porId.get(conteudo.publisher_id)?.name ?? null)
      : null,
  });

  // Capa do vídeo: ficha simplificada (sem roteiro, sem gravação/edição).
  const capa = ehCapa(conteudo);
  const videoOrigem =
    capa && conteudo.cover_source_id
      ? await getContent(conteudo.cover_source_id)
      : null;

  return (
    <>
      <VoltarLink fallback="/conteudos" fallbackLabel="Voltar para conteúdos" />

      <PageHeader
        titulo={conteudo.title}
        descricao={cliente?.name ?? undefined}
        acao={
          <ContentActions
            id={conteudo.id}
            status={conteudo.status}
            redirecionarAoExcluir={`/clientes/${conteudo.client_id}`}
          />
        }
      />

      {/* Resumo + ações rápidas */}
      <Card>
        <CardContent className="grid grid-cols-1 gap-5 sm:grid-cols-3">
          <Item rotulo="Status">
            <QuickStatus
              id={conteudo.id}
              status={conteudo.status}
              format={conteudo.format}
            />
          </Item>
          <Item rotulo="Prioridade">
            <QuickPriority id={conteudo.id} priority={conteudo.priority} />
          </Item>
          <Item rotulo="Formato">{conteudo.format ?? "·"}</Item>
          <Item rotulo="Próxima ação">
            {rotuloAcao(proximaAcao(conteudo.status), ehArte(conteudo.format))}
          </Item>
          <Item rotulo="Responsável atual">{responsavel}</Item>
          <Item rotulo="Prazo principal">
            {formatarData(prazoPrincipal(conteudo))}
          </Item>
          <Item rotulo="Situação">
            {estaAtrasado(conteudo) ? (
              <Badge tom="vermelho">Atrasado</Badge>
            ) : entregaEmAlerta(conteudo) ? (
              <Badge tom="laranja">Entregar</Badge>
            ) : (
              <Badge tom="verde">Em dia</Badge>
            )}
          </Item>
          {conteudo.revision_count > 0 ? (
            <Item rotulo="Ajustes">{conteudo.revision_count}</Item>
          ) : null}
        </CardContent>
      </Card>

      {capa ? (
        <CoverPanel
          content={conteudo}
          videoId={conteudo.cover_source_id}
          videoTitulo={videoOrigem?.title ?? null}
        />
      ) : (
        <>
      {/* Planejamento, mostra só o que está preenchido (sem campos vazios) */}
      <div className="mt-6">
        <h2 className="mb-2 text-sm font-semibold text-gray-900">Planejamento</h2>
        <Card>
          <CardContent className="grid grid-cols-1 gap-5 sm:grid-cols-3">
            <Item rotulo="Mês de referência">
              {conteudo.reference_month ?? "·"}
            </Item>
            <PlanejamentoDatas
              contentId={conteudo.id}
              plannedDate={conteudo.planned_date}
              actualPostDate={conteudo.actual_post_date}
            />
            {conteudo.content_pillar ? (
              <Item rotulo="Pilar">{conteudo.content_pillar}</Item>
            ) : null}
            {conteudo.objective ? (
              <Item rotulo="Objetivo">{conteudo.objective}</Item>
            ) : null}
            {conteudo.description ? (
              <div className="sm:col-span-3">
                <Item rotulo="Descrição">
                  <span className="whitespace-pre-wrap">
                    {conteudo.description}
                  </span>
                </Item>
              </div>
            ) : null}
            {conteudo.is_fixed_date || conteudo.is_campaign ? (
              <div className="flex gap-2 sm:col-span-3">
                {conteudo.is_fixed_date ? (
                  <Badge tom="roxo">Data fixa</Badge>
                ) : null}
                {conteudo.is_campaign ? (
                  <Badge tom="azul">Campanha</Badge>
                ) : null}
              </div>
            ) : null}
          </CardContent>
        </Card>
      </div>

      {/* Produção por etapa (editável) */}
      <ProductionStages content={conteudo} />

      {/* Fotos de referência (sobe no sistema; o cliente vê no painel) */}
      <ContentImages
        contentId={conteudo.id}
        clientId={conteudo.client_id}
        imagens={imagens}
      />

      {/* Observações */}
      {conteudo.notes ? (
        <div className="mt-6">
          <h2 className="mb-2 text-sm font-semibold text-gray-900">
            Observações
          </h2>
          <Card>
            <CardContent>
              <p className="whitespace-pre-wrap text-sm text-gray-700">
                {conteudo.notes}
              </p>
            </CardContent>
          </Card>
        </div>
      ) : null}

      {/* Roteiro, legenda e stories */}
      <ContentScriptPanel
        id={conteudo.id}
        script={conteudo.script}
        caption={conteudo.caption}
        format={conteudo.format}
      />

      {/* Postagem, último passo, depois do roteiro */}
      <PostagemStage content={conteudo} />
        </>
      )}

      {/* Histórico e comentários */}
      <div className="mt-6 grid grid-cols-1 gap-6 lg:grid-cols-2">
        <div>
          <h2 className="mb-3 text-sm font-semibold text-gray-900">
            Histórico de alterações
          </h2>
          <Card>
            <CardContent>
              <HistoryTimeline itens={historico} nomePorId={nomePorId} />
            </CardContent>
          </Card>
        </div>

        <div>
          <h2 className="mb-3 text-sm font-semibold text-gray-900">
            Comentários
          </h2>
          <Card>
            <CardContent>
              <CommentsSection
                contentId={conteudo.id}
                comentarios={comentariosView}
                usuarioAtualId={ctx.user?.id ?? null}
              />
            </CardContent>
          </Card>
        </div>
      </div>
    </>
  );
}

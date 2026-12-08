/**
 * =============================================================
 * TIPOS DO BANCO DE DADOS (Supabase)
 * =============================================================
 * Espelham fielmente o schema definido em
 * `supabase/migrations/20260714120000_initial_schema.sql`.
 *
 * Fonte única de verdade dos modelos de dados. Quando o schema mudar,
 * atualize este arquivo (ou gere-o via `supabase gen types typescript`).
 *
 * Convenção: colunas em snake_case; datas como string ISO 8601;
 * IDs como UUID (string).
 * =============================================================
 */

export type UUID = string;
/** Data/hora ISO 8601, ex.: "2026-07-14T12:00:00Z". */
export type ISODateString = string;
/** Data (sem hora) no formato "YYYY-MM-DD". */
export type DateString = string;

// -------------------------------------------------------------
// ENUMs (espelham os tipos ENUM do Postgres)
// -------------------------------------------------------------

export type UserRole = "planner" | "producer" | "admin";

export type ContentStatus =
  | "Planejamento"
  | "Roteiro pronto"
  | "Aguardando gravação"
  | "Gravado"
  | "Fila de edição"
  | "Em edição"
  | "Revisão interna"
  | "Aprovação do cliente"
  | "Ajustes"
  | "Aprovado"
  | "Agendado"
  | "Publicado"
  | "Pausado"
  | "Cancelado";

export type ContentPriority = "Urgente" | "Alta" | "Média" | "Baixa";

// -------------------------------------------------------------
// Linhas das tabelas (Row)
// -------------------------------------------------------------

/** profiles */
export type Profile = {
  id: UUID; // = auth.users.id
  name: string;
  email: string;
  role: UserRole;
  avatar_url: string | null;
  created_at: ISODateString;
  updated_at: ISODateString;
}

/** clients */
export type Client = {
  id: UUID;
  name: string;
  active: boolean;
  color: string | null;
  niche: string | null;
  /** Meta de conteúdos por mês (opcional; combo contratado). */
  monthly_goal: number | null;
  notes: string | null;
  /** Conteúdo interno da agência (favie), fora dos clientes. Auto-provisionado. */
  is_internal: boolean;
  /** Token secreto do link do painel do cliente (/portal/<token>). */
  portal_token: string | null;
  /** Se o painel do cliente está ativo. */
  portal_enabled: boolean;
  /** Planilha de resultados (Google Sheets) criada/preenchida pelo sistema. */
  results_sheet_id: string | null;
  results_sheet_url: string | null;
  created_at: ISODateString;
  updated_at: ISODateString;
}

/** content_ideas — banco de ideias (conteúdo próprio da favie) */
export type ContentIdea = {
  id: UUID;
  client_id: UUID;
  title: string;
  format: string | null;
  pillar: string | null;
  notes: string | null;
  status: string; // "Ideia" | "Escolhida"
  promoted_content_id: UUID | null;
  created_by: UUID | null;
  archived_at: string | null;
  created_at: ISODateString;
  updated_at: ISODateString;
};
export type ContentIdeaInsert = {
  id?: UUID;
  client_id: UUID;
  title: string;
  format?: string | null;
  pillar?: string | null;
  notes?: string | null;
  status?: string;
  promoted_content_id?: UUID | null;
  created_by?: UUID | null;
  archived_at?: string | null;
  created_at?: ISODateString;
  updated_at?: ISODateString;
};

/** contents — entidade central */
export type Content = {
  id: UUID;
  client_id: UUID;

  // Identificação / planejamento
  title: string;
  description: string | null;
  format: string | null;
  content_pillar: string | null;
  objective: string | null;
  status: ContentStatus;
  priority: ContentPriority;

  // Datas de planejamento
  reference_month: string | null;
  planned_week: number | null;
  planned_date: DateString | null;
  actual_post_date: DateString | null;

  // Gravação
  requires_recording: boolean;
  recording_date: DateString | null;
  recording_time: string | null; // "HH:MM" (opcional)
  recording_location: string | null;
  participants: string[];
  outfit: string | null;
  required_materials: string[];

  // Responsáveis
  planner_id: UUID | null;
  recorder_id: UUID | null;
  editor_id: UUID | null;
  publisher_id: UUID | null;

  // Prazos
  script_deadline: DateString | null;
  recording_deadline: DateString | null;
  editing_deadline: DateString | null;

  // Sessão de edição (quando a Fran vai editar — vira bloco no Google Agenda)
  editing_date: DateString | null;
  editing_time: string | null;

  // Conteúdo rico (vindo do planejamento)
  script: string | null; // roteiro completo (cenas/falas/stories)
  caption: string | null; // legenda do post

  // Arquivos / links
  reference_url: string | null; // referência (Instagram/TikTok) que inspira o conteúdo
  script_url: string | null;
  raw_files_url: string | null;
  edited_file_url: string | null;
  published_url: string | null;
  storyboard_url: string | null; // link do storyboard (Canva/Drive) p/ ensaio

  // Controle
  notes: string | null;
  revision_count: number;
  editing_queue_position: number | null;
  is_fixed_date: boolean;
  is_campaign: boolean;
  /** Se for uma CAPA gerada de um vídeo, guarda o id do vídeo de origem. */
  cover_source_id: UUID | null;

  created_at: ISODateString;
  updated_at: ISODateString;
}

/** content_history */
export type ContentHistory = {
  id: UUID;
  content_id: UUID;
  user_id: UUID | null;
  field_changed: string;
  old_value: string | null;
  new_value: string | null;
  created_at: ISODateString;
}

/** comments */
export type Comment = {
  id: UUID;
  content_id: UUID;
  user_id: UUID | null;
  comment: string;
  created_at: ISODateString;
}

/** client_files — arquivos centralizados por cliente (metadados). */
export type ClientFile = {
  id: UUID;
  client_id: UUID;
  name: string;
  path: string;
  size_bytes: number | null;
  mime_type: string | null;
  uploaded_by: UUID | null;
  created_at: ISODateString;
}
export type ClientFileInsert = Omit<ClientFile, "id" | "created_at"> & {
  id?: UUID;
};

/** content_images — fotos de referência de cada conteúdo (bucket client-files). */
export type ContentImage = {
  id: UUID;
  content_id: UUID;
  path: string;
  file_name: string | null;
  size_bytes: number | null;
  mime_type: string | null;
  position: number;
  uploaded_by: UUID | null;
  created_at: ISODateString;
}
export type ContentImageInsert = Omit<ContentImage, "id" | "created_at"> & {
  id?: UUID;
  position?: number;
};

/** client_onboarding — DNA/onboarding do cliente (JSONB flexível). */
export type ClientOnboarding = {
  client_id: UUID;
  data: Record<string, string>;
  created_at: ISODateString;
  updated_at: ISODateString;
}
export type ClientOnboardingInsert = {
  client_id: UUID;
  data?: Record<string, string>;
};

/** client_reports — relatórios mensais/quinzenais do cliente. */
export type ClientReport = {
  id: UUID;
  client_id: UUID;
  reference_month: string | null;
  title: string | null;
  path: string | null;
  file_name: string | null;
  size_bytes: number | null;
  mime_type: string | null;
  notes: string | null;
  uploaded_by: UUID | null;
  created_at: ISODateString;
  /** Análise "mastigada" gerada por IA (JSON serializado). */
  analysis: string | null;
}
export type ClientReportInsert = Omit<
  ClientReport,
  "id" | "created_at" | "analysis"
> & {
  id?: UUID;
  analysis?: string | null;
};

/** client_diagnostics — diagnóstico do cliente (HTML inline ou arquivo PDF). */
export type ClientDiagnostic = {
  id: UUID;
  client_id: UUID;
  title: string | null;
  /** HTML inline (diagnóstico visual). Nulo quando é um arquivo no Storage. */
  html: string | null;
  /** Caminho no Storage (bucket client-files) quando é PDF/arquivo. */
  path: string | null;
  /** Tipo do arquivo no Storage (ex.: application/pdf). */
  mime_type: string | null;
  created_at: ISODateString;
  uploaded_by: UUID | null;
}
export type ClientDiagnosticInsert = Omit<
  ClientDiagnostic,
  "id" | "created_at"
> & {
  id?: UUID;
};

/** content_feedback — retorno do cliente (aprovar/ajuste/comentar) no portal. */
export type ContentFeedback = {
  id: UUID;
  content_id: UUID;
  client_id: UUID;
  /** 'aprovado' | 'ajuste' | null (só comentário). */
  decision: string | null;
  message: string | null;
  created_at: ISODateString;
};
export type ContentFeedbackInsert = Omit<ContentFeedback, "id" | "created_at"> & {
  id?: UUID;
};

/** client_weekly_notes — recado semanal da equipe (aparece no painel do cliente). */
export type ClientWeeklyNote = {
  id: UUID;
  client_id: UUID;
  week_start: string; // 'YYYY-MM-DD' (segunda-feira)
  note: string | null;
  file_path: string | null;
  file_name: string | null;
  created_by: UUID | null;
  created_at: ISODateString;
  updated_at: ISODateString;
};
export type ClientWeeklyNoteInsert = {
  id?: UUID;
  client_id: UUID;
  week_start: string;
  note?: string | null;
  file_path?: string | null;
  file_name?: string | null;
  created_by?: UUID | null;
  updated_at?: ISODateString;
};

/** action_plan_items — estratégias do plano de ação do cliente. */
export type ActionPlanItem = {
  id: UUID;
  client_id: UUID;
  title: string;
  type: string | null;
  status: string; // A fazer | Fazendo | Feito
  description: string | null;
  file_path: string | null;
  file_name: string | null;
  due_date: DateString | null;
  assignee_id: UUID | null;
  position: number;
  owner: string; // FAVIE | Cliente
  stage: string | null; // Preparar | Produzir | Lançar | Acompanhar
  date_label: string | null; // previsão em texto ("05 a 09/10", "toda semana")
  linked_demand_id: UUID | null;
  linked_content_id: UUID | null;
  archived_at: string | null;
  created_at: ISODateString;
  updated_at: ISODateString;
};
export type ActionPlanItemInsert = {
  id?: UUID;
  client_id: UUID;
  title: string;
  type?: string | null;
  status?: string;
  description?: string | null;
  file_path?: string | null;
  file_name?: string | null;
  due_date?: DateString | null;
  assignee_id?: UUID | null;
  position?: number;
  owner?: string;
  stage?: string | null;
  date_label?: string | null;
  linked_demand_id?: UUID | null;
  linked_content_id?: UUID | null;
  archived_at?: string | null;
  updated_at?: ISODateString;
};

/** client_checklist_items — checklists do cliente (onboard e plano). */
export type ClientChecklistItem = {
  id: UUID;
  client_id: UUID;
  kind: string; // 'onboard' | 'plano'
  label: string;
  done: boolean;
  position: number;
  created_at: ISODateString;
  updated_at: ISODateString;
};
export type ClientChecklistItemInsert = {
  id?: UUID;
  client_id: UUID;
  kind: string;
  label: string;
  done?: boolean;
  position?: number;
  updated_at?: ISODateString;
};

/** Uma métrica de tráfego (rótulo + valor livres). */
export type MetricaTrafego = { label: string; value: string };

/** client_monthly_results — resultados do mês (tráfego da equipe + retorno do cliente). */
export type ClientMonthlyResult = {
  id: UUID;
  client_id: UUID;
  month: string | null; // 'YYYY-MM' (legado)
  week_start: string | null; // 'YYYY-MM-DD' (segunda-feira) — chave semanal
  metrics: MetricaTrafego[];
  /** Planilha de tráfego extraída de um Excel/CSV (linhas x colunas). */
  traffic_table: string[][] | null;
  traffic_file_name: string | null;
  team_note: string | null;
  closed_count: number | null;
  /** Viraram cliente vindos do tráfego (anúncio) e do orgânico (demais fontes). */
  closed_traffic: number | null;
  closed_organic: number | null;
  sources: string | null;
  /** De onde vieram os contatos, por fonte: { "Anúncio": 3, "Link da bio": 2 }. */
  sources_breakdown: Record<string, number>;
  client_comment: string | null;
  client_updated_at: ISODateString | null;
  /** Relatório da semana editado à mão (sobrepõe o gerado automático). */
  report_text: string | null;
  created_at: ISODateString;
  updated_at: ISODateString;
};
export type ClientMonthlyResultInsert = {
  id?: UUID;
  client_id: UUID;
  month?: string | null;
  week_start?: string | null;
  metrics?: MetricaTrafego[];
  traffic_table?: string[][] | null;
  traffic_file_name?: string | null;
  team_note?: string | null;
  closed_count?: number | null;
  closed_traffic?: number | null;
  closed_organic?: number | null;
  sources?: string | null;
  sources_breakdown?: Record<string, number>;
  client_comment?: string | null;
  client_updated_at?: ISODateString | null;
  updated_at?: ISODateString;
};

/** plannings — gestão da criação do planejamento mensal por cliente */
export type Planning = {
  id: UUID;
  client_id: UUID;
  reference_month: string;
  status: string;
  /** "Conteúdo" | "Plano de ação". */
  plan_type: string;
  meeting_date: DateString | null;
  meeting_time: string | null;
  delivery_deadline: DateString | null;
  notes: string | null;
  situation: string | null;
  created_at: ISODateString;
  updated_at: ISODateString;
}
export type PlanningInsert = {
  id?: UUID;
  client_id: UUID;
  reference_month: string;
  status?: string;
  plan_type?: string;
  meeting_date?: DateString | null;
  meeting_time?: string | null;
  delivery_deadline?: DateString | null;
  notes?: string | null;
  situation?: string | null;
  created_at?: ISODateString;
  updated_at?: ISODateString;
};

/** planning_google_sync — mapeia planejamento -> evento/tarefa no Google */
export type PlanningGoogleSync = {
  id: UUID;
  planning_id: UUID;
  user_id: UUID;
  kind: string;
  external_id: string;
  updated_at: ISODateString;
}
export type PlanningGoogleSyncInsert = Omit<
  PlanningGoogleSync,
  "id" | "updated_at"
> & { id?: UUID; updated_at?: ISODateString };

/** google_accounts — conexão do usuário com o Google */
export type GoogleAccount = {
  user_id: UUID;
  email: string | null;
  refresh_token: string;
  scope: string | null;
  cal_reunioes: string | null;
  cal_producao: string | null;
  cal_postagens: string | null;
  revoked_at: string | null;
  connected_at: ISODateString;
  updated_at: ISODateString;
}
export type GoogleAccountInsert = Omit<
  GoogleAccount,
  | "connected_at"
  | "updated_at"
  | "cal_reunioes"
  | "cal_producao"
  | "cal_postagens"
  | "revoked_at"
> & {
  cal_reunioes?: string | null;
  cal_producao?: string | null;
  cal_postagens?: string | null;
  revoked_at?: string | null;
  connected_at?: ISODateString;
  updated_at?: ISODateString;
};

/** google_sync — mapeia conteúdo -> evento/tarefa no Google, por usuário */
export type GoogleSync = {
  id: UUID;
  content_id: UUID;
  user_id: UUID;
  kind: string; // 'event' | 'task'
  external_id: string;
  updated_at: ISODateString;
}
export type GoogleSyncInsert = Omit<GoogleSync, "id" | "updated_at"> & {
  id?: UUID;
  updated_at?: ISODateString;
};

// Demandas gerais (tarefas fora do fluxo de conteúdo).
/** Uma etapa (subtarefa) de uma demanda. */
export type DemandStep = {
  label: string;
  done: boolean;
};

export type DemandRow = {
  id: string;
  title: string;
  description: string | null;
  category: string | null;
  assignee_ids: string[];
  client_id: string | null;
  due_date: string | null;
  status: string;
  created_by: string | null;
  google_task_id: string | null;
  steps: DemandStep[];
  archived_at: string | null;
  created_at: string;
  updated_at: string;
};
export type DemandInsert = {
  id?: string;
  title: string;
  description?: string | null;
  category?: string | null;
  assignee_ids?: string[];
  client_id?: string | null;
  due_date?: string | null;
  status?: string;
  created_by?: string | null;
  google_task_id?: string | null;
  steps?: DemandStep[];
  archived_at?: string | null;
  created_at?: string;
  updated_at?: string;
};

// -------------------------------------------------------------
// Tipos de Insert / Update (colunas com default são opcionais)
// -------------------------------------------------------------

export type ProfileInsert = Omit<Profile, "created_at" | "updated_at"> & {
  role?: UserRole;
  avatar_url?: string | null;
};
export type ProfileUpdate = Partial<Omit<Profile, "id" | "created_at" | "updated_at">>;

export type ClientInsert = Omit<
  Client,
  | "id"
  | "created_at"
  | "updated_at"
  | "is_internal"
  | "portal_token"
  | "portal_enabled"
  | "results_sheet_id"
  | "results_sheet_url"
> & {
  id?: UUID;
  active?: boolean;
  niche?: string | null;
  monthly_goal?: number | null;
  is_internal?: boolean;
  portal_token?: string | null;
  portal_enabled?: boolean;
  results_sheet_id?: string | null;
  results_sheet_url?: string | null;
};
export type ClientUpdate = Partial<Omit<Client, "id" | "created_at" | "updated_at">>;

export type ContentInsert = Omit<
  Content,
  | "id"
  | "created_at"
  | "updated_at"
  | "editing_queue_position"
  | "status"
  | "priority"
  | "requires_recording"
  | "participants"
  | "required_materials"
  | "revision_count"
  | "is_fixed_date"
  | "is_campaign"
  | "script"
  | "caption"
  | "reference_url"
  | "storyboard_url"
  | "recording_time"
  | "cover_source_id"
  | "editing_date"
  | "editing_time"
> & {
  id?: UUID;
  status?: ContentStatus;
  reference_url?: string | null;
  storyboard_url?: string | null;
  recording_time?: string | null;
  cover_source_id?: UUID | null;
  editing_date?: DateString | null;
  editing_time?: string | null;
  priority?: ContentPriority;
  requires_recording?: boolean;
  participants?: string[];
  required_materials?: string[];
  revision_count?: number;
  editing_queue_position?: number | null;
  is_fixed_date?: boolean;
  is_campaign?: boolean;
  script?: string | null;
  caption?: string | null;
};
export type ContentUpdate = Partial<Omit<Content, "id" | "created_at" | "updated_at">>;

export type ContentHistoryInsert = Omit<ContentHistory, "id" | "created_at"> & {
  id?: UUID;
};

export type CommentInsert = Omit<Comment, "id" | "created_at"> & {
  id?: UUID;
};

// -------------------------------------------------------------
// Tipo Database (formato compatível com @supabase/supabase-js)
// -------------------------------------------------------------

export type PushSubscriptionRow = {
  id: UUID;
  user_id: UUID;
  endpoint: string;
  subscription: Record<string, unknown>;
  user_agent: string | null;
  created_at: string;
  updated_at: string;
};
export type PushSubscriptionInsert = {
  id?: UUID;
  user_id: UUID;
  endpoint: string;
  subscription: Record<string, unknown>;
  user_agent?: string | null;
  created_at?: string;
  updated_at?: string;
};

export interface Database {
  public: {
    Tables: {
      profiles: {
        Row: Profile;
        Insert: ProfileInsert;
        Update: ProfileUpdate;
        Relationships: [];
      };
      clients: {
        Row: Client;
        Insert: ClientInsert;
        Update: ClientUpdate;
        Relationships: [];
      };
      contents: {
        Row: Content;
        Insert: ContentInsert;
        Update: ContentUpdate;
        Relationships: [];
      };
      content_history: {
        Row: ContentHistory;
        Insert: ContentHistoryInsert;
        Update: Partial<ContentHistoryInsert>;
        Relationships: [];
      };
      comments: {
        Row: Comment;
        Insert: CommentInsert;
        Update: Partial<CommentInsert>;
        Relationships: [];
      };
      client_files: {
        Row: ClientFile;
        Insert: ClientFileInsert;
        Update: Partial<ClientFileInsert>;
        Relationships: [];
      };
      client_onboarding: {
        Row: ClientOnboarding;
        Insert: ClientOnboardingInsert;
        Update: Partial<ClientOnboardingInsert>;
        Relationships: [];
      };
      client_reports: {
        Row: ClientReport;
        Insert: ClientReportInsert;
        Update: Partial<ClientReportInsert>;
        Relationships: [];
      };
      content_images: {
        Row: ContentImage;
        Insert: ContentImageInsert;
        Update: Partial<ContentImageInsert>;
        Relationships: [];
      };
      client_diagnostics: {
        Row: ClientDiagnostic;
        Insert: ClientDiagnosticInsert;
        Update: Partial<ClientDiagnosticInsert>;
        Relationships: [];
      };
      content_feedback: {
        Row: ContentFeedback;
        Insert: ContentFeedbackInsert;
        Update: Partial<ContentFeedbackInsert>;
        Relationships: [];
      };
      client_monthly_results: {
        Row: ClientMonthlyResult;
        Insert: ClientMonthlyResultInsert;
        Update: Partial<ClientMonthlyResultInsert>;
        Relationships: [];
      };
      client_weekly_notes: {
        Row: ClientWeeklyNote;
        Insert: ClientWeeklyNoteInsert;
        Update: Partial<ClientWeeklyNoteInsert>;
        Relationships: [];
      };
      action_plan_items: {
        Row: ActionPlanItem;
        Insert: ActionPlanItemInsert;
        Update: Partial<ActionPlanItemInsert>;
        Relationships: [];
      };
      client_checklist_items: {
        Row: ClientChecklistItem;
        Insert: ClientChecklistItemInsert;
        Update: Partial<ClientChecklistItemInsert>;
        Relationships: [];
      };
      plannings: {
        Row: Planning;
        Insert: PlanningInsert;
        Update: Partial<PlanningInsert>;
        Relationships: [];
      };
      google_accounts: {
        Row: GoogleAccount;
        Insert: GoogleAccountInsert;
        Update: Partial<GoogleAccountInsert>;
        Relationships: [];
      };
      google_sync: {
        Row: GoogleSync;
        Insert: GoogleSyncInsert;
        Update: Partial<GoogleSyncInsert>;
        Relationships: [];
      };
      planning_google_sync: {
        Row: PlanningGoogleSync;
        Insert: PlanningGoogleSyncInsert;
        Update: Partial<PlanningGoogleSyncInsert>;
        Relationships: [];
      };
      demands: {
        Row: DemandRow;
        Insert: DemandInsert;
        Update: Partial<DemandInsert>;
        Relationships: [];
      };
      push_subscriptions: {
        Row: PushSubscriptionRow;
        Insert: PushSubscriptionInsert;
        Update: Partial<PushSubscriptionInsert>;
        Relationships: [];
      };
      content_ideas: {
        Row: ContentIdea;
        Insert: ContentIdeaInsert;
        Update: Partial<ContentIdeaInsert>;
        Relationships: [];
      };
    };
    Views: Record<string, never>;
    Functions: Record<string, never>;
    Enums: {
      user_role: UserRole;
      content_status: ContentStatus;
      content_priority: ContentPriority;
    };
    CompositeTypes: Record<string, never>;
  };
}

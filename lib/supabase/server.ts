import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";
import { umaVezPorRequisicao } from "@/lib/uma-vez";
import type { Database } from "@/types";

/**
 * Cliente Supabase para uso em Server Components, Route Handlers e
 * Server Actions. Lê/grava a sessão a partir dos cookies da requisição.
 *
 * `cache` do React: UM cliente por requisição, não um por consulta.
 * Abrir o Dashboard criava trinta e um clientes, cada um lendo os
 * cookies de novo, para falar com o mesmo banco. O cache do React
 * dura o tempo de uma requisição e some junto com ela, então duas
 * pessoas nunca compartilham sessão.
 */
export const createClient = umaVezPorRequisicao(function criar() {
  const cookieStore = cookies();

  return createServerClient<Database>(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll() {
          return cookieStore.getAll();
        },
        setAll(
          cookiesToSet: {
            name: string;
            value: string;
            options?: Record<string, unknown>;
          }[],
        ) {
          try {
            cookiesToSet.forEach(({ name, value, options }) =>
              cookieStore.set(name, value, options),
            );
          } catch {
            // O método setAll pode ser chamado a partir de um Server Component.
            // Isso é seguro de ignorar quando há um middleware atualizando a sessão.
          }
        },
      },
    },
  );
});

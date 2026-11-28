import * as React from "react";

/**
 * Uma leitura, uma vez por requisição.
 *
 * O Dashboard abria com trinta e uma consultas e dez delas eram
 * iguais byte a byte: cada tela monta o que precisa sem saber o que
 * a vizinha já pediu. Envolver a leitura aqui faz a segunda chamada
 * devolver a primeira resposta, dentro da MESMA requisição. Nada é
 * guardado entre requisições, então ninguém vê dado de ontem nem
 * dado de outra pessoa.
 *
 * POR QUE NÃO IMPORTAR `cache` DIRETO DO REACT
 *
 * O `cache` só existe no react quando ele é carregado na condição
 * `react-server`, que é como o Next carrega os Server Components. Em
 * qualquer outro lugar, um teste de componente por exemplo, o
 * import existe mas o valor é `undefined`, e aí o módulo inteiro
 * quebra com "cache is not a function" por causa de uma otimização
 * que nem é o assunto daquele teste.
 *
 * Aqui ele é lido com cuidado: tem `cache`, memoriza; não tem,
 * devolve a função como ela é. O pior caso é a consulta sair duas
 * vezes, que é exatamente o que acontecia antes.
 */
type Leitura = (...args: never[]) => unknown;

const doReact = (React as { cache?: <T extends Leitura>(fn: T) => T }).cache;

export const umaVezPorRequisicao: <T extends Leitura>(fn: T) => T =
  doReact ?? ((fn) => fn);

-- Incremental filter preview: evaluate one metric only against IDs surviving the previous step.
-- The caller supplies the candidate IDs, so later conditions never scan the full games table.
CREATE OR REPLACE FUNCTION public.filtrar_ids_por_metrica(
  p_game_ids bigint[],
  p_condition jsonb
)
RETURNS bigint[]
LANGUAGE sql
STABLE
AS $function$
WITH condition_config AS (
  SELECT
    m.id AS metric_id,
    COALESCE(NULLIF(p_condition->>'equipe',''), m.equipe, 'CASA') AS team,
    UPPER(COALESCE(NULLIF(p_condition->>'contexto',''), m.contexto, 'GERAL')) AS ctx,
    COALESCE(m.janela_jogos, 5) AS win,
    COALESCE(m.minimo_jogos, 4) AS min_games,
    COALESCE(m.operacao, 'MEDIA') AS operation,
    NULLIF(p_condition->>'metrica_comparada_id','')::bigint AS compare_id,
    COALESCE(NULLIF(p_condition->>'equipe',''), cm.equipe, 'CASA') AS compare_team,
    UPPER(COALESCE(NULLIF(p_condition->>'contexto',''), cm.contexto, 'GERAL')) AS compare_ctx,
    COALESCE(cm.janela_jogos, 5) AS compare_win,
    COALESCE(cm.minimo_jogos, 4) AS compare_min,
    COALESCE(cm.operacao, 'MEDIA') AS compare_operation,
    COALESCE(p_condition->>'operador','>') AS op,
    NULLIF(p_condition->>'valor','')::numeric AS target_value
  FROM public.metricas_config m
  LEFT JOIN public.metricas_config cm
    ON cm.id = NULLIF(p_condition->>'metrica_comparada_id','')::bigint
  WHERE m.id = (p_condition->>'metrica_id')::bigint
),
evaluated AS (
  SELECT candidate.id,
    v.valor AS value,
    COALESCE(rhs.valor, c.target_value) AS compare_value,
    c.op,
    c.compare_id,
    c.target_value
  FROM unnest(COALESCE(p_game_ids, ARRAY[]::bigint[])) AS candidate(id)
  CROSS JOIN condition_config c
  LEFT JOIN public.metricas_cache v
    ON v.jogo_id = candidate.id
   AND v.metrica_id = c.metric_id
   AND v.equipe = c.team AND v.contexto = c.ctx
   AND v.janela = c.win AND v.minimo = c.min_games
   AND v.operacao = c.operation
  LEFT JOIN public.metricas_cache rhs
    ON c.compare_id IS NOT NULL
   AND rhs.jogo_id = candidate.id
   AND rhs.metrica_id = c.compare_id
   AND rhs.equipe = c.compare_team AND rhs.contexto = c.compare_ctx
   AND rhs.janela = c.compare_win AND rhs.minimo = c.compare_min
   AND rhs.operacao = c.compare_operation
)
SELECT COALESCE(array_agg(id ORDER BY id), ARRAY[]::bigint[])
FROM evaluated
WHERE value IS NOT NULL
  AND compare_value IS NOT NULL
  AND CASE op
    WHEN '>' THEN value > compare_value
    WHEN '>=' THEN value >= compare_value
    WHEN '<' THEN value < compare_value
    WHEN '<=' THEN value <= compare_value
    WHEN '=' THEN value = compare_value
    WHEN '<>' THEN value <> compare_value
    ELSE false
  END;
$function$;

COMMENT ON FUNCTION public.filtrar_ids_por_metrica(bigint[], jsonb)
IS 'Applies a single filter metric only to supplied game IDs, enabling sequential/incremental filter previews.';

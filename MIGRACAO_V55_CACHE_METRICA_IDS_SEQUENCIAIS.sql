CREATE OR REPLACE FUNCTION public.preencher_cache_metrica_filtro_ids_lote(
  p_metrica_id bigint,
  p_equipe text DEFAULT 'CASA',
  p_contexto text DEFAULT 'GERAL',
  p_game_ids bigint[] DEFAULT ARRAY[]::bigint[]
)
RETURNS jsonb
LANGUAGE plpgsql
AS $function$
DECLARE
  r record;
  n integer := 0;
  v_team text;
  v_ctx text;
  v_window integer;
  v_minimum integer;
  v_operation text;
  v_updated timestamptz;
BEGIN
  v_team := CASE WHEN upper(coalesce(nullif(trim(p_equipe),''),'')) IN ('VISITANTE','FORA','AWAY') THEN 'VISITANTE' ELSE 'CASA' END;
  v_ctx := upper(coalesce(nullif(trim(p_contexto),''),'GERAL'));
  SELECT janela_jogos,minimo_jogos,operacao,atualizado_em
    INTO v_window,v_minimum,v_operation,v_updated
  FROM public.metricas_config
  WHERE id=p_metrica_id AND coalesce(ativa,true)=true;
  IF NOT FOUND THEN RAISE EXCEPTION 'Métrica não encontrada ou inativa.'; END IF;
  FOR r IN
    SELECT DISTINCT x.id
    FROM unnest(coalesce(p_game_ids,ARRAY[]::bigint[])) AS x(id)
    WHERE x.id IS NOT NULL
      AND NOT EXISTS (
        SELECT 1 FROM public.metricas_cache mc
        WHERE mc.metrica_id=p_metrica_id AND mc.jogo_id=x.id
          AND mc.equipe=v_team AND mc.contexto=v_ctx
          AND mc.janela IS NOT DISTINCT FROM v_window
          AND mc.minimo IS NOT DISTINCT FROM v_minimum
          AND mc.operacao IS NOT DISTINCT FROM v_operation
          AND mc.config_atualizado_em IS NOT DISTINCT FROM v_updated
      )
    ORDER BY x.id
    LIMIT 500
  LOOP
    PERFORM public.calcular_metrica_jogo_filtro_v59(p_metrica_id,r.id,v_team,v_ctx);
    n := n+1;
  END LOOP;
  RETURN jsonb_build_object('processed',n,'done',true,'candidate_count',coalesce(cardinality(p_game_ids),0));
END;
$function$;

COMMENT ON FUNCTION public.preencher_cache_metrica_filtro_ids_lote(bigint,text,text,bigint[])
IS 'Populates metric cache only for game IDs surviving previous filter steps, in batches of 500.';

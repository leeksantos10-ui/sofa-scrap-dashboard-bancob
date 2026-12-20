-- V56: acelera a busca de jogos anteriores nas métricas históricas.
-- Mantém os cálculos e os dados existentes; apenas cria índices de apoio.
CREATE INDEX IF NOT EXISTS idx_jogos_confronto_mandante_data
ON public.jogos (split_part("CONFRONTO", ' x ', 1), "DATA" DESC);

CREATE INDEX IF NOT EXISTS idx_jogos_confronto_visitante_data
ON public.jogos (split_part("CONFRONTO", ' x ', 2), "DATA" DESC);

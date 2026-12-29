-- Panchina: va tutta la rosa disponibile (si può rifare)
do $do$
declare r record; d text; n text;
begin
  for r in select p.oid, p.proname from pg_proc p join pg_namespace s on s.oid = p.pronamespace
    where s.nspname = 'public' and p.proname in ('lm_salva_prepartita','lm_schieramento','lm_formazione_auto','lm_simula','lm_avanza') loop
    d := pg_get_functiondef(r.oid); n := d;
    if r.proname = 'lm_salva_prepartita' then
      n := replace(n, 'if coalesce(array_length(p_panchina, 1), 0) > 7 then raise exception ''In panchina al massimo 7 giocatori''; end if;', '');
    elsif r.proname = 'lm_schieramento' then
      n := replace(n, 'from unnest(pp.panchina) with ordinality u(x, o)', 'from unnest(''{}''::bigint[]) with ordinality u(x, o)');
      n := replace(n, ' limit greatest(0, 7 - coalesce(array_length(pan, 1), 0))) z', ') z');
    elsif r.proname = 'lm_formazione_auto' then
      n := replace(n, 'order by gen desc limit 7) x', 'order by gen desc) x');
    elsif r.proname = 'lm_simula' then
      n := replace(n, 'pan := array[array[0,0,0,0,0,0,0]::bigint[], array[0,0,0,0,0,0,0]::bigint[]];', 'pan := array_fill(0::bigint, array[2, 80]);');
      n := replace(n, 'for i in 1..7 loop pan[side][i]', 'for i in 1..80 loop pan[side][i]');
      n := replace(n, '''pan1'', pan[1:1][1:7], ''pan2'', pan[2:2][1:7]', '''pan1'', pan[1:1][1:80], ''pan2'', pan[2:2][1:80]');
    else
      n := replace(n, 'generate_series(1, 7) b(n)', 'generate_series(1, 80) b(n)');
      n := replace(n, 'for bj in 1..7 loop', 'for bj in 1..80 loop');
      -- il vice non manda un portiere in campo al posto di un giocatore di movimento (e viceversa)
      n := replace(n, 'continue when (case when side = 1 then pan1[bj] else pan2[bj] end) = 0;',
        'continue when coalesce(case when side = 1 then pan1[bj] else pan2[bj] end, 0) = 0;
              continue when ((select ruolo from public.giocatori where id = case when side = 1 then pan1[bj] else pan2[bj] end) = ''POR'') <> (posto[o + i] = ''POR'');');
    end if;
    if n <> d then execute n; end if;
  end loop;
end $do$;

select 'Panchina pronta' as esito;

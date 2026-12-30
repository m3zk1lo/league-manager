-- Passo: CENTRO ALLENAMENTO. +1 punto ogni 2 livelli (2: +1, 4: +2, 6: +3, 8: +4, 10: +5). Si può rieseguire.
create or replace function public.lm_trg_allena_partita() returns trigger
language plpgsql security definer set search_path = public as $$
declare i int; cid int; mio int; suo int;
begin
  if new.amichevole and not new.prova then return new; end if;
  for i in 1..2 loop
    cid := case i when 1 then new.casa else new.trasferta end;
    mio := case i when 1 then new.gol_casa else new.gol_trasferta end;
    suo := case i when 1 then new.gol_trasferta else new.gol_casa end;
    update public.club set
        punti_all = punti_all + p.n, punti_nuovi = punti_nuovi + p.n
      from (select (case when mio > suo then 5 when mio = suo then 4 else 3 end)
                   + coalesce((strutture->>'allen')::int, 1) / 2 as n from public.club where id = cid) p
      where id = cid and manager_id is not null;
  end loop;
  update public.giocatori g set ruolo_fatti = least(g.ruolo_serve, g.ruolo_fatti + 1)
    from public.risultati_segreti r
    where r.partita_id = new.id and r.voti ? g.id::text and g.ruolo_nuovo is not null and g.ruolo_fatti < g.ruolo_serve;
  return new;
end $$;
revoke all on function public.lm_trg_allena_partita() from public, anon, authenticated;

select 'Centro allenamento aggiornato' as esito;

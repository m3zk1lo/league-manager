-- Passo: INFERMERIA. Gli infortuni in partita durano l'8% in meno per ogni livello sopra il primo. Si può rieseguire.
create or replace function public.lm_trg_infortuni() returns trigger
language plpgsql volatile security definer set search_path = public as $$
declare r record; ore int; torna timestamptz;
begin
  if not (new.stato = 'finita' and old.stato = 'in_corso') or new.amichevole then return new; end if;
  for r in select e.giocatore_id g, coalesce((e.dati->>'giorni')::int, 1) giorni, x.cognome, c.manager_id,
        coalesce((c.strutture->>'medico')::int, 1) liv
      from public.eventi e join public.giocatori x on x.id = e.giocatore_id join public.club c on c.id = x.club_id
      where e.partita_id = new.id and e.tipo = 'infortunio' loop
    ore := greatest(1, round(r.giorni * 24 * (1 - 0.08 * (least(greatest(r.liv, 1), 10) - 1))))::int;
    update public.giocatori set infortunio_fino = greatest(coalesce(infortunio_fino, now()), now() + make_interval(hours => ore))
      where id = r.g returning infortunio_fino into torna;
    if r.manager_id is not null then
      insert into public.posta (manager_id, icona, mittente, titolo, testo)
        values (r.manager_id, '🚑', 'Medico', 'Infortunio', r.cognome || ' si è fatto male in partita: fuori per circa ' || ore
          || case when ore = 1 then ' ora' else ' ore' end || ', torna il ' || to_char(torna at time zone 'Europe/Rome', 'DD/MM "alle" HH24:MI') || '.');
    end if;
  end loop;
  return new;
end $$;
revoke all on function public.lm_trg_infortuni() from public, anon, authenticated;

select 'Infermeria attiva' as esito;

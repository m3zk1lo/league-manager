-- il fiato torna più in fretta: 8% all'ora (16% a Riposo), più i fisioterapisti
create or replace function public.lm_recupero() returns void
language sql volatile security definer set search_path = public as $$
  update public.giocatori g set fiato = least(100, g.fiato + round((case when g.intensita = 0 then 16 else 8 end) + 0.5 * (coalesce((k.strutture->>'fisio')::int, 1) - 1)))
    from public.club k where k.id = g.club_id and g.fiato < 100 $$;
revoke all on function public.lm_recupero() from public, anon, authenticated;

select 'Recupero più veloce pronto' as risultato;

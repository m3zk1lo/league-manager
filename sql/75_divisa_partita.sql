-- Passo: DIVISA DI OGNI PARTITA (1ª, 2ª o 3ª, scelta fino al fischio d'inizio). Si può rieseguire.
create table if not exists public.divise_partita (
  partita_id bigint not null references public.partite(id) on delete cascade,
  club_id int not null references public.club(id) on delete cascade,
  n int not null check (n between 1 and 3),
  primary key (partita_id, club_id)
);
alter table public.divise_partita enable row level security;
drop policy if exists leggi on public.divise_partita;
create policy leggi on public.divise_partita for select to authenticated using (true);
revoke all on public.divise_partita from anon, authenticated;
grant select on public.divise_partita to authenticated;

create or replace function public.lm_scegli_divisa_partita(p_partita bigint, p_n int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club();
begin
  if cid is null then raise exception 'Non hai un club'; end if;
  if p_n is null or p_n not between 1 and 3 then raise exception 'Divisa non valida'; end if;
  if not exists (select 1 from public.partite where id = p_partita and cid in (casa, trasferta)
                 and stato = 'programmata' and inizio > now()) then
    raise exception 'La divisa si sceglie solo prima del fischio d''inizio';
  end if;
  insert into public.divise_partita values (p_partita, cid, p_n)
    on conflict (partita_id, club_id) do update set n = excluded.n;
  return 'Divisa scelta';
end $$;
revoke all on function public.lm_scegli_divisa_partita(bigint, int) from public, anon;
grant execute on function public.lm_scegli_divisa_partita(bigint, int) to authenticated;

-- chi lascia il club perde anche le scelte per le partite ancora da giocare
create or replace function public.lm_divise_reset() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.manager_id is distinct from old.manager_id then
    new.divise := null;
    delete from public.divise_partita d using public.partite p
      where p.id = d.partita_id and d.club_id = old.id and p.stato = 'programmata';
  end if;
  return new;
end $$;

select 'Divisa della partita pronta' as esito;

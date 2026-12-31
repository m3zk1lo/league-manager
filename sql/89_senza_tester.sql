-- La Scalata · niente più tester, e iscrizioni aperte solo da sabato 2 gennaio 2027 alle 12:00.
create or replace function public.lm_e_tester() returns boolean
language sql stable security definer set search_path = public as $$ select false $$;
update public.manager set tester = false;
create or replace function public.lm_trg_iscrizioni() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if now() < timestamptz '2027-01-02 12:00:00+01' then raise exception 'Le iscrizioni aprono sabato 2 gennaio dalle 12:00'; end if;
  if not public.lm_on('iscrizioni') then raise exception 'Le iscrizioni sono chiuse per ora'; end if;
  return new;
end $$;
select 'Tester tolti e iscrizioni dal 2 gennaio alle 12' as esito;

-- Il testo di «Come pago?» (può contenere un numero di telefono) sta in una tabella chiusa:
-- prima era in «impostazioni», che leggono tutti. Va eseguito dopo l'84; se si riesegue l'84, rieseguire anche questo.
create table if not exists public.come_pago (uno boolean primary key default true check (uno), testo text not null);
alter table public.come_pago enable row level security;
revoke all on public.come_pago from anon, authenticated;
delete from public.impostazioni where chiave = 'come_pago';

create or replace function public.lm_admin_come_pago(p_testo text) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  insert into public.come_pago (testo) values (left(trim(coalesce(p_testo, '')), 500))
    on conflict (uno) do update set testo = excluded.testo;
  perform public.lm_log('come_pago', '{}');
end $$;

-- la funzione che dà il testo al telefono (solo agli iscritti) ora lo prende dalla tabella chiusa
do $$
declare d text := pg_get_functiondef('public.lm_mio_abbonamento()'::regprocedure);
  vecchio text := '(select valore #>> ''{}'' from public.impostazioni where chiave = ''come_pago'')';
begin
  if position('public.come_pago' in d) > 0 then return; end if;
  if position(vecchio in d) = 0 then raise exception 'lm_mio_abbonamento è diversa dal previsto'; end if;
  execute replace(d, vecchio, '(select nullif(testo, '''') from public.come_pago)');
end $$;

select 'Numero al sicuro' as esito;

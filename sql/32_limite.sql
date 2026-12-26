-- Passo 16 · Vendere al computer con il LIMITE SEGRETO (banco «Vendere con il limite segreto»)
-- Ogni offerta ha un massimo nascosto (+5%..+30%) che nessun telefono può leggere.
-- Il manager vede solo il consiglio del direttore sportivo (interesse e motivi).

create table if not exists public.offerte_cpu_segreti (
  offerta_id bigint primary key references public.offerte_cpu(id) on delete cascade,
  limite bigint not null
);
alter table public.offerte_cpu_segreti enable row level security;   -- nessuna policy e nessun grant: illeggibile
revoke all on public.offerte_cpu_segreti from anon, authenticated;

alter table public.offerte_cpu add column if not exists interesse int;     -- 0..100, per la barra
alter table public.offerte_cpu add column if not exists motivi text[];

-- calcola interesse, motivi e limite per un'offerta
create or replace function public.lm_offerta_cpu_segreto(p_id bigint) returns void
language plpgsql volatile security definer set search_path = public as $$
declare o public.offerte_cpu; g public.giocatori; c public.club; nrep int; need float; cash float; age float; k float; lim bigint; mot text[] := '{}';
begin
  select * into o from public.offerte_cpu where id = p_id;
  select * into g from public.giocatori where id = o.giocatore_id;
  select * into c from public.club where id = o.club;
  select count(*) into nrep from public.giocatori x where x.club_id = c.id and public.lm_gruppo(x.ruolo) = public.lm_gruppo(g.ruolo);
  need := case public.lm_gruppo(g.ruolo) when 'POR' then greatest(0, least(1, (3 - nrep) / 2.0)) else greatest(0, least(1, (7 - nrep) / 4.0)) end;
  need := least(1, greatest(0, need * 0.8 + random() * 0.2));
  cash := least(1, greatest(0, (c.soldi::float / greatest(o.importo, 1) - 1) / 6));
  age := case when g.eta <= 23 then 1 when g.eta >= 30 then 0 else 0.5 end;
  k := need * 0.5 + cash * 0.3 + age * 0.2;
  lim := floor(o.importo * (1.05 + 0.25 * k) / 10000) * 10000;
  if need > 0.66 then mot := mot || ('cercano proprio un ' || g.ruolo); elsif need < 0.33 then mot := mot || 'in quel ruolo sono già coperti'::text; end if;
  if cash > 0.66 then mot := mot || 'hanno soldi in cassa'::text; elsif cash < 0.33 then mot := mot || 'hanno pochi soldi'::text; end if;
  if age = 1 then mot := mot || 'piace perché è giovane'::text; elsif age = 0 then mot := mot || 'l''età non aiuta'::text; end if;
  insert into public.offerte_cpu_segreti (offerta_id, limite) values (o.id, lim)
    on conflict (offerta_id) do update set limite = excluded.limite;
  update public.offerte_cpu set interesse = round(k * 100), motivi = mot where id = o.id;
end $$;

-- ogni offerta nuova riceve il suo segreto
create or replace function public.lm_trg_offerta_cpu() returns trigger
language plpgsql security definer set search_path = public as $$
begin perform public.lm_offerta_cpu_segreto(new.id); return null; end $$;
drop trigger if exists lm_offerta_cpu_segreto on public.offerte_cpu;
create trigger lm_offerta_cpu_segreto after insert on public.offerte_cpu for each row execute function public.lm_trg_offerta_cpu();

-- le offerte già aperte prendono subito il loro segreto
do $$ declare r record; begin
  for r in select id from public.offerte_cpu o where stato in ('attesa','controfferta')
    and not exists (select 1 from public.offerte_cpu_segreti s where s.offerta_id = o.id) loop
    perform public.lm_offerta_cpu_segreto(r.id);
  end loop;
end $$;

-- risposta del manager con il limite segreto
create or replace function public.lm_rispondi_cpu(p_id bigint, p_azione text, p_importo bigint default null) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare o public.offerte_cpu; lim bigint; cn text; v bigint;
begin
  select * into o from public.offerte_cpu where id = p_id and manager = auth.uid() for update;
  if o.id is null or o.stato not in ('attesa','controfferta') or o.scade < now() then raise exception 'Offerta non più valida'; end if;
  select nome into cn from public.club where id = o.club;
  if p_azione = 'rifiuta' then
    update public.offerte_cpu set stato = 'rifiutata' where id = o.id;
    return jsonb_build_object('esito', 'rifiutata', 'testo', 'Offerta rifiutata');
  elsif p_azione = 'accetta' then
    perform public.lm_offerta_cpu_esegui(o.id, case when o.stato = 'controfferta' then o.richiesta else o.importo end);
    return jsonb_build_object('esito', 'fatta', 'testo', 'Affare fatto!');
  elsif p_azione = 'chiedi' then
    if o.stato = 'controfferta' then raise exception 'Il club ti ha già detto il suo massimo: accetta o rifiuta'; end if;
    v := round(coalesce(p_importo, 0) / 10000.0)::bigint * 10000;
    if v <= o.importo then raise exception 'Chiedi più di %', public.lm_eur(o.importo); end if;
    select limite into lim from public.offerte_cpu_segreti where offerta_id = o.id;
    if lim is null then perform public.lm_offerta_cpu_segreto(o.id); select limite into lim from public.offerte_cpu_segreti where offerta_id = o.id; end if;
    update public.offerte_cpu set giri = giri + 1 where id = o.id;
    if v <= lim then
      perform public.lm_offerta_cpu_esegui(o.id, v);
      return jsonb_build_object('esito', 'fatta', 'testo', cn || ' accetta: venduto a ' || public.lm_eur(v));
    elsif v <= lim * 1.1 then
      update public.offerte_cpu set stato = 'controfferta', richiesta = lim where id = o.id;
      return jsonb_build_object('esito', 'controfferta', 'testo', cn || ': «Più di ' || public.lm_eur(lim) || ' non possiamo.»');
    else
      update public.offerte_cpu set stato = 'ritirata', nota = 'Hai chiesto troppo: il loro massimo era ' || public.lm_eur(lim) where id = o.id;
      return jsonb_build_object('esito', 'ritirata', 'testo', cn || ': «Troppo.» Si ritirano. Il loro massimo era ' || public.lm_eur(lim));
    end if;
  end if;
  raise exception 'Azione sconosciuta';
end $$;

-- per il telefono: in più interesse e motivi (il limite resta segreto)
create or replace function public.lm_vendite_info() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int := public.lm_mio_club();
begin
  return jsonb_build_object(
    'rosa', (select count(*) from public.giocatori where club_id = cid),
    'lista', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'eta', g.eta, 'gen', g.gen, 'stelle', g.stelle,
        'valore', g.valore, 'prezzo', g.lista_prezzo, 'prestito', g.prestito_da is not null) order by g.lista_prezzo is null, g.gen desc)
      from public.giocatori g where g.club_id = cid), '[]'::jsonb),
    'offerte', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'stato', o.stato, 'importo', o.importo, 'richiesta', o.richiesta, 'giri', o.giri,
        'scade', o.scade, 'nota', o.nota, 'creata', o.creata, 'club', c.nome, 'livello', public.lm_livello(c.id),
        'interesse', coalesce(o.interesse, 50), 'motivi', coalesce(to_jsonb(o.motivi), '[]'::jsonb),
        'g', jsonb_build_object('id', g.id, 'nome', g.nome, 'cognome', g.cognome, 'ruolo', g.ruolo, 'gen', g.gen, 'stelle', g.stelle, 'valore', g.valore, 'prezzo', g.lista_prezzo)) order by o.creata desc)
      from public.offerte_cpu o join public.giocatori g on g.id = o.giocatore_id join public.club c on c.id = o.club
      where o.manager = auth.uid() and (o.stato in ('attesa','controfferta') or o.creata > now() - interval '7 days')), '[]'::jsonb));
end $$;

revoke all on function public.lm_offerta_cpu_segreto(bigint), public.lm_trg_offerta_cpu() from public, anon, authenticated;

select 'Limite segreto pronto' as fatto;

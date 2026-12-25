-- ============================================================
-- La Scalata · Passo 9: scambi di giocatori tra manager
-- Max 3 giocatori per parte + soldi, equilibrio 70%, 48 ore,
-- 2 scambi a settimana (1 con lo stesso), giocatore bloccato 14 giorni,
-- rose 16-25 e limite stelle, tassa 10% sui soldi,
-- commissione 5 Talenti a testa solo se lo scambio si fa,
-- l'admin può annullare entro 24 ore.
-- ============================================================

alter table public.giocatori add column if not exists scambiato_il timestamptz;

insert into public.impostazioni (chiave, valore) values ('scambi', 'true'), ('scambi_giorni', '7')
on conflict (chiave) do nothing;

create table if not exists public.scambi (
  id bigserial primary key,
  da int not null references public.club(id) on delete cascade,      -- chi propone
  a int not null references public.club(id) on delete cascade,       -- chi riceve la proposta
  da_mgr uuid references public.manager(id) on delete set null,
  a_mgr uuid references public.manager(id) on delete set null,
  dai bigint[] not null default '{}',      -- giocatori che passano da «da» ad «a»
  ricevi bigint[] not null default '{}',   -- giocatori che passano da «a» a «da»
  soldi bigint not null default 0,         -- > 0 paga «da», < 0 paga «a»
  messaggio text,
  stato text not null default 'attesa' check (stato in ('attesa','fatto','rifiutato','ritirato','scaduto','annullato','controproposta')),
  risposta_a bigint references public.scambi(id) on delete set null,
  nomi jsonb not null default '{}',        -- nomi dei giocatori (per la storia)
  creato timestamptz not null default now(),
  scade timestamptz not null default now() + interval '48 hours',
  deciso timestamptz
);
create index if not exists scambi_da_ix on public.scambi (da, creato desc);
create index if not exists scambi_a_ix on public.scambi (a, creato desc);
alter table public.scambi enable row level security;
drop policy if exists leggi on public.scambi;
create policy leggi on public.scambi for select using (auth.uid() in (da_mgr, a_mgr));
revoke all on public.scambi from anon, authenticated;
grant select on public.scambi to authenticated;

drop trigger if exists lm_regole on public.scambi;
create trigger lm_regole before insert on public.scambi for each row execute function public.lm_trg_regole();

-- l'admin può accendere/spegnere gli scambi e cambiare i giorni minimi
create or replace function public.lm_admin_imposta(p_chiave text, p_valore jsonb) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  if p_chiave not in ('iscrizioni', 'solo_tester', 'aste', 'chat', 'pagamenti', 'manutenzione', 'prova_ripeti', 'scambi', 'scambi_giorni') then raise exception 'Impostazione sconosciuta'; end if;
  insert into public.impostazioni values (p_chiave, p_valore) on conflict (chiave) do update set valore = excluded.valore;
  perform public.lm_log('imposta', jsonb_build_object(p_chiave, p_valore));
end $$;

-- messaggio privato di avviso (se la chat è chiusa non blocca lo scambio)
create or replace function public.lm_scambio_avvisa(p_da uuid, p_a uuid, p_testo text) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  if p_da is null or p_a is null then return; end if;
  begin insert into public.privati (da, a, testo) values (p_da, p_a, p_testo);
  exception when others then null; end;
end $$;

create or replace function public.lm_nomi_gioc(p_ids bigint[]) returns text
language sql stable security definer set search_path = public as $$
  select coalesce(string_agg(cognome || ' (' || ruolo || ' ' || gen || ')', ', ' order by gen desc), '') from public.giocatori where id = any(p_ids) $$;

-- tutti i controlli: si usano quando si propone e di nuovo quando si accetta
create or replace function public.lm_scambio_controlla(p_da int, p_a int, p_dai bigint[], p_ricevi bigint[], p_soldi bigint, p_escludi bigint default null) returns void
language plpgsql stable security definer set search_path = public as $$
declare cda public.club; ca public.club; mda public.manager; ma public.manager; gg int; n int;
  vda bigint; va bigint; x bigint; g public.giocatori; paga int; libero bigint;
begin
  if not public.lm_on('scambi') and not public.lm_e_admin() then raise exception 'Gli scambi sono chiusi per ora'; end if;
  if (public.lm_imp('manutenzione')->>'on')::boolean and not public.lm_e_admin() then raise exception 'Il gioco è in manutenzione'; end if;
  if p_da = p_a then raise exception 'Non puoi scambiare con te stesso'; end if;
  select * into cda from public.club where id = p_da;
  select * into ca from public.club where id = p_a;
  if cda.manager_id is null or ca.manager_id is null then raise exception 'Si scambia solo con club di manager veri'; end if;
  select * into mda from public.manager where id = cda.manager_id;
  select * into ma from public.manager where id = ca.manager_id;
  if mda.bloccato or ma.bloccato then raise exception 'Uno dei due account è bloccato'; end if;
  gg := coalesce((public.lm_imp('scambi_giorni'))::text::int, 7);
  if mda.creato_il > now() - make_interval(days => gg) or ma.creato_il > now() - make_interval(days => gg) then
    raise exception 'Servono almeno % giorni di gioco a tutti e due i manager', gg;
  end if;
  p_dai := coalesce(p_dai, '{}'); p_ricevi := coalesce(p_ricevi, '{}');
  if cardinality(p_dai) > 3 or cardinality(p_ricevi) > 3 then raise exception 'Massimo 3 giocatori per parte'; end if;
  if cardinality(p_dai) + cardinality(p_ricevi) = 0 then raise exception 'Scegli almeno un giocatore'; end if;
  if (select count(distinct v) from unnest(p_dai || p_ricevi) v) <> cardinality(p_dai) + cardinality(p_ricevi) then raise exception 'Giocatore ripetuto'; end if;
  if abs(coalesce(p_soldi, 0)) > 100000000 then raise exception 'Troppi soldi'; end if;

  vda := greatest(coalesce(p_soldi, 0), 0); va := greatest(-coalesce(p_soldi, 0), 0);
  foreach x in array p_dai || p_ricevi loop
    select * into g from public.giocatori where id = x;
    if g.id is null then raise exception 'Giocatore non trovato'; end if;
    if x = any(p_dai) and g.club_id is distinct from p_da then raise exception '% non è più nella rosa di chi lo dà', g.cognome; end if;
    if x = any(p_ricevi) and g.club_id is distinct from p_a then raise exception '% non è più nella rosa di chi lo dà', g.cognome; end if;
    if exists (select 1 from public.aste where giocatore_id = x and not chiusa) then raise exception '% è all''asta', g.cognome; end if;
    if g.scambiato_il > now() - interval '14 days' then raise exception '% è stato scambiato da poco: bloccato per 14 giorni', g.cognome; end if;
    if coalesce(g.ritiro, false) then raise exception '% si ritira a fine stagione', g.cognome; end if;
    if x = any(p_dai) then
      vda := vda + g.valore;
      if g.stelle > public.lm_max_stelle(p_a) then raise exception '% ha troppe stelle per la categoria dell''altro club', g.cognome; end if;
    else
      va := va + g.valore;
      if g.stelle > public.lm_max_stelle(p_da) then raise exception '% ha troppe stelle per la tua categoria', g.cognome; end if;
    end if;
  end loop;
  if least(vda, va) < 0.7 * greatest(vda, va) then
    raise exception 'Scambio troppo sbilanciato: una parte deve valere almeno il 70%% dell''altra';
  end if;

  -- rose tra 16 e 25
  if public.lm_posti(p_da) - cardinality(p_dai) + cardinality(p_ricevi) > 25 then raise exception 'Il tuo club supererebbe i 25 posti'; end if;
  if public.lm_posti(p_a) - cardinality(p_ricevi) + cardinality(p_dai) > 25 then raise exception 'L''altro club supererebbe i 25 posti'; end if;
  if (select count(*) from public.giocatori where club_id = p_da) - (select count(*) from public.aste where venditore = p_da and not chiusa)
     - cardinality(p_dai) + cardinality(p_ricevi) < 16 then raise exception 'Il tuo club scenderebbe sotto i 16 giocatori'; end if;
  if (select count(*) from public.giocatori where club_id = p_a) - (select count(*) from public.aste where venditore = p_a and not chiusa)
     - cardinality(p_ricevi) + cardinality(p_dai) < 16 then raise exception 'L''altro club scenderebbe sotto i 16 giocatori'; end if;

  -- soldi (chi paga deve averli, niente rosso)
  if coalesce(p_soldi, 0) <> 0 then
    paga := case when p_soldi > 0 then p_da else p_a end;
    select soldi - public.lm_soldi_bloccati(paga) into libero from public.club where id = paga;
    if libero < abs(p_soldi) then raise exception 'Chi paga non ha abbastanza soldi liberi'; end if;
  end if;

  -- partite in corso
  if exists (select 1 from public.partite p where p.stato = 'in_corso' and (p.casa in (p_da, p_a) or p.trasferta in (p_da, p_a))) then
    raise exception 'Aspetta che finiscano le partite in corso';
  end if;

  -- limiti a settimana
  select count(*) into n from public.scambi where stato = 'fatto' and deciso > now() - interval '7 days' and p_da in (da, a) and id is distinct from p_escludi;
  if n >= 2 then raise exception 'Hai già fatto 2 scambi questa settimana'; end if;
  select count(*) into n from public.scambi where stato = 'fatto' and deciso > now() - interval '7 days' and p_a in (da, a) and id is distinct from p_escludi;
  if n >= 2 then raise exception 'L''altro manager ha già fatto 2 scambi questa settimana'; end if;
  if exists (select 1 from public.scambi where stato = 'fatto' and deciso > now() - interval '7 days'
             and ((da = p_da and a = p_a) or (da = p_a and a = p_da))) then
    raise exception 'Con questo manager hai già fatto uno scambio questa settimana';
  end if;
end $$;

-- proporre (o fare una controproposta)
create or replace function public.lm_proponi_scambio(p_a int, p_dai bigint[], p_ricevi bigint[], p_soldi bigint, p_msg text, p_risposta bigint default null) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); ca public.club; s public.scambi; sid bigint; nm jsonb;
begin
  if (select talenti from public.manager where id = auth.uid()) < 5 then raise exception 'Servono 5 Talenti per la commissione'; end if;
  if p_risposta is not null then
    select * into s from public.scambi where id = p_risposta for update;
    if s.a is distinct from cid or s.stato <> 'attesa' then raise exception 'Proposta non più valida'; end if;
    if s.da <> p_a then raise exception 'La controproposta va a chi ti ha scritto'; end if;
    update public.scambi set stato = 'controproposta', deciso = now() where id = s.id;
  end if;
  if (select count(*) from public.scambi where da = cid and stato = 'attesa') >= 5 then raise exception 'Hai già 5 proposte in attesa'; end if;
  if exists (select 1 from public.scambi where da = cid and a = p_a and stato = 'attesa') then raise exception 'Hai già una proposta in attesa con questo club: ritirala prima'; end if;
  perform public.lm_scambio_controlla(cid, p_a, p_dai, p_ricevi, p_soldi);
  select * into ca from public.club where id = p_a;
  select coalesce(jsonb_object_agg(id::text, jsonb_build_object('n', nome || ' ' || cognome, 'r', ruolo, 'g', gen, 's', stelle, 'v', valore)), '{}')
    into nm from public.giocatori where id = any(coalesce(p_dai, '{}') || coalesce(p_ricevi, '{}'));
  insert into public.scambi (da, a, da_mgr, a_mgr, dai, ricevi, soldi, messaggio, risposta_a, nomi)
    values (cid, p_a, auth.uid(), ca.manager_id, coalesce(p_dai, '{}'), coalesce(p_ricevi, '{}'), coalesce(p_soldi, 0),
            nullif(left(public.lm_pulisci(coalesce(p_msg, '')), 200), ''), p_risposta, nm)
    returning id into sid;
  perform public.lm_scambio_avvisa(auth.uid(), ca.manager_id,
    '🔁 ' || case when p_risposta is null then 'Proposta di scambio' else 'Controproposta di scambio' end || ' per te! Guarda in Mercato → Scambi (48 ore per rispondere).');
  return sid;
end $$;

-- fare lo scambio vero (dentro lm_rispondi_scambio)
create or replace function public.lm_scambio_esegui(s public.scambi) returns void
language plpgsql volatile security definer set search_path = public as $$
declare paga int; riceve int; netto bigint;
begin
  perform 1 from public.giocatori where id = any(s.dai || s.ricevi) for update;
  perform public.lm_scambio_controlla(s.da, s.a, s.dai, s.ricevi, s.soldi, s.id);
  if (select talenti from public.manager where id = s.da_mgr) < 5 then raise exception 'Chi ha proposto non ha più 5 Talenti per la commissione'; end if;
  if (select talenti from public.manager where id = s.a_mgr) < 5 then raise exception 'Servono 5 Talenti per la commissione'; end if;
  update public.manager set talenti = talenti - 5 where id in (s.da_mgr, s.a_mgr);
  update public.giocatori set club_id = s.a, scambiato_il = now() where id = any(s.dai);
  update public.giocatori set club_id = s.da, scambiato_il = now() where id = any(s.ricevi);
  if s.soldi <> 0 then
    paga := case when s.soldi > 0 then s.da else s.a end;
    riceve := case when s.soldi > 0 then s.a else s.da end;
    netto := round(abs(s.soldi) * 0.9);
    perform public.lm_movimento(paga, 'Scambio: soldi dati', -abs(s.soldi));
    perform public.lm_movimento(riceve, 'Scambio: soldi ricevuti (tassa 10%)', netto);
  end if;
  update public.scambi set stato = 'fatto', deciso = now() where id = s.id;
  -- le altre proposte con questi giocatori non valgono più
  update public.scambi set stato = 'scaduto', deciso = now()
    where stato = 'attesa' and id <> s.id and (dai && (s.dai || s.ricevi) or ricevi && (s.dai || s.ricevi));
end $$;

create or replace function public.lm_rispondi_scambio(p_id bigint, p_azione text) returns text
language plpgsql volatile security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); s public.scambi;
begin
  select * into s from public.scambi where id = p_id for update;
  if s.id is null or cid not in (s.da, s.a) then raise exception 'Proposta non trovata'; end if;
  if s.stato <> 'attesa' then raise exception 'Questa proposta non è più in attesa'; end if;
  if s.scade < now() then update public.scambi set stato = 'scaduto', deciso = now() where id = s.id; raise exception 'La proposta è scaduta'; end if;
  if p_azione = 'ritira' then
    if cid <> s.da then raise exception 'Solo chi l''ha mandata può ritirarla'; end if;
    update public.scambi set stato = 'ritirato', deciso = now() where id = s.id;
    return 'ritirato';
  end if;
  if cid <> s.a then raise exception 'Solo chi la riceve può rispondere'; end if;
  if (select bloccato from public.manager where id = auth.uid()) then raise exception 'Il tuo account è bloccato'; end if;
  if p_azione = 'rifiuta' then
    update public.scambi set stato = 'rifiutato', deciso = now() where id = s.id;
    perform public.lm_scambio_avvisa(s.a_mgr, s.da_mgr, '🔁 La tua proposta di scambio è stata rifiutata.');
    return 'rifiutato';
  elsif p_azione = 'accetta' then
    perform public.lm_scambio_esegui(s);
    perform public.lm_scambio_avvisa(s.a_mgr, s.da_mgr, '🔁 Scambio fatto! Hai ricevuto ' || coalesce(nullif(public.lm_nomi_gioc(s.ricevi), ''), 'soldi') || '. Giocano dalla prossima partita.');
    return 'fatto';
  end if;
  raise exception 'Azione non valida';
end $$;

-- scadenza dopo 48 ore (cron)
create or replace function public.lm_scambi_scaduti() returns int
language sql volatile security definer set search_path = public as $$
  with u as (update public.scambi set stato = 'scaduto', deciso = now() where stato = 'attesa' and scade < now() returning 1)
  select count(*)::int from u $$;

-- per il telefono: le mie proposte (ultimi 30 giorni) e i miei limiti
create or replace function public.lm_miei_scambi() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); gg int := coalesce((public.lm_imp('scambi_giorni'))::text::int, 7); m public.manager;
begin
  select * into m from public.manager where id = auth.uid();
  return jsonb_build_object(
    'aperti', public.lm_on('scambi'),
    'giorni', gg,
    'posso', m.creato_il <= now() - make_interval(days => gg),
    'dal', m.creato_il + make_interval(days => gg),
    'settimana', (select count(*) from public.scambi where stato = 'fatto' and deciso > now() - interval '7 days' and cid in (da, a)),
    'talenti', m.talenti,
    'lista', coalesce((select jsonb_agg(jsonb_build_object(
        'id', s.id, 'mia', s.da = cid, 'da', s.da, 'a', s.a, 'dai', s.dai, 'ricevi', s.ricevi, 'soldi', s.soldi,
        'messaggio', s.messaggio, 'stato', s.stato, 'creato', s.creato, 'scade', s.scade, 'deciso', s.deciso, 'nomi', s.nomi,
        'club_da', (select nome from public.club where id = s.da), 'club_a', (select nome from public.club where id = s.a),
        'nick_da', (select nick from public.manager where id = s.da_mgr), 'nick_a', (select nick from public.manager where id = s.a_mgr))
      order by (s.stato = 'attesa') desc, s.creato desc)
      from public.scambi s where cid in (s.da, s.a) and s.creato > now() - interval '30 days'), '[]'));
end $$;

-- per il telefono: le due rose con chi si può scambiare
create or replace function public.lm_scambio_rose(p_club int) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid int := public.lm_mio_club(); f jsonb;
begin
  if (select manager_id from public.club where id = p_club) is null then raise exception 'Si scambia solo con club di manager veri'; end if;
  select jsonb_object_agg(c, (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'nome', g.nome || ' ' || g.cognome, 'cognome', g.cognome,
      'ruolo', g.ruolo, 'gen', g.gen, 'stelle', g.stelle, 'valore', g.valore, 'eta', g.eta,
      'blocco', case when exists (select 1 from public.aste where giocatore_id = g.id and not chiusa) then 'all''asta'
                     when g.scambiato_il > now() - interval '14 days' then 'scambiato da poco'
                     when coalesce(g.ritiro, false) then 'si ritira' end) order by g.gen desc), '[]')
      from public.giocatori g where g.club_id = c))
    into f from unnest(array[cid, p_club]) c;
  return jsonb_build_object('mio', f->(cid::text), 'suo', f->(p_club::text),
    'max_mio', public.lm_max_stelle(cid), 'max_suo', public.lm_max_stelle(p_club),
    'soldi', (select soldi - public.lm_soldi_bloccati(cid) from public.club where id = cid));
end $$;

-- ---------- admin ----------
create or replace function public.lm_admin_scambi() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.lm_solo_admin();
  return coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'stato', s.stato, 'creato', s.creato, 'deciso', s.deciso,
      'soldi', s.soldi, 'nomi', s.nomi, 'dai', s.dai, 'ricevi', s.ricevi,
      'club_da', cd.nome, 'club_a', ca.nome, 'nick_da', md.nick, 'nick_a', ma.nick,
      'annullabile', s.stato = 'fatto' and s.deciso > now() - interval '24 hours') order by s.creato desc)
    from (select * from public.scambi order by creato desc limit 60) s
    join public.club cd on cd.id = s.da join public.club ca on ca.id = s.a
    left join public.manager md on md.id = s.da_mgr left join public.manager ma on ma.id = s.a_mgr), '[]');
end $$;

create or replace function public.lm_admin_annulla_scambio(p_id bigint, p_motivo text) returns void
language plpgsql volatile security definer set search_path = public as $$
declare s public.scambi; paga int; riceve int;
begin
  perform public.lm_solo_admin();
  select * into s from public.scambi where id = p_id for update;
  if s.stato <> 'fatto' then raise exception 'Si annullano solo scambi fatti'; end if;
  if s.deciso < now() - interval '24 hours' then raise exception 'Sono passate più di 24 ore'; end if;
  if exists (select 1 from public.giocatori where id = any(s.dai) and club_id is distinct from s.a)
     or exists (select 1 from public.giocatori where id = any(s.ricevi) and club_id is distinct from s.da) then
    raise exception 'Qualche giocatore non è più nel club che l''aveva ricevuto';
  end if;
  update public.giocatori set club_id = s.da, scambiato_il = null where id = any(s.dai);
  update public.giocatori set club_id = s.a, scambiato_il = null where id = any(s.ricevi);
  if s.soldi <> 0 then
    paga := case when s.soldi > 0 then s.da else s.a end;
    riceve := case when s.soldi > 0 then s.a else s.da end;
    perform public.lm_movimento(paga, 'Scambio annullato dall''admin: soldi restituiti', abs(s.soldi));
    perform public.lm_movimento(riceve, 'Scambio annullato dall''admin', -round(abs(s.soldi) * 0.9)::bigint);
  end if;
  update public.manager set talenti = talenti + 5 where id in (s.da_mgr, s.a_mgr);
  update public.scambi set stato = 'annullato', deciso = now() where id = s.id;
  perform public.lm_scambio_avvisa(auth.uid(), s.da_mgr, '🔁 Lo scambio è stato annullato dall''admin: ' || coalesce(nullif(p_motivo, ''), 'controllo') || '. Giocatori, soldi e Talenti tornati.');
  perform public.lm_scambio_avvisa(auth.uid(), s.a_mgr, '🔁 Lo scambio è stato annullato dall''admin: ' || coalesce(nullif(p_motivo, ''), 'controllo') || '. Giocatori, soldi e Talenti tornati.');
  perform public.lm_log('annulla_scambio', jsonb_build_object('scambio', p_id, 'motivo', p_motivo));
end $$;

-- ---------- chi può chiamare cosa ----------
revoke all on function public.lm_scambio_avvisa(uuid, uuid, text) from public, anon, authenticated;
revoke all on function public.lm_nomi_gioc(bigint[]) from public, anon, authenticated;
revoke all on function public.lm_scambio_controlla(int, int, bigint[], bigint[], bigint, bigint) from public, anon, authenticated;
revoke all on function public.lm_scambio_esegui(public.scambi) from public, anon, authenticated;
revoke all on function public.lm_scambi_scaduti() from public, anon, authenticated;
revoke all on function public.lm_proponi_scambio(int, bigint[], bigint[], bigint, text, bigint) from public, anon;
revoke all on function public.lm_rispondi_scambio(bigint, text) from public, anon;
revoke all on function public.lm_miei_scambi() from public, anon;
revoke all on function public.lm_scambio_rose(int) from public, anon;
revoke all on function public.lm_admin_scambi() from public, anon;
revoke all on function public.lm_admin_annulla_scambio(bigint, text) from public, anon;
grant execute on function public.lm_proponi_scambio(int, bigint[], bigint[], bigint, text, bigint), public.lm_rispondi_scambio(bigint, text),
  public.lm_miei_scambi(), public.lm_scambio_rose(int), public.lm_admin_scambi(), public.lm_admin_annulla_scambio(bigint, text) to authenticated;

select cron.unschedule(jobid) from cron.job where jobname = 'lm-scambi';
select cron.schedule('lm-scambi', '*/10 * * * *', 'select public.lm_scambi_scaduti()');

select 'Scambi pronti' as esito;

-- 56: vivaio e carte premio spenti
-- niente più carte premio
create or replace function public.lm_dai_carta(p_manager uuid, p_tipo text, p_motivo text) returns void
language plpgsql volatile security definer set search_path = public as $$ begin return; end $$;

-- niente più ragazzi del lunedì
create or replace function public.lm_giovani_settimana() returns int
language sql volatile security definer set search_path = public as $$ select 0 $$;

-- il ritirato rinasce e torna subito in rosa (prima andava nel vivaio)
create or replace function public.lm_rinasci(p_giocatore bigint, p_numero int) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare v public.giocatori; c public.club; nid bigint; pot int;
begin
  select * into v from public.giocatori where id = p_giocatore;
  select * into c from public.club where id = coalesce(v.prestito_da, v.club_id);
  if c.id is null then return null; end if;
  pot := least(95, greatest(coalesce(v.picco, 0), v.gen, coalesce(v.potenziale, 0)));
  nid := public.lm_crea_giocatore(c.id, public.lm_naz_giocatore(c.paese, 7), v.ruolo, 41, 47);
  -- livello di ripartenza tra 40 e 48
  perform public.lm_sposta_livello(nid, public.lm_rnd(40, 48) - (select gen from public.giocatori where id = nid));
  update public.giocatori set nome = v.nome, cognome = v.cognome, nazione = v.nazione, naz2 = v.naz2, eta = 15, potenziale = pot, picco = gen,
    valore = public.lm_valore(gen, 16), stipendio = greatest(100, round(public.lm_stipendio(gen) * 0.5 / 100) * 100),
    contratto_fino = p_numero + 4, offerta_per = null
    where id = nid;
  if c.manager_id is not null then
    perform public.lm_posta(c.manager_id, '🔁', 'Segreteria', v.cognome || ' è rinato',
      v.nome || ' ' || v.cognome || ' si è ritirato. È tornato a 16 anni nella tua rosa e può arrivare a ' || pot || '.', 'rosa');
  end if;
  return nid;
end $$;
revoke all on function public.lm_dai_carta(uuid, text, text), public.lm_giovani_settimana(), public.lm_rinasci(bigint, int) from public, anon, authenticated;

-- il settore giovanile non si paga più nella manutenzione
create or replace function public.lm_upkeep(c public.club) returns int
language sql immutable as $$ select (select coalesce(sum(coalesce((c.strutture->>k)::int, 1) ^ 2 * 1500), 0)
  from unnest(array['stadio','medico','fisio','allen']) k)::int $$;

-- i rinati che stavano aspettando nel vivaio passano in rosa
update public.giocatori p set club_id = y.club_id from public.giovani y
  where y.giocatore_id = p.id and y.rinato and p.club_id is null;
delete from public.giovani where rinato;

select 'Vivaio e carte spenti' as risultato;

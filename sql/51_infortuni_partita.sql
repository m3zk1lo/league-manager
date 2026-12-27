-- =====================================================================
-- League Manager: La Scalata · infortuni durante la partita
-- Chi si fa male esce dal gioco: il manager lo cambia, se no dopo
-- 5 minuti di gioco ci pensa il vice. Senza cambi si resta in dieci.
-- Si può rifare senza danni.
-- =====================================================================
do $patch$
declare d text; blocco text;
begin
  select pg_get_functiondef('public.lm_avanza(bigint,jsonb,int)'::regprocedure) into d;
  if position('lm:infortuni' in d) = 0 then
    if position('ab jsonb; lv numeric;' in d) = 0 or position('-- ===== il vice' in d) = 0
       or position('''dentro'', dentro))' in d) = 0
       or position('dentro := array(select jsonb_array_elements_text(st->''dentro'')::bigint);' in d) = 0 then
      raise exception 'lm_avanza è diversa da quella attesa: non ho cambiato niente';
    end if;
    blocco := $b$-- lm:infortuni
    for side in 1..2 loop
      o := (side - 1) * 11;
      -- il vice sostituisce chi si è fatto male, se il manager non l'ha già fatto
      for i in 1..11 loop
        continue when not (inf ? (o + i)::text) or m < (inf->>(o + i)::text)::int + 5;
        best := null;
        if usati[side] < 5 then
          select b.n into best from generate_series(1, 7) b(n)
            join public.giocatori g on g.id = case when side = 1 then pan1[b.n] else pan2[b.n] end
            order by ((g.ruolo = 'POR') = (posto[o + i] = 'POR')) desc,
              (public.lm_gruppo(g.ruolo) = public.lm_gruppo(posto[o + i])) desc, g.gen desc limit 1;
        end if;
        if best is not null then
          if side = 1 then ent := pan1[best]; pan1[best] := 0; else ent := pan2[best]; pan2[best] := 0; end if;
          usati[side] := usati[side] + 1;
          select left(nome, 1) || '. ' || cognome into nm from public.giocatori where id = ids[o + i];
          select left(nome, 1) || '. ' || cognome into nm_a from public.giocatori where id = ent;
          insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, assist_id, testo, visibile_dal)
            values (p.id, m, 'cambio', club_[side], ent, ids[o + i], '🔁 Entra ' || nm_a || ', esce ' || nm, t0 + make_interval(secs => public.lm_secondi(m)));
          ids[o + i] := ent; nat[o + i] := (select ruolo from public.giocatori where id = ent);
          gen[o + i] := (select g.gen from public.giocatori g where g.id = ent); fi[o + i] := (select fiato from public.giocatori where id = ent);
          mo[o + i] := (select morale from public.giocatori where id = ent);
          fuori[o + i] := false;
          if not (voti ? ent::text) then voti := voti || jsonb_build_object(ent::text, 6.0); end if;
          if not (ent = any(dentro)) then dentro := dentro || ent; end if;
        end if;
        inf := inf - (o + i)::text;
      end loop;
      -- nuovo infortunio (nelle amichevoli normali no); chi ha meno fiato rischia di più
      if (not p.amichevole or p.prova) and m < 85 and random() < 0.0025 then
        select n into i from generate_series(1, 11) n where not fuori[o + n]
          order by random() * (130 - fi[o + n]) * case when n = 1 then 0.3 else 1 end desc limit 1;
        if i is not null then
          fuori[o + i] := true; inf := inf || jsonb_build_object((o + i)::text, m);
          if pun[side] = ids[o + i] then pun[side] := 0; end if;
          if ang[side] = ids[o + i] then ang[side] := 0; end if;
          if rig[side] = ids[o + i] then rig[side] := 0; end if;
          select cognome into nm from public.giocatori where id = ids[o + i];
          insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
            values (p.id, m, 'infortunio', club_[side], ids[o + i], '🚑 Si fa male ' || nm || '!', t0 + make_interval(secs => public.lm_secondi(m)),
              jsonb_build_object('giorni', 1 + floor(random() * 2)::int));
        end if;
      end if;
    end loop;

    $b$;
    d := replace(d, 'ab jsonb; lv numeric;', 'ab jsonb; inf jsonb; lv numeric;');
    d := replace(d, 'dentro := array(select jsonb_array_elements_text(st->''dentro'')::bigint);',
      'dentro := array(select jsonb_array_elements_text(st->''dentro'')::bigint); inf := coalesce(st->''inf'', ''{}''::jsonb);');
    d := replace(d, '''dentro'', dentro))', '''dentro'', dentro, ''inf'', inf))');
    d := replace(d, '-- ===== il vice', blocco || '-- ===== il vice');
    execute d;
  end if;

  -- il manager può cambiare l'infortunato
  select pg_get_functiondef('public.lm_comando(bigint,text,jsonb)'::regprocedure) into d;
  if position('st->''inf''' in d) = 0 then
    if position('if (st->''fuori''->>(o + i - 1))::boolean then' in d) = 0
       or position('''dentro'', (st->''dentro'') || to_jsonb(entra));' in d) = 0 then
      raise exception 'lm_comando è diversa da quella attesa: non ho cambiato niente';
    end if;
    d := replace(d, 'if (st->''fuori''->>(o + i - 1))::boolean then',
      'if (st->''fuori''->>(o + i - 1))::boolean and not coalesce(st->''inf'' ? (o + i)::text, false) then');
    d := replace(d, '''dentro'', (st->''dentro'') || to_jsonb(entra));',
      '''dentro'', (st->''dentro'') || to_jsonb(entra)); st := st || jsonb_build_object(''inf'', coalesce(st->''inf'', ''{}''::jsonb) - (o + i)::text, ''fuori'', jsonb_set(st->''fuori'', array[(o + i - 1)::text], ''false''::jsonb));');
    execute d;
  end if;
end $patch$;

-- a fine partita l'infortunato resta fuori 1 o 2 giorni (non nelle amichevoli)
create or replace function public.lm_trg_infortuni() returns trigger
language plpgsql volatile security definer set search_path = public as $$
declare r record;
begin
  if not (new.stato = 'finita' and old.stato = 'in_corso') or new.amichevole then return new; end if;
  for r in select e.giocatore_id g, coalesce((e.dati->>'giorni')::int, 1) giorni, x.cognome, c.manager_id
      from public.eventi e join public.giocatori x on x.id = e.giocatore_id join public.club c on c.id = x.club_id
      where e.partita_id = new.id and e.tipo = 'infortunio' loop
    update public.giocatori set infortunio_fino = greatest(coalesce(infortunio_fino, now()), now() + make_interval(days => r.giorni)) where id = r.g;
    if r.manager_id is not null then
      insert into public.posta (manager_id, icona, mittente, titolo, testo)
        values (r.manager_id, '🚑', 'Medico', 'Infortunio', r.cognome || ' si è fatto male in partita: fuori per ' || r.giorni || case when r.giorni = 1 then ' giorno.' else ' giorni.' end);
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists lm_infortuni_partita on public.partite;
create trigger lm_infortuni_partita after update of stato on public.partite for each row execute function public.lm_trg_infortuni();
revoke all on function public.lm_trg_infortuni() from public, anon, authenticated;

select 'Infortuni in partita pronti' as esito;

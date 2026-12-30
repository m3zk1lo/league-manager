-- Passo: CHI SEGNA come nella realtà (corner, punizioni, inserimenti, ripartenze). Si può rieseguire.
create or replace function public.lm_peso_gol(ro text, sit text, ment int) returns numeric language sql immutable as $$
  select case sit
    when 'angolo' then case when ro = 'DC' then 3.5 when ro = 'ATT' then 3 when ro in ('CDC','CC') then 1.2 when ro in ('TD','TS') then 0.8 else 0.7 end
    when 'piazzato' then case when ro = 'DC' then 3 when ro = 'ATT' then 3 when ro in ('CDC','CC','COC') then 1.1 else 0.8 end
    else case when ro = 'ATT' then 5 when ro in ('AS','AD') then 3.5 when ro = 'COC' then 2.8 when ro in ('ED','ES') then 1.8 when ro = 'CC' then 1.6
              when ro in ('TD','TS') then case when ment = 2 then 1.3 else 0.8 end when ro = 'CDC' then 0.8 else 0.12 end
  end::numeric $$;

do $patch$
declare d text; x int; y int;
begin
  d := pg_get_functiondef('public.lm_avanza(bigint,jsonb,integer)'::regprocedure);
  d := replace(d, chr(13), '');  -- il codice salvato su Supabase può avere gli «a capo» di Windows
  if position('lm_peso_gol' in d) > 0 then return; end if;

  -- variabili nuove
  if position('  usati int[];' in d) = 0 then raise exception 'lm_avanza diversa dal previsto (1)'; end if;
  d := replace(d, '  usati int[];', E'  sit text; batt bigint; prima int; ruolo_sc text;\n  usati int[];');

  -- 1) chi tira: prima si decide la situazione, poi l'estrazione (con i "biglietti")
  x := position(E'    tiri[side] := tiri[side] + 1;\n    select u.gid into sc from unnest' in d);
  y := position(E'    select cognome into nm from public.giocatori where id = sc;\n    i := array_position(ids, sc);' in d);
  if x = 0 or y <= x then raise exception 'lm_avanza diversa dal previsto (2)'; end if;
  d := left(d, x - 1) || $n$    tiri[side] := tiri[side] + 1;
    prima := gol[side];
    r := random();
    sit := case when r < 0.13 then 'angolo' when r < 0.20 then 'piazzato' else 'azione' end;
    batt := case sit when 'angolo' then ang[side] when 'piazzato' then pun[side] end;
    if sit <> 'azione' and (batt is null or not batt = any(ids[o + 1:o + 11])) then
      select u.gid into batt from unnest(ids[o + 1:o + 11], posto[o + 1:o + 11], fuori[o + 1:o + 11]) u(gid, ro, fu)
        where not u.fu and u.ro in ('CC','COC','ED','ES','AS','AD','CDC') order by random() limit 1;
    end if;
    select u.gid, u.ro into sc, ruolo_sc from unnest(ids[o + 1:o + 11], posto[o + 1:o + 11], fuori[o + 1:o + 11]) u(gid, ro, fu)
      join public.giocatori z on z.id = u.gid
      where not u.fu and u.ro <> 'POR' and u.gid is distinct from batt
      order by power(random(), 1.0 / (public.lm_peso_gol(u.ro, sit, ment[side]) * power(z.gen / 75.0, 5)
        * (1 + 0.15 * public.lm_ablv(ab, u.gid, 'tiro_fuori', 100) + 0.15 * public.lm_ablv(ab, u.gid, 'torre', 100))
        * case when marc[3 - side] ? u.gid::text and (marc[3 - side]->>u.gid::text)::bigint = any(ids) then 0.55 else 1 end)) desc limit 1;
$n$ || substr(d, y);

  -- 2) assist
  x := position(E'        if random() < 0.7 then\n          if random() < 0.15 and ang[side]' in d);
  y := position('        -- abilità del gol' in d);
  if x = 0 or y <= x then raise exception 'lm_avanza diversa dal previsto (3)'; end if;
  d := left(d, x - 1) || $n$        if sit <> 'azione' then
          asst := batt; come := case sit when 'angolo' then 'angolo' else 'testa' end;
          tipo_gol := case sit when 'angolo' then ' sul calcio d''angolo di ' else ' sulla punizione di ' end;
          select cognome into nm_a from public.giocatori where id = asst;
        elsif random() < 0.7 then
          select u.gid into asst from unnest(ids[o + 1:o + 11], posto[o + 1:o + 11], fuori[o + 1:o + 11]) u(gid, ro, fu)
            join public.giocatori z on z.id = u.gid
            where u.gid <> sc and not u.fu and u.ro <> 'POR'
            order by power(random(), 1.0 / (case when u.ro in ('COC','AS','AD','ED','ES') then 4 when u.ro in ('CC','TD','TS') then 2.5 when u.ro = 'ATT' then 2.5 when u.ro = 'CDC' then 1.5 else 0.5 end
              * power(z.gen / 75.0, 4) * (1 + 0.5 * public.lm_ablv(ab, u.gid, 'regista', 100)))) desc limit 1;
          select cognome into nm_a from public.giocatori where id = asst;
        else
          kk := 1 + floor(random() * 3)::int; come := (array['tiro','testa','mischia'])[kk];
        end if;
$n$ || substr(d, y);
  d := replace(d, 'elsif lv > 0 then' || E'\n          if random() < 0.5 then abk := ''tiro_fuori''', 'elsif lv > 0 and sit = ''azione'' then' || E'\n          if random() < 0.5 then abk := ''tiro_fuori''');

  -- 3) racconto del gol: inserimento dei terzini
  x := position(E'        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, assist_id, testo, visibile_dal, dati)\n          values (p.id, m, ''gol''' in d);
  if x = 0 then raise exception 'lm_avanza diversa dal previsto (4)'; end if;
  d := left(d, x - 1) || $n$        if sit = 'azione' and ruolo_sc in ('TD','TS','ED','ES') and abk is null then
          sit := 'inserimento';
          tx := 'GOL! ' || nm || ' spinge sulla fascia, si inserisce e segna' || case when nm_a is not null then ' su invito di ' || nm_a else '' end;
        elsif sit <> 'azione' and ruolo_sc = 'DC' and abk is null then
          tx := 'GOL! ' || nm || ' sale dalla difesa e di testa la mette dentro' || tipo_gol || nm_a;
        end if;
$n$ || substr(d, x);
  d := replace(d, 'jsonb_build_object(''come'', come, ''esultanza'', public.lm_esu(esu[side]), ''var'', vd)',
                  'jsonb_build_object(''come'', come, ''sit'', sit, ''esultanza'', public.lm_esu(esu[side]), ''var'', vd)');

  -- 4) ripartenza quando i difensori sono saliti
  x := position(E'  end loop;\n\n  insert into public.eventi (partita_id, minuto, tipo, testo, visibile_dal)\n    values (p.id, 90, ''fischio''' in d);
  if x = 0 then raise exception 'lm_avanza diversa dal previsto (5)'; end if;
  d := left(d, x - 1) || $n$    if sit in ('angolo','piazzato') and gol[side] = prima and random() < 0.09 then
      vt := 3 - side; kk := (vt - 1) * 11;
      select u.gid into sc from unnest(ids[kk + 1:kk + 11], posto[kk + 1:kk + 11], fuori[kk + 1:kk + 11]) u(gid, ro, fu)
        where not u.fu and u.ro <> 'POR'
        order by power(random(), 1.0 / case when u.ro in ('ATT','AS','AD') then 5 when u.ro in ('ED','ES','COC') then 2 when u.ro = 'CC' then 1 else 0.3 end) desc limit 1;
      select cognome into nm from public.giocatori where id = sc;
      tiri[vt] := tiri[vt] + 1; r := random(); ts := t0 + make_interval(secs => public.lm_secondi(m) + 15);
      if r < 0.32 then
        gol[vt] := gol[vt] + 1; porta[vt] := porta[vt] + 1;
        voti := jsonb_set(voti, array[sc::text], to_jsonb(coalesce((voti->>sc::text)::numeric, 6) + 1.0));
        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
          values (p.id, m, 'gol', club_[vt], sc, '⚡ Difensori saliti, ripartenza di ' || nm || '… GOL!', ts,
            jsonb_build_object('come', 'tiro', 'sit', 'contropiede', 'esultanza', public.lm_esu(esu[vt])));
      elsif r < 0.62 then
        porta[vt] := porta[vt] + 1;
        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
          values (p.id, m, 'occasione', club_[vt], sc, '⚡ Ripartenza di ' || nm || ' con la difesa scoperta: para il portiere', ts,
            jsonb_build_object('sit', 'contropiede', 'esito', 'parata', 'parata', 'presa'));
      else
        insert into public.eventi (partita_id, minuto, tipo, club_id, giocatore_id, testo, visibile_dal, dati)
          values (p.id, m, 'occasione', club_[vt], sc, '⚡ Ripartenza di ' || nm || ' con la difesa scoperta: fuori', ts,
            jsonb_build_object('sit', 'contropiede', 'esito', 'fuori'));
      end if;
    end if;
$n$ || substr(d, x);
  execute d;
end $patch$;

select 'Marcatori realistici attivi' as esito;

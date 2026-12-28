-- =====================================================================
-- League Manager: La Scalata · il modulo conta e il computer si adatta
-- 1) Più centrocampisti = più possesso, più attaccanti = più occasioni,
--    più difensori = l'avversario crea meno.
-- 2) Contro un manager vero, il computer cambia modulo e mentalità
--    secondo come va la partita. Si può rieseguire.
-- =====================================================================

-- [porta, difesa, centrocampo, attacco, centrocampo per il possesso, attacco per il possesso]
create or replace function public.lm_forza(gen int[], fiato int[], morale int[], nat text[], posto text[], fuori boolean[], capitano_in boolean) returns numeric[]
language plpgsql immutable as $$
declare s numeric[] := array[0,0,0,0]; n numeric[] := array[0,0,0,0]; i int; k int; v numeric;
begin
  for i in 1..11 loop
    k := case public.lm_gruppo(posto[i]) when 'POR' then 1 when 'DIF' then 2 when 'CEN' then 3 else 4 end;
    n[k] := n[k] + 1;
    if not fuori[i] then
      v := gen[i] * public.lm_resa(nat[i], posto[i]) * (0.75 + 0.25 * fiato[i] / 100.0) * (0.97 + 0.015 * (morale[i] - 3));
      s[k] := s[k] + v;
    end if;
  end loop;
  for k in 1..4 loop s[k] := case when n[k] > 0 then s[k] / n[k] else 20 end * case when capitano_in then 1.01 else 1 end; end loop;
  return array[s[1], s[2] * (1 + 0.05 * (n[2] - 4)), s[3], s[4] * (1 + 0.06 * (n[4] - 2)),
               s[3] * (1 + 0.15 * (n[3] - 4)), s[4]];
end $$;

do $patch$
declare d text; blocco text;
begin
  select pg_get_functiondef('public.lm_avanza(bigint,jsonb,int)'::regprocedure) into d;
  if position('lm:computer' in d) > 0 then return; end if;
  if position('F[4] := F[4] * 1.02;' in d) = 0 or position('(F[3] + F[4] * 0.3)' in d) = 0
     or position('(G[3] + G[4] * 0.3)' in d) = 0 or position('-- ===== il vice' in d) = 0 or position('lm:infortuni' in d) = 0 then
    raise exception 'lm_avanza è diversa da quella attesa: non ho cambiato niente';
  end if;
  d := replace(d, 'F[4] := F[4] * 1.02;', 'F[4] := F[4] * 1.02; F[5] := F[5] * 1.02; F[6] := F[6] * 1.02;');
  d := replace(d, '(F[3] + F[4] * 0.3)', '(F[5] + F[6] * 0.3)');
  d := replace(d, '(G[3] + G[4] * 0.3)', '(G[5] + G[6] * 0.3)');

  blocco := $b$-- lm:computer
    if umano and m in (25, 40, 55, 60, 63, 70, 78, 80, 85) then
      declare
        s int; b0 int; diff int; loro numeric; mod_n text; men int; ru text[]; libero boolean[]; scelta int[]; k int; j int; passo numeric;
        nf int; a_ids bigint[]; a_nat text[]; a_gen int[]; a_fi int[]; a_mo int[]; a_fuori boolean[]; inf2 jsonb; perche text; frase text;
      begin
        for s in 1..2 loop
          continue when exists (select 1 from public.club c where c.id = club_[s] and c.manager_id is not null);
          b0 := (s - 1) * 11;
          -- per il computer decide questa parte, non il vice
          vice[s] := coalesce(vice[s], '{}'::jsonb) || '{"sotto60":false,"sopra80":false}'::jsonb;
          diff := gol[s] - gol[3 - s];
          loro := case when s = 1 then 1 - pos_h / greatest(1, m - 1) else pos_h / greatest(1, m - 1) end;
          mod_n := null;
          if diff <= -2 then mod_n := '3-4-3'; men := 2; perche := 'sono sotto di ' || (-diff) || ': rischiano tutto';
          elsif diff = -1 and m >= 55 then mod_n := '4-3-3'; men := 2; perche := 'sono sotto: aggiungono un attaccante';
          elsif diff > 0 and m >= 70 then mod_n := '5-3-2'; men := 0; perche := 'sono avanti: si chiudono';
          elsif diff = 0 and m >= 40 and loro > 0.55 then mod_n := '4-5-1'; men := 1; perche := 'non vedono palla: rinforzano il centrocampo';
          elsif diff = 0 and not (moduli[s] = '4-5-1' and loro > 0.48) then mod_n := '4-4-2'; men := 1; perche := 'partita in equilibrio';
          end if;
          continue when mod_n is null or (mod_n = moduli[s] and men = ment[s]);
          frase := null;
          if mod_n <> moduli[s] then
            -- gli undici si sistemano nei ruoli nuovi (chi è fuori resta in fondo)
            ru := public.lm_ruoli_modulo(mod_n);
            libero := array(select not fuori[b0 + x] from generate_series(1, 11) x order by x);
            scelta := array_fill(0, array[11]);
            nf := (select count(*) from generate_series(1, 11) x where fuori[b0 + x]);
            foreach passo in array array[1, 0.96, 0.8, 0] loop
              for k in 1..(11 - nf) loop
                continue when scelta[k] > 0;
                select x into j from generate_series(1, 11) x
                  where libero[x] and public.lm_resa(nat[b0 + x], ru[k]) >= passo
                    and (passo = 0 or (ru[k] = 'POR') = (nat[b0 + x] = 'POR'))
                  order by gen[b0 + x] desc, x limit 1;
                if j is not null then scelta[k] := j; libero[j] := false; end if;
              end loop;
            end loop;
            for k in 1..11 loop
              if scelta[k] = 0 then
                select x into j from generate_series(1, 11) x where not (x = any(scelta)) order by x limit 1;
                scelta[k] := j;
              end if;
            end loop;
            a_ids := ids; a_nat := nat; a_gen := gen; a_fi := fi; a_mo := mo; a_fuori := fuori; inf2 := inf;
            for k in 1..11 loop inf2 := inf2 - (b0 + k)::text; end loop;
            for k in 1..11 loop
              j := scelta[k];
              ids[b0 + k] := a_ids[b0 + j]; nat[b0 + k] := a_nat[b0 + j]; gen[b0 + k] := a_gen[b0 + j];
              fi[b0 + k] := a_fi[b0 + j]; mo[b0 + k] := a_mo[b0 + j]; fuori[b0 + k] := a_fuori[b0 + j]; posto[b0 + k] := ru[k];
              if inf ? (b0 + j)::text then inf2 := inf2 || jsonb_build_object((b0 + k)::text, inf->(b0 + j)::text); end if;
            end loop;
            inf := inf2; moduli[s] := mod_n;
            frase := '📐 ' || nomi[s] || ' passa al ' || mod_n || case men when 2 then ' e attacca' when 0 then ' e si chiude' else '' end;
          end if;
          if frase is null then
            frase := case men when 2 then '📣 ' || nomi[s] || ' passa all''attacco'
              when 0 then '🧱 ' || nomi[s] || ' si chiude in difesa' else '🧠 ' || nomi[s] || ' torna a giocare normale' end;
          end if;
          ment[s] := men;
          insert into public.eventi (partita_id, minuto, tipo, club_id, testo, visibile_dal, dati)
            values (p.id, m, 'tattica', club_[s], frase, t0 + make_interval(secs => public.lm_secondi(m)),
              jsonb_build_object('cpu', true, 'perche', perche)
              || case when frase like '📐%' then jsonb_build_object('ordine', to_jsonb(ids[b0 + 1:b0 + 11])) else '{}'::jsonb end);
        end loop;
      end;
    end if;

    $b$;
  d := replace(d, '-- ===== il vice', blocco || '-- ===== il vice');
  execute d;
end $patch$;
select 'Moduli e computer pronti' as esito;

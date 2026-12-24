-- =====================================================================
-- League Manager: La Scalata · Correzione del calendario
-- Casa e trasferta si alternano (metodo di Berger). Rifà il calendario
-- della stagione di prova solo se non è ancora iniziata nessuna partita.
-- =====================================================================
create or replace function public.lm_crea_calendario(p_stagione int) returns text
language plpgsql volatile security definer set search_path = public as $$
declare st public.stagioni; g record; t int[]; n int; r int; i int; a int; b int; rot int[]; n_part int := 0;
begin
  select * into st from public.stagioni where id = p_stagione;
  if st.id is null then raise exception 'Stagione non trovata'; end if;
  if exists (select 1 from public.partite where stagione_id = p_stagione) then
    return 'Il calendario di ' || st.nome || ' esiste già: non faccio niente.';
  end if;
  for g in select gi.id, c.livello from public.gironi gi join public.categorie c on c.id = gi.categoria_id loop
    select array_agg(id order by random()) into t from public.club where girone_id = g.id;
    n := array_length(t, 1);
    if n is null or n < 2 or n % 2 = 1 then continue; end if;
    rot := t;
    for r in 1..(n - 1) loop
      for i in 1..(n / 2) loop
        a := rot[i]; b := rot[n + 1 - i];
        -- metodo di Berger: casa e trasferta si alternano giornata dopo giornata
        if (i = 1 and r % 2 = 0) or (i > 1 and i % 2 = 0) then a := rot[n + 1 - i]; b := rot[i]; end if;
        insert into public.partite (stagione_id, girone_id, giornata, casa, trasferta, inizio)
          values (p_stagione, g.id, r, a, b, public.lm_orario(g.livello, g.id, r, st.inizio + (r - 1))),
                 (p_stagione, g.id, r + n - 1, b, a, public.lm_orario(g.livello, g.id, r + n - 1, st.inizio + (r + n - 2)));
        n_part := n_part + 2;
      end loop;
      rot := array[rot[1]] || rot[n:n] || rot[2:n - 1];   -- metodo del cerchio
    end loop;
  end loop;
  return 'Calendario di ' || st.nome || ': ' || n_part || ' partite.';
end $$;

revoke all on function public.lm_crea_calendario(int) from public, anon, authenticated;

do $$
declare sid int := (select id from public.stagioni where numero = 0);
begin
  if exists (select 1 from public.partite where stagione_id = sid and stato <> 'programmata') then
    raise exception 'Alcune partite sono già iniziate: il calendario non si può rifare';
  end if;
  delete from public.partite where stagione_id = sid;
end $$;

select public.lm_crea_calendario((select id from public.stagioni where numero = 0)) as esito;

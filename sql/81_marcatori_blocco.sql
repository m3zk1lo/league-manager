-- Corregge il blocco raro "value out of range: underflow" nella scelta di chi segna.
-- Stesso ordine casuale pesato di prima, calcolato con il logaritmo.
do $$
declare r record;
begin
  for r in select oid from pg_proc
    where proname like 'lm\_%' and prosrc like '%power(random(), 1.0 / (%'
  loop
    execute replace(pg_get_functiondef(r.oid),
      'power(random(), 1.0 / (', 'ln(1 - random()) / abs((');
  end loop;
end $$;

-- Talenti spenti per ora (27/12/2026). Si può eseguire più volte.
-- 1) le carte premio non danno più Talenti (né il disegno di maglia, ormai gratis)
create or replace function public.lm_carte_info() returns jsonb language sql immutable as $$
  select '{"bronzo":{"nome":"Bronzo","quando":"Vittoria in campionato","pool":[["soldi",35,50000,150000],["fiato",15],["morale",10],["cura",10],["pt",10,1,1]]},
    "argento":{"nome":"Argento","quando":"Turno di coppa passato","pool":[["soldi",32,200000,500000],["fiato",12],["morale",10],["cura",10],["pt",11,2,3]]},
    "oro":{"nome":"Oro","quando":"Promozione, trofeo o 1° posto","pool":[["soldi",28,800000,2000000],["fiato",10],["morale",8],["cura",7],["pt",12,5,5]]}}'::jsonb $$;

-- 2) le carte non ancora aperte vengono rifatte senza Talenti
update public.carte set opzioni = jsonb_build_array(public.lm_tira_carta(tipo), public.lm_tira_carta(tipo), public.lm_tira_carta(tipo))
  where scelta is null;

-- 3) marcature aperte a tutti (prima si sbloccavano anche coi Talenti)
alter table public.manager alter column marcature_sbloccate set default true;
update public.manager set marcature_sbloccate = true where not marcature_sbloccate;

select 'Talenti spenti' as risultato;

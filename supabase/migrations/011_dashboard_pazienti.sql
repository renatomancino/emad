-- =============================================================================
-- Cenato · 011_dashboard_pazienti.sql
-- Dashboard del nutrizionista in UNA chiamata (RNF_P_2: 30 pazienti < 2 s).
-- UC_GAD_1, SC_GAD_1, SD_3 · RF_GAD_1, RF_GAD_2, RF_GI_6 · RNF_S_3
--
-- Per ogni paziente del nutrizionista che chiama: nome, stato, inizio del
-- piano corrente, i dati grezzi degli ultimi p_giorni giorni COMPLETI (ieri e
-- i precedenti, nel fuso dell'app), ultimo check-in, prossima e ultima visita.
--
-- Il punteggio NON si calcola qui: per ogni giorno la funzione restituisce i
-- pasti previsti dalla versione del piano in vigore quel giorno e i check-in
-- (pasto e stato). Media e semaforo li calcola l'app con la stessa funzione di
-- tutto il resto (lib/domain/regole/aderenza.dart), così punti e soglie stanno
-- in un punto solo (CLAUDE.md, regola 2). I pasti extra non sono letti.
--
-- SECURITY INVOKER: valgono le policy RLS di chi chiama (pazienti, piani,
-- check-in, visite); in più si filtra sul nutrizionista collegato. Un paziente
-- o un altro nutrizionista ottengono zero righe.
-- =============================================================================

create or replace function public.dashboard_pazienti(
  p_paziente uuid default null,   -- un solo paziente (intestazione del dettaglio)
  p_giorni   integer default 3    -- = giorniSemaforo in lib/domain/regole/soglie.dart
)
returns table (
  id                uuid,
  nome              text,
  stato             public.stato_paziente,
  archiviato_da     public.ruolo_utente,
  data_collegamento timestamptz,
  inizio_piano      date,
  giorni            jsonb,         -- [{data, previsti: [pasto_id], check_in: [{pasto_id, stato}]}], da ieri indietro
  ultimo_check_in   date,
  prossima_visita   timestamptz,
  ultima_visita     timestamptz
)
language sql stable security invoker set search_path = ''
as $$
  with oggi as (
    select (now() at time zone public.fuso_orario())::date as d
  ),
  miei as (
    select p.*
    from public.pazienti p
    where p.nutrizionista_id = (select auth.uid())
      and (p_paziente is null or p.id = p_paziente)
  )
  select
    m.id,
    coalesce(pr.nome, m.nome, 'Paziente invitato'),
    m.stato,
    m.archiviato_da,
    m.data_collegamento,
    (select pi.data_inizio from public.piani pi
      where pi.paziente_id = m.id and pi.stato = 'corrente'),
    coalesce((
      select jsonb_agg(jsonb_build_object(
               'data', g.data,
               'previsti', coalesce((
                  select jsonb_agg(pa.id order by pa.ordine)
                  from public.giorni gg
                  join public.pasti pa on pa.giorno_id = gg.id
                  where gg.piano_id = g.piano_id
                    and gg.giorno_settimana = extract(isodow from g.data)), '[]'::jsonb),
               'check_in', coalesce((
                  select jsonb_agg(jsonb_build_object('pasto_id', c.pasto_id, 'stato', c.stato))
                  from public.check_in c
                  where c.paziente_id = m.id and c.data = g.data), '[]'::jsonb)
             ) order by g.data desc)
      from (
        select x.data,
               -- versione del piano in vigore quel giorno (non le bozze)
               (select pi.id from public.piani pi
                 where pi.paziente_id = m.id and pi.stato <> 'bozza'
                   and pi.data_inizio <= x.data
                 order by pi.data_inizio desc, pi.versione desc
                 limit 1) as piano_id
        from (select (select d from oggi) - s as data
              from generate_series(1, greatest(least(p_giorni, 14), 1)) s) x
      ) g
    ), '[]'::jsonb),
    (select max(c.data) from public.check_in c where c.paziente_id = m.id),
    (select min(v.inizio) from public.visite v
      where v.paziente_id = m.id and v.stato in ('fissata', 'prenotata') and v.inizio >= now()),
    (select max(v.inizio) from public.visite v
      where v.paziente_id = m.id and v.stato <> 'annullata' and v.inizio < now())
  from miei m
  left join public.profili pr on pr.id = m.utente_id
  order by m.creato_il;
$$;

comment on function public.dashboard_pazienti(uuid, integer) is
  'Dashboard del nutrizionista in una chiamata (RNF_P_2). Dati grezzi per il semaforo: il calcolo è in lib/domain/regole/aderenza.dart. UC_GAD_1, RF_GAD_1, RF_GAD_2.';

revoke all on function public.dashboard_pazienti(uuid, integer) from public, anon;
grant execute on function public.dashboard_pazienti(uuid, integer) to authenticated;

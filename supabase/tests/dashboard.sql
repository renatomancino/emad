-- =============================================================================
-- Cenato · test della dashboard del nutrizionista (011)
-- UC_GAD_1, RF_GAD_1, RF_GAD_2, RNF_P_2, RNF_S_3. Richiede 000-011.
-- Come rls.sql: nel SQL Editor, in una transazione annullata (ROLLBACK).
-- Crea un nutrizionista con 30 pazienti (piano di 4 pasti al giorno e
-- check-in degli ultimi 10 giorni), controlla visibilità e contenuto, poi
-- misura la chiamata. Ogni riga deve avere esito OK; in fondo il piano di
-- esecuzione con i tempi (Execution Time).
-- =============================================================================
begin;

create temp table esiti (n serial, utente text, prova text, atteso text, ottenuto text, esito text) on commit drop;

create or replace function pg_temp.conta(p_uid uuid, p_sql text) returns bigint language plpgsql as $f$
declare v bigint;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return v;
end $f$;

create or replace function pg_temp.registra(p_utente text, p_prova text, p_atteso text, p_ottenuto text, p_ok boolean)
returns void language sql as $f$
  insert into esiti (utente, prova, atteso, ottenuto, esito)
  values (p_utente, p_prova, p_atteso, p_ottenuto, case when p_ok then 'OK' else 'KO' end);
$f$;

create temp table ids (chiave text primary key, id uuid) on commit drop;

do $$
declare
  nut_a uuid := gen_random_uuid();
  nut_b uuid := gen_random_uuid();
  u uuid; paz uuid; piano uuid; giorno uuid; pasto uuid;
  i int; g int; t int; d int;
  tipi text[] := array['colazione', 'spuntino', 'pranzo', 'cena'];
  oggi date := (now() at time zone public.fuso_orario())::date;
  c bigint;
begin
  insert into auth.users (id, email, raw_user_meta_data) values
    (nut_a, 'nut.a@dashboard.local', '{"consenso_dati":true,"ruolo":"nutrizionista","nome":"Nut A"}'),
    (nut_b, 'nut.b@dashboard.local', '{"consenso_dati":true,"ruolo":"nutrizionista","nome":"Nut B"}');
  update public.nutrizionisti set piano_abbonamento = 'pro', periodo_fatturazione = 'annuale' where id in (nut_a, nut_b);
  insert into ids values ('nut_a', nut_a), ('nut_b', nut_b);

  for i in 1..30 loop
    u := gen_random_uuid();
    insert into auth.users (id, email, raw_user_meta_data) values
      (u, format('paz%s@dashboard.local', i), json_build_object('consenso_dati', true, 'ruolo', 'paziente', 'nome', 'Paziente ' || i)::jsonb);
    insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento)
      values (nut_a, u, 'attivo', now() - interval '30 days') returning id into paz;
    if i = 1 then insert into ids values ('u_1', u), ('paz_1', paz); end if;
    insert into public.piani (paziente_id, nutrizionista_id, versione, stato, data_inizio)
      values (paz, nut_a, 1, 'corrente', oggi - 20) returning id into piano;
    for g in 1..7 loop
      insert into public.giorni (piano_id, giorno_settimana) values (piano, g) returning id into giorno;
      for t in 1..4 loop
        insert into public.pasti (giorno_id, tipo, ordine) values (giorno, tipi[t]::public.tipo_pasto, t);
      end loop;
    end loop;
    -- Check-in degli ultimi 10 giorni: i pazienti 1-10 seguono tutto,
    -- 11-20 seguono 2 pasti su 4 (resto saltato), 21-30 non registrano nulla.
    for d in 1..10 loop
      for t in 1..4 loop
        select pa.id into pasto from public.pasti pa join public.giorni gg on gg.id = pa.giorno_id
          where gg.piano_id = piano and gg.giorno_settimana = extract(isodow from oggi - d) and pa.ordine = t;
        if i <= 10 then
          insert into public.check_in (paziente_id, pasto_id, data, stato) values (paz, pasto, oggi - d, 'seguito');
        elsif i <= 20 then
          insert into public.check_in (paziente_id, pasto_id, data, stato)
            values (paz, pasto, oggi - d, (case when t <= 2 then 'seguito' else 'saltato' end)::public.stato_checkin);
        end if;
      end loop;
    end loop;
  end loop;

  c := pg_temp.conta(nut_a, 'select count(*) from public.dashboard_pazienti()');
  perform pg_temp.registra('NUT A', 'Una chiamata restituisce i suoi 30 pazienti', '30', c::text, c = 30);
  c := pg_temp.conta(nut_b, 'select count(*) from public.dashboard_pazienti()');
  perform pg_temp.registra('NUT B', 'Non vede i pazienti di NUT A', '0', c::text, c = 0);
  c := pg_temp.conta((select id from ids where chiave = 'u_1'), 'select count(*) from public.dashboard_pazienti()');
  perform pg_temp.registra('PAZ 1', 'Un paziente non ottiene righe', '0', c::text, c = 0);
  c := pg_temp.conta(nut_a, 'select min(jsonb_array_length(giorni)) from public.dashboard_pazienti()');
  perform pg_temp.registra('NUT A', 'Ogni riga ha i 3 giorni del semaforo', '3', c::text, c = 3);
  c := pg_temp.conta(nut_a, format(
    'select jsonb_array_length(giorni->0->''previsti'') + jsonb_array_length(giorni->0->''check_in'') from public.dashboard_pazienti(%L)',
    (select id from ids where chiave = 'paz_1')));
  perform pg_temp.registra('NUT A', 'Ieri: 4 pasti previsti e 4 check-in (paziente 1)', '8', c::text, c = 8);
  c := pg_temp.conta(nut_a, 'select count(*) from public.dashboard_pazienti() where ultimo_check_in is null');
  perform pg_temp.registra('NUT A', 'Senza check-in: ultimo check-in vuoto (pazienti 21-30)', '10', c::text, c = 10);
  c := pg_temp.conta(nut_a, 'select count(*) from public.dashboard_pazienti(p_giorni => 5) where jsonb_array_length(giorni) = 5');
  perform pg_temp.registra('NUT A', 'La finestra segue p_giorni', '30', c::text, c = 30);
end $$;

select n, utente, prova, atteso, ottenuto, esito from esiti order by n;

-- Tempi con 30 pazienti (RNF_P_2): guardare "Execution Time".
select set_config('request.jwt.claims', json_build_object('sub', (select id from ids where chiave = 'nut_a'), 'role', 'authenticated')::text, true);
set local role authenticated;
explain (analyze, buffers, costs off) select * from public.dashboard_pazienti();
reset role;

rollback;

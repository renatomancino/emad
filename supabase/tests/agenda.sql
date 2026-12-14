-- =============================================================================
-- Cenato · test dell'agenda delle visite (015)
-- UC_GV_1-UC_GV_4, RF_GV_1-RF_GV_9, RF_GN_5, RNF_A_6, SCD_2. Richiede 000-015.
-- Come rls.sql: nel SQL Editor, in una transazione annullata (ROLLBACK).
-- Ogni riga deve avere esito OK.
-- =============================================================================
begin;

create temp table esiti (n serial, utente text, prova text, atteso text, ottenuto text, esito text) on commit drop;

create or replace function pg_temp.esegui(p_uid uuid, p_sql text) returns text language plpgsql as $f$
declare r text := 'ok';
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql;
  exception when others then
    r := sqlstate || ': ' || sqlerrm;
  end;
  execute 'reset role';
  return r;
end $f$;

create or replace function pg_temp.conta(p_uid uuid, p_sql text) returns bigint language plpgsql as $f$
declare v bigint;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return v;
end $f$;

-- Operazioni "di sistema" (come service_role/seed): nessun utente collegato.
create or replace function pg_temp.sistema() returns void language sql as $f$
  select set_config('request.jwt.claims', '{}', true)
$f$;

create or replace function pg_temp.registra(p_utente text, p_prova text, p_atteso text, p_ottenuto text, p_ok boolean)
returns void language sql as $f$
  insert into esiti (utente, prova, atteso, ottenuto, esito)
  values (p_utente, p_prova, p_atteso, p_ottenuto, case when p_ok then 'OK' else 'KO' end);
$f$;

-- Istante locale (Europe/Rome) di un giorno e di un'ora.
create or replace function pg_temp.roma(p_giorno date, p_ora text) returns timestamptz language sql as $f$
  select ((p_giorno + p_ora::time) at time zone 'Europe/Rome')
$f$;

do $$
declare
  nut_a uuid := gen_random_uuid();
  nut_b uuid := gen_random_uuid();
  u_a1 uuid := gen_random_uuid();
  u_a2 uuid := gen_random_uuid();
  u_a3 uuid := gen_random_uuid();
  u_b1 uuid := gen_random_uuid();
  paz_a1 uuid; paz_a2 uuid; paz_a3 uuid; paz_b1 uuid;
  lun date := current_date + ((8 - extract(isodow from current_date)::int) % 7) + 14; -- un lunedì tra 2 e 3 settimane
  mar date := lun + 1;
  vis uuid; vis2 uuid;
  r text; c bigint;
begin
  insert into auth.users (id, email, raw_user_meta_data) values
    (nut_a, 'nut.a@agenda.local', '{"consenso_dati":true,"ruolo":"nutrizionista","nome":"Nut A"}'),
    (nut_b, 'nut.b@agenda.local', '{"consenso_dati":true,"ruolo":"nutrizionista","nome":"Nut B"}'),
    (u_a1,  'paz.a1@agenda.local', '{"consenso_dati":true,"ruolo":"paziente","nome":"Paz A1"}'),
    (u_a2,  'paz.a2@agenda.local', '{"consenso_dati":true,"ruolo":"paziente","nome":"Paz A2"}'),
    (u_a3,  'paz.a3@agenda.local', '{"consenso_dati":true,"ruolo":"paziente","nome":"Paz A3"}'),
    (u_b1,  'paz.b1@agenda.local', '{"consenso_dati":true,"ruolo":"paziente","nome":"Paz B1"}');
  update public.nutrizionisti set piano_abbonamento = 'pro', periodo_fatturazione = 'annuale' where id in (nut_a, nut_b);
  insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento) values
    (nut_a, u_a1, 'attivo', now() - interval '10 days') returning id into paz_a1;
  insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento) values
    (nut_a, u_a2, 'attivo', now() - interval '10 days') returning id into paz_a2;
  insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento) values
    (nut_a, u_a3, 'attivo', now() - interval '10 days') returning id into paz_a3;
  insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento) values
    (nut_b, u_b1, 'attivo', now() - interval '10 days') returning id into paz_b1;

  -- Disponibilità (UC_GV_3, RF_GV_6) ------------------------------------------------
  r := pg_temp.esegui(nut_a, $q$select public.salva_disponibilita(45, '[
        {"giorno":1,"inizio":"14:00","fine":"19:00"},
        {"giorno":2,"inizio":"09:00","fine":"13:00"}]'::jsonb)$q$);
  perform pg_temp.registra('NUT A', 'Salva giorni, fasce e durata', 'ok', r, r = 'ok');
  c := (select count(*) from public.disponibilita where nutrizionista_id = nut_a);
  perform pg_temp.registra('NUT A', 'Le fasce salvate sono 2', '2', c::text, c = 2);
  c := (select durata_visita_min from public.nutrizionisti where id = nut_a);
  perform pg_temp.registra('NUT A', 'Durata della visita salvata', '45', c::text, c = 45);
  r := pg_temp.esegui(nut_a, $q$select public.salva_disponibilita(45, '[
        {"giorno":1,"inizio":"14:00","fine":"16:00"},{"giorno":1,"inizio":"15:00","fine":"18:00"}]'::jsonb)$q$);
  perform pg_temp.registra('NUT A', 'Fasce sovrapposte rifiutate', 'CN014', r, r like 'CN014%');
  r := pg_temp.esegui(nut_a, $q$select public.salva_disponibilita(45, '[{"giorno":1,"inizio":"16:00","fine":"14:00"}]'::jsonb)$q$);
  perform pg_temp.registra('NUT A', 'Fine prima dell''inizio rifiutata (UC_GV_3)', 'CN014', r, r like 'CN014%');
  r := pg_temp.esegui(nut_a, $q$select public.salva_disponibilita(5, '[]'::jsonb)$q$);
  perform pg_temp.registra('NUT A', 'Durata fuori limiti rifiutata', 'CN014', r, r like 'CN014%');
  c := (select count(*) from public.disponibilita where nutrizionista_id = nut_a);
  perform pg_temp.registra('NUT A', 'Dopo un rifiuto le fasce restano quelle di prima', '2', c::text, c = 2);
  r := pg_temp.esegui(u_a1, $q$select public.salva_disponibilita(30, '[]'::jsonb)$q$);
  perform pg_temp.registra('PAZ A1', 'Il paziente non imposta la disponibilità', 'CN007', r, r like 'CN007%');
  c := pg_temp.conta(u_a1, 'select count(*) from public.disponibilita');
  perform pg_temp.registra('PAZ A1', 'Legge le fasce del proprio nutrizionista', '2', c::text, c = 2);
  c := pg_temp.conta(u_b1, 'select count(*) from public.disponibilita');
  perform pg_temp.registra('PAZ B1', 'Non legge le fasce di un altro nutrizionista', '0', c::text, c = 0);

  -- Fissare una visita (UC_GV_1, RF_GV_1) ----------------------------------------------
  r := pg_temp.esegui(nut_a, format(
    'insert into public.visite (nutrizionista_id, paziente_id, inizio, durata_min, stato, origine) values (%L, %L, %L, 45, ''fissata'', ''nutrizionista'')',
    nut_a, paz_a1, pg_temp.roma(lun, '14:00')));
  perform pg_temp.registra('NUT A', 'Fissa una visita per un proprio paziente', 'ok', r, r = 'ok');
  select id into vis from public.visite where paziente_id = paz_a1;
  c := (select count(*) from public.notifiche where utente_id = u_a1 and tipo = 'visita_fissata');
  perform pg_temp.registra('sistema', 'Il paziente è avvisato: visita fissata (RF_GN_5)', '1', c::text, c = 1);
  c := (select count(*) from public.notifiche where utente_id = nut_a);
  perform pg_temp.registra('sistema', 'Il nutrizionista non avvisa sé stesso', '0', c::text, c = 0);
  c := (select count(*) from public.notifiche where tipo::text like 'visita%' and titolo ~* 'Paz A|kcal|peso');
  perform pg_temp.registra('sistema', 'Gli avvisi non contengono nomi né dati sanitari', '0', c::text, c = 0);

  r := pg_temp.esegui(nut_a, format(
    'insert into public.visite (nutrizionista_id, paziente_id, inizio, durata_min, stato, origine) values (%L, %L, %L, 45, ''fissata'', ''nutrizionista'')',
    nut_a, paz_a2, pg_temp.roma(lun, '14:00')));
  perform pg_temp.registra('NUT A', 'Stesso slot di un''altra visita: impedito (RNF_A_6)', '23P01', r, r like '23P01%');
  r := pg_temp.esegui(nut_a, format(
    'insert into public.visite (nutrizionista_id, paziente_id, inizio, durata_min, stato, origine) values (%L, %L, %L, 45, ''fissata'', ''nutrizionista'')',
    nut_a, paz_a2, pg_temp.roma(lun, '14:30')));
  perform pg_temp.registra('NUT A', 'Slot in parte sovrapposto: impedito (RNF_A_6)', '23P01', r, r like '23P01%');
  r := pg_temp.esegui(nut_a, format(
    'insert into public.visite (nutrizionista_id, paziente_id, inizio, durata_min, stato, origine) values (%L, %L, now() - interval ''2 hours'', 45, ''fissata'', ''nutrizionista'')',
    nut_a, paz_a2));
  perform pg_temp.registra('NUT A', 'Data nel passato rifiutata (UC_GV_1, 5.2)', 'CN005', r, r like 'CN005%');
  r := pg_temp.esegui(nut_a, format(
    'insert into public.visite (nutrizionista_id, paziente_id, inizio, durata_min, stato, origine) values (%L, %L, %L, 45, ''fissata'', ''nutrizionista'')',
    nut_a, paz_a1, pg_temp.roma(lun, '16:30')));
  perform pg_temp.registra('NUT A', 'Una sola visita futura per paziente (RF_GV_8)', '23P01', r, r like '23P01%');
  r := pg_temp.esegui(nut_b, format(
    'insert into public.visite (nutrizionista_id, paziente_id, inizio, durata_min, stato, origine) values (%L, %L, %L, 45, ''fissata'', ''nutrizionista'')',
    nut_b, paz_a2, pg_temp.roma(lun, '17:30')));
  perform pg_temp.registra('NUT B', 'Non fissa visite per il paziente di un altro', '42501', r, r like '42501%' or r like '23514%');
  r := pg_temp.esegui(u_a2, format(
    'insert into public.visite (nutrizionista_id, paziente_id, inizio, durata_min, stato, origine) values (%L, %L, %L, 45, ''prenotata'', ''paziente'')',
    nut_a, paz_a2, pg_temp.roma(lun, '17:30')));
  perform pg_temp.registra('PAZ A2', 'Il paziente non inserisce visite direttamente', '42501', r, r like '42501%');

  -- Spostare e annullare da parte del nutrizionista (RF_GV_4) -----------------------------
  r := pg_temp.esegui(nut_a, format('update public.visite set inizio = %L where id = %L', pg_temp.roma(lun, '14:45'), vis));
  perform pg_temp.registra('NUT A', 'Sposta la visita a un altro slot', 'ok', r, r = 'ok');
  c := (select count(*) from public.notifiche where utente_id = u_a1 and tipo = 'visita_spostata');
  perform pg_temp.registra('sistema', 'Il paziente è avvisato dello spostamento', '1', c::text, c = 1);
  r := pg_temp.esegui(nut_a, format('update public.visite set nota = ''portare esami'' where id = %L', vis));
  c := (select count(*) from public.notifiche where utente_id = u_a1 and tipo = 'visita_spostata');
  perform pg_temp.registra('sistema', 'Modificare la nota non genera un altro avviso', '1', c::text, c = 1);
  r := pg_temp.esegui(nut_a, format('update public.visite set inizio = now() - interval ''1 day'' where id = %L', vis));
  perform pg_temp.registra('NUT A', 'Non sposta la visita nel passato', 'CN005', r, r like 'CN005%');
  r := pg_temp.esegui(nut_a, format('update public.visite set inizio = %L where id = %L', pg_temp.roma(mar, '15:00'), vis));
  perform pg_temp.registra('NUT A', 'Fuori disponibilità: consentito al nutrizionista (eccezione esplicita)', 'ok', r, r = 'ok');
  r := pg_temp.esegui(nut_a, format('update public.visite set inizio = %L where id = %L', pg_temp.roma(lun, '14:00'), vis));
  perform pg_temp.registra('NUT A', 'Rimette la visita nello slot di partenza', 'ok', r, r = 'ok');
  r := pg_temp.esegui(nut_a, format('update public.visite set stato = ''svolta'' where id = %L', vis));
  perform pg_temp.registra('NUT A', 'Una visita futura non si segna svolta (SCD_2)', 'CN007', r, r like 'CN007%');

  -- Finestra di prenotazione (UC_GV_3 passo 5, RF_GV_7) ------------------------------------
  r := pg_temp.esegui(nut_a, format(
    'insert into public.finestre_prenotazione (paziente_id, dal, al) values (%L, %L, %L)', paz_a2, current_date - 1, lun + 3));
  perform pg_temp.registra('NUT A', 'Imposta la finestra di un proprio paziente', 'ok', r, r = 'ok');
  r := pg_temp.esegui(nut_a, format(
    'insert into public.finestre_prenotazione (paziente_id, dal, al) values (%L, %L, %L)', paz_a3, current_date - 1, lun + 3));
  r := pg_temp.esegui(nut_b, format(
    'insert into public.finestre_prenotazione (paziente_id, dal, al) values (%L, %L, %L)', paz_a1, lun, lun + 3));
  perform pg_temp.registra('NUT B', 'Non imposta la finestra di un paziente altrui', '42501', r, r like '42501%');
  c := pg_temp.conta(u_a2, 'select public.genera_avvisi_finestra()');
  perform pg_temp.registra('PAZ A2', 'Finestra aperta: un avviso', '1', c::text, c = 1);
  c := pg_temp.conta(u_a2, 'select public.genera_avvisi_finestra()');
  perform pg_temp.registra('PAZ A2', 'Riapertura dell''app: nessun doppione', '0', c::text, c = 0);
  c := pg_temp.conta(u_a1, 'select public.genera_avvisi_finestra()');
  perform pg_temp.registra('PAZ A1', 'Senza finestra nessun avviso', '0', c::text, c = 0);

  -- Prenotazione da parte del paziente (UC_GV_4, RF_GV_8, SD_5) -----------------------------
  c := pg_temp.conta(u_a2, format('select count(*) from public.intervalli_occupati(%L, %L)', pg_temp.roma(lun, '00:00'), pg_temp.roma(lun + 4, '00:00')));
  perform pg_temp.registra('PAZ A2', 'Vede l''intervallo occupato da un altro paziente', '1', c::text, c = 1);
  c := pg_temp.conta(u_b1, format('select count(*) from public.intervalli_occupati(%L, %L)', pg_temp.roma(lun, '00:00'), pg_temp.roma(lun + 4, '00:00')));
  perform pg_temp.registra('PAZ B1', 'Non vede gli intervalli di un altro nutrizionista', '0', c::text, c = 0);
  r := pg_temp.esegui(u_a2, format('select public.prenota_visita(%L)', pg_temp.roma(lun, '14:00')));
  perform pg_temp.registra('PAZ A2', 'Slot già occupato: "non più disponibile" (RNF_A_6)', 'CN003', r, r like 'CN003%');
  r := pg_temp.esegui(u_a2, format('select public.prenota_visita(%L)', pg_temp.roma(lun, '15:00')));
  perform pg_temp.registra('PAZ A2', 'Orario non allineato agli slot: rifiutato', 'CN005', r, r like 'CN005%');
  r := pg_temp.esegui(u_a2, format('select public.prenota_visita(%L)', pg_temp.roma(lun + 7, '14:00')));
  perform pg_temp.registra('PAZ A2', 'Fuori finestra: rifiutato', 'CN005', r, r like 'CN005%');
  r := pg_temp.esegui(u_a2, format('select public.prenota_visita(%L)', pg_temp.roma(lun, '14:45')));
  perform pg_temp.registra('PAZ A2', 'Prenota uno slot libero nella finestra: confermata subito', 'ok', r, r = 'ok');
  select id into vis2 from public.visite where paziente_id = paz_a2 and stato = 'prenotata';
  c := (select count(*) from public.notifiche where utente_id = nut_a and tipo = 'visita_prenotata');
  perform pg_temp.registra('sistema', 'Il nutrizionista è avvisato della prenotazione', '1', c::text, c = 1);
  r := pg_temp.esegui(u_a2, format('select public.prenota_visita(%L)', pg_temp.roma(lun, '15:30')));
  perform pg_temp.registra('PAZ A2', 'Una sola visita futura: seconda prenotazione rifiutata', 'CN004', r, r like 'CN004%');
  c := pg_temp.conta(u_a2, 'select public.genera_avvisi_finestra()');
  perform pg_temp.registra('PAZ A2', 'Con una visita futura niente avviso di finestra', '0', c::text, c = 0);
  c := pg_temp.conta(u_a3, 'select public.genera_avvisi_finestra()');
  perform pg_temp.registra('PAZ A3', 'Finestra aperta: avviso anche per un altro paziente', '1', c::text, c = 1);

  -- Scontro tra due prenotazioni: vince la prima ----------------------------------------------
  r := pg_temp.esegui(u_a3, format('select public.prenota_visita(%L)', pg_temp.roma(lun, '14:45')));
  perform pg_temp.registra('PAZ A3', 'Secondo paziente sullo stesso slot: "non più disponibile"', 'CN003', r, r like 'CN003%');
  r := pg_temp.esegui(u_a3, format('select public.prenota_visita(%L)', pg_temp.roma(lun, '17:00')));
  perform pg_temp.registra('PAZ A3', 'Può prenotare un altro slot libero', 'ok', r, r = 'ok');

  -- Spostamento del paziente (RF_GV_9) -----------------------------------------------------------
  r := pg_temp.esegui(u_a2, format('select public.sposta_visita(%L, %L)', vis2, pg_temp.roma(lun, '17:00')));
  perform pg_temp.registra('PAZ A2', 'Sposta su uno slot occupato: rifiutato', 'CN003', r, r like 'CN003%');
  c := (select count(*) from public.visite where id = vis2 and inizio = pg_temp.roma(lun, '14:45'));
  perform pg_temp.registra('PAZ A2', 'Spostamento fallito: la visita resta dov''era', '1', c::text, c = 1);
  r := pg_temp.esegui(u_a2, format('select public.sposta_visita(%L, %L)', vis2, pg_temp.roma(lun, '16:00')));
  perform pg_temp.registra('PAZ A2', 'Sposta su orario non allineato: rifiutato', 'CN005', r, r like 'CN005%');
  r := pg_temp.esegui(u_a2, format('select public.sposta_visita(%L, %L)', vis2, pg_temp.roma(lun, '15:30')));
  perform pg_temp.registra('PAZ A2', 'Sposta su uno slot libero della finestra', 'ok', r, r = 'ok');
  c := (select count(*) from public.notifiche where utente_id = nut_a and tipo = 'visita_spostata');
  perform pg_temp.registra('sistema', 'Il nutrizionista è avvisato dello spostamento del paziente', '1', c::text, c = 1);
  c := (select count(*) from public.visite where id = vis2 and stato = 'prenotata');
  perform pg_temp.registra('sistema', 'Dopo lo spostamento resta Prenotata', '1', c::text, c = 1);
  r := pg_temp.esegui(u_a3, format('select public.sposta_visita(%L, %L)', vis2, pg_temp.roma(lun, '18:15')));
  perform pg_temp.registra('PAZ A3', 'Non sposta la visita di un altro paziente', 'CN007', r, r like 'CN007%');

  -- Regola delle 24 ore (RF_GV_9) --------------------------------------------------------------------
  -- Visita fra 10 ore per A1 (inserita saltando i controlli sul passato non serve: è futura).
  perform pg_temp.sistema();
  update public.visite set stato = 'annullata' where id = vis;  -- libera A1 dalla visita futura
  insert into public.visite (nutrizionista_id, paziente_id, inizio, durata_min, stato, origine)
    values (nut_a, paz_a1, now() + interval '10 hours', 45, 'prenotata', 'paziente') returning id into vis;
  r := pg_temp.esegui(u_a1, format('select public.annulla_visita(%L)', vis));
  perform pg_temp.registra('PAZ A1', 'Annullamento sotto le 24 ore: bloccato', 'CN006', r, r like 'CN006%');
  r := pg_temp.esegui(u_a1, format('select public.sposta_visita(%L, %L)', vis, pg_temp.roma(lun, '18:15')));
  perform pg_temp.registra('PAZ A1', 'Spostamento sotto le 24 ore: bloccato', 'CN006', r, r like 'CN006%');
  c := (select count(*) from public.visite where id = vis and stato = 'prenotata');
  perform pg_temp.registra('sistema', 'La visita resta prenotata', '1', c::text, c = 1);

  -- Annullamento del paziente libera lo slot ----------------------------------------------------------
  r := pg_temp.esegui(u_a2, format('select public.annulla_visita(%L)', vis2));
  perform pg_temp.registra('PAZ A2', 'Annulla fino a 24 ore prima', 'ok', r, r = 'ok');
  c := (select count(*) from public.notifiche where utente_id = nut_a and tipo = 'visita_annullata');
  perform pg_temp.registra('sistema', 'Il nutrizionista è avvisato dell''annullamento', '1', c::text, c = 1);
  c := pg_temp.conta(u_a3, format('select count(*) from public.intervalli_occupati(%L, %L)', pg_temp.roma(lun, '15:30'), pg_temp.roma(lun, '16:15')));
  perform pg_temp.registra('PAZ A3', 'Lo slot annullato non risulta più occupato', '0', c::text, c = 0);
  c := pg_temp.conta(u_a2, 'select public.genera_avvisi_finestra()');
  perform pg_temp.registra('PAZ A2', 'Dopo l''annullamento la stessa finestra non riavvisa', '0', c::text, c = 0);
  r := pg_temp.esegui(nut_a, format('update public.visite set inizio = %L where id = %L', pg_temp.roma(lun, '16:00'), vis2));
  perform pg_temp.registra('NUT A', 'Una visita annullata non si può più modificare (SCD_2)', 'CN007', r, r like 'CN007%');

  -- Annullamento del nutrizionista avvisa il paziente ------------------------------------------------------
  select id into vis from public.visite where paziente_id = paz_a3 and stato = 'prenotata';
  r := pg_temp.esegui(nut_a, format('update public.visite set stato = ''annullata'', annullata_il = now() where id = %L', vis));
  perform pg_temp.registra('NUT A', 'Annulla la visita di un paziente', 'ok', r, r = 'ok');
  c := (select count(*) from public.notifiche where utente_id = u_a3 and tipo = 'visita_annullata');
  perform pg_temp.registra('sistema', 'Il paziente è avvisato dell''annullamento', '1', c::text, c = 1);

  -- Svolta (SCD_2) ----------------------------------------------------------------------------------------------
  perform pg_temp.sistema();
  alter table public.visite disable trigger visite_transizione;
  insert into public.visite (nutrizionista_id, paziente_id, inizio, durata_min, stato, origine)
    values (nut_a, paz_a3, now() - interval '3 hours', 45, 'fissata', 'nutrizionista') returning id into vis;
  alter table public.visite enable trigger visite_transizione;
  c := pg_temp.conta(u_b1, 'select public.segna_visite_svolte()');
  perform pg_temp.registra('PAZ B1', 'Non tocca le visite degli altri', '0', c::text, c = 0);
  c := pg_temp.conta(nut_a, 'select public.segna_visite_svolte()');
  perform pg_temp.registra('NUT A', 'Le visite concluse diventano Svolte', '1', c::text, c = 1);
  c := (select count(*) from public.visite where id = vis and stato = 'svolta');
  perform pg_temp.registra('sistema', 'Stato Svolta registrato', '1', c::text, c = 1);

  -- Archiviazione e scollegamento (SCD_2) ---------------------------------------------------------------------------
  r := pg_temp.esegui(u_a2, format('select public.prenota_visita(%L)', pg_temp.roma(lun, '17:45')));
  perform pg_temp.registra('PAZ A2', 'Prenota di nuovo dopo l''annullamento', 'ok', r, r = 'ok');
  r := pg_temp.esegui(nut_a, format('select public.archivia_paziente(%L)', paz_a2));
  perform pg_temp.registra('NUT A', 'Archivia il paziente', 'ok', r, r = 'ok');
  c := (select count(*) from public.visite where paziente_id = paz_a2 and stato = 'annullata' and inizio > now());
  perform pg_temp.registra('sistema', 'Visite future annullate all''archiviazione', '2', c::text, c = 2);
  c := (select count(*) from public.notifiche where utente_id = u_a2 and tipo = 'visita_annullata');
  perform pg_temp.registra('sistema', 'Il paziente archiviato non riceve avvisi', '0', c::text, c = 0);
  r := pg_temp.esegui(u_a2, format('select public.prenota_visita(%L)', pg_temp.roma(lun, '17:00')));
  perform pg_temp.registra('PAZ A2', 'Paziente archiviato: nessuna prenotazione', 'CN007', r, r like 'CN007%');

  r := pg_temp.esegui(u_a3, format('select public.prenota_visita(%L)', pg_temp.roma(lun, '15:30')));
  perform pg_temp.registra('PAZ A3', 'Prenota uno slot liberato da un annullamento', 'ok', r, r = 'ok');
  c := (select count(*) from public.notifiche where utente_id = nut_a and tipo = 'visita_annullata');
  r := pg_temp.esegui(u_a3, 'select public.scollega_paziente()');
  perform pg_temp.registra('PAZ A3', 'Si scollega con una visita futura', 'ok', r, r = 'ok');
  perform pg_temp.registra('sistema', 'Il nutrizionista è avvisato dell''annullamento da scollegamento', (c + 1)::text,
    (select count(*) from public.notifiche where utente_id = nut_a and tipo = 'visita_annullata')::text,
    (select count(*) from public.notifiche where utente_id = nut_a and tipo = 'visita_annullata') = c + 1);
  c := (select count(*) from public.visite where paziente_id = paz_a3 and stato in ('fissata', 'prenotata') and fine > now());
  perform pg_temp.registra('sistema', 'Nessuna visita futura resta dopo lo scollegamento', '0', c::text, c = 0);
end $$;

select n, utente, prova, atteso, ottenuto, esito from esiti order by n;

rollback;

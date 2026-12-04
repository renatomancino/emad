-- =============================================================================
-- Cenato · test di promemoria e notifiche (014)
-- UC_GN_1, RF_GN_3, RF_GN_6. Richiede 000-014.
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

create or replace function pg_temp.registra(p_utente text, p_prova text, p_atteso text, p_ottenuto text, p_ok boolean)
returns void language sql as $f$
  insert into esiti (utente, prova, atteso, ottenuto, esito)
  values (p_utente, p_prova, p_atteso, p_ottenuto, case when p_ok then 'OK' else 'KO' end);
$f$;

do $$
declare
  nut_a uuid := gen_random_uuid();
  nut_b uuid := gen_random_uuid();
  u_a1 uuid := gen_random_uuid();
  u_a2 uuid := gen_random_uuid();
  paz_a1 uuid; paz_a2 uuid; piano uuid; piano2 uuid; giorno uuid; pasto uuid; notifica uuid;
  r text; c bigint;
begin
  insert into auth.users (id, email, raw_user_meta_data) values
    (nut_a, 'nut.a@notifiche.local', '{"consenso_dati":true,"ruolo":"nutrizionista","nome":"Nut A"}'),
    (nut_b, 'nut.b@notifiche.local', '{"consenso_dati":true,"ruolo":"nutrizionista","nome":"Nut B"}'),
    (u_a1,  'paz.a1@notifiche.local', '{"consenso_dati":true,"ruolo":"paziente","nome":"Paz A1"}'),
    (u_a2,  'paz.a2@notifiche.local', '{"consenso_dati":true,"ruolo":"paziente","nome":"Paz A2"}');
  update public.nutrizionisti set piano_abbonamento = 'pro', periodo_fatturazione = 'annuale' where id in (nut_a, nut_b);
  insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento) values
    (nut_a, u_a1, 'attivo', now() - interval '10 days') returning id into paz_a1;
  insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento) values
    (nut_a, u_a2, 'attivo', now() - interval '10 days') returning id into paz_a2;

  -- Nuovo piano (RF_GN_6) -------------------------------------------------------
  insert into public.piani (paziente_id, nutrizionista_id, versione, stato)
    values (paz_a1, nut_a, 1, 'bozza') returning id into piano;
  c := (select count(*) from public.notifiche where utente_id = u_a1 and tipo = 'nuovo_piano');
  perform pg_temp.registra('sistema', 'Una bozza non notifica il paziente', '0', c::text, c = 0);
  update public.piani set stato = 'corrente', data_inizio = current_date - 5 where id = piano;
  c := (select count(*) from public.notifiche where utente_id = u_a1 and tipo = 'nuovo_piano');
  perform pg_temp.registra('sistema', 'Piano in uso: notifica "nuovo piano" al paziente', '1', c::text, c = 1);
  update public.piani set data_fine = null where id = piano;
  update public.piani set stato = 'corrente' where id = piano;
  c := (select count(*) from public.notifiche where utente_id = u_a1 and tipo = 'nuovo_piano');
  perform pg_temp.registra('sistema', 'Nessun doppione se resta in uso', '1', c::text, c = 1);
  c := (select count(*) from public.notifiche where tipo = 'nuovo_piano' and (titolo ~* 'kcal|grammi|peso' or testo is not null));
  perform pg_temp.registra('sistema', 'Testo generico, senza dati sanitari', '0', c::text, c = 0);

  -- Lettura, consegna e permessi ------------------------------------------------
  select id into notifica from public.notifiche where utente_id = u_a1 and tipo = 'nuovo_piano';
  c := pg_temp.conta(u_a2, format('select count(*) from public.notifiche where id = %L', notifica));
  perform pg_temp.registra('PAZ A2', 'Non vede le notifiche altrui', '0', c::text, c = 0);
  c := pg_temp.conta(u_a1, format('with u as (update public.notifiche set letta_il = now(), esito = ''inviata'' where id = %L returning 1) select count(*) from u', notifica));
  perform pg_temp.registra('PAZ A1', 'Segna letta e consegnata la propria notifica', '1', c::text, c = 1);
  r := pg_temp.esegui(u_a1, format('update public.notifiche set titolo = ''x'' where id = %L', notifica));
  perform pg_temp.registra('PAZ A1', 'Non cambia il titolo', '42501', r, r like '42501%');
  r := pg_temp.esegui(u_a1, format('update public.notifiche set utente_id = %L where id = %L', u_a2, notifica));
  perform pg_temp.registra('PAZ A1', 'Non cambia il destinatario', '42501', r, r like '42501%');
  r := pg_temp.esegui(u_a1, 'insert into public.notifiche (utente_id, tipo, titolo) values (auth.uid(), ''commento'', ''finta'')');
  perform pg_temp.registra('PAZ A1', 'Non crea notifiche', '42501', r, r like '42501%');

  -- Preferenze (UC_GN_2) ----------------------------------------------------------
  r := pg_temp.esegui(u_a1, 'insert into public.preferenze_notifiche (utente_id, promemoria_pasti, pasti_attivi) values (auth.uid(), true, ''{"colazione": false}'')');
  perform pg_temp.registra('PAZ A1', 'Salva le proprie preferenze', 'ok', r, r = 'ok');
  r := pg_temp.esegui(u_a2, format('update public.preferenze_notifiche set promemoria_pasti = false where utente_id = %L', u_a1));
  c := (select count(*) from public.preferenze_notifiche where utente_id = u_a1 and promemoria_pasti);
  perform pg_temp.registra('PAZ A2', 'Non cambia le preferenze altrui', '1', c::text, c = 1);

  -- Inattività (RF_GN_3) -----------------------------------------------------------
  insert into public.giorni (piano_id, giorno_settimana)
    values (piano, extract(isodow from current_date)) returning id into giorno;
  insert into public.pasti (giorno_id, tipo) values (giorno, 'cena') returning id into pasto;
  -- A1: ultimo check-in 4 giorni fa -> avviso. A2: check-in ieri -> nessuno.
  insert into public.check_in (paziente_id, pasto_id, data, stato) values (paz_a1, pasto, current_date - 4, 'seguito');
  insert into public.piani (paziente_id, nutrizionista_id, versione, stato, data_inizio)
    values (paz_a2, nut_a, 1, 'corrente', current_date - 5) returning id into piano2;
  insert into public.giorni (piano_id, giorno_settimana) values (piano2, 1) returning id into giorno;
  insert into public.pasti (giorno_id, tipo) values (giorno, 'cena') returning id into pasto;
  insert into public.check_in (paziente_id, pasto_id, data, stato) values (paz_a2, pasto, current_date - 1, 'seguito');

  c := pg_temp.conta(nut_a, 'select public.genera_avvisi_inattivita()');
  perform pg_temp.registra('NUT A', 'Un avviso per il paziente fermo da 4 giorni', '1', c::text, c = 1);
  c := pg_temp.conta(nut_a, format('select count(*) from public.notifiche where tipo = ''inattivita'' and riferimento->>''paziente_id'' = %L', paz_a1));
  perform pg_temp.registra('NUT A', 'L''avviso riguarda il paziente giusto', '1', c::text, c = 1);
  c := pg_temp.conta(nut_a, 'select public.genera_avvisi_inattivita()');
  perform pg_temp.registra('NUT A', 'Riapertura: nessun doppione', '0', c::text, c = 0);
  c := pg_temp.conta(nut_b, 'select public.genera_avvisi_inattivita()');
  perform pg_temp.registra('NUT B', 'Un altro nutrizionista non riceve avvisi sui pazienti di A', '0', c::text, c = 0);
  c := pg_temp.conta(u_a1, 'select public.genera_avvisi_inattivita()');
  perform pg_temp.registra('PAZ A1', 'Un paziente non genera avvisi', '0', c::text, c = 0);
  c := (select count(*) from public.notifiche where tipo = 'inattivita' and titolo ~* 'Paz A1');
  perform pg_temp.registra('sistema', 'Il titolo non contiene il nome del paziente', '0', c::text, c = 0);

  -- Torna a fare check-in e poi si ferma di nuovo: nuovo avviso.
  update public.check_in set data = current_date - 3 where paziente_id = paz_a1;
  c := pg_temp.conta(nut_a, 'select public.genera_avvisi_inattivita()');
  perform pg_temp.registra('NUT A', 'Nuovo periodo di inattività: nuovo avviso', '1', c::text, c = 1);

  update public.pazienti set stato = 'archiviato', data_archiviazione = now() where id = paz_a2;
  update public.check_in set data = current_date - 10 where paziente_id = paz_a2;
  c := pg_temp.conta(nut_a, 'select public.genera_avvisi_inattivita()');
  perform pg_temp.registra('NUT A', 'Archiviato: nessun avviso', '0', c::text, c = 0);
end $$;

select n, utente, prova, atteso, ottenuto, esito from esiti order by n;

rollback;

-- =============================================================================
-- Cenato · test dei commenti ai check-in (012)
-- UC_GC_1, SC_GC_1, RF_GC_1, RF_GN_6. Richiede 000-012.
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
  paz_a1 uuid; paz_a2 uuid; piano uuid; giorno uuid; pasto uuid;
  ci_a1 uuid; ci_a2 uuid; cm uuid;
  r text; c bigint;
  ins text := 'insert into public.commenti (check_in_id, nutrizionista_id, testo) values (%L, %L, %L)';
begin
  insert into auth.users (id, email, raw_user_meta_data) values
    (nut_a, 'nut.a@commenti.local', '{"consenso_dati":true,"ruolo":"nutrizionista","nome":"Nut A"}'),
    (nut_b, 'nut.b@commenti.local', '{"consenso_dati":true,"ruolo":"nutrizionista","nome":"Nut B"}'),
    (u_a1,  'paz.a1@commenti.local', '{"consenso_dati":true,"ruolo":"paziente","nome":"Paz A1"}'),
    (u_a2,  'paz.a2@commenti.local', '{"consenso_dati":true,"ruolo":"paziente","nome":"Paz A2"}');
  update public.nutrizionisti set piano_abbonamento = 'pro', periodo_fatturazione = 'annuale' where id in (nut_a, nut_b);
  insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento) values
    (nut_a, u_a1, 'attivo', now()) returning id into paz_a1;
  insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento) values
    (nut_a, u_a2, 'attivo', now()) returning id into paz_a2;
  -- Un check-in per ciascun paziente.
  foreach paz_a1 in array array[paz_a1, paz_a2] loop
    insert into public.piani (paziente_id, nutrizionista_id, versione, stato, data_inizio)
      values (paz_a1, nut_a, 1, 'corrente', current_date - 5) returning id into piano;
    insert into public.giorni (piano_id, giorno_settimana)
      values (piano, extract(isodow from current_date)) returning id into giorno;
    insert into public.pasti (giorno_id, tipo) values (giorno, 'cena') returning id into pasto;
    insert into public.check_in (paziente_id, pasto_id, data, stato)
      values (paz_a1, pasto, current_date, 'fuori_piano') returning id into ci_a2;
    if ci_a1 is null then ci_a1 := ci_a2; end if;
  end loop;
  select p.id into paz_a1 from public.pazienti p where p.utente_id = u_a1;

  r := pg_temp.esegui(nut_a, format(ins, ci_a1, nut_a, 'Ottimo lavoro!'));
  perform pg_temp.registra('NUT A', 'Commenta un check-in del proprio paziente', 'ok', r, r = 'ok');
  c := (select count(*) from public.notifiche where utente_id = u_a1 and tipo = 'commento');
  perform pg_temp.registra('sistema', 'Il commento crea la notifica per il paziente', '1', c::text, c = 1);
  c := (select count(*) from public.notifiche where utente_id = u_a1 and coalesce(testo, '') like '%Ottimo%');
  perform pg_temp.registra('sistema', 'La notifica non contiene il testo del commento', '0', c::text, c = 0);
  c := pg_temp.conta(u_a1, format('select count(*) from public.commenti where check_in_id = %L', ci_a1));
  perform pg_temp.registra('PAZ A1', 'Il paziente legge il commento', '1', c::text, c = 1);
  c := pg_temp.conta(u_a2, format('select count(*) from public.commenti where check_in_id = %L', ci_a1));
  perform pg_temp.registra('PAZ A2', 'Un altro paziente non lo vede', '0', c::text, c = 0);

  r := pg_temp.esegui(nut_b, format(ins, ci_a1, nut_b, 'Intruso'));
  perform pg_temp.registra('NUT B', 'Un altro nutrizionista non può commentare', '42501', r, r like '42501%');
  r := pg_temp.esegui(u_a1, format(ins, ci_a1, u_a1, 'Rispondo'));
  perform pg_temp.registra('PAZ A1', 'Il paziente non può rispondere (niente chat)', '42501', r, r like '42501%');
  r := pg_temp.esegui(nut_a, format(ins, ci_a1, nut_a, '   '));
  perform pg_temp.registra('NUT A', 'Commento vuoto rifiutato', '23514', r, r like '23514%');
  r := pg_temp.esegui(nut_a, format(ins, ci_a1, nut_a, repeat('a', 501)));
  perform pg_temp.registra('NUT A', 'Commento di 501 caratteri rifiutato', '23514', r, r like '23514%');
  r := pg_temp.esegui(nut_a, format(ins, ci_a1, nut_a, repeat('a', 500)));
  perform pg_temp.registra('NUT A', 'Commento di 500 caratteri accettato', 'ok', r, r = 'ok');

  select id into cm from public.commenti where check_in_id = ci_a1 and testo = 'Ottimo lavoro!';
  c := pg_temp.conta(nut_a, format('with u as (update public.commenti set testo = ''Ottimo lavoro, continua!'' where id = %L returning 1) select count(*) from u', cm));
  perform pg_temp.registra('NUT A', 'Modifica il proprio commento entro 15 minuti', '1', c::text, c = 1);
  update public.commenti set creato_il = now() - interval '16 minutes' where id = cm;
  c := pg_temp.conta(nut_a, format('with u as (update public.commenti set testo = ''Troppo tardi'' where id = %L returning 1) select count(*) from u', cm));
  perform pg_temp.registra('NUT A', 'Dopo 15 minuti la modifica non trova la riga', '0', c::text, c = 0);
  r := pg_temp.esegui(nut_a, format('update public.commenti set creato_il = now() where id = %L', cm));
  perform pg_temp.registra('NUT A', 'Non può cambiare la data del commento', '42501', r, r like '42501%');

  update public.pazienti set stato = 'archiviato', data_archiviazione = now() where id = paz_a2;
  r := pg_temp.esegui(nut_a, format(ins, ci_a2, nut_a, 'Ciao'));
  perform pg_temp.registra('NUT A', 'Paziente archiviato: non si commenta', '42501', r, r like '42501%');
end $$;

select n, utente, prova, atteso, ottenuto, esito from esiti order by n;

rollback;

-- =============================================================================
-- Cenato · test della lettura dei commenti (013)
-- UC_GC_2, RF_GC_2. Richiede 000-013.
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
  u_a1 uuid := gen_random_uuid();
  u_a2 uuid := gen_random_uuid();
  paz_a1 uuid; paz_a2 uuid; piano uuid; giorno uuid; pasto uuid; ci uuid;
  r text; c bigint;
  non_letti text := 'select count(*) from public.commenti m join public.check_in c on c.id = m.check_in_id where c.paziente_id = %L and m.letto_il is null';
begin
  insert into auth.users (id, email, raw_user_meta_data) values
    (nut_a, 'nut.a@letti.local', '{"consenso_dati":true,"ruolo":"nutrizionista","nome":"Nut A"}'),
    (u_a1,  'paz.a1@letti.local', '{"consenso_dati":true,"ruolo":"paziente","nome":"Paz A1"}'),
    (u_a2,  'paz.a2@letti.local', '{"consenso_dati":true,"ruolo":"paziente","nome":"Paz A2"}');
  update public.nutrizionisti set piano_abbonamento = 'pro', periodo_fatturazione = 'annuale' where id = nut_a;
  insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento) values
    (nut_a, u_a1, 'attivo', now()) returning id into paz_a1;
  insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento) values
    (nut_a, u_a2, 'attivo', now()) returning id into paz_a2;
  insert into public.piani (paziente_id, nutrizionista_id, versione, stato, data_inizio)
    values (paz_a1, nut_a, 1, 'corrente', current_date - 5) returning id into piano;
  insert into public.giorni (piano_id, giorno_settimana)
    values (piano, extract(isodow from current_date)) returning id into giorno;
  insert into public.pasti (giorno_id, tipo) values (giorno, 'cena') returning id into pasto;
  insert into public.check_in (paziente_id, pasto_id, data, stato)
    values (paz_a1, pasto, current_date, 'seguito') returning id into ci;
  insert into public.commenti (check_in_id, nutrizionista_id, testo) values
    (ci, nut_a, 'Bene!'), (ci, nut_a, 'Continua così.');

  c := pg_temp.conta(u_a1, format(non_letti, paz_a1));
  perform pg_temp.registra('PAZ A1', 'Due commenti nuovi (badge)', '2', c::text, c = 2);

  r := pg_temp.esegui(u_a2, format('select public.segna_commenti_letti(%L)', paz_a1));
  perform pg_temp.registra('PAZ A2', 'Un altro paziente non segna letti i commenti altrui', '42501', r, r like '42501%');
  r := pg_temp.esegui(nut_a, format('select public.segna_commenti_letti(%L)', paz_a1));
  perform pg_temp.registra('NUT A', 'Il nutrizionista non li segna letti al posto del paziente', '42501', r, r like '42501%');

  c := pg_temp.conta(u_a1, format('select public.segna_commenti_letti(%L)', paz_a1));
  perform pg_temp.registra('PAZ A1', 'Apertura della schermata Commenti: 2 segnati letti', '2', c::text, c = 2);
  c := pg_temp.conta(u_a1, format(non_letti, paz_a1));
  perform pg_temp.registra('PAZ A1', 'Dopo l''apertura nessun non letto', '0', c::text, c = 0);
  c := pg_temp.conta(u_a1, format('select public.segna_commenti_letti(%L)', paz_a1));
  perform pg_temp.registra('PAZ A1', 'Seconda apertura: niente da segnare', '0', c::text, c = 0);

  r := pg_temp.esegui(u_a1, format('update public.commenti set testo = ''cambiato'' where check_in_id = %L', ci));
  c := (select count(*) from public.commenti where testo = 'cambiato');
  perform pg_temp.registra('PAZ A1', 'Il paziente non modifica il testo', '0', c::text || ' (' || r || ')', c = 0);
  r := pg_temp.esegui(u_a1, format('update public.commenti set letto_il = null where check_in_id = %L', ci));
  c := (select count(*) from public.commenti where check_in_id = ci and letto_il is null);
  perform pg_temp.registra('PAZ A1', 'Né azzera letto_il direttamente', '0', c::text || ' (' || r || ')', c = 0);
  r := pg_temp.esegui(u_a1, format('delete from public.commenti where check_in_id = %L', ci));
  c := (select count(*) from public.commenti where check_in_id = ci);
  perform pg_temp.registra('PAZ A1', 'Il paziente non cancella i commenti', '2', c::text || ' (' || r || ')', c = 2);
end $$;

select n, utente, prova, atteso, ottenuto, esito from esiti order by n;

rollback;

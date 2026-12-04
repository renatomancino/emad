-- =============================================================================
-- Cenato · test del pasto extra con tipo (010)
-- RF_GD_6, RF_GD_7, UC_GD_2. Richiede 001, 002 e 010.
-- Come rls.sql: nel SQL Editor, in una transazione annullata (ROLLBACK).
-- Ogni riga deve avere esito OK.
-- =============================================================================
begin;

create temp table esiti (n serial, utente text, prova text, atteso text, ottenuto text, esito text) on commit drop;

-- Esegue un comando come un utente; restituisce 'ok' oppure SQLSTATE: messaggio.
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

-- Conta le righe visibili a un utente.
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
  paz_a1 uuid; paz_a2 uuid;
  r text; c bigint;
  ins text := 'insert into public.pasti_extra (paziente_id, data, tipo, etichetta, nota) values (%L, current_date, %L, %L, %L)';
begin
  insert into auth.users (id, email, raw_user_meta_data) values
    (nut_a, 'nut.a@extra.local', '{"consenso_dati":true,"ruolo":"nutrizionista","nome":"Nut A"}'),
    (u_a1,  'paz.a1@extra.local', '{"consenso_dati":true,"ruolo":"paziente","nome":"Paz A1"}'),
    (u_a2,  'paz.a2@extra.local', '{"consenso_dati":true,"ruolo":"paziente","nome":"Paz A2"}');
  update public.nutrizionisti set piano_abbonamento = 'pro', periodo_fatturazione = 'annuale' where id = nut_a;
  insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento) values
    (nut_a, u_a1, 'attivo', now()) returning id into paz_a1;
  insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento) values
    (nut_a, u_a2, 'attivo', now()) returning id into paz_a2;

  r := pg_temp.esegui(u_a1, format(ins, paz_a1, 'merenda', 'Dolce', null));
  perform pg_temp.registra('PAZ A1', 'Registra un pasto extra con tipo ed etichetta', 'ok', r, r = 'ok');
  r := pg_temp.esegui(u_a1, format(ins, paz_a1, null, null, 'Due biscotti'));
  perform pg_temp.registra('PAZ A1', 'Il tipo è facoltativo (solo nota)', 'ok', r, r = 'ok');
  r := pg_temp.esegui(u_a1, format(ins, paz_a1, 'brunch', 'Dolce', null));
  perform pg_temp.registra('PAZ A1', 'Rifiuta un tipo che non esiste', '22P02', r, r like '22P02%');
  r := pg_temp.esegui(u_a1, format(ins, paz_a1, 'cena', null, null));
  perform pg_temp.registra('PAZ A1', 'Senza etichetta né nota: rifiutato', '23514', r, r like '23514%');
  r := pg_temp.esegui(u_a1, format(ins, paz_a2, 'cena', 'Pizza', null));
  perform pg_temp.registra('PAZ A1', 'Non registra pasti extra per un altro paziente', '42501', r, r like '42501%');
  c := pg_temp.conta(u_a2, 'select count(*) from public.pasti_extra');
  perform pg_temp.registra('PAZ A2', 'Non vede i pasti extra di PAZ A1', '0', c::text, c = 0);
  c := pg_temp.conta(nut_a, format('select count(*) from public.pasti_extra where paziente_id = %L and tipo = ''merenda''', paz_a1));
  perform pg_temp.registra('NUT A', 'Vede il pasto extra del proprio paziente con il tipo', '1', c::text, c = 1);
end $$;

select n, utente, prova, atteso, ottenuto, esito from esiti order by n;

rollback;

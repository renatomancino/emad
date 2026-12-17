-- =============================================================================
-- Cenato · misura della dashboard con 30 pazienti (RNF_P_2: < 2 s)
-- Crea in una transazione ANNULLATA un nutrizionista con 30 pazienti attivi,
-- un piano di 4 pasti al giorno e 10 giorni di check-in (1200 righe), poi
-- chiama public.dashboard_pazienti() come quel nutrizionista, 5 volte, e
-- riporta il tempo lato database. Non lascia dati.
--
-- Uso: SQL Editor → incolla → Run. Il risultato è l'ultima tabella (oppure,
-- da strumenti che mostrano solo l'errore finale, il messaggio "MISURA ...").
-- Il tempo percepito nell'app aggiunge la rete: vedi docs/verifica-rnf.md.
-- =============================================================================
begin;

do $$
declare
  nut uuid := gen_random_uuid();
  u uuid; paz uuid; piano uuid; giorno uuid; pasto uuid;
  i int; g int; m int; d int;
  t0 timestamptz; ms numeric; tempi numeric[] := '{}'; righe int;
  tipi text[] := array['colazione', 'spuntino', 'pranzo', 'cena'];
  stati text[] := array['seguito', 'seguito', 'fuori_piano', 'saltato']; -- 'alternativa' richiede un'alternativa: non serve alla misura
begin
  insert into auth.users (id, email, raw_user_meta_data)
    values (nut, 'nut.p2@prestazioni.local', '{"consenso_dati":true,"ruolo":"nutrizionista","nome":"Nut P2"}');
  update public.nutrizionisti set piano_abbonamento = 'pro', periodo_fatturazione = 'annuale' where id = nut;

  for i in 1..30 loop
    u := gen_random_uuid();
    insert into auth.users (id, email, raw_user_meta_data)
      values (u, format('paz%s@prestazioni.local', i),
              json_build_object('consenso_dati', true, 'ruolo', 'paziente', 'nome', 'Paziente ' || i)::jsonb);
    insert into public.pazienti (nutrizionista_id, utente_id, stato, data_collegamento)
      values (nut, u, 'attivo', now() - interval '20 days') returning id into paz;
    insert into public.piani (paziente_id, nutrizionista_id, versione, stato, data_inizio)
      values (paz, nut, 1, 'corrente', current_date - 15) returning id into piano;
    for g in 1..7 loop
      insert into public.giorni (piano_id, giorno_settimana) values (piano, g) returning id into giorno;
      for m in 1..4 loop
        insert into public.pasti (giorno_id, tipo, ordine) values (giorno, tipi[m]::public.tipo_pasto, m);
      end loop;
    end loop;
    for d in 1..10 loop
      for m in 1..4 loop
        select pa.id into pasto from public.giorni gg join public.pasti pa on pa.giorno_id = gg.id
         where gg.piano_id = piano and gg.giorno_settimana = extract(isodow from current_date - d) and pa.tipo::text = tipi[m];
        insert into public.check_in (paziente_id, pasto_id, data, stato)
          values (paz, pasto, current_date - d, stati[1 + (i + d + m) % 4]::public.stato_checkin);
      end loop;
    end loop;
  end loop;

  perform set_config('request.jwt.claims', json_build_object('sub', nut, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  for i in 1..5 loop
    t0 := clock_timestamp();
    select count(*) into righe from public.dashboard_pazienti();
    ms := round(extract(epoch from clock_timestamp() - t0) * 1000, 1);
    tempi := tempi || ms;
  end loop;
  execute 'reset role';

  raise exception 'MISURA dashboard_pazienti: % righe; tempi (ms) %; peggiore % ms; soglia RNF_P_2 2000 ms: %',
    righe, tempi, (select max(x) from unnest(tempi) x),
    case when righe = 30 and (select max(x) from unnest(tempi) x) < 2000 then 'OK' else 'KO' end;
end $$;

rollback;

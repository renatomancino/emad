-- =============================================================================
-- Cenato · 014_notifiche.sql
-- Promemoria e notifiche (UC_GN_1, UC_GN_2, SC_GN_1, RF_GN_1-RF_GN_4,
-- RF_GN_6, RNF_IN_2). Scelta per l'MVP (docs/notifiche.md): niente push
-- remote. I promemoria (pasti, visita) sono notifiche locali programmate
-- dall'app; gli avvisi che nascono sul server (commento, nuovo piano,
-- inattività, visite) sono righe di `notifiche`, lette dall'app all'apertura
-- (campanella) e mostrate anche come notifica locale una volta sola
-- (esito 'programmata' -> 'inviata').
--
-- Nessun dato sanitario nel titolo/testo: solo frasi generiche.
-- =============================================================================

-- 1. Promemoria per tipo di pasto (UC_GN_2): interruttore per pasto.
--    L'interruttore generale resta `promemoria_pasti`; gli orari sono costanti
--    dell'app (lib/domain/regole/notifiche.dart), la colonna `orari` resta per
--    un'eventuale personalizzazione futura.
alter table public.preferenze_notifiche
  add column if not exists pasti_attivi jsonb not null
  default '{"colazione": true, "spuntino": true, "pranzo": true, "merenda": true, "cena": true}';

-- 2. Il destinatario segna letta una notifica e l'app segna consegnata la
--    notifica locale (esito). Nient'altro: titolo, tipo e destinatario no.
revoke update on public.notifiche from authenticated;
grant update (letta_il, esito) on public.notifiche to authenticated;

-- 3. Notifica "nuovo piano" al paziente (RF_GN_6) quando una versione
--    diventa quella in uso (salva_piano, 008, o qualunque altro percorso).
create or replace function privato.notifica_nuovo_piano()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_utente uuid;
begin
  if new.stato <> 'corrente' or (tg_op = 'UPDATE' and old.stato = 'corrente') then
    return new;
  end if;
  select p.utente_id into v_utente from public.pazienti p
   where p.id = new.paziente_id and p.stato = 'attivo';
  if v_utente is not null then
    insert into public.notifiche (utente_id, tipo, titolo, riferimento)
    values (v_utente, 'nuovo_piano', 'Il tuo nutrizionista ha aggiornato il piano',
            jsonb_build_object('piano_id', new.id));
  end if;
  return new;
end;
$$;

drop trigger if exists piani_notifica_nuovo on public.piani;
create trigger piani_notifica_nuovo
  after insert or update of stato on public.piani
  for each row execute function privato.notifica_nuovo_piano();

-- 4. Avviso al nutrizionista: paziente senza check-in da N giorni (RF_GN_3).
--    [DA CONFERMARE] N = 3 (= giorniSenzaCheckInAvviso in
--    lib/domain/regole/notifiche.dart).
create or replace function public.giorni_senza_checkin_avviso()
returns integer language sql immutable set search_path = '' as $$ select 3 $$;

-- Calcolata all'apertura dell'app del nutrizionista (nessun job pianificato
-- sul piano gratuito). Crea al massimo un avviso per paziente e per periodo
-- di inattività: non lo ripete finché il paziente non torna a fare check-in.
-- Riferimento del periodo: ultimo check-in, oppure il collegamento se non ne
-- ha mai fatti. Solo pazienti attivi del nutrizionista che chiama.
create or replace function public.genera_avvisi_inattivita()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_nut uuid := (select auth.uid());
  v_n integer;
begin
  if not exists (select 1 from public.nutrizionisti where id = v_nut) then
    return 0;
  end if;
  with ultimi as (
    select p.id as paziente_id,
           coalesce(max(c.data), p.data_collegamento::date) as riferimento
      from public.pazienti p
      left join public.check_in c on c.paziente_id = p.id
     where p.nutrizionista_id = v_nut and p.stato = 'attivo'
     group by p.id, p.data_collegamento
  ), nuovi as (
    insert into public.notifiche (utente_id, tipo, titolo, riferimento)
    select v_nut, 'inattivita',
           'Un paziente non fa check-in da ' || public.giorni_senza_checkin_avviso() || ' giorni o più',
           jsonb_build_object('paziente_id', u.paziente_id, 'dal', u.riferimento)
      from ultimi u
     where u.riferimento is not null
       and u.riferimento <= current_date - public.giorni_senza_checkin_avviso()
       and not exists (
         select 1 from public.notifiche n
          where n.utente_id = v_nut and n.tipo = 'inattivita'
            and n.riferimento->>'paziente_id' = u.paziente_id::text
            and (n.riferimento->>'dal')::date >= u.riferimento
       )
    returning 1
  )
  select count(*) into v_n from nuovi;
  return v_n;
end;
$$;

revoke all on function public.genera_avvisi_inattivita() from public, anon;
grant execute on function public.genera_avvisi_inattivita() to authenticated;

create index if not exists notifiche_non_lette_idx
  on public.notifiche (utente_id) where letta_il is null;

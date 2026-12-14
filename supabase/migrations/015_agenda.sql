-- =============================================================================
-- Cenato · 015_agenda.sql
-- Agenda delle visite, fase 4 (UC_GV_1, UC_GV_2, UC_GV_3, UC_GV_4, UC_GN_1;
-- RF_GV_1-RF_GV_9, RF_GN_4, RF_GN_5, RNF_A_6; SCD_2, SD_5).
-- Richiede 000-014. Le tabelle `disponibilita`, `finestre_prenotazione` e
-- `visite` e le RPC `prenota_visita` / `annulla_visita` esistono già
-- (001, 002); qui si aggiungono:
--   1. le transizioni di stato ammesse da SCD_2 e il rifiuto delle date nel
--      passato (UC_GV_1, flusso 5.2);
--   2. gli avvisi sulle visite (RF_GN_5) con trigger, senza doppioni;
--   3. gli avvisi di apertura della finestra di prenotazione (RF_GV_7);
--   4. il controllo dello slot condiviso da prenota/sposta (RNF_A_6);
--   5. le RPC: salva_disponibilita, intervalli_occupati, sposta_visita,
--      segna_visite_svolte, genera_avvisi_finestra.
--
-- Scelta (D59, docs/decisioni-sviluppo.md): gli slot liberi si calcolano
-- nell'app con UNA sola funzione (lib/domain/regole/slot.dart) a partire da
-- disponibilità, durata e visite già occupate; il database li RICONTROLLA
-- sempre al momento di prenotare/spostare (verifica_slot) e impedisce la
-- doppia prenotazione con il vincolo `visite_slot_unico`. Il paziente non
-- può leggere le visite degli altri: riceve solo gli intervalli occupati
-- (intervalli_occupati), senza chi li occupa.
--
-- Codici di errore: CN003 slot occupato, CN004 visita futura già presente,
-- CN005 fuori finestra/disponibilità o data nel passato, CN006 annullamento
-- o spostamento oltre il termine, CN007 operazione non consentita,
-- CN014 disponibilità non valida.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Transizioni di stato (SCD_2)
-- -----------------------------------------------------------------------------
-- Fissata/Prenotata -> Annullata | Svolta | (spostata: stesso stato di
-- partenza; se la sposta il nutrizionista una Prenotata diventa Fissata).
-- Annullata e Svolta sono finali. Nessuna visita nuova nel passato (fa
-- eccezione chi inserisce già una visita svolta/annullata, es. il seed).
create or replace function privato.verifica_transizione_visita()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_da_nut boolean := coalesce((select auth.uid()) = new.nutrizionista_id, true);
begin
  if tg_op = 'INSERT' then
    if new.stato in ('fissata', 'prenotata') and new.inizio <= now() then
      raise exception using errcode = 'CN005', message = 'Scegli una data e un''ora future.';
    end if;
    return new;
  end if;

  -- UPDATE
  if old.stato in ('annullata', 'svolta') then
    if new.stato is distinct from old.stato or new.inizio is distinct from old.inizio then
      raise exception using errcode = 'CN007',
        message = 'La visita è già conclusa o annullata e non si può più modificare.';
    end if;
    return new;
  end if;

  if new.stato = 'annullata' then
    return new;
  end if;

  if new.stato = 'svolta' then
    if old.inizio > now() then
      raise exception using errcode = 'CN007',
        message = 'Una visita futura non si può segnare come svolta.';
    end if;
    return new;
  end if;

  -- Resta attiva (fissata/prenotata): spostamento oppure modifica della nota.
  if new.inizio is distinct from old.inizio then
    if new.inizio <= now() then
      raise exception using errcode = 'CN005', message = 'Scegli una data e un''ora future.';
    end if;
    -- SCD_2: se la sposta il nutrizionista una visita Prenotata torna Fissata.
    if v_da_nut and old.stato = 'prenotata' and new.stato = 'prenotata' then
      new.stato := 'fissata';
    end if;
  end if;
  if new.stato = 'prenotata' and old.stato = 'fissata' then
    raise exception using errcode = 'CN007',
      message = 'Una visita fissata dal nutrizionista non diventa una prenotazione.';
  end if;
  return new;
end;
$$;

drop trigger if exists visite_transizione on public.visite;
create trigger visite_transizione
  before insert or update on public.visite
  for each row execute function privato.verifica_transizione_visita();

-- -----------------------------------------------------------------------------
-- 2. Avvisi sulle visite (RF_GN_5, UC_GN_1)
-- -----------------------------------------------------------------------------
-- nutrizionista fissa/sposta/annulla -> paziente
-- paziente prenota/sposta/annulla    -> nutrizionista
-- Un solo avviso per evento: il trigger scatta solo quando cambia davvero
-- qualcosa (nuova riga, stato, orario). Archiviazione/scollegamento: il
-- paziente non è più Attivo, quindi non riceve avvisi sulle visite annullate.
-- Nessun dato sanitario: solo data e ora della visita (ora di Roma).
create or replace function privato.notifica_visita()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_da_nut boolean := coalesce((select auth.uid()) = new.nutrizionista_id, true);
  v_utente_paz uuid;
  v_destinatario uuid;
  v_tipo public.tipo_notifica;
  v_titolo text;
  v_quando text := to_char(new.inizio at time zone public.fuso_orario(), 'DD/MM "alle" HH24:MI');
begin
  select p.utente_id into v_utente_paz from public.pazienti p
   where p.id = new.paziente_id and p.stato = 'attivo';

  if tg_op = 'INSERT' then
    if new.stato = 'fissata' and new.origine = 'nutrizionista' then
      v_destinatario := v_utente_paz;
      v_tipo := 'visita_fissata';
      v_titolo := 'Il tuo nutrizionista ha fissato una visita: ' || v_quando;
    elsif new.stato = 'prenotata' and new.origine = 'paziente' then
      v_destinatario := new.nutrizionista_id;
      v_tipo := 'visita_prenotata';
      v_titolo := 'Un paziente ha prenotato una visita: ' || v_quando;
    end if;
  else
    if old.stato in ('fissata', 'prenotata') and new.stato = 'annullata' then
      v_destinatario := case when v_da_nut then v_utente_paz else new.nutrizionista_id end;
      v_tipo := 'visita_annullata';
      v_titolo := case when v_da_nut
        then 'Il tuo nutrizionista ha annullato la visita del ' || v_quando
        else 'Un paziente ha annullato la visita del ' || v_quando end;
    elsif old.stato in ('fissata', 'prenotata') and new.stato in ('fissata', 'prenotata')
          and new.inizio is distinct from old.inizio then
      v_destinatario := case when v_da_nut then v_utente_paz else new.nutrizionista_id end;
      v_tipo := 'visita_spostata';
      v_titolo := case when v_da_nut
        then 'Il tuo nutrizionista ha spostato la visita: ' || v_quando
        else 'Un paziente ha spostato la visita: ' || v_quando end;
    end if;
  end if;

  if v_destinatario is not null and v_tipo is not null then
    insert into public.notifiche (utente_id, tipo, titolo, riferimento)
    values (v_destinatario, v_tipo, v_titolo,
            jsonb_build_object('visita_id', new.id, 'paziente_id', new.paziente_id));
  end if;
  return new;
end;
$$;

drop trigger if exists visite_notifica on public.visite;
create trigger visite_notifica
  after insert or update on public.visite
  for each row execute function privato.notifica_visita();

-- -----------------------------------------------------------------------------
-- 3. Finestra di prenotazione aperta (RF_GV_7, RF_GN_5)
-- -----------------------------------------------------------------------------
-- Senza job pianificati (piano gratuito) l'avviso si genera quando il
-- paziente apre l'app, come l'inattività (014): al massimo uno per ogni data
-- di apertura della finestra. Se ha già una visita futura non serve.
create or replace function public.genera_avvisi_finestra()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_paz public.pazienti%rowtype;
  v_oggi date := (now() at time zone public.fuso_orario())::date;
  v_dal date;
  v_n integer := 0;
begin
  select * into v_paz from public.pazienti
   where utente_id = (select auth.uid()) and stato = 'attivo';
  if not found then
    return 0;
  end if;

  select f.dal into v_dal from public.finestre_prenotazione f
   where f.paziente_id = v_paz.id and v_oggi between f.dal and f.al;
  if v_dal is null then
    return 0;
  end if;

  if exists (
    select 1 from public.visite
     where paziente_id = v_paz.id and stato in ('fissata', 'prenotata') and fine > now()
  ) then
    return 0;
  end if;

  if exists (
    select 1 from public.notifiche n
     where n.utente_id = v_paz.utente_id and n.tipo = 'finestra_prenotazione'
       and n.riferimento->>'dal' = v_dal::text
  ) then
    return 0;
  end if;

  insert into public.notifiche (utente_id, tipo, titolo, riferimento)
  values (v_paz.utente_id, 'finestra_prenotazione',
          'Puoi prenotare la tua prossima visita',
          jsonb_build_object('paziente_id', v_paz.id, 'dal', v_dal));
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

-- -----------------------------------------------------------------------------
-- 4. Controllo dello slot (RNF_A_6): usato da prenota_visita e sposta_visita
-- -----------------------------------------------------------------------------
-- Lo slot deve stare in una fascia di disponibilità ed essere allineato alla
-- durata della visita (gli slot partono dall'inizio della fascia; l'ultimo
-- slot incompleto non esiste). Gli orari sono quelli locali (Europe/Rome).
create or replace function privato.verifica_slot(p_nutrizionista uuid, p_inizio timestamptz, p_durata integer)
returns void language plpgsql stable security definer set search_path = '' as $$
declare
  v_locale timestamp := p_inizio at time zone public.fuso_orario();
  v_giorno smallint := extract(isodow from (p_inizio at time zone public.fuso_orario()));
begin
  if not exists (
    select 1 from public.disponibilita d
    where d.nutrizionista_id = p_nutrizionista
      and d.giorno_settimana = v_giorno
      and v_locale::time >= d.ora_inizio
      and (v_locale + make_interval(mins => p_durata))::time <= d.ora_fine
      and (v_locale + make_interval(mins => p_durata))::date = v_locale::date
      and (extract(epoch from (v_locale::time - d.ora_inizio))::integer / 60) % p_durata = 0
  ) then
    raise exception using errcode = 'CN005',
      message = 'L''orario scelto non è tra gli slot di ricevimento del nutrizionista.';
  end if;
end;
$$;

-- Come in 002, ma con il controllo dello slot condiviso.
create or replace function public.prenota_visita(p_inizio timestamptz)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_paz public.pazienti%rowtype;
  v_durata integer;
  v_locale timestamp := p_inizio at time zone public.fuso_orario();
  v_visita uuid;
begin
  select * into v_paz from public.pazienti
  where utente_id = (select auth.uid()) and stato = 'attivo';
  if not found then
    raise exception using errcode = 'CN007', message = 'Per prenotare devi essere collegato a un nutrizionista.';
  end if;

  if p_inizio <= now() then
    raise exception using errcode = 'CN005', message = 'Scegli un orario futuro.';
  end if;

  if not exists (
    select 1 from public.finestre_prenotazione f
    where f.paziente_id = v_paz.id and v_locale::date between f.dal and f.al
  ) then
    raise exception using errcode = 'CN005',
      message = 'La data è fuori dalla tua finestra di prenotazione.';
  end if;

  select durata_visita_min into v_durata from public.nutrizionisti where id = v_paz.nutrizionista_id;
  perform privato.verifica_slot(v_paz.nutrizionista_id, p_inizio, v_durata);

  if exists (
    select 1 from public.visite
    where paziente_id = v_paz.id and stato in ('fissata', 'prenotata') and fine > now()
  ) then
    raise exception using errcode = 'CN004',
      message = 'Hai già una visita in programma: annullala prima di prenotarne un''altra.';
  end if;

  begin
    insert into public.visite (nutrizionista_id, paziente_id, inizio, durata_min, stato, origine)
    values (v_paz.nutrizionista_id, v_paz.id, p_inizio, v_durata, 'prenotata', 'paziente')
    returning id into v_visita;
  exception when exclusion_violation then
    if exists (select 1 from public.visite
               where paziente_id = v_paz.id and stato in ('fissata', 'prenotata') and fine > now()) then
      raise exception using errcode = 'CN004',
        message = 'Hai già una visita in programma: annullala prima di prenotarne un''altra.';
    end if;
    raise exception using errcode = 'CN003',
      message = 'Lo slot non è più disponibile: scegline un altro.';
  end;
  return v_visita;
end;
$$;

-- -----------------------------------------------------------------------------
-- 5. RPC
-- -----------------------------------------------------------------------------

-- UC_GV_3 · RF_GV_6: salva giorni, fasce e durata della visita in un colpo
-- solo. Le visite già fissate NON si spostano. `p_fasce` è un array di
-- {"giorno": 1-7, "inizio": "HH:MM", "fine": "HH:MM"} (1 = lunedì).
create or replace function public.salva_disponibilita(p_durata integer, p_fasce jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_nut uuid := (select auth.uid());
  v_invalide integer;
  v_sovrapposte integer;
begin
  if not privato.e_nutrizionista() then
    raise exception using errcode = 'CN007', message = 'Solo il nutrizionista imposta la disponibilità.';
  end if;
  if p_durata is null or p_durata not between 10 and 240 then
    raise exception using errcode = 'CN014', message = 'La durata della visita deve essere tra 10 e 240 minuti.';
  end if;
  if p_fasce is null or jsonb_typeof(p_fasce) <> 'array' then
    raise exception using errcode = 'CN014', message = 'Le fasce orarie non sono valide.';
  end if;

  -- Controlli sulle fasce ricevute (una query, senza tabelle d'appoggio).
  begin
    with f as (
      select e.n::integer as n, (e.elem->>'giorno')::smallint as giorno,
             (e.elem->>'inizio')::time as inizio, (e.elem->>'fine')::time as fine
        from jsonb_array_elements(p_fasce) with ordinality as e(elem, n)
    )
    select count(*) filter (where giorno is null or giorno not between 1 and 7
                                  or inizio is null or fine is null or fine <= inizio),
           (select count(*) from f a join f b
              on a.giorno = b.giorno and a.n < b.n and a.inizio < b.fine and b.inizio < a.fine)
      into v_invalide, v_sovrapposte
      from f;
  exception when others then
    raise exception using errcode = 'CN014', message = 'Le fasce orarie non sono valide.';
  end;
  if v_invalide > 0 then
    raise exception using errcode = 'CN014',
      message = 'Ogni fascia deve avere un giorno e un''ora di fine successiva a quella di inizio.';
  end if;
  if v_sovrapposte > 0 then
    raise exception using errcode = 'CN014', message = 'Le fasce dello stesso giorno non possono sovrapporsi.';
  end if;

  update public.nutrizionisti set durata_visita_min = p_durata where id = v_nut;
  delete from public.disponibilita where nutrizionista_id = v_nut;
  insert into public.disponibilita (nutrizionista_id, giorno_settimana, ora_inizio, ora_fine)
  select v_nut, (e.elem->>'giorno')::smallint, (e.elem->>'inizio')::time, (e.elem->>'fine')::time
    from jsonb_array_elements(p_fasce) as e(elem);
end;
$$;

-- UC_GV_4, SD_5: intervalli già occupati del proprio nutrizionista, senza
-- sapere da chi (il paziente non può leggere le visite degli altri).
create or replace function public.intervalli_occupati(p_da timestamptz, p_a timestamptz)
returns table (inizio timestamptz, fine timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_nut uuid;
begin
  select nutrizionista_id into v_nut from public.pazienti
   where utente_id = (select auth.uid()) and stato = 'attivo';
  if v_nut is null then
    raise exception using errcode = 'CN007', message = 'Per vedere gli orari devi essere collegato a un nutrizionista.';
  end if;
  if p_a - p_da > interval '120 days' then
    raise exception using errcode = 'CN005', message = 'Intervallo troppo lungo.';
  end if;
  return query
    select v.inizio, v.fine from public.visite v
     where v.nutrizionista_id = v_nut and v.stato in ('fissata', 'prenotata')
       and v.fine > p_da and v.inizio < p_a
     order by v.inizio;
end;
$$;

-- UC_GV_4, RF_GV_9: il paziente sposta la propria visita fino a 24 ore prima,
-- in modo atomico (se il nuovo slot non va, la visita resta dov'è). Il nuovo
-- slot deve stare nella sua finestra di prenotazione. [DA CONFERMARE]
create or replace function public.sposta_visita(p_visita uuid, p_nuovo_inizio timestamptz)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v public.visite%rowtype;
  v_durata integer;
  v_locale timestamp := p_nuovo_inizio at time zone public.fuso_orario();
begin
  select vi.* into v
    from public.visite vi join public.pazienti p on p.id = vi.paziente_id
   where vi.id = p_visita and p.utente_id = (select auth.uid()) and p.stato = 'attivo'
     and vi.stato in ('fissata', 'prenotata')
   for update of vi;
  if not found then
    raise exception using errcode = 'CN007', message = 'Visita non trovata o già annullata.';
  end if;
  if v.inizio - now() < make_interval(hours => public.ore_minime_annullamento()) then
    raise exception using errcode = 'CN006',
      message = format('Puoi spostare la visita fino a %s ore prima: contatta il nutrizionista.',
                       public.ore_minime_annullamento());
  end if;
  if p_nuovo_inizio <= now() then
    raise exception using errcode = 'CN005', message = 'Scegli un orario futuro.';
  end if;
  if not exists (
    select 1 from public.finestre_prenotazione f
     where f.paziente_id = v.paziente_id and v_locale::date between f.dal and f.al
  ) then
    raise exception using errcode = 'CN005', message = 'La data è fuori dalla tua finestra di prenotazione.';
  end if;

  select durata_visita_min into v_durata from public.nutrizionisti where id = v.nutrizionista_id;
  perform privato.verifica_slot(v.nutrizionista_id, p_nuovo_inizio, v_durata);

  begin
    update public.visite set inizio = p_nuovo_inizio, durata_min = v_durata where id = p_visita;
  exception when exclusion_violation then
    raise exception using errcode = 'CN003', message = 'Lo slot non è più disponibile: scegline un altro.';
  end;
end;
$$;

-- SCD_2: le visite di cui è passata la fine diventano Svolte. Lo chiama
-- l'app all'apertura del calendario/delle visite (nessun job pianificato);
-- tocca solo le visite di chi chiama. Restituisce quante.
create or replace function public.segna_visite_svolte()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_utente uuid := (select auth.uid());
  v_n integer;
begin
  update public.visite v set stato = 'svolta'
   where v.stato in ('fissata', 'prenotata') and v.fine <= now()
     and (v.nutrizionista_id = v_utente
          or exists (select 1 from public.pazienti p where p.id = v.paziente_id and p.utente_id = v_utente));
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

-- Permessi: come in 002 e 014, solo gli utenti autenticati chiamano le RPC.
revoke all on function public.genera_avvisi_finestra() from public, anon;
revoke all on function public.salva_disponibilita(integer, jsonb) from public, anon;
revoke all on function public.intervalli_occupati(timestamptz, timestamptz) from public, anon;
revoke all on function public.sposta_visita(uuid, timestamptz) from public, anon;
revoke all on function public.segna_visite_svolte() from public, anon;
revoke all on function public.prenota_visita(timestamptz) from public, anon;
grant execute on function
  public.genera_avvisi_finestra(), public.salva_disponibilita(integer, jsonb),
  public.intervalli_occupati(timestamptz, timestamptz), public.sposta_visita(uuid, timestamptz),
  public.segna_visite_svolte(), public.prenota_visita(timestamptz)
to authenticated;

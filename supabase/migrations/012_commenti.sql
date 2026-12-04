-- =============================================================================
-- Cenato · 012_commenti.sql
-- Commento del nutrizionista a un check-in (UC_GC_1, SC_GC_1, SD_3, RF_GC_1)
-- e notifica al paziente (RF_GN_6). Completa le policy di 002_rls.sql.
--
-- 1. Testo al massimo 500 caratteri (scheda; prima 1000).
-- 2. Si commenta solo un paziente ATTIVO del nutrizionista: un archiviato è in
--    sola lettura (dettaglio paziente, D53).
-- 3. Il nutrizionista modifica un proprio commento solo entro 15 minuti
--    [DA CONFERMARE] (= minutiModificaCommento in lib/domain/regole/commenti.dart).
-- 4. Ogni commento nuovo crea la riga della notifica per il paziente (la
--    consegna push è della scheda Notifiche). Il testo della notifica è
--    generico: niente contenuto sanitario (RNF_S_*, "nessun dato sanitario
--    nei log").
-- Il paziente non può scrivere commenti (nessuna policy di insert per lui):
-- non è una chat.
-- =============================================================================

alter table public.commenti drop constraint if exists commenti_testo_check;
alter table public.commenti add constraint commenti_testo_check
  check (char_length(trim(testo)) between 1 and 500);

create or replace function public.minuti_modifica_commento()
returns integer language sql immutable set search_path = '' as $$ select 15 $$;

drop policy if exists commenti_insert_nut on public.commenti;
create policy commenti_insert_nut on public.commenti
  for insert to authenticated
  with check (
    nutrizionista_id = (select auth.uid())
    and exists (
      select 1 from public.check_in c
      join public.pazienti p on p.id = c.paziente_id
      where c.id = check_in_id
        and p.nutrizionista_id = (select auth.uid())
        and p.stato = 'attivo'
    )
  );

drop policy if exists commenti_update_nut on public.commenti;
create policy commenti_update_nut on public.commenti
  for update to authenticated
  using (
    nutrizionista_id = (select auth.uid())
    and creato_il > now() - make_interval(mins => public.minuti_modifica_commento())
  )
  with check (nutrizionista_id = (select auth.uid()));

-- Notifica "nuovo commento" al paziente (RF_GN_6).
create or replace function privato.notifica_commento()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_utente uuid;
begin
  select p.utente_id into v_utente
  from public.check_in c join public.pazienti p on p.id = c.paziente_id
  where c.id = new.check_in_id;
  if v_utente is not null then
    insert into public.notifiche (utente_id, tipo, titolo, riferimento)
    values (v_utente, 'commento', 'Nuovo commento dal tuo nutrizionista',
            jsonb_build_object('check_in_id', new.check_in_id, 'commento_id', new.id));
  end if;
  return new;
end;
$$;

drop trigger if exists commenti_notifica on public.commenti;
create trigger commenti_notifica
  after insert on public.commenti
  for each row execute function privato.notifica_commento();

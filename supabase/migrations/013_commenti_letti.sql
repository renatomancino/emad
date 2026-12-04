-- =============================================================================
-- Cenato · 013_commenti_letti.sql
-- Lettura dei commenti da parte del paziente (UC_GC_2, RF_GC_2, RF_GM_4).
--
-- Il paziente segna come letti i commenti del nutrizionista ai propri
-- check-in (campo letto_il, già in 001_schema.sql). Non gli si dà un permesso
-- di UPDATE sulla tabella: con una policy di update potrebbe toccare anche
-- il testo. Si usa una funzione SECURITY DEFINER che cambia **solo**
-- letto_il, solo dei commenti non ancora letti e solo se chi chiama è
-- proprio quel paziente (privato.e_mio_collegamento, anche archiviato: lo
-- storico resta consultabile). Non è una chat: nessuna risposta.
-- =============================================================================

create or replace function public.segna_commenti_letti(p_paziente_id uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_n integer;
begin
  if not privato.e_mio_collegamento(p_paziente_id) then
    raise exception 'Non autorizzato' using errcode = '42501';
  end if;
  update public.commenti m
     set letto_il = now()
   where m.letto_il is null
     and m.check_in_id in (
       select c.id from public.check_in c where c.paziente_id = p_paziente_id
     );
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

revoke all on function public.segna_commenti_letti(uuid) from public, anon;
grant execute on function public.segna_commenti_letti(uuid) to authenticated;

-- Conteggio dei non letti (badge): indice parziale sui commenti nuovi.
create index if not exists commenti_non_letti_idx
  on public.commenti (check_in_id) where letto_il is null;

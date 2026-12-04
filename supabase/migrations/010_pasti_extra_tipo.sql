-- =============================================================================
-- Cenato · 010_pasti_extra_tipo.sql
-- Tipo di pasto del pasto extra · RF_GD_6, UC_GD_2
-- Scheda Trello: [MC] Pasto extra e fuori piano rapido. Scelta annotata in
-- docs/decisioni-sviluppo.md (D46).
--
-- La scheda chiede di registrare il pasto extra con il tipo (colazione,
-- spuntino, pranzo, merenda, cena), l'etichetta rapida e una nota breve; la
-- tabella `pasti_extra` (001) aveva solo etichetta e nota. La colonna è
-- facoltativa: le righe già presenti restano valide.
--
-- Nessuna policy nuova: il paziente inserisce già i propri pasti extra
-- (002, pasti_extra_insert_paz) e il privilegio di INSERT è sulla tabella
-- intera, quindi vale anche per la colonna nuova. Il pasto extra continua a
-- non avere uno stato di aderenza: non entra nel punteggio (RF_GD_6).
-- =============================================================================

alter table public.pasti_extra
  add column if not exists tipo public.tipo_pasto;

comment on column public.pasti_extra.tipo is
  'Tipo del pasto extra (facoltativo). RF_GD_6, UC_GD_2.';

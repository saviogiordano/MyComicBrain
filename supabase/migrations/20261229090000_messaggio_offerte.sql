-- I pulsanti "Cerca Offerte" di una risposta dell'Assistente (§37.2): titolo,
-- numero, lingua e collegamento facoltativo a Edizione o Serie. Nessuna
-- chiave esterna: se il collegamento non esiste più, si cerca con titolo e
-- numero. Mai dati di un annuncio (ADR-0010).
alter table public.messaggio
  add column offerte jsonb check (jsonb_typeof(offerte->'ricerche') = 'array');

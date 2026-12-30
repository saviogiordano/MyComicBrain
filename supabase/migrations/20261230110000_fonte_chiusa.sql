-- Fine del contratto con una Fonte di Offerte (§37.8): le sue Offerte
-- preferite si eliminano e non possono più tornare, nemmeno da un dispositivo
-- rimasto offline o da un'importazione. Procedura in `supabase/README.md`.

create table private.fonti_chiuse (
  fonte text primary key check (fonte in ('ebay', 'shopify')),
  chiusa_il timestamptz not null default now()
);
alter table private.fonti_chiuse enable row level security;

-- La riga non entra e risulta eliminata: al pull successivo il dispositivo
-- che l'ha mandata la toglie, senza una Modifica rifiutata.
create function private.scarta_fonte_chiusa()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from private.fonti_chiuse where fonte = new.fonte) then
    return new;
  end if;
  insert into public.eliminazioni (tabella, riga, collection_id)
  values ('offerte_preferite', new.id, new.collection_id)
  on conflict (tabella, riga) do nothing;
  return null;
end;
$$;

create trigger scarta_fonte_chiusa before insert on public.offerte_preferite
for each row execute function private.scarta_fonte_chiusa();

-- Chiude la fonte e restituisce quante preferite ha eliminato. Si può
-- ripetere. L'eliminazione arriva ai dispositivi con la Sincronizzazione.
create function private.chiudi_fonte(p_fonte text)
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_eliminate integer;
begin
  -- Aspetta i salvataggi in corso e ferma i nuovi: nessuno sfugge.
  lock table public.offerte_preferite in share row exclusive mode;
  insert into private.fonti_chiuse (fonte) values (p_fonte)
  on conflict do nothing;
  delete from public.offerte_preferite where fonte = p_fonte;
  get diagnostics v_eliminate = row_count;
  return v_eliminate;
end;
$$;

revoke execute on function private.scarta_fonte_chiusa() from public;
revoke execute on function private.chiudi_fonte(text) from public;

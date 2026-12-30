-- Le Offerte preferite sono personali (§37.7): anche in una Collezione
-- condivisa le legge e le modifica solo il Proprietario.

drop policy "collection members read" on public.offerte_preferite;
drop policy "owner and editor insert" on public.offerte_preferite;
drop policy "owner and editor update" on public.offerte_preferite;
drop policy "owner and editor delete" on public.offerte_preferite;

create policy "owner only" on public.offerte_preferite
for all to authenticated
using ( (select private.member_role(collection_id)) = 'owner' )
with check ( (select private.member_role(collection_id)) = 'owner' );

-- Cambiato il Proprietario, il nuovo non deve trovare quelle del precedente.
create or replace function public.transfer_collection_ownership(target_collection_id uuid, new_owner_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if private.member_role(target_collection_id) is distinct from 'owner' then
    raise exception 'Solo il Proprietario può trasferire la proprietà.';
  end if;

  if new_owner_id = (select auth.uid()) or not exists (
    select 1 from public.collection_members
    where collection_id = target_collection_id and user_id = new_owner_id
  ) then
    raise exception 'Il nuovo Proprietario deve essere un altro membro della collezione.';
  end if;

  delete from public.offerte_preferite where collection_id = target_collection_id;

  update public.collection_members set role = 'editor'
    where collection_id = target_collection_id and user_id = (select auth.uid());
  update public.collection_members set role = 'owner'
    where collection_id = target_collection_id and user_id = new_owner_id;
end;
$$;

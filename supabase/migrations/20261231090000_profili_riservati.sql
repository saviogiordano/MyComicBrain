-- Profili riservati (§20). Finora ogni account leggeva tutti i Profili, e il
-- nome visualizzato di chi non ne aveva indicato uno era la sua email.

-- Il nome fornito alla registrazione o da Google e Apple. Mai un'email.
create function private.nome_profilo(p_dati jsonb)
returns text
language sql
immutable
set search_path = ''
as $$
  select coalesce(
    (select n.nome
     from unnest(array[
       trim(p_dati ->> 'display_name'),
       trim(p_dati ->> 'full_name'),
       trim(p_dati ->> 'name')
     ]) with ordinality as n (nome, ordine)
     where n.nome <> '' and n.nome not like '%@%'
     order by n.ordine
     limit 1),
    'Utente')
$$;
revoke execute on function private.nome_profilo(jsonb) from public;

create or replace function private.handle_new_user()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, private.nome_profilo(new.raw_user_meta_data));

  perform private.create_collection_for(new.id);

  return new;
end;
$$;

-- Apple dà il nome all'app, che lo salva solo dopo la registrazione. Un nome
-- già presente non si tocca.
create function private.aggiorna_nome_profilo()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  update public.profiles
  set display_name = private.nome_profilo(new.raw_user_meta_data)
  where id = new.id and display_name = 'Utente';
  return new;
end;
$$;
revoke execute on function private.aggiorna_nome_profilo() from public;

create trigger on_auth_user_nome
after update of raw_user_meta_data on auth.users
for each row
when (new.raw_user_meta_data is distinct from old.raw_user_meta_data)
execute function private.aggiorna_nome_profilo();

-- I Profili che hanno già un'email come nome. Il confronto è sulla "@" e non
-- sull'email attuale, che può essere cambiata dopo la registrazione.
update public.profiles p
set display_name = private.nome_profilo(
  (select u.raw_user_meta_data from auth.users u where u.id = p.id))
where p.display_name like '%@%';

-- Si leggono il proprio Profilo e quelli di chi è nelle stesse Collezioni.
-- I Profili degli account eliminati non contengono dati personali e servono
-- ad attribuire le modifiche passate (ADR-0004).
create function private.visible_profile_ids()
returns setof uuid
language sql security definer set search_path = '' stable
as $$
  select (select auth.uid())
  union
  select user_id from public.collection_members
  where collection_id in (select private.visible_collection_ids())
$$;
revoke execute on function private.visible_profile_ids() from public;
grant execute on function private.visible_profile_ids() to authenticated;

drop policy "authenticated read profiles" on public.profiles;

create policy "members read profiles of their collections" on public.profiles
for select to authenticated
using (
  deleted_at is not null
  or id in (select private.visible_profile_ids())
);

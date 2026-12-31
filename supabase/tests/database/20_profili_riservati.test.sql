-- Profili riservati (§20): nessuna email come nome, nessun Profilo estraneo.
begin;
\ir helpers.psql
select plan(14);

select tests.create_user('anna@example.com') as anna \gset
select tests.create_user('bruno@example.com') as bruno \gset
select tests.create_user('carla@example.com') as carla \gset
select tests.create_user('eliminato@example.com') as eliminato \gset

create function tests.nome(p_id uuid) returns text
language sql security definer set search_path = '' as $$
  select display_name from public.profiles where id = p_id
$$;

-- Nome ---------------------------------------------------------------------------

select is(tests.nome(:'anna'), 'Utente', 'senza un nome il Profilo non prende l''email');
select is(private.nome_profilo('{"full_name": "Anna Rossi", "name": "Anna"}'), 'Anna Rossi',
  'usa il nome completo di Google o Apple');
select is(private.nome_profilo('{"full_name": " ", "name": "Anna"}'), 'Anna',
  'salta un nome vuoto');
select is(private.nome_profilo('{"full_name": "anna@example.com", "name": "Anna"}'), 'Anna',
  'salta un nome che è un''email');
select is(private.nome_profilo(null), 'Utente', 'regge i dati assenti');

update auth.users set raw_user_meta_data = '{"full_name": "Anna Rossi"}' where id = :'anna';
select is(tests.nome(:'anna'), 'Anna Rossi', 'il nome arrivato dopo la registrazione si aggiunge');

update auth.users set raw_user_meta_data = '{"full_name": "Altro"}' where id = :'anna';
select is(tests.nome(:'anna'), 'Anna Rossi', 'un nome già presente non cambia');

-- Lettura ------------------------------------------------------------------------

insert into public.collection_members (collection_id, user_id, role)
values (tests.collection_of(:'anna'), :'bruno', 'viewer');
delete from auth.users where id = :'eliminato';

select tests.authenticate_as(:'carla');
select results_eq(
  $$ select id from public.profiles where deleted_at is null $$,
  format($$ values (%L::uuid) $$, :'carla'),
  'chi non condivide nulla vede solo il proprio Profilo');
select results_eq(
  format($$ select display_name from public.profiles where id = %L $$, :'eliminato'),
  $$ values ('Utente eliminato') $$,
  'il Profilo di un account eliminato resta leggibile, anonimo');
select is(
  tests.affected(format($$ update public.profiles set display_name = 'Carla' where id = %L $$, :'carla')),
  1, 'ognuno può ancora cambiare il proprio nome');
reset role;

select tests.authenticate_as(:'bruno');
select set_eq(
  $$ select id from public.profiles where deleted_at is null $$,
  format($$ values (%L::uuid), (%L::uuid) $$, :'anna', :'bruno'),
  'un membro vede gli altri della stessa Collezione, e nessun altro');
reset role;

select tests.authenticate_as(:'anna');
select set_eq(
  $$ select id from public.profiles where deleted_at is null $$,
  format($$ values (%L::uuid), (%L::uuid) $$, :'anna', :'bruno'),
  'anche il Proprietario vede i membri');
reset role;

delete from public.collection_members where user_id = :'bruno' and role = 'viewer';
select tests.authenticate_as(:'bruno');
select results_eq(
  $$ select id from public.profiles where deleted_at is null $$,
  format($$ values (%L::uuid) $$, :'bruno'),
  'chi lascia la Collezione non vede più gli altri');
reset role;

set local role anon;
select is_empty($$ select 1 from public.profiles $$, 'senza account non si legge nulla');
reset role;

select * from finish();
rollback;

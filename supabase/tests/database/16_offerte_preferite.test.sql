-- Offerte preferite (§37.7, ADR-0010): una per annuncio in ogni Collezione,
-- personali, collegamenti che si staccano, Sincronizzazione e importazione.
begin;
\ir helpers.psql
select plan(27);

create function tests.scrivi(op bigint, tabella text, riga uuid, valori jsonb, ms bigint)
returns jsonb
language sql immutable
as $$
  select jsonb_build_object(
    'id', tests.id(op), 'tabella', tabella, 'riga', riga, 'valori', valori,
    'hlc', (select coalesce(jsonb_object_agg(k, lpad(ms::text, 13, '0') || '-0000-device'), '{}')
            from jsonb_object_keys(valori) k))
$$;

create function tests.applica(variadic ops jsonb[])
returns jsonb
language sql
as $$ select public.applica_modifiche(to_jsonb(ops), '1.0.0+1') $$;

create function tests.preferita(annuncio text, edizione uuid default null, serie uuid default null)
returns jsonb
language sql immutable
as $$
  select jsonb_build_object('fonte', 'shopify', 'annuncio_id', annuncio,
    'link', 'https://negozio.example/' || annuncio, 'titolo_cercato', 'Tex',
    'numero_cercato', '700', 'edizione_id', edizione, 'serie_id', serie,
    'motivi_da_verificare', jsonb_build_array('lotto', 'ristampa'))
$$;

create function tests.tabelle(pagina jsonb)
returns text[]
language sql immutable
as $$
  select array_agg(distinct c->>'tabella' order by c->>'tabella')
  from jsonb_array_elements(pagina->'cambiamenti') c
$$;

grant execute on all functions in schema tests to authenticated;

select tests.create_user('preferite@example.com') as utente \gset
select tests.create_user('editor@example.com') as editor \gset
select tests.create_user('visualizza@example.com') as visualizza \gset
select tests.create_user('estraneo@example.com') as estraneo \gset
select tests.collection_of(:'utente') as col \gset
insert into public.collection_members (collection_id, user_id, role)
values (:'col', :'editor', 'editor'), (:'col', :'visualizza', 'viewer');

-- Solo il riferimento all'annuncio ------------------------------------------------

select columns_are('public', 'offerte_preferite', array[
  'id', 'collection_id', 'created_by', 'fonte', 'annuncio_id', 'link',
  'titolo_cercato', 'numero_cercato', 'lingua_cercata', 'edizione_id',
  'serie_id', 'motivi_da_verificare', 'scaduta_il', 'created_at', 'hlc_campi',
  'xid_modifica'], 'nessuna colonna per il contenuto dell''annuncio');

-- Push -----------------------------------------------------------------------------

select tests.authenticate_as(:'utente');
select tests.applica(
  tests.scrivi(1, 'opere', tests.id(1), '{"title": "Tex"}', 100),
  tests.scrivi(2, 'serie', tests.id(1), '{"name": "Tex"}', 100),
  tests.scrivi(3, 'edizioni', tests.id(1),
    jsonb_build_object('opera_id', tests.id(1), 'serie_id', tests.id(1)), 100),
  tests.scrivi(4, 'offerte_preferite', tests.id(1),
    tests.preferita('a1', tests.id(1), tests.id(1)), 100)) as esito \gset
select is(:'esito'::jsonb, '{"eliminate": [], "rifiutate": []}'::jsonb, 'la preferita è accolta');
select is((select motivi_da_verificare from public.offerte_preferite where id = tests.id(1)),
  array['lotto', 'ristampa'], '... con i suoi motivi');

select tests.applica(
  tests.scrivi(5, 'offerte_preferite', tests.id(2), tests.preferita('a1'), 200)) as esito \gset
select is(:'esito'::jsonb->'rifiutate', '[]'::jsonb,
  'lo stesso annuncio da un altro device non è una Modifica rifiutata');
select is(:'esito'::jsonb->'eliminate'->0->>'id', tests.id(2)::text, '... ma si scarta');
select is((select array_agg(id) from public.offerte_preferite), array[tests.id(1)],
  '... e ne resta una sola');

-- Pull: solo a chi conosce la tabella ----------------------------------------------

-- Le righe di questa transazione stanno oltre l'orizzonte: si sposta.
reset role;
create or replace function private.orizzonte_sincronizzazione()
returns xid8 language sql stable
as $$ select (pg_current_xact_id()::text::bigint + 1)::text::xid8 $$;
select tests.authenticate_as(:'utente');

select is(tests.tabelle(public.cambiamenti_da('0')), array['edizioni', 'opere', 'serie'],
  'un''app precedente non riceve le preferite, né le loro eliminazioni');
select is(
  tests.tabelle(public.cambiamenti_da('0', 1000, array['opere', 'offerte_preferite', 'futura'])),
  array['offerte_preferite', 'opere'],
  'chi passa le tabelle che conosce riceve quelle, e solo quelle');
select is(
  (select count(*)::int
   from jsonb_array_elements(public.cambiamenti_da('0', 1000, array['offerte_preferite'])->'cambiamenti') c
   where c->'riga' = 'null'),
  1, '... eliminazioni comprese');

-- Personali: solo il Proprietario ---------------------------------------------------

select lives_ok(format(
  $$ insert into public.offerte_preferite (collection_id, fonte, annuncio_id, link, titolo_cercato)
     values (%L, 'ebay', 'a1', 'https://e.example', 'Tex') $$, :'col'),
  'lo stesso id su un''altra fonte è un altro annuncio');

select tests.authenticate_as(:'editor');
select is((select count(*)::int from public.offerte_preferite), 0,
  'un Editor della Collezione non vede le preferite');
select is(
  (select count(*)::int
   from jsonb_array_elements(public.cambiamenti_da('0', 1000, array['offerte_preferite'])->'cambiamenti') c
   where c->'riga' <> 'null'),
  0, '... nemmeno sincronizzando');
select throws_ok(format(
  $$ insert into public.offerte_preferite (collection_id, fonte, annuncio_id, link, titolo_cercato)
     values (%L, 'ebay', 'a2', 'https://e.example', 'Tex') $$, :'col'),
  '42501', null, '... non salva');
select is(tests.affected('delete from public.offerte_preferite'), 0, '... non elimina');

select tests.authenticate_as(:'visualizza');
select is((select count(*)::int from public.offerte_preferite), 0, 'un Visualizzatore non le vede');

select tests.authenticate_as(:'estraneo');
select is((select count(*)::int from public.offerte_preferite), 0, 'un estraneo non le vede');

select tests.authenticate_as(:'utente');
select is(tests.affected($$ delete from public.offerte_preferite where fonte = 'shopify' $$), 1,
  'il Proprietario le elimina');

-- Audit: chi e quando, senza id né link dell'annuncio ------------------------------

select tests.authenticate_as(:'utente');
select is(
  (select array_agg(action order by action) from public.audit_log
   where table_name = 'offerte_preferite' and row_id = tests.id(1)),
  array['delete', 'insert'], 'salvataggio ed eliminazione sono tracciati');
select is(
  (select count(*)::int from public.audit_log
   where table_name = 'offerte_preferite' and diff is not null),
  0, '... senza conservare il riferimento all''annuncio');

-- Edizione e Serie eliminate -------------------------------------------------------

select tests.applica(tests.scrivi(20, 'offerte_preferite', tests.id(3),
  tests.preferita('a3', tests.id(1), tests.id(1)), 300));
delete from public.edizioni where id = tests.id(1);
select results_eq(
  $$ select edizione_id, serie_id from public.offerte_preferite where id = tests.id(3) $$,
  $$ values (null::uuid, tests.id(1)) $$, 'eliminata l''Edizione resta, legata alla Serie');
delete from public.serie where id = tests.id(1);
select results_eq(
  $$ select edizione_id, serie_id from public.offerte_preferite where id = tests.id(3) $$,
  $$ values (null::uuid, null::uuid) $$, '... e poi senza collegamenti');
select is(
  tests.applica(tests.scrivi(21, 'offerte_preferite', tests.id(4),
    tests.preferita('a4', tests.id(1), tests.id(1)), 400)),
  '{"eliminate": [], "rifiutate": []}'::jsonb,
  'salvata offline su un''Edizione eliminata altrove: si accoglie');
select is((select edizione_id from public.offerte_preferite where id = tests.id(4)), null,
  '... senza collegamento');

-- Importazione della Modalità locale -----------------------------------------------

\set payload '{"opere":[{"id":"o1","title":"Zagor"}],"serie":[{"id":"s1","name":"Zagor"}],"edizioni":[{"id":"e1","opera_id":"o1","serie_id":"s1"}],"offerte_preferite":[{"id":"p1","fonte":"shopify","annuncio_id":"a3","link":"https://x.example","titolo_cercato":"Doppia","motivi_da_verificare":null},{"id":"p2","fonte":"shopify","annuncio_id":"z1","link":"https://z.example","titolo_cercato":"Zagor","edizione_id":"e1","serie_id":"s1","motivi_da_verificare":["lotto"]}]}'
select public.importa_modalita_locale(:'payload'::jsonb, '00000000-0000-4000-8000-000000000016');
select is(
  (select array_agg(titolo_cercato) from public.offerte_preferite where annuncio_id = 'a3'),
  array['Tex'], 'l''annuncio già salvato nell''account resta com''è');
select is(
  (select s.name || '/' || (p.edizione_id = e.id) || '/' || p.motivi_da_verificare[1]
   from public.offerte_preferite p join public.serie s on s.id = p.serie_id
   join public.edizioni e on e.serie_id = s.id where p.annuncio_id = 'z1'),
  'Zagor/true/lotto', '... gli altri entrano con i collegamenti rimappati');
select public.importa_modalita_locale(:'payload'::jsonb, '00000000-0000-4000-8000-000000000016');
select is((select count(*)::int from public.offerte_preferite where annuncio_id = 'z1'), 1,
  '... una volta sola anche ritentando');

-- Trasferimento della Collezione ----------------------------------------------------

select public.transfer_collection_ownership(:'col', :'editor');
select tests.authenticate_as(:'editor');
select is((select count(*)::int from public.offerte_preferite where collection_id = :'col'), 0,
  'il nuovo Proprietario non trova le preferite del precedente');

select * from finish();
rollback;

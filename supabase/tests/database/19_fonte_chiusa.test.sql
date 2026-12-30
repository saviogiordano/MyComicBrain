-- Fine del contratto con una fonte (§37.8): le preferite spariscono e la
-- Sincronizzazione non le fa ricomparire.
begin;
\ir helpers.psql
select plan(12);

create function tests.salva(op bigint, riga bigint, fonte text, annuncio text)
returns jsonb
language sql
as $$
  select public.applica_modifiche(jsonb_build_array(jsonb_build_object(
    'id', tests.id(op), 'tabella', 'offerte_preferite', 'riga', tests.id(riga),
    'valori', v, 'hlc', (select jsonb_object_agg(k, lpad(op::text, 13, '0') || '-0000-device')
                         from jsonb_object_keys(v) k))), '1.0.0+1')
  from jsonb_build_object('fonte', fonte, 'annuncio_id', annuncio,
    'link', 'https://x.example', 'titolo_cercato', 'Tex') v
$$;
grant execute on all functions in schema tests to authenticated;

-- Le righe di questa transazione stanno oltre l'orizzonte: si sposta.
create or replace function private.orizzonte_sincronizzazione()
returns xid8 language sql stable
as $$ select (pg_current_xact_id()::text::bigint + 1)::text::xid8 $$;

select tests.create_user('uno@example.com') as uno \gset
select tests.create_user('due@example.com') as due \gset

select tests.authenticate_as(:'due');
select tests.salva(1, 1, 'ebay', 'a1');
select tests.authenticate_as(:'uno');
select tests.salva(2, 2, 'ebay', 'a1');
select tests.salva(3, 3, 'shopify', 'a1');

select throws_ok($$ select private.chiudi_fonte('ebay') $$, '42501', null,
  'un utente non può chiudere una fonte');

reset role;
-- Il database locale può contenere altre preferite.
select count(*) filter (where fonte = 'ebay') as ebay,
       count(*) filter (where fonte = 'shopify') as altre
from public.offerte_preferite \gset
select is(private.chiudi_fonte('ebay'), :ebay, 'elimina le preferite eBay di tutti');
select results_eq(
  $$ select fonte, count(*)::int from public.offerte_preferite group by fonte $$,
  format($$ values ('shopify', %s) $$, :altre), '... e lascia le altre');
select is(private.chiudi_fonte('ebay'), 0, 'ripeterla non fa danni');

select tests.authenticate_as(:'uno');
select is(
  (select array_agg(c->>'id')
   from jsonb_array_elements(public.cambiamenti_da('0', 1000, array['offerte_preferite'])->'cambiamenti') c
   where c->'riga' = 'null'),
  array[tests.id(2)::text], 'l''eliminazione arriva ai dispositivi');

-- Un dispositivo rimasto offline.
select is(tests.salva(4, 2, 'ebay', 'a1')->'eliminate'->0->>'id', tests.id(2)::text,
  'una modifica a una preferita eliminata si scarta');
select is(tests.salva(5, 4, 'ebay', 'a2')->'rifiutate', '[]'::jsonb,
  'una mai arrivata prima non è una Modifica rifiutata');
select is((select count(*)::int from public.offerte_preferite where fonte = 'ebay'), 0,
  '... ma non entra');
select ok(
  exists (select 1
   from jsonb_array_elements(public.cambiamenti_da('0', 1000, array['offerte_preferite'])->'cambiamenti') c
   where c->'riga' = 'null' and c->>'id' = tests.id(4)::text),
  '... e il dispositivo la toglie');
select tests.salva(6, 5, 'shopify', 'a2');
select is((select count(*)::int from public.offerte_preferite), 2, 'le altre fonti si salvano ancora');

select public.importa_modalita_locale(
  '{"offerte_preferite":[{"id":"p1","fonte":"ebay","annuncio_id":"a3","link":"https://x.example","titolo_cercato":"Tex"},{"id":"p2","fonte":"shopify","annuncio_id":"a3","link":"https://x.example","titolo_cercato":"Tex"}]}'::jsonb,
  '00000000-0000-4000-8000-000000000019');
select is((select array_agg(fonte) from public.offerte_preferite where annuncio_id = 'a3'),
  array['shopify'], 'nemmeno l''importazione le riporta');

select tests.authenticate_as(:'due');
select is((select count(*)::int from public.offerte_preferite), 0, 'vale per ogni utente');

select * from finish();
rollback;

-- I pulsanti "Cerca Offerte" di un Messaggio (§37.2) restano privati come la
-- Conversazione.
begin;
\ir helpers.psql
select plan(4);

select tests.create_user('chat@example.com') as utente \gset
select tests.create_user('altro@example.com') as altro \gset
select tests.authenticate_as(:'utente');
insert into public.conversazione default values returning id as conversazione \gset

select lives_ok(format(
  $$ insert into public.messaggio (conversazione_id, ruolo, testo, offerte)
     values (%s, 'assistente', 'Ecco.', '{"ricerche": [{"titolo": "Tex", "numero": "1"}]}') $$,
  :'conversazione'), 'un Messaggio conserva le ricerche pronte');
select lives_ok(format(
  $$ insert into public.messaggio (conversazione_id, ruolo, testo) values (%s, 'utente', 'Ciao') $$,
  :'conversazione'), 'un''app precedente continua a scrivere senza la colonna');
select throws_ok(format(
  $$ insert into public.messaggio (conversazione_id, ruolo, testo, offerte)
     values (%s, 'assistente', 'Ecco.', '{"ricerche": "Tex"}') $$, :'conversazione'),
  '23514', null, 'una forma che l''app non saprebbe leggere si rifiuta');

select tests.authenticate_as(:'altro');
select is_empty($$ select offerte from public.messaggio $$, 'un altro utente non le vede');

select * from finish();
rollback;

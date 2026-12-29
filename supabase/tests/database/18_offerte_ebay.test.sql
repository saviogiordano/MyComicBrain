-- Limiti della Edge Function `offerte-ebay` (ADR-0009, §37.1, §37.8).
begin;
\ir helpers.psql
select plan(30);

create function tests.prenota(ip text, ricontrollo boolean default false)
returns text
language sql
as $$ select public.ebay_prenota(ip, ricontrollo) ->> 'esito' $$;

create function tests.giorno_ebay()
returns date
language sql
as $$ select (now() at time zone 'America/Los_Angeles')::date $$;

-- Solo la Edge Function.
select ok(not has_function_privilege(r, f, 'execute'), r || ' non esegue ' || f)
from unnest(array['anon', 'authenticated']) r,
  unnest(array['public.ebay_prenota(text, boolean)',
    'public.ebay_salva_token(text, timestamptz)',
    'public.ebay_segna_esaurita(timestamptz)']) f;
select ok(has_function_privilege('service_role', f, 'execute'),
  'service_role esegue ' || f)
from unnest(array['public.ebay_prenota(text, boolean)',
  'public.ebay_salva_token(text, timestamptz)',
  'public.ebay_segna_esaurita(timestamptz)']) f;
select ok(not has_table_privilege(r, 'private.ebay_stato', 'select'),
  r || ' non legge il token')
from unnest(array['anon', 'authenticated']) r;

-- Conteggio e impronta.
select is(tests.prenota('1.1.1.1'), 'ok', 'la prima chiamata passa');
select is((select chiamate from private.ebay_consumi
    where giorno = tests.giorno_ebay()), 1, 'e viene contata');
select is((select count(*)::int from private.ebay_richieste_ip
    where position(convert_to('1.1.1.1', 'UTF8') in impronta) > 0
      or impronta = extensions.digest('1.1.1.1', 'sha256')), 0,
  'l''indirizzo non si conserva, nemmeno con un''impronta senza chiave');

-- Token.
select is(public.ebay_prenota('1.1.1.1', false) -> 'token', 'null'::jsonb,
  'all''inizio il token manca');
select public.ebay_salva_token('t', now() + interval '2 hours');
select is(public.ebay_prenota('1.1.1.1', false) ->> 'token', 't',
  'il token salvato si riusa');
select public.ebay_salva_token('t', now() + interval '30 seconds');
select is(public.ebay_prenota('1.1.1.1', false) -> 'token', 'null'::jsonb,
  'un token che sta per scadere no');

-- Limite per IP: 4 chiamate già fatte.
select is((select count(*)::int from generate_series(1, 96)
    where tests.prenota('1.1.1.1') = 'ok'), 96, 'fino a 100 in 10 minuti');
select is(tests.prenota('1.1.1.1'), 'limite_ip', 'la 101ª è rifiutata');
select ok((public.ebay_prenota('1.1.1.1', false) ->> 'riprova_tra')::int
    between 1 and 600, 'con i secondi da attendere');
select is(tests.prenota('2.2.2.2'), 'ok', 'un altro indirizzo non ne risente');
select is((select chiamate from private.ebay_consumi
    where giorno = tests.giorno_ebay()), 101,
  'le richieste rifiutate non consumano la quota');

update private.ebay_richieste_ip set finestra = finestra - interval '1 hour',
  chiamate = chiamate * 5;
select is(tests.prenota('1.1.1.1'), 'limite_ip', 'al massimo 500 al giorno');

-- Tetti giornalieri.
update private.ebay_consumi set chiamate = 4000;
select is(tests.prenota('3.3.3.3', true), 'quota_esaurita',
  'oltre 4.000 si rifiutano i ricontrolli');
select is(tests.prenota('3.3.3.3'), 'ok', 'ma non le ricerche');
update private.ebay_consumi set chiamate = 4800;
select is((public.ebay_prenota('3.3.3.3', false) ->> 'riprende_alle')::timestamptz,
  (tests.giorno_ebay() + 1)::timestamp at time zone 'America/Los_Angeles',
  'al tetto si riparte a mezzanotte del Pacifico');

-- Quota finita secondo eBay.
update private.ebay_consumi set chiamate = 0;
select public.ebay_segna_esaurita(now() + interval '1 hour');
select is((public.ebay_prenota('3.3.3.3', false) ->> 'riprende_alle')::timestamptz,
  now() + interval '1 hour', 'vale l''ora detta da eBay');
select public.ebay_segna_esaurita(now() - interval '1 second');
select is(tests.prenota('3.3.3.3'), 'ok', 'passata l''ora si riprende');

-- Pulizia.
insert into private.ebay_richieste_ip
values ('\x01', now() - interval '23 hours 1 minute', 1);
insert into private.ebay_chiavi_ip values (tests.giorno_ebay() - 1, '\x01');
select private.ebay_pulisci();
select is((select count(*)::int from private.ebay_richieste_ip
    where impronta = '\x01')
  + (select count(*)::int from private.ebay_chiavi_ip where chiave = '\x01'),
  0, 'impronte e chiavi vecchie spariscono');
select is((select schedule from cron.job where jobname = 'ebay-pulisci'),
  '7 * * * *', 'ogni ora, anche senza traffico');

select * from finish();
rollback;

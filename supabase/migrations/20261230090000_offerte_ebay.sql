-- Limiti e stato della Edge Function `offerte-ebay` (ADR-0009, §37.1, §37.8).
--
-- La funzione risponde senza account, quindi conta qui le chiamate: per
-- indirizzo IP e in totale. Tutto sta in `private` e si raggiunge solo dalle
-- funzioni qui sotto, riservate a `service_role`. Il testo cercato non arriva
-- mai al database.

create extension if not exists pg_cron;

-- Il giorno è quello di eBay, che azzera la quota a mezzanotte del Pacifico
-- (le 9:00 in Italia).
create table private.ebay_consumi (
  giorno date primary key,
  chiamate integer not null default 0
);

-- La chiave dell'impronta cambia ogni giorno: distrutta quella, dalle
-- impronte rimaste non si risale più agli indirizzi.
create table private.ebay_chiavi_ip (
  giorno date primary key,
  chiave bytea not null
);

create table private.ebay_richieste_ip (
  impronta bytea not null,
  finestra timestamptz not null,
  chiamate integer not null default 0,
  primary key (impronta, finestra)
);

-- Una riga sola. Il token dell'applicazione sta qui e non solo in memoria:
-- le istanze della funzione durano poco ed eBay concede 1.000 token al giorno.
create table private.ebay_stato (
  unico boolean primary key default true check (unico),
  token text,
  token_scade_il timestamptz,
  esaurita_fino timestamptz
);
insert into private.ebay_stato default values;

alter table private.ebay_consumi enable row level security;
alter table private.ebay_chiavi_ip enable row level security;
alter table private.ebay_richieste_ip enable row level security;
alter table private.ebay_stato enable row level security;

-- Prenota una chiamata a eBay per questo indirizzo. Restituisce
--   {"esito": "ok", "token": <text|null>}
--   {"esito": "limite_ip", "riprova_tra": <secondi>}
--   {"esito": "quota_esaurita", "riprende_alle": <timestamptz>}
-- Una richiesta rifiutata non consuma nulla.
create function public.ebay_prenota(p_ip text, p_ricontrollo boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  -- Soglie stimate, da ritoccare con l'uso. eBay concede 5.000 chiamate: il
  -- margine copre quelle che il conteggio non vede.
  tetto constant integer := 4800;
  tetto_ricontrolli constant integer := 4000;
  tetto_ip_finestra constant integer := 100;
  tetto_ip_giorno constant integer := 500;
  durata_finestra constant interval := interval '10 minutes';

  v_giorno date := (now() at time zone 'America/Los_Angeles')::date;
  v_mezzanotte timestamptz :=
    (v_giorno + 1)::timestamp at time zone 'America/Los_Angeles';
  v_finestra timestamptz :=
    date_bin(durata_finestra, now(), timestamptz '2026-01-01 00:00:00+00');
  v_chiamate integer;
  v_impronta bytea;
  v_ip_finestra integer;
  v_ip_giorno integer;
  v_stato private.ebay_stato;
begin
  -- La riga del giorno fa da lucchetto: le prenotazioni passano una alla
  -- volta e nessun tetto si supera in concorrenza.
  insert into private.ebay_consumi (giorno) values (v_giorno)
  on conflict do nothing;
  select chiamate into v_chiamate
  from private.ebay_consumi where giorno = v_giorno for update;

  insert into private.ebay_chiavi_ip (giorno, chiave)
  values (v_giorno, extensions.gen_random_bytes(32))
  on conflict do nothing;
  select extensions.hmac(convert_to(p_ip, 'UTF8'), k.chiave, 'sha256')
  into v_impronta
  from private.ebay_chiavi_ip k where k.giorno = v_giorno;

  select coalesce(sum(r.chiamate) filter (where r.finestra = v_finestra), 0),
         coalesce(sum(r.chiamate), 0)
  into v_ip_finestra, v_ip_giorno
  from private.ebay_richieste_ip r where r.impronta = v_impronta;

  if v_ip_giorno >= tetto_ip_giorno then
    return jsonb_build_object('esito', 'limite_ip',
      'riprova_tra', ceil(extract(epoch from v_mezzanotte - now())));
  end if;
  if v_ip_finestra >= tetto_ip_finestra then
    return jsonb_build_object('esito', 'limite_ip', 'riprova_tra',
      ceil(extract(epoch from v_finestra + durata_finestra - now())));
  end if;

  select * into v_stato from private.ebay_stato;
  if v_stato.esaurita_fino > now() then
    return jsonb_build_object('esito', 'quota_esaurita',
      'riprende_alle', v_stato.esaurita_fino);
  end if;
  if v_chiamate >=
    (case when p_ricontrollo then tetto_ricontrolli else tetto end)
  then
    return jsonb_build_object('esito', 'quota_esaurita',
      'riprende_alle', v_mezzanotte);
  end if;

  update private.ebay_consumi set chiamate = chiamate + 1
  where giorno = v_giorno;
  insert into private.ebay_richieste_ip as r (impronta, finestra, chiamate)
  values (v_impronta, v_finestra, 1)
  on conflict (impronta, finestra) do update set chiamate = r.chiamate + 1;

  return jsonb_build_object('esito', 'ok', 'token',
    case when v_stato.token_scade_il > now() + interval '1 minute'
      then v_stato.token end);
end;
$$;

create function public.ebay_salva_token(p_token text, p_scade_il timestamptz)
returns void
language sql
security definer
set search_path = ''
as $$
  update private.ebay_stato
  set token = p_token, token_scade_il = p_scade_il where unico
$$;

-- eBay ha detto che la quota è finita: fino a quell'ora non si richiama. Il
-- tetto di due giorni evita che una data sbagliata spenga la fonte.
create function public.ebay_segna_esaurita(p_fino timestamptz)
returns void
language sql
security definer
set search_path = ''
as $$
  update private.ebay_stato
  set esaurita_fino = least(p_fino, now() + interval '2 days') where unico
$$;

revoke execute on function public.ebay_prenota(text, boolean)
  from public, anon, authenticated;
revoke execute on function public.ebay_salva_token(text, timestamptz)
  from public, anon, authenticated;
revoke execute on function public.ebay_segna_esaurita(timestamptz)
  from public, anon, authenticated;
grant execute on function public.ebay_prenota(text, boolean) to service_role;
grant execute on function public.ebay_salva_token(text, timestamptz)
  to service_role;
grant execute on function public.ebay_segna_esaurita(timestamptz)
  to service_role;

-- Gira ogni ora: con la soglia a 23 ore nessuna impronta ne supera 24, anche
-- se nessuno usa più la funzione.
create function private.ebay_pulisci()
returns void
language sql
set search_path = ''
as $$
  delete from private.ebay_richieste_ip
  where finestra < now() - interval '23 hours';
  delete from private.ebay_chiavi_ip
  where giorno < (now() at time zone 'America/Los_Angeles')::date;
  delete from private.ebay_consumi
  where giorno < (now() at time zone 'America/Los_Angeles')::date - 30;
$$;
revoke execute on function private.ebay_pulisci() from public;

select cron.schedule('ebay-pulisci', '7 * * * *',
  'select private.ebay_pulisci()');

-- Offerte preferite (§37.7, §37.9, ADR-0010): il riferimento a un annuncio
-- salvato. Titolo, foto, prezzo, spedizione, venditore e condizione
-- dell'annuncio non devono mai avere una colonna: i termini delle fonti
-- vietano di conservarli.
--
-- Da applicare prima di distribuire l'app che le sincronizza: quella passa a
-- `cambiamenti_da` le tabelle che conosce.

create table public.offerte_preferite (
  id uuid primary key default private.uuid_v7(),
  collection_id uuid not null references public.collections (id) on delete cascade,
  created_by uuid default auth.uid() references public.profiles (id),
  fonte text not null check (fonte in ('ebay', 'shopify')),
  annuncio_id text not null,
  link text not null,
  titolo_cercato text not null,
  numero_cercato text,
  lingua_cercata text,
  edizione_id uuid,
  serie_id uuid,
  motivi_da_verificare text[],
  scaduta_il timestamptz,
  created_at timestamptz not null default now(),
  hlc_campi jsonb not null default '{}',
  xid_modifica xid8 not null default pg_current_xact_id(),
  unique (collection_id, id),
  -- Una sola preferita per annuncio in ogni Collezione.
  unique (collection_id, fonte, annuncio_id),
  -- Eliminata l'Edizione o la Serie, la preferita resta senza collegamento.
  foreign key (collection_id, edizione_id) references public.edizioni (collection_id, id)
    on delete set null (edizione_id),
  foreign key (collection_id, serie_id) references public.serie (collection_id, id)
    on delete set null (serie_id)
);

create index offerte_preferite_created_by_idx on public.offerte_preferite (created_by);
create index offerte_preferite_edizione_id_idx on public.offerte_preferite (collection_id, edizione_id);
create index offerte_preferite_serie_id_idx on public.offerte_preferite (collection_id, serie_id);
create index offerte_preferite_xid_modifica_idx on public.offerte_preferite (xid_modifica);

-- RLS: le stesse policy delle altre tabelle della Collezione --------------------

alter table public.offerte_preferite enable row level security;

create policy "collection members read" on public.offerte_preferite
for select to authenticated
using ( collection_id in (select private.visible_collection_ids()) );

create policy "owner and editor insert" on public.offerte_preferite
for insert to authenticated
with check ( collection_id in (select private.editable_collection_ids()) );

create policy "owner and editor update" on public.offerte_preferite
for update to authenticated
using ( collection_id in (select private.editable_collection_ids()) )
with check ( collection_id in (select private.editable_collection_ids()) );

create policy "owner and editor delete" on public.offerte_preferite
for delete to authenticated
using ( collection_id in (select private.editable_collection_ids()) );

-- Audit: chi e quando, senza il contenuto della riga. ID e link di un annuncio
-- devono sparire con la preferita, anche a contratto con la fonte finito.
create function private.log_change_senza_diff()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'DELETE' and not exists (
    select 1 from public.collections where id = old.collection_id
  ) then
    return old;
  end if;
  insert into public.audit_log (collection_id, table_name, row_id, action, actor_id)
  values (coalesce(new.collection_id, old.collection_id), tg_table_name,
          coalesce(new.id, old.id), lower(tg_op), (select auth.uid()));
  return coalesce(new, old);
end;
$$;

create trigger audit_offerte_preferite
after insert or update or delete on public.offerte_preferite
for each row execute function private.log_change_senza_diff();

-- Sincronizzazione ---------------------------------------------------------------

-- Una tabella aggiunta dopo la prima versione va solo a chi la chiede: un'app
-- precedente si fermerebbe ricevendo righe di una tabella che non ha.
alter table private.tabelle_replicate
  add column solo_se_richiesta boolean not null default false;

insert into private.tabelle_replicate (tabella, ambito, solo_se_richiesta)
values ('offerte_preferite', 'collezione', true);

create trigger segna_modifica before insert or update on public.offerte_preferite
for each row execute function private.segna_modifica();

create trigger registra_eliminazione after delete on public.offerte_preferite
for each row execute function private.registra_eliminazione('collezione');

-- Come prima (20261018090000), con [tabelle]: quelle che il client conosce.
-- Senza, solo quelle della prima versione.
drop function public.cambiamenti_da(text, integer);

create function public.cambiamenti_da(
  cursore text default null, limite integer default 1000, tabelle text[] default null)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_orizzonte xid8 := private.orizzonte_sincronizzazione();
  v_parti text[];
  v_primo boolean := cursore is null or cursore like 'primo:%';
  v_inizio xid8;
  v_xid xid8 := '0';
  v_tabella text := '';
  v_id uuid := '00000000-0000-0000-0000-000000000000';
  v_sql text;
  v_pagina jsonb;
  v_altre boolean;
  v_ultima jsonb;
begin
  if limite is null or limite < 1 then
    raise exception 'limite deve essere positivo' using errcode = '22023';
  end if;
  -- [primo:<inizio>:]<xid>[:<tabella>:<id>]
  if cursore is not null then
    v_parti := regexp_match(cursore,
      '^(?:primo:([0-9]+):)?([0-9]+)(?::([a-z_]+):([0-9a-f-]{36}))?$');
    if v_parti is null then
      raise exception 'Cursore non valido: %', cursore using errcode = '22023';
    end if;
    v_inizio := v_parti[1]::xid8;
    v_xid := v_parti[2]::xid8;
    v_tabella := coalesce(v_parti[3], '');
    v_id := coalesce(v_parti[4]::uuid, v_id);
  end if;
  v_inizio := coalesce(v_inizio, v_orizzonte);

  select string_agg(format(
    'select %L::text as tabella, t.id, t.xid_modifica as xid, to_jsonb(t) - %L as riga
     from public.%I t where t.xid_modifica >= $1 and t.xid_modifica < $2',
    tabella, 'xid_modifica', tabella), ' union all ')
  into v_sql
  from private.tabelle_replicate r
  where case when tabelle is null then not r.solo_se_richiesta else r.tabella = any (tabelle) end;
  if not v_primo then
    v_sql := v_sql || ' union all select e.tabella, e.riga, e.xid_modifica, null
      from public.eliminazioni e
      join private.tabelle_replicate r on r.tabella = e.tabella
      where e.xid_modifica >= $1 and e.xid_modifica < $2
        and case when $6 is null then not r.solo_se_richiesta else r.tabella = any ($6) end';
  end if;

  execute format(
    'select coalesce(jsonb_agg(jsonb_build_object(%L, p.tabella, %L, p.id, %L, p.riga, %L, p.xid::text)
                               order by p.xid, p.tabella collate "C", p.id), %L)
     from (select * from (%s) u
           where (u.xid, u.tabella collate "C", u.id) > ($1, $3 collate "C", $4)
           order by u.xid, u.tabella collate "C", u.id
           limit $5) p',
    'tabella', 'id', 'riga', 'xid', '[]', v_sql)
    into v_pagina using v_xid, v_orizzonte, v_tabella, v_id, limite + 1, tabelle;

  v_altre := jsonb_array_length(v_pagina) > limite;
  if v_altre then
    v_pagina := v_pagina - limite;
    v_ultima := v_pagina->(limite - 1);
  end if;

  return jsonb_build_object(
    'cambiamenti', (select coalesce(jsonb_agg(c - 'xid' order by n), '[]')
                    from jsonb_array_elements(v_pagina) with ordinality as e(c, n)),
    'cursore', case
                 when v_altre then
                   case when v_primo then 'primo:' || v_inizio::text || ':' else '' end
                   || (v_ultima->>'xid') || ':' || (v_ultima->>'tabella') || ':' || (v_ultima->>'id')
                 when v_primo then v_inizio::text
                 else v_orizzonte::text end,
    'altre', v_altre);
end;
$$;

revoke execute on function public.cambiamenti_da(text, integer, text[]) from public, anon;
grant execute on function public.cambiamenti_da(text, integer, text[]) to authenticated;

-- Importazione della Modalità locale ---------------------------------------------

-- Come prima (20261017090000), più le Offerte preferite.
create or replace function public.importa_modalita_locale(payload jsonb, import_id uuid)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_collection_id uuid;
  v_esito jsonb;
  m_opere jsonb;
  m_serie jsonb;
  m_edizioni jsonb;
  m_copie jsonb;
  m_creator jsonb;
  m_tag jsonb;
  m_character jsonb;
  m_scansioni jsonb;
  m_identificazione jsonb;
  m_valore_stimato jsonb;
  m_candidati jsonb;
  m_analisi_copertina jsonb;
  m_edizione_genere jsonb;
  m_comic_character jsonb;
  m_edizione_tag jsonb;
  m_comic_creator jsonb;
  m_offerte_preferite jsonb;
begin
  if v_user_id is null then
    raise exception 'importa_modalita_locale richiede un utente autenticato'
      using errcode = '42501';
  end if;

  select collection_id into v_collection_id
  from public.collection_members
  where user_id = v_user_id and role = 'owner';
  if v_collection_id is null then
    raise exception 'nessuna Collezione di proprietà per l''utente'
      using errcode = 'P0002';
  end if;

  -- Prima della scrittura dei dati: un secondo tentativo concorrente con lo
  -- stesso id resta in attesa qui finché il primo non finisce.
  insert into public.importazioni (id, user_id, collection_id)
  values (import_id, v_user_id, v_collection_id)
  on conflict (id) do nothing;
  if not found then
    select esito into v_esito from public.importazioni where id = import_id;
    if v_esito is null then
      raise exception 'importazione % non appartiene all''utente', import_id
        using errcode = '42501';
    end if;
    return v_esito;
  end if;

  -- Catalogo ----------------------------------------------------------------

  m_opere := private.mappa_uuid(payload->'opere', import_id::text || ':opere');
  insert into public.opere (id, collection_id, created_by, title, created_at)
  select (m_opere->>(riga->>'id'))::uuid, v_collection_id, v_user_id,
         r.title, coalesce(r.created_at, now())
  from jsonb_array_elements(coalesce(payload->'opere', '[]')) as riga,
       jsonb_populate_record(null::public.opere, private.senza_id(riga)) as r;

  m_serie := private.mappa_uuid(payload->'serie', import_id::text || ':serie');
  insert into public.serie (id, collection_id, created_by, name, total_issues,
                            issn, cover_image)
  select (m_serie->>(riga->>'id'))::uuid, v_collection_id, v_user_id,
         r.name, r.total_issues, r.issn, r.cover_image
  from jsonb_array_elements(coalesce(payload->'serie', '[]')) as riga,
       jsonb_populate_record(null::public.serie, private.senza_id(riga)) as r;

  m_edizioni := private.mappa_uuid(payload->'edizioni', import_id::text || ':edizioni');
  insert into public.edizioni (id, collection_id, created_by, opera_id, serie_id,
                               publisher, issue_number, issue_number_label,
                               cover_image, release_date, cover_price, page_count,
                               language, color, ean, created_at, volume,
                               description, printing_type, classificazione,
                               year, format)
  select (m_edizioni->>(riga->>'id'))::uuid, v_collection_id, v_user_id,
         (m_opere->>(riga->>'opera_id'))::uuid,
         (m_serie->>(riga->>'serie_id'))::uuid,
         r.publisher, r.issue_number, r.issue_number_label, r.cover_image,
         r.release_date, r.cover_price, r.page_count, r.language, r.color,
         r.ean, coalesce(r.created_at, now()), r.volume, r.description, r.printing_type,
         r.classificazione, r.year, r.format
  from jsonb_array_elements(coalesce(payload->'edizioni', '[]')) as riga,
       jsonb_populate_record(null::public.edizioni, private.senza_id(riga)) as r;

  m_creator := private.mappa_uuid(payload->'creator', import_id::text || ':creator');
  insert into public.creator (id, collection_id, created_by, name)
  select (m_creator->>(riga->>'id'))::uuid, v_collection_id, v_user_id, r.name
  from jsonb_array_elements(coalesce(payload->'creator', '[]')) as riga,
       jsonb_populate_record(null::public.creator, private.senza_id(riga)) as r;

  m_comic_creator := private.mappa_uuid(payload->'comic_creator', import_id::text || ':comic_creator');
  insert into public.comic_creator (id, collection_id, created_by, edizione_id,
                                    creator_id, ruolo)
  select (m_comic_creator->>(riga->>'id'))::uuid, v_collection_id, v_user_id,
         (m_edizioni->>(riga->>'edizione_id'))::uuid,
         (m_creator->>(riga->>'creator_id'))::uuid, r.ruolo
  from jsonb_array_elements(coalesce(payload->'comic_creator', '[]')) as riga,
       jsonb_populate_record(null::public.comic_creator, private.senza_id(riga)) as r;

  m_tag := private.mappa_uuid(payload->'tag', import_id::text || ':tag');
  insert into public.tag (id, collection_id, created_by, name)
  select (m_tag->>(riga->>'id'))::uuid, v_collection_id, v_user_id, r.name
  from jsonb_array_elements(coalesce(payload->'tag', '[]')) as riga,
       jsonb_populate_record(null::public.tag, private.senza_id(riga)) as r;

  m_edizione_tag := private.mappa_uuid(payload->'edizione_tag', import_id::text || ':edizione_tag');
  insert into public.edizione_tag (id, collection_id, created_by, edizione_id, tag_id)
  select (m_edizione_tag->>(riga->>'id'))::uuid, v_collection_id, v_user_id,
         (m_edizioni->>(riga->>'edizione_id'))::uuid,
         (m_tag->>(riga->>'tag_id'))::uuid
  from jsonb_array_elements(coalesce(payload->'edizione_tag', '[]')) as riga;

  m_character := private.mappa_uuid(payload->'character', import_id::text || ':character');
  insert into public.character (id, collection_id, created_by, name)
  select (m_character->>(riga->>'id'))::uuid, v_collection_id, v_user_id, r.name
  from jsonb_array_elements(coalesce(payload->'character', '[]')) as riga,
       jsonb_populate_record(null::public.character, private.senza_id(riga)) as r;

  m_comic_character := private.mappa_uuid(payload->'comic_character', import_id::text || ':comic_character');
  insert into public.comic_character (id, collection_id, created_by, edizione_id,
                                      character_id)
  select (m_comic_character->>(riga->>'id'))::uuid, v_collection_id, v_user_id,
         (m_edizioni->>(riga->>'edizione_id'))::uuid,
         (m_character->>(riga->>'character_id'))::uuid
  from jsonb_array_elements(coalesce(payload->'comic_character', '[]')) as riga;

  m_edizione_genere := private.mappa_uuid(payload->'edizione_genere', import_id::text || ':edizione_genere');
  insert into public.edizione_genere (id, collection_id, created_by, edizione_id, genere)
  select (m_edizione_genere->>(riga->>'id'))::uuid, v_collection_id, v_user_id,
         (m_edizioni->>(riga->>'edizione_id'))::uuid, r.genere
  from jsonb_array_elements(coalesce(payload->'edizione_genere', '[]')) as riga,
       jsonb_populate_record(null::public.edizione_genere, private.senza_id(riga)) as r;

  -- Scansioni non ancora risolte in una Copia (private all'utente) ----------

  m_scansioni := private.mappa_uuid(payload->'scansioni', import_id::text || ':scansioni');
  insert into public.scansioni (id, user_id, collection_id, image, created_at)
  select (m_scansioni->>(riga->>'id'))::uuid, v_user_id, v_collection_id,
         r.image, coalesce(r.created_at, now())
  from jsonb_array_elements(coalesce(payload->'scansioni', '[]')) as riga,
       jsonb_populate_record(null::public.scansioni, private.senza_id(riga)) as r;

  m_analisi_copertina := private.mappa_uuid(payload->'analisi_copertina', import_id::text || ':analisi_copertina');
  insert into public.analisi_copertina (id, user_id, scansione_id, title,
                                        issue_number_label, publisher,
                                        series_name, isbn, barcode, price,
                                        release_date, year, page_count,
                                        language, color, issn, characters,
                                        cover_style_tags, visual_element_tags,
                                        recognized_publisher_logo,
                                        recognized_series_logo, printing_type,
                                        classificazione, description,
                                        raw_response, status, error_message,
                                        completed_at, created_at)
  select (m_analisi_copertina->>(riga->>'id'))::uuid, v_user_id, (m_scansioni->>(riga->>'scansione_id'))::uuid,
         r.title, r.issue_number_label, r.publisher, r.series_name, r.isbn,
         r.barcode, r.price, r.release_date, r.year, r.page_count, r.language,
         r.color, r.issn, coalesce(r.characters, '{}'),
         coalesce(r.cover_style_tags, '{}'), coalesce(r.visual_element_tags, '{}'),
         r.recognized_publisher_logo, r.recognized_series_logo,
         r.printing_type, r.classificazione, r.description, r.raw_response,
         coalesce(r.status, 'pending'), r.error_message, r.completed_at,
         coalesce(r.created_at, now())
  from jsonb_array_elements(coalesce(payload->'analisi_copertina', '[]')) as riga,
       jsonb_populate_record(null::public.analisi_copertina, private.senza_id(riga)) as r;

  m_identificazione := private.mappa_uuid(payload->'identificazione', import_id::text || ':identificazione');
  insert into public.identificazione (id, user_id, scansione_id, status,
                                      error_message, created_at, completed_at)
  select (m_identificazione->>(riga->>'id'))::uuid, v_user_id,
         (m_scansioni->>(riga->>'scansione_id'))::uuid,
         coalesce(r.status, 'pending'), r.error_message,
         coalesce(r.created_at, now()), r.completed_at
  from jsonb_array_elements(coalesce(payload->'identificazione', '[]')) as riga,
       jsonb_populate_record(null::public.identificazione, private.senza_id(riga)) as r;

  m_candidati := private.mappa_uuid(payload->'candidati', import_id::text || ':candidati');
  insert into public.candidati (id, user_id, identificazione_id, source, edizione_id,
                                title, series_name, issue_number_label,
                                publisher, year, cover_image_url, punteggio,
                                scelto)
  select (m_candidati->>(riga->>'id'))::uuid, v_user_id, (m_identificazione->>(riga->>'identificazione_id'))::uuid,
         r.source, (m_edizioni->>(riga->>'edizione_id'))::uuid, r.title,
         r.series_name, r.issue_number_label, r.publisher, r.year,
         r.cover_image_url, r.punteggio, coalesce(r.scelto, false)
  from jsonb_array_elements(coalesce(payload->'candidati', '[]')) as riga,
       jsonb_populate_record(null::public.candidati, private.senza_id(riga)) as r;

  -- Copie (dopo le Scansioni, che possono riferire) --------------------------

  m_copie := private.mappa_uuid(payload->'copie', import_id::text || ':copie');
  insert into public.copie (id, collection_id, created_by, edizione_id, status,
                            reading_status, condition, purchase_price,
                            purchase_price_currency, purchase_date, seller,
                            valutazione, location, notes, created_at,
                            updated_at, scansione_id, for_sale)
  select (m_copie->>(riga->>'id'))::uuid, v_collection_id, v_user_id,
         (m_edizioni->>(riga->>'edizione_id'))::uuid, r.status,
         r.reading_status, r.condition, r.purchase_price,
         r.purchase_price_currency, r.purchase_date, r.seller, r.valutazione,
         r.location, r.notes, coalesce(r.created_at, now()),
         coalesce(r.updated_at, r.created_at, now()),
         (m_scansioni->>(riga->>'scansione_id'))::uuid,
         coalesce(r.for_sale, false)
  from jsonb_array_elements(coalesce(payload->'copie', '[]')) as riga,
       jsonb_populate_record(null::public.copie, private.senza_id(riga)) as r;

  m_valore_stimato := private.mappa_uuid(payload->'valore_stimato', import_id::text || ':valore_stimato');
  insert into public.valore_stimato (id, collection_id, created_by, copia_id, status,
                                     value, error_message, completed_at,
                                     created_at)
  select (m_valore_stimato->>(riga->>'id'))::uuid, v_collection_id, v_user_id, (m_copie->>(riga->>'copia_id'))::uuid,
         r.status, r.value, r.error_message, r.completed_at,
         coalesce(r.created_at, now())
  from jsonb_array_elements(coalesce(payload->'valore_stimato', '[]')) as riga,
       jsonb_populate_record(null::public.valore_stimato, private.senza_id(riga)) as r;

  -- Un annuncio già salvato nell'account resta com'è (§37.7).
  -- `annuncio_id` si legge da [riga]: `senza_id` toglie ogni campo `*_id`.
  m_offerte_preferite := private.mappa_uuid(payload->'offerte_preferite', import_id::text || ':offerte_preferite');
  insert into public.offerte_preferite (id, collection_id, created_by, fonte, annuncio_id,
                                        link, titolo_cercato, numero_cercato,
                                        lingua_cercata, edizione_id, serie_id,
                                        motivi_da_verificare, scaduta_il, created_at)
  select (m_offerte_preferite->>(riga->>'id'))::uuid, v_collection_id, v_user_id,
         r.fonte, riga->>'annuncio_id', r.link, r.titolo_cercato, r.numero_cercato,
         r.lingua_cercata, (m_edizioni->>(riga->>'edizione_id'))::uuid,
         (m_serie->>(riga->>'serie_id'))::uuid, r.motivi_da_verificare,
         r.scaduta_il, coalesce(r.created_at, now())
  from jsonb_array_elements(coalesce(payload->'offerte_preferite', '[]')) as riga,
       jsonb_populate_record(null::public.offerte_preferite, private.senza_id(riga)) as r
  on conflict (collection_id, fonte, annuncio_id) do nothing;

  v_esito := jsonb_build_object(
    'copie_importate', jsonb_array_length(coalesce(payload->'copie', '[]')),
    'scansioni_importate', jsonb_array_length(coalesce(payload->'scansioni', '[]')),
    'copie_collezione', (select count(*) from public.copie
                         where collection_id = v_collection_id)
  );
  update public.importazioni set esito = v_esito where id = import_id;
  return v_esito;
end;
$$;

-- Additive publication guard for Events linked to Investigations.
-- Enforce at the published snapshot boundary so direct and approval
-- publication use the same check. Existing tenant and safety checks remain.

create or replace function public.publish_website_content(
  requested_website_id uuid,
  requested_content_key text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  authenticated_tenant_id uuid := public.current_tenant_id();
  content_record public.website_content%rowtype;
begin
  if auth.uid() is null or authenticated_tenant_id is null then
    raise exception 'An authenticated tenant profile is required';
  end if;

  if not public.website_can_publish(requested_website_id) then
    raise exception 'Website lifecycle or expiry does not permit publishing';
  end if;

  select *
    into content_record
  from public.website_content
  where website_id = requested_website_id
    and content_key = requested_content_key
    and tenant_id = authenticated_tenant_id;

  if content_record.id is null then
    raise exception 'Website content is not available to the authenticated tenant';
  end if;

  if exists (
    select 1
    from public.website_capabilities
    where website_id = requested_website_id
      and capability = 'contentApproval'
  ) then
    raise exception 'This website requires content approval before publication';
  end if;

  if public.content_safety_blocks_publication(content_record.id) then
    raise exception 'Content safety review must be resolved before publishing';
  end if;

  insert into public.published_website_content (
    website_content_id, tenant_id, website_id, content_key, content, published_at
  ) values (
    content_record.id,
    content_record.tenant_id,
    content_record.website_id,
    content_record.content_key,
    content_record.content,
    pg_catalog.timezone('utc', pg_catalog.now())
  )
  on conflict (website_content_id) do update
    set content = excluded.content,
        published_at = excluded.published_at,
        tenant_id = excluded.tenant_id,
        website_id = excluded.website_id,
        content_key = excluded.content_key;

  update public.website_content
  set content_status = 'PUBLISHED'
  where id = content_record.id;
end;
$$;

create or replace function public.validate_published_event_investigation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  event_record public.website_content%rowtype;
  linked_record public.website_content%rowtype;
  linked_key text;
  record_type text;
  record_section text;
begin
  select content.*
    into event_record
  from public.website_content as content
  where content.id = new.website_content_id
    and content.tenant_id = new.tenant_id
    and content.website_id = new.website_id
    and content.content_key = new.content_key;

  if event_record.id is null then
    raise exception 'Published website content source is unavailable';
  end if;

  record_type := pg_catalog.lower(pg_catalog.btrim(coalesce(event_record.content ->> 'recordType', '')));
  record_section := pg_catalog.lower(pg_catalog.btrim(coalesce(
    event_record.content ->> 'section',
    event_record.content ->> 'category',
    ''
  )));

  if record_type in ('investigation', 'investigations')
     or record_section in ('investigation', 'investigations') then
    return new;
  end if;

  if record_type not in ('event', 'events')
     and record_section not in ('event', 'events')
     and event_record.content_key !~* '(^|[-_ ])events?($|[-_ ])' then
    return new;
  end if;

  linked_key := nullif(pg_catalog.btrim(event_record.content ->> 'investigationKey'), '');
  if linked_key is null then
    return new;
  end if;

  select investigation.*
    into linked_record
  from public.website_content as investigation
  join public.published_website_content as published
    on published.website_content_id = investigation.id
  where investigation.tenant_id = event_record.tenant_id
    and investigation.website_id = event_record.website_id
    and investigation.content_key = linked_key
    and investigation.content_status = 'PUBLISHED'
    and pg_catalog.lower(pg_catalog.btrim(coalesce(investigation.content ->> 'recordType', ''))) not in ('event', 'events')
    and pg_catalog.lower(pg_catalog.btrim(coalesce(investigation.content ->> 'section', investigation.content ->> 'category', ''))) not in ('event', 'events')
    and (
      pg_catalog.lower(pg_catalog.btrim(coalesce(investigation.content ->> 'recordType', ''))) in ('investigation', 'investigations')
      or pg_catalog.lower(pg_catalog.btrim(coalesce(investigation.content ->> 'section', investigation.content ->> 'category', ''))) in ('investigation', 'investigations')
      or investigation.content_key ~* '(^|[-_ ])investigations?($|[-_ ])'
    )
  for share of investigation;

  if linked_record.id is null then
    raise exception 'Linked investigation must be published on the same website before publishing this event';
  end if;

  return new;
end;
$$;

revoke execute on function public.validate_published_event_investigation() from public, anon, authenticated;

drop trigger if exists published_event_investigation_guard on public.published_website_content;

create trigger published_event_investigation_guard
before insert or update on public.published_website_content
for each row execute function public.validate_published_event_investigation();
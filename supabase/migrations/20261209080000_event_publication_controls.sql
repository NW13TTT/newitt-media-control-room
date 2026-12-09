-- Event Manager can unpublish an event without altering its payload or booking links.
-- Both anonymous feeds omit staff-only event fields.
create or replace function public.mark_website_content_draft_on_edit()
returns trigger language plpgsql set search_path = '' as $$
begin
  if old.content_status = 'PUBLISHED'
    and new.content_status = 'DRAFT'
    and new.content is not distinct from old.content
    and old.content ->> 'recordType' is distinct from 'event' then
    raise exception 'Published content must be edited before it returns to draft';
  end if;
  if new.content is distinct from old.content then
    new.content_status := 'DRAFT'; new.approval_requested_at := null; new.approval_requested_by := null;
    new.approved_at := null; new.approved_by := null; new.rejected_at := null; new.rejected_by := null; new.rejection_reason := null;
  end if;
  return new;
end;
$$;

create or replace function public.get_published_website_content(
  requested_domain text
)
returns table (
  content_key text,
  content jsonb,
  published_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    published_record.content_key,
    case when content_record.content ->> 'recordType' = 'event'
      then published_record.content - 'internalArtworkPath' - 'unverifiedBookingUrl'
      else published_record.content
    end,
    published_record.published_at
  from public.websites as website
  join public.website_content as content_record
    on content_record.website_id = website.id
  join public.published_website_content as published_record
    on published_record.website_content_id = content_record.id
  where website.domain = pg_catalog.lower(pg_catalog.btrim(requested_domain))
    and content_record.content_status = 'PUBLISHED'
  order by content_record.content_key;
$$;

create or replace function public.get_public_website_content_payload(
  requested_domain text
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'website', jsonb_build_object('name', website.name, 'domain', website.domain, 'website_settings', website.website_settings),
    'content', coalesce((select jsonb_agg(jsonb_build_object('content_key', content.content_key, 'content', case when content.content ->> 'recordType' = 'event'
      then content.content - 'internalArtworkPath' - 'unverifiedBookingUrl'
      else content.content end, 'updated_at', content.updated_at, 'content_status', content.content_status) order by content.updated_at desc) from public.website_content as content join public.published_website_content as published on published.website_content_id = content.id where content.website_id = website.id and content.tenant_id = website.tenant_id and content.content_status = 'PUBLISHED'), '[]'::jsonb),
    'pages', coalesce((select jsonb_agg(jsonb_build_object('title', page.title, 'slug', page.slug, 'page_type', page.page_type, 'visibility', page.visibility, 'sort_order', page.sort_order, 'published', page.published) order by page.sort_order) from public.website_pages as page where page.website_id = website.id and page.published and page.visibility), '[]'::jsonb),
    'social_links', coalesce((select jsonb_agg(jsonb_build_object('platform', link.platform, 'url', link.url) order by link.platform) from public.social_links as link where link.website_id = website.id and link.tenant_id = website.tenant_id and link.url like 'https://%'), '[]'::jsonb),
    'media', coalesce((select jsonb_agg(jsonb_build_object('id', media.id, 'title', media.title, 'metadata', media.metadata) order by media.created_at desc) from public.media as media where media.website_id = website.id and media.tenant_id = website.tenant_id and media.metadata ->> 'published' = 'true'), '[]'::jsonb)
  )
  from public.websites as website
  where website.domain = lower(btrim(requested_domain))
    and website.domain in ('newittmedia.co.uk', 'essexparanormal.com')
    and website.site_lifecycle in ('APPROVED', 'PUBLISHED')
  limit 1;
$$;

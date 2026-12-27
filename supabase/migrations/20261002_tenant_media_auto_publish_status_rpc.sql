-- Additive migration only. Do not modify or rerun earlier migrations.
--
-- tenant_media_auto_publish is readable only by MASTER_ADMIN, so a customer
-- has no way to know their own tenant's beta auto-publish state and the
-- Media Library keeps showing a "Publish on website" control that is
-- misleading once every upload is already being published automatically.
--
-- This function reveals nothing beyond a boolean for the caller's own
-- tenant. It is security definer so it can read the flag table without
-- granting customers table access, and it never accepts a client-supplied
-- tenant id: the tenant is always resolved from the caller's own profile row.

create or replace function public.tenant_media_auto_publish_active()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (
      select setting.enabled
      from public.tenant_media_auto_publish as setting
      join public.profiles as caller_profile
        on caller_profile.tenant_id = setting.tenant_id
      where caller_profile.id = auth.uid()
    ),
    false
  );
$$;

revoke execute on function public.tenant_media_auto_publish_active() from public;

grant execute on function public.tenant_media_auto_publish_active() to authenticated;
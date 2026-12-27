-- Restrict approval RPC execution to authenticated users.
-- Keep this change scoped to the approval function.

revoke execute
on function public.approve_website_content(uuid, text)
from PUBLIC, anon;

grant execute
on function public.approve_website_content(uuid, text)
to authenticated;
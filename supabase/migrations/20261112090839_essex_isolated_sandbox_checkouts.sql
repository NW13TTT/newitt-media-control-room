
create table essex_checkout.sandbox_attempts(
 id uuid primary key default gen_random_uuid(),
 pence integer not null check(pence in (1100,2000,6000)),
 checkout_id text unique,
 status text not null default 'PENDING' check(status in ('PENDING','PAID','FAILED','EXPIRED')),
 created_at timestamptz not null default now()
);
alter table essex_checkout.sandbox_attempts enable row level security;
revoke all on essex_checkout.sandbox_attempts from public,anon,authenticated;
create function public.essex_sandbox_create(p_pence integer) returns uuid language sql security definer set search_path='' as $$
 insert into essex_checkout.sandbox_attempts(pence) values(p_pence) returning id
$$;
create function public.essex_sandbox_record(p_ref uuid,p_pence integer,p_checkout text,p_status text) returns text language sql security definer set search_path='' as $$
 update essex_checkout.sandbox_attempts set checkout_id=p_checkout,status=case when status in ('PAID','EXPIRED') then status else p_status end
 where id=p_ref and pence=p_pence and (checkout_id is null or checkout_id=p_checkout) returning status
$$;
create function public.essex_sandbox_pending() returns table(id uuid,checkout_id text) language sql security definer set search_path='' as $$
 select id,checkout_id from essex_checkout.sandbox_attempts where status in ('PENDING','FAILED') and created_at>now()-interval '2 days' order by created_at limit 20
$$;
revoke all on function public.essex_sandbox_create(integer),public.essex_sandbox_record(uuid,integer,text,text),public.essex_sandbox_pending() from public,anon,authenticated;
grant execute on function public.essex_sandbox_create(integer),public.essex_sandbox_record(uuid,integer,text,text),public.essex_sandbox_pending() to service_role;

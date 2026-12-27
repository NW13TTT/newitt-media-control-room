
create schema if not exists essex_checkout;
revoke all on schema essex_checkout from public, anon, authenticated;
create table essex_checkout.holds (
 id uuid primary key default gen_random_uuid(),
 event_id uuid not null references public.event_booking_settings(event_content_id),
 quantity integer not null check (quantity between 1 and 10),
 payment_type text not null check (payment_type in ('deposit','full')),
 amount_pence integer generated always as (quantity * case payment_type when 'deposit' then 2000 else 6000 end) stored,
 customer jsonb not null,
 checkout_id text unique,
 state text not null default 'pending' check (state in ('pending','paid','failed','cancelled')),
 created_at timestamptz not null default now()
);
alter table essex_checkout.holds enable row level security;
create index on essex_checkout.holds(event_id) where state='pending';
create function public.essex_reserve(p_event uuid,p_quantity integer,p_type text,p_customer jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare s public.event_booking_settings%rowtype; h essex_checkout.holds%rowtype; used bigint;
begin
 select * into s from public.event_booking_settings where event_content_id=p_event
 and tenant_id='46257e26-0079-4241-8100-5feb8a51b053' and website_id='651ef99c-2169-48d4-8c54-cf9223d856f0' for update;
 if not found or not exists(select 1 from public.website_content w where w.id=p_event and w.tenant_id=s.tenant_id and w.website_id=s.website_id and w.content_status='PUBLISHED' and lower(coalesce(w.content->>'recordType',w.content->>'section',w.content->>'category','')) in ('event','events') and w.content->>'date'>=(now() at time zone 'Europe/London')::date::text) then
  raise exception using errcode='P0001',message='Event is not available for booking';
 end if;
 select coalesce((select sum(attendee_count) from public.event_bookings where event_content_id=p_event and tenant_id=s.tenant_id and status='CONFIRMED'),0)
 +coalesce((select sum(quantity) from essex_checkout.holds where event_id=p_event and state='pending'),0) into used;
 if p_quantity is null or p_quantity not between 1 and 10 or used+p_quantity>s.capacity then
  raise exception using errcode='23514',message='Not enough tickets available';
 end if;
 insert into essex_checkout.holds(event_id,quantity,payment_type,customer) values(p_event,p_quantity,p_type,p_customer) returning * into h;
 return jsonb_build_object('id',h.id,'amount_pence',h.amount_pence);
end $$;
revoke all on function public.essex_reserve(uuid,integer,text,jsonb) from public,anon,authenticated;
grant execute on function public.essex_reserve(uuid,integer,text,jsonb) to service_role;
create function essex_checkout.guard_capacity() returns trigger language plpgsql security definer set search_path='' as $$
declare cap integer; held bigint; booked bigint;
begin
 if new.tenant_id <> '46257e26-0079-4241-8100-5feb8a51b053' or new.website_id <> '651ef99c-2169-48d4-8c54-cf9223d856f0' then return new; end if;
 select coalesce(sum(quantity),0) into held from essex_checkout.holds where event_id=new.event_content_id and state='pending';
 if held=0 then return new; end if;
 if tg_table_name='event_bookings' then
  if new.status <> 'CONFIRMED' then return new; end if;
  select capacity into cap from public.event_booking_settings where event_content_id=new.event_content_id for update;
  select coalesce(sum(quantity),0) into held from essex_checkout.holds where event_id=new.event_content_id and state='pending';
  select coalesce(sum(attendee_count),0) into booked from public.event_bookings where event_content_id=new.event_content_id and status='CONFIRMED' and id<>new.id;
  booked:=booked+new.attendee_count;
 else
  cap:=new.capacity;
  select coalesce(sum(attendee_count),0) into booked from public.event_bookings where event_content_id=new.event_content_id and status='CONFIRMED';
 end if;
 if booked+held>cap then raise exception using errcode='23514',message='Capacity includes active online ticket holds'; end if;
 return new;
end $$;
revoke all on function essex_checkout.guard_capacity() from public,anon,authenticated;
create trigger essex_online_holds_booking before insert or update on public.event_bookings for each row when (new.tenant_id='46257e26-0079-4241-8100-5feb8a51b053' and new.website_id='651ef99c-2169-48d4-8c54-cf9223d856f0') execute function essex_checkout.guard_capacity();
create trigger essex_online_holds_capacity before update of capacity on public.event_booking_settings for each row when (new.tenant_id='46257e26-0079-4241-8100-5feb8a51b053' and new.website_id='651ef99c-2169-48d4-8c54-cf9223d856f0') execute function essex_checkout.guard_capacity();

create table public.event_booking_settings (
  event_content_id uuid primary key references public.website_content(id) on delete restrict,
  tenant_id uuid not null references public.customer_accounts(id) on delete restrict,
  website_id uuid not null references public.websites(id) on delete restrict,
  capacity integer not null check (capacity > 0),
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  constraint event_booking_settings_event_scope_unique
    unique (event_content_id, tenant_id, website_id)
);

create table public.event_bookings (
  id uuid primary key default gen_random_uuid(),
  event_content_id uuid not null,
  tenant_id uuid not null references public.customer_accounts(id) on delete restrict,
  website_id uuid not null references public.websites(id) on delete restrict,
  customer_name text not null check (char_length(btrim(customer_name)) between 1 and 200),
  customer_email text check (customer_email is null or char_length(customer_email) <= 254),
  customer_telephone text check (customer_telephone is null or char_length(customer_telephone) <= 40),
  attendee_count integer not null check (attendee_count > 0),
  status text not null default 'PENDING'
    check (status in ('PENDING', 'CONFIRMED', 'CANCELLED')),
  payment_status text not null default 'UNPAID'
    check (payment_status in ('UNPAID', 'PARTIAL', 'PAID', 'REFUNDED')),
  notes text check (notes is null or char_length(notes) <= 4000),
  cancellation_reason text check (cancellation_reason is null or char_length(cancellation_reason) <= 1000),
  cancelled_at timestamptz,
  created_by uuid not null references public.profiles(id) on delete restrict,
  updated_by uuid not null references public.profiles(id) on delete restrict,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now()),
  constraint event_bookings_event_content_id_fkey
    foreign key (event_content_id)
    references public.website_content(id)
    on delete restrict,
  constraint event_bookings_event_scope_fk
    foreign key (event_content_id, tenant_id, website_id)
    references public.event_booking_settings(event_content_id, tenant_id, website_id)
    on delete restrict,
  constraint event_bookings_cancelled_integrity
    check ((status = 'CANCELLED') = (cancelled_at is not null))
);

create index event_bookings_tenant_status_event_idx
  on public.event_bookings (tenant_id, status, event_content_id);

create index event_bookings_event_status_idx
  on public.event_bookings (event_content_id, status);

create trigger event_booking_settings_set_updated_at
before update on public.event_booking_settings
for each row execute function public.set_updated_at();

create trigger event_bookings_set_updated_at
before update on public.event_bookings
for each row execute function public.set_updated_at();

create or replace function public.validate_bookable_event_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  settings_record public.event_booking_settings%rowtype;
begin
  select *
    into settings_record
    from public.event_booking_settings
   where event_content_id = old.id;

  if settings_record.event_content_id is null then
    return new;
  end if;

  if new.tenant_id <> settings_record.tenant_id
    or new.website_id <> settings_record.website_id
    or lower(coalesce(
      new.content ->> 'recordType',
      new.content ->> 'section',
      new.content ->> 'category',
      ''
    )) not in ('event', 'events')
    or coalesce(new.content ->> 'date', '') !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception 'An event with bookings must remain a dated event on its original website';
  end if;

  perform (new.content ->> 'date')::date;
  return new;
end;
$$;

revoke all on function public.validate_bookable_event_change() from public, anon, authenticated;

create trigger validate_bookable_event_change
before update of content, tenant_id, website_id on public.website_content
for each row execute function public.validate_bookable_event_change();

alter table public.event_booking_settings enable row level security;

alter table public.event_bookings enable row level security;

create or replace function public.is_event_booking_staff()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    auth.uid() is not null
    and public.current_tenant_id() is not null
    and public.current_user_role() = 'OWNER'::public.app_role,
    false
  );
$$;

revoke all on function public.is_event_booking_staff() from public, anon, authenticated;

grant execute on function public.is_event_booking_staff() to authenticated;

create policy event_booking_settings_select_tenant
on public.event_booking_settings
for select to authenticated
using (
  tenant_id = public.current_tenant_id()
  and public.is_event_booking_staff()
  and exists (
    select 1
    from public.websites as website
    where website.id = event_booking_settings.website_id
      and website.tenant_id = public.current_tenant_id()
  )
);

create policy event_bookings_select_tenant
on public.event_bookings
for select to authenticated
using (
  tenant_id = public.current_tenant_id()
  and public.is_event_booking_staff()
  and exists (
    select 1
    from public.websites as website
    where website.id = event_bookings.website_id
      and website.tenant_id = public.current_tenant_id()
  )
);

revoke all on public.event_booking_settings from public, anon, authenticated;

revoke all on public.event_bookings from public, anon, authenticated;

grant select on public.event_booking_settings to authenticated;

grant select on public.event_bookings to authenticated;

create or replace function public._assert_staff_booking_access()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  caller_id uuid := auth.uid();
  caller_tenant_id uuid := public.current_tenant_id();
begin
  if caller_id is null
    or caller_tenant_id is null
    or not public.is_event_booking_staff() then
    raise exception 'An authorized tenant staff account is required'
      using errcode = '42501';
  end if;
  return caller_tenant_id;
end;
$$;

revoke all on function public._assert_staff_booking_access() from public, anon, authenticated;

create or replace function public.set_event_booking_capacity(
  requested_event_content_id uuid,
  requested_capacity integer
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_tenant_id uuid := public._assert_staff_booking_access();
  event_record public.website_content%rowtype;
  current_capacity integer;
  reserved_places bigint;
begin
  if requested_capacity is null or requested_capacity < 1 then
    raise exception 'Event capacity must be at least one';
  end if;

  select *
    into event_record
    from public.website_content
   where id = requested_event_content_id
     and tenant_id = caller_tenant_id
     and content_status = 'PUBLISHED'
     and lower(coalesce(content ->> 'recordType', content ->> 'section', content ->> 'category', ''))
       in ('event', 'events')
   for share;

  if event_record.id is null
    or coalesce(event_record.content ->> 'date', '') !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception 'A published dated event in this tenant is required';
  end if;
  perform (event_record.content ->> 'date')::date;

  insert into public.event_booking_settings (
    event_content_id, tenant_id, website_id, capacity
  ) values (
    event_record.id, caller_tenant_id, event_record.website_id, requested_capacity
  )
  on conflict (event_content_id) do nothing;

  select capacity
    into current_capacity
    from public.event_booking_settings
   where event_content_id = requested_event_content_id
     and tenant_id = caller_tenant_id
   for update;

  if current_capacity is null then
    raise exception 'Event booking capacity is unavailable';
  end if;

  select coalesce(sum(attendee_count), 0)
    into reserved_places
    from public.event_bookings
   where event_content_id = requested_event_content_id
     and tenant_id = caller_tenant_id
     and status = 'CONFIRMED';

  if requested_capacity < reserved_places then
    raise exception 'Capacity cannot be lower than confirmed attendees';
  end if;

  update public.event_booking_settings
     set capacity = requested_capacity
   where event_content_id = requested_event_content_id
     and tenant_id = caller_tenant_id;

  return requested_capacity;
end;
$$;

create or replace function public.save_event_booking(
  requested_booking_id uuid,
  requested_event_content_id uuid,
  requested_customer_name text,
  requested_customer_email text,
  requested_customer_telephone text,
  requested_attendee_count integer,
  requested_status text,
  requested_payment_status text,
  requested_notes text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := auth.uid();
  caller_tenant_id uuid := public._assert_staff_booking_access();
  event_record public.website_content%rowtype;
  settings_record public.event_booking_settings%rowtype;
  existing_record public.event_bookings%rowtype;
  reserved_places bigint;
  booking_id uuid;
begin
  if requested_customer_name is null
    or char_length(btrim(requested_customer_name)) not between 1 and 200
    or requested_customer_email is not null and char_length(requested_customer_email) > 254
    or requested_customer_telephone is not null and char_length(requested_customer_telephone) > 40
    or requested_attendee_count is null or requested_attendee_count < 1
    or requested_notes is not null and char_length(requested_notes) > 4000
    or requested_status is null
    or requested_status not in ('PENDING', 'CONFIRMED')
    or requested_payment_status is null
    or requested_payment_status not in ('UNPAID', 'PARTIAL', 'PAID', 'REFUNDED') then
    raise exception 'Booking details are invalid';
  end if;

  select *
    into settings_record
    from public.event_booking_settings
   where event_content_id = requested_event_content_id
     and tenant_id = caller_tenant_id
   for update;

  if settings_record.event_content_id is null then
    raise exception 'Configure capacity for this event before adding bookings';
  end if;

  select *
    into event_record
    from public.website_content
   where id = requested_event_content_id
     and tenant_id = caller_tenant_id
     and website_id = settings_record.website_id
     and content_status = 'PUBLISHED'
     and lower(coalesce(content ->> 'recordType', content ->> 'section', content ->> 'category', ''))
       in ('event', 'events');

  if event_record.id is null
    or coalesce(event_record.content ->> 'date', '') !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception 'A published dated event in this tenant is required';
  end if;
  perform (event_record.content ->> 'date')::date;

  if requested_booking_id is not null then
    select *
      into existing_record
      from public.event_bookings
     where id = requested_booking_id
       and tenant_id = caller_tenant_id
     for update;
    if existing_record.id is null
      or existing_record.status = 'CANCELLED'
      or existing_record.event_content_id <> requested_event_content_id then
      raise exception 'Booking cannot be edited';
    end if;
  end if;

  if requested_status = 'CONFIRMED' then
    select coalesce(sum(attendee_count), 0)
      into reserved_places
      from public.event_bookings
     where event_content_id = requested_event_content_id
       and tenant_id = caller_tenant_id
       and status = 'CONFIRMED'
       and (requested_booking_id is null or id <> requested_booking_id);

    if reserved_places + requested_attendee_count > settings_record.capacity then
      raise exception 'Not enough remaining places to confirm this booking'
        using errcode = '23514';
    end if;
  end if;

  if requested_booking_id is null then
    insert into public.event_bookings (
      event_content_id, tenant_id, website_id,
      customer_name, customer_email, customer_telephone, attendee_count,
      status, payment_status, notes, created_by, updated_by
    ) values (
      settings_record.event_content_id, caller_tenant_id, settings_record.website_id,
      btrim(requested_customer_name),
      nullif(btrim(coalesce(requested_customer_email, '')), ''),
      nullif(btrim(coalesce(requested_customer_telephone, '')), ''),
      requested_attendee_count, requested_status, requested_payment_status,
      nullif(btrim(coalesce(requested_notes, '')), ''), caller_id, caller_id
    )
    returning id into booking_id;
  else
    update public.event_bookings
       set customer_name = btrim(requested_customer_name),
           customer_email = nullif(btrim(coalesce(requested_customer_email, '')), ''),
           customer_telephone = nullif(btrim(coalesce(requested_customer_telephone, '')), ''),
           attendee_count = requested_attendee_count,
           status = requested_status,
           payment_status = requested_payment_status,
           notes = nullif(btrim(coalesce(requested_notes, '')), ''),
           updated_by = caller_id
     where id = requested_booking_id
       and tenant_id = caller_tenant_id
    returning id into booking_id;
  end if;

  return booking_id;
end;
$$;

create or replace function public.cancel_event_booking(
  requested_booking_id uuid,
  requested_reason text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := auth.uid();
  caller_tenant_id uuid := public._assert_staff_booking_access();
  booking_record public.event_bookings%rowtype;
begin
  if requested_reason is not null and char_length(requested_reason) > 1000 then
    raise exception 'Cancellation reason is too long';
  end if;

  select *
    into booking_record
    from public.event_bookings
   where id = requested_booking_id
     and tenant_id = caller_tenant_id;

  if booking_record.id is null then
    raise exception 'Booking is unavailable';
  end if;

  perform 1
    from public.event_booking_settings
   where event_content_id = booking_record.event_content_id
     and tenant_id = caller_tenant_id
   for update;

  update public.event_bookings
     set status = 'CANCELLED',
         cancelled_at = coalesce(cancelled_at, timezone('utc', now())),
         cancellation_reason = nullif(btrim(coalesce(requested_reason, '')), ''),
         updated_by = caller_id
   where id = requested_booking_id
     and tenant_id = caller_tenant_id
     and status <> 'CANCELLED';
end;
$$;

revoke all on function public.set_event_booking_capacity(uuid, integer) from public, anon, authenticated;

revoke all on function public.save_event_booking(uuid, uuid, text, text, text, integer, text, text, text) from public, anon, authenticated;

revoke all on function public.cancel_event_booking(uuid, text) from public, anon, authenticated;

grant execute on function public.set_event_booking_capacity(uuid, integer) to authenticated;

grant execute on function public.save_event_booking(uuid, uuid, text, text, text, integer, text, text, text) to authenticated;

grant execute on function public.cancel_event_booking(uuid, text) to authenticated;

alter table public.event_bookings
 add constraint event_bookings_staff_actor_required check (
 (created_by is not null and updated_by is not null) or
 (tenant_id='46257e26-0079-4241-8100-5feb8a51b053' and website_id='651ef99c-2169-48d4-8c54-cf9223d856f0' and created_by is null)
 );
alter table public.event_bookings alter column created_by drop not null, alter column updated_by drop not null;
create function essex_checkout.require_verified_online_actor() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.created_by is null and not exists (
  select 1 from essex_checkout.holds where id=new.id and event_id=new.event_content_id and state='paid'
 ) then raise exception using errcode='23514', message='Online booking requires a verified paid checkout'; end if;
 return new;
end $$;
revoke all on function essex_checkout.require_verified_online_actor() from public,anon,authenticated;
create trigger essex_verified_online_actor before insert or update on public.event_bookings
for each row when (new.tenant_id='46257e26-0079-4241-8100-5feb8a51b053' and new.website_id='651ef99c-2169-48d4-8c54-cf9223d856f0' and new.created_by is null)
execute function essex_checkout.require_verified_online_actor();

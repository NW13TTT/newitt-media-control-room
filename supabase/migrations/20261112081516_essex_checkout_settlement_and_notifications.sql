
create table essex_checkout.mail_queue (
 hold_id uuid not null references essex_checkout.holds(id),
 audience text not null check(audience in ('customer','administrator')),
 sent_at timestamptz,
 primary key(hold_id,audience)
);
alter table essex_checkout.mail_queue enable row level security;
create function public.essex_attach_checkout(p_hold uuid,p_checkout text)
returns boolean language sql security definer set search_path='' as $$
 update essex_checkout.holds set checkout_id=p_checkout
 where id=p_hold and state='pending' and (checkout_id is null or checkout_id=p_checkout)
 returning true
$$;
create function public.essex_settle_checkout(p_checkout text,p_reference uuid,p_pence integer,p_status text)
returns text language plpgsql security definer set search_path='' as $$
declare h essex_checkout.holds%rowtype; s public.event_booking_settings%rowtype;
begin
 select * into h from essex_checkout.holds where id=p_reference and checkout_id=p_checkout and amount_pence=p_pence;
 if not found then return null; end if;
 select * into s from public.event_booking_settings where event_content_id=h.event_id for update;
 select * into h from essex_checkout.holds where id=p_reference for update;
 if h.state<>'pending' then return h.state; end if;
 if p_status='PAID' then
  update essex_checkout.holds set state='paid' where id=h.id;
  insert into public.event_bookings(id,event_content_id,tenant_id,website_id,customer_name,customer_email,customer_telephone,attendee_count,status,payment_status,notes)
  values(h.id,h.event_id,s.tenant_id,s.website_id,h.customer->>'customer_name',h.customer->>'customer_email',nullif(h.customer->>'customer_phone',''),h.quantity,'CONFIRMED',case h.payment_type when 'deposit' then 'PARTIAL' else 'PAID' end,
   case when h.customer->>'is_gift'='true' then concat('Gift for ',h.customer->>'recipient_name',E'\n',h.customer->>'recipient_email',E'\n',h.customer->>'gift_message') end);
  insert into essex_checkout.mail_queue(hold_id,audience) values (h.id,'customer'),(h.id,'administrator');
  return 'paid';
 elsif p_status in ('FAILED','EXPIRED','CANCELLED') then
  update essex_checkout.holds set state=case when p_status='FAILED' then 'failed' else 'cancelled' end where id=h.id returning * into h;
 end if;
 return h.state;
end $$;
revoke all on function public.essex_attach_checkout(uuid,text), public.essex_settle_checkout(text,uuid,integer,text) from public,anon,authenticated;
grant execute on function public.essex_attach_checkout(uuid,text), public.essex_settle_checkout(text,uuid,integer,text) to service_role;

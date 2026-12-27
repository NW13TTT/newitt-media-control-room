
create function public.essex_pending_checkouts() returns table(id uuid,checkout_id text,created_at timestamptz)
language sql security definer set search_path='' as $$
 select id,checkout_id,created_at from essex_checkout.holds where state='pending' order by created_at limit 100
$$;
create function public.essex_pending_emails() returns table(id uuid,audience text,email text,quantity integer,amount_pence integer,balance_pence integer)
language sql security definer set search_path='' as $$
 select h.id,q.audience,h.customer->>'customer_email',h.quantity,h.amount_pence,h.quantity*6000-h.amount_pence
 from essex_checkout.mail_queue q join essex_checkout.holds h on h.id=q.hold_id
 where q.sent_at is null order by h.created_at,q.audience limit 50
$$;
create function public.essex_mark_email_sent(p_hold uuid,p_audience text) returns void
language sql security definer set search_path='' as $$
 update essex_checkout.mail_queue set sent_at=now() where hold_id=p_hold and audience=p_audience and sent_at is null
$$;
revoke all on function public.essex_pending_checkouts(),public.essex_pending_emails(),public.essex_mark_email_sent(uuid,text) from public,anon,authenticated;
grant execute on function public.essex_pending_checkouts(),public.essex_pending_emails(),public.essex_mark_email_sent(uuid,text) to service_role;


do $$ declare n text; begin
 foreach n in array array['essex_sandbox_test_token','essex_checkout_maintenance_token'] loop
  if not exists(select 1 from vault.secrets where name=n) then perform vault.create_secret(replace(gen_random_uuid()::text||gen_random_uuid()::text,'-',''),n); end if;
 end loop;
end $$;
create function public.essex_verify_job_token(p_name text,p_token text) returns boolean
language sql security definer set search_path='' as $$
 select p_name in ('essex_sandbox_test_token','essex_checkout_maintenance_token') and length(p_token) between 32 and 256 and exists(
 select 1 from vault.decrypted_secrets where name=p_name and sha256(convert_to(decrypted_secret,'UTF8'))=sha256(convert_to(p_token,'UTF8')))
$$;
revoke all on function public.essex_verify_job_token(text,text) from public,anon,authenticated;
grant execute on function public.essex_verify_job_token(text,text) to service_role;

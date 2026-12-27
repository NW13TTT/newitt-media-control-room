
create extension if not exists pg_cron;
create extension if not exists pg_net;
select cron.schedule('essex-checkout-reconciliation','*/5 * * * *',$job$
 select net.http_post(
  url := 'https://bluprrtwvubrqgzuimyc.supabase.co/functions/v1/' || x.route,
  headers := jsonb_build_object('Authorization','Bearer '||v.decrypted_secret,'Content-Type','application/json'),
  body := '{}'::jsonb, timeout_milliseconds := 55000
 )
 from (values ('essex_checkout_maintenance_token','essex-checkout-maintenance'),('essex_sandbox_test_token','essex-sumup-sandbox/reconcile')) x(secret_name,route)
 join vault.decrypted_secrets v on v.name=x.secret_name and length(v.decrypted_secret)>=32;
$job$);

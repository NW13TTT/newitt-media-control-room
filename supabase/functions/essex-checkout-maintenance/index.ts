
const env = (name: string) => Deno.env.get(name);
async function rpc(name: string, args = {}) {
 const key = env("SUPABASE_SERVICE_ROLE_KEY");
 const response = await fetch(env("SUPABASE_URL") + "/rest/v1/rpc/" + name, {
  method:"POST",headers:{apikey:key!,Authorization:"Bearer "+key,"Content-Type":"application/json"},
  body:JSON.stringify(args),signal:AbortSignal.timeout(6000)
 });
 if (!response.ok) throw new Error("database");
 return response.json();
}
Deno.serve(async request => {
 const token = env("ESSEX_MAINTENANCE_TOKEN");
 const bearer=request.headers.get("Authorization")?.match(/^Bearer ([A-Za-z0-9_-]{32,256})$/)?.[1];
 if(request.method!=="POST"||!bearer) return new Response(null,{status:404});
 try {
  if(bearer!==token&&!await rpc("essex_verify_job_token",{p_name:"essex_checkout_maintenance_token",p_token:bearer})) return new Response(null,{status:404});
 } catch {return new Response(null,{status:503});}
 const key = env("ESSEX_SUMUP_API_KEY"), merchant = env("ESSEX_SUMUP_MERCHANT_CODE") ?? "MBHEFYRS";
 let errors = 0, settled = 0, sent = 0;
 try {
  if (key) for (const hold of (await rpc("essex_pending_checkouts")).slice(0,15)) {
   try {
    const path = hold.checkout_id ? "/"+encodeURIComponent(hold.checkout_id) : "?checkout_reference="+encodeURIComponent(hold.id);
    const response = await fetch("https://api.sumup.com/v0.1/checkouts"+path,{headers:{Authorization:"Bearer "+key},signal:AbortSignal.timeout(4000)});
    if (!response.ok) { errors++; continue; }
    const result = await response.json();
    const matches = (Array.isArray(result) ? result : [result]).filter(item => item.checkout_reference===hold.id && item.currency==="GBP" && item.merchant_code===merchant && typeof item.amount==="number" && typeof item.id==="string");
    if (matches.length!==1) { errors++; continue; }
    const payment = matches[0];
    if (!hold.checkout_id && !await rpc("essex_attach_checkout",{p_hold:hold.id,p_checkout:payment.id})) { errors++; continue; }
    if (["PAID","EXPIRED"].includes(payment.status)) {
     const state = await rpc("essex_settle_checkout",{p_checkout:payment.id,p_reference:hold.id,p_pence:Math.round(payment.amount*100),p_status:payment.status});
     if (state) settled++; else errors++;
    }
   } catch { errors++; }
  }
  const mailKey = env("ESSEX_RESEND_API_KEY"), from = env("ESSEX_EMAIL_FROM"), admin = env("ESSEX_ADMIN_EMAIL");
  if (mailKey && from && admin) for (const job of (await rpc("essex_pending_emails")).slice(0,15)) {
   try {
    const response = await fetch("https://api.resend.com/emails",{
     method:"POST",headers:{Authorization:"Bearer "+mailKey,"Content-Type":"application/json","Idempotency-Key":"essex-"+job.id+"-"+job.audience},
     body:JSON.stringify({from,to:[job.audience==="customer"?job.email:admin],
      subject:job.audience==="customer"?"Essex Paranormal booking confirmed":"New Essex Paranormal booking",
      text:"Booking reference: "+job.id+"\nTickets: "+job.quantity+"\nPaid: GBP "+(job.amount_pence/100).toFixed(2)+"\nBalance: GBP "+(job.balance_pence/100).toFixed(2)}),
     signal:AbortSignal.timeout(4000)
    });
    if (!response.ok) { errors++; continue; }
    await rpc("essex_mark_email_sent",{p_hold:job.id,p_audience:job.audience}); sent++;
   } catch { errors++; }
  }
 } catch { errors++; }
 return Response.json({settled,sent,errors},{status:errors?503:200});
});
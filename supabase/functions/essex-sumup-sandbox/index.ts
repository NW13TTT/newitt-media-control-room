
const get=(key:string)=>Deno.env.get(key);
const project="https://bluprrtwvubrqgzuimyc.supabase.co";
const endpoint=project+"/functions/v1/essex-sumup-sandbox";
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
async function call(url:string,key:string,body?:object,db=false) {
 const r=await fetch(url,{method:body?"POST":"GET",headers:{Authorization:"Bearer "+key,"Content-Type":"application/json",...(db?{apikey:key}:{})},body:body?JSON.stringify(body):undefined,signal:AbortSignal.timeout(4500)});
 if(!r.ok) throw Error("upstream");
 return r.json();
}
const rpc=(name:string,body:object)=>call(project+"/rest/v1/rpc/"+name,get("SUPABASE_SERVICE_ROLE_KEY")!,body,true);
Deno.serve(async req=>{
 const action=new URL(req.url).pathname.split("/").at(-1);
 const token=get("ESSEX_SANDBOX_TEST_TOKEN");
 const isWebhook=action==="webhook";
 if(req.method!=="POST") return new Response(null,{status:404});
 if(!isWebhook){
  const bearer=req.headers.get("Authorization")?.match(/^Bearer ([A-Za-z0-9_-]{32,256})$/)?.[1];
  if(!bearer) return new Response(null,{status:404});
  try {
   if(bearer!==token && !await rpc("essex_verify_job_token",{p_name:"essex_sandbox_test_token",p_token:bearer})) return new Response(null,{status:404});
  } catch {return new Response(null,{status:503});}
 }
 const key=get("ESSEX_SUMUP_SANDBOX_API_KEY"),merchant=get("ESSEX_SUMUP_SANDBOX_MERCHANT_CODE");
 if(!key||!merchant||merchant.trim().toUpperCase()==="MBHEFYRS") return new Response(null,{status:503});
 const base="https://api.sumup.com/v0.1/checkouts";
 const record=async (checkout:any,ref:string,knownId?:string)=>{
  if(!uuid.test(ref)||checkout.checkout_reference!==ref||!uuid.test(checkout.id)||(knownId&&checkout.id!==knownId)||checkout.merchant_code!==merchant||checkout.currency!=="GBP"||typeof checkout.amount!=="number"||!["PENDING","PAID","FAILED","EXPIRED"].includes(checkout.status)) throw Error("mismatch");
  return rpc("essex_sandbox_record",{p_ref:ref,p_checkout:checkout.id,p_pence:Math.round(checkout.amount*100),p_status:checkout.status});
 };
 try {
  if(action==="reconcile"){
   let checked=0,errors=0;
   for(const row of (await rpc("essex_sandbox_pending",{})).slice(0,10)){
    try {
     const result=await call(base+(row.checkout_id?"/"+encodeURIComponent(row.checkout_id):"?checkout_reference="+encodeURIComponent(row.id)),key);
     const matches=(Array.isArray(result)?result:[result]).filter(x=>x.checkout_reference===row.id);
     if(matches.length===1&&await record(matches[0],row.id,row.checkout_id??undefined)) checked++; else errors++;
    } catch {errors++;}
   }
   return Response.json({checked,errors},{status:errors?503:200});
  }
  const input=await req.json();
  if(isWebhook){
   if(input.event_type!=="CHECKOUT_STATUS_CHANGED") return new Response(null,{status:204});
   if(typeof input.id!=="string"||!uuid.test(input.id)) return new Response(null,{status:400});
   const checkout=await call(base+"/"+input.id,key);
   await record(checkout,checkout.checkout_reference,input.id);
   return new Response(null,{status:204});
  }
  if(action==="email-test"){
   const resend=get("ESSEX_RESEND_API_KEY"),from=get("ESSEX_EMAIL_FROM"),admin=get("ESSEX_ADMIN_EMAIL"),customer=get("ESSEX_SANDBOX_CUSTOMER_EMAIL");
   if(!resend||!from||!admin||!customer) return new Response(null,{status:503});
   if(typeof input.test_id!=="string"||!uuid.test(input.test_id)) return new Response(null,{status:400});
   for(const [audience,to] of [["customer",customer],["administrator",admin]]){
    const r=await fetch("https://api.resend.com/emails",{method:"POST",headers:{Authorization:"Bearer "+resend,"Content-Type":"application/json","Idempotency-Key":"essex-sandbox-"+input.test_id+"-"+audience},body:JSON.stringify({from,to:[to],subject:"Essex Paranormal sandbox "+audience+" email",text:"This is a sandbox notification. No live booking or payment was made."}),signal:AbortSignal.timeout(4500)});
    if(!r.ok) throw Error("email");
   }
   return Response.json({accepted:2});
  }
  if(action!=="essex-sumup-sandbox") return new Response(null,{status:404});
  const amount=input.scenario==="failure"?11:input.scenario==="deposit"?20:input.scenario==="full"?60:0;
  if(!amount) return new Response(null,{status:400});
  const reference=await rpc("essex_sandbox_create",{p_pence:amount*100});
  const payment=await call(base,key,{merchant_code:merchant,checkout_reference:reference,amount,currency:"GBP",description:"Essex Paranormal sandbox test",hosted_checkout:{enabled:true},...(input.skip_webhook===true?{}:{return_url:endpoint+"/webhook"})});
  if(!await record(payment,reference)||new URL(payment.hosted_checkout_url).origin!=="https://checkout.sumup.com") throw Error("checkout");
  return Response.json({reference,checkoutUrl:payment.hosted_checkout_url},{headers:{"Cache-Control":"no-store"}});
 }catch{return new Response(null,{status:503});}
});
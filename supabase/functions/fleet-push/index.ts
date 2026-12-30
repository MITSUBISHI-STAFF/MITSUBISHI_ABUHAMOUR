import {duty} from "./duty.js";
import {createClient} from "npm:@supabase/supabase-js@2.120.0";
import {generateVAPIDKeys,generateRequestDetails} from "npm:web-push@4.0.0";

const url = Deno.env.get("SUPABASE_URL")!;
const db = createClient(url,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,{
  auth:{persistSession:false,autoRefreshToken:false}
});
const headers = {
  "Access-Control-Allow-Origin":"https://mitsubishi-staff.github.io",
  "Access-Control-Allow-Headers":"authorization, apikey, x-client-info, content-type",
  "Access-Control-Allow-Methods":"POST, OPTIONS",
  "Cache-Control":"no-store"
};
const reply = (data:object,status=200) => Response.json(data,{status,headers});
async function keys(){
  const current = await db.from("fm_push_keys").select("pair").eq("id",1).maybeSingle().throwOnError();
  if(current.data) return current.data.pair;
  await db.from("fm_push_keys").upsert({id:1,pair:generateVAPIDKeys()},{ignoreDuplicates:true}).throwOnError();
  return (await db.from("fm_push_keys").select("pair").eq("id",1).single().throwOnError()).data.pair;
}
type Device = {endpoint:string,keys:{auth:string,p256dh:string},owner_id:string};
function allowed(endpoint:string){
  try {
    const u = new URL(endpoint);
    return endpoint.length < 1800 && u.protocol==="https:" && !u.port && !u.username && !u.password &&
      /^(fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|([a-z0-9-]+\.)*push\.apple\.com|([a-z0-9-]+\.)+notify\.windows\.com)$/.test(u.hostname);
  } catch {return false;}
}
async function deliver(device:Device,kind:string,pair:object){
  if(!allowed(device.endpoint)) return false;
  // Only a category is sent. Staff details stay behind sign-in.
  const details = generateRequestDetails(device,JSON.stringify({kind}),{
    TTL:kind.startsWith("lube")?14400:86400,urgency:"normal",vapidDetails:{...pair,subject:"https://mitsubishi-staff.github.io/MITSUBISHI_ABUHAMOUR/"}
  });
  const result = await fetch(device.endpoint,{
    method:"POST",headers:details.headers,body:details.body,redirect:"error",signal:AbortSignal.timeout(8000)
  });
  await result.body?.cancel();
  if(result.status===404 || result.status===410){
    await db.from("fm_push_devices").delete().eq("endpoint",device.endpoint).eq("owner_id",device.owner_id);
  }
  return result.ok;
}
Deno.serve(async req=>{
  if(req.method==="OPTIONS")return new Response(null,{headers});
  if(req.method!=="POST")return reply({},405);
  try{
    const body=await req.json();
    if(body.ticket && /^[0-9a-f-]{36}$/.test(body.ticket)){
      // Only the trigger knows this one-time random ID. Never accept client-supplied recipients.
      const {data:job}=await db.from("fm_push_jobs").delete().eq("id",body.ticket)
        .gt("created_at",new Date(Date.now()-3600000).toISOString()).select("recipients").maybeSingle().throwOnError();
      if(!job)return reply({},403);
      const pair=await keys();
      const {data:devices}=await db.from("fm_push_devices").select("*").throwOnError();
      const tasks=[];
      let recipients=job.recipients;
      const task=recipients[0];
      if(task?.kind==="duty"){
        const assignments=duty(task.schedule,task.date);
        recipients=assignments.flatMap(({id,slot}:{id:string,slot:string})=>
          task.users.filter((u:{id:string})=>u.id===id).map(({owner}:{owner:string})=>({
            owner, kind:"lube-"+(task.tomorrow?"tomorrow":"today")+"-"+slot
          })));
      }
      for(const {owner,kind} of recipients){
        for(const device of devices)if(device.owner_id===owner)tasks.push(deliver(device,kind,pair));
      }
      const results=await Promise.allSettled(tasks);
      const failed=results.filter(r=>r.status==="rejected"||!r.value).length;
      if(failed)console.warn("Undelivered notifications",failed);
      return reply({sent:tasks.length-failed,failed});
    }
    const auth=req.headers.get("authorization");
    if(!auth?.startsWith("Bearer "))return reply({},401);
    const {data:{user},error}=await db.auth.getUser(auth.slice(7));
    if(error||!user||!["mechanic","supervisor"].includes(user.app_metadata.role))return reply({},403);
    const subscription=body.subscription;
    if(body.action==="config"){
      const pair=await keys();
      const active=subscription?.endpoint && (await db.from("fm_push_devices").select("owner_id")
        .eq("owner_id",user.id).eq("endpoint",subscription.endpoint).maybeSingle().throwOnError()).data;
      return reply({publicKey:pair.publicKey,active:!!active});
    }
    if(!allowed(subscription?.endpoint))return reply({},400);
    const device={endpoint:subscription.endpoint,keys:subscription.keys,owner_id:user.id};
    if(body.action==="disable"){
      await db.from("fm_push_devices").delete().eq("owner_id",user.id).eq("endpoint",device.endpoint).throwOnError();
      return reply({ok:true});
    }
    if(body.action!=="enable" || !/^[\w-]{87}$/.test(device.keys?.p256dh) ||
        !/^[\w-]{22}$/.test(device.keys?.auth))return reply({},400);
    const pair=await keys();
    if(!await deliver(device,"test",pair))return reply({},502);
    await db.from("fm_push_devices").upsert(device,{onConflict:"endpoint"}).throwOnError();
    return reply({ok:true});
  }catch{return reply({error:"Push service unavailable"},503);}
});

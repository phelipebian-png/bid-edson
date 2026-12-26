// Edge Function: recebe o webhook de INSERT em public.notificacoes e envia Web Push
// para todos os aparelhos inscritos (menos quem fez a ação).
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const ETAPAS = ["Documentação","ANP","CETEM","Aferição Tacógrafo (VDO)","Implementação","Check list Oficina","Adesivamento - Funilaria","Borracharia","Inst. Sensor Maneco","Inst. Sensor Tanque","Lavador/Lubrificação","Instalação Rastreador","Concessionária","Encurtamento de chassis","Pintura","Vistoria de coloração","Liberação","Trava Anti-Furto"];
// CONFERIR: a lista acima deve ser igual à const ETAPAS do index.html.

webpush.setVapidDetails(Deno.env.get("VAPID_SUBJECT")!, Deno.env.get("VAPID_PUBLIC")!, Deno.env.get("VAPID_PRIVATE")!);
const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

Deno.serve(async (req) => {
  const { record: n } = await req.json();
  if (!n) return new Response("sem registro", { status: 400 });
  const e = ETAPAS[n.etapa] ?? "etapa";
  const txt = n.tipo === "abriu" ? `abriu ${e}` : n.tipo === "fechou" ? `fechou ${e}`
    : `movido para ${n.destino === "p" ? "Pátio matriz" : "aguardando " + (ETAPAS[+n.destino] ?? "outra etapa")}`;
  const payload = JSON.stringify({ title: `Frota ${n.frota ?? ""}`, body: txt, tag: `bid-${n.veiculo_id}`, id: n.id });
  const { data: subs } = await sb.from("push_subs").select("endpoint,sub,email");
  let ok = 0;
  await Promise.all((subs ?? []).filter((s) => s.email !== n.autor_email).map(async (s) => {
    try { await webpush.sendNotification(s.sub, payload); ok++; }
    catch (err) { if ([404, 410].includes(err.statusCode)) await sb.from("push_subs").delete().eq("endpoint", s.endpoint); }
  }));
  return new Response(JSON.stringify({ enviados: ok }), { headers: { "Content-Type": "application/json" } });
});

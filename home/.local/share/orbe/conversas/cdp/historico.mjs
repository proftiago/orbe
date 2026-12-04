// uso: node historico.mjs <cid> <desde AAAA-MM-DD> <saida.json>
import fs from "fs"; import {conectar} from "./lib.mjs";
const [cid, desde, out] = process.argv.slice(2);
const s = await conectar(cid);
const r = await s.ev(`(async()=>{const C=require("WAWebCollections");const M=require("WAWebChatLoadMessages");const chat=C.Chat.get("${cid}");
const lim=new Date("${desde}T00:00:00").getTime()/1000;let prev=-1,loops=0;
while(loops<200){const a=chat.msgs.getModelsArray();if(!a.length||a[0].t<lim||a.length===prev)break;prev=a.length;loops++;try{await M.loadEarlierMsgs({chat})}catch(e){return "erro "+e.message}}
const a=chat.msgs.getModelsArray();
return {loops,primeira:new Date(a[0].t*1000).toISOString(),msgs:a.filter(m=>m.t>=lim).map(m=>({t:m.t,d:new Date(m.t*1000).toLocaleString("pt-BR",{timeZone:"America/Sao_Paulo"}),eu:m.id.fromMe,tipo:m.type,txt:(m.type=="chat"?m.body:(m.caption||m.filename||""))||""}))}})()`);
if (typeof r === "string") { console.log(r); process.exit(1); }
fs.writeFileSync(out, JSON.stringify(r.msgs, null, 1));
console.log("loops", r.loops, "| mais antiga carregada", r.primeira, "| msgs no período", r.msgs.length);
s.ws.close();

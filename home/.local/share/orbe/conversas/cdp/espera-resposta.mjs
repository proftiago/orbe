// uso: node espera-resposta.mjs <cid> <desde (epoch s)>  → imprime as mensagens DELE depois de <desde> e sai 0; sai 3 se ainda não há
import {conectar} from "./lib.mjs";
const [cid, desde] = process.argv.slice(2);
const s = await conectar(cid);
const r = await s.ev(`(()=>{const c=require("WAWebCollections").Chat.get("${cid}");return c.msgs.getModelsArray().filter(m=>!m.id.fromMe&&m.t>${+desde}).map(m=>({d:new Date(m.t*1000).toLocaleString("pt-BR",{timeZone:"America/Sao_Paulo"}),tipo:m.type,txt:(m.type=="chat"?m.body:(m.caption||""))||""}))})()`);
s.ws.close();
if (Array.isArray(r) && r.length) { console.log(JSON.stringify(r)); process.exit(0); }
process.exit(3);

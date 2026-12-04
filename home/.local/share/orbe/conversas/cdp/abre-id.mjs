// uso: node abre-id.mjs <cid>  → abre a conversa PELO ID (Cmd.openChatBottom({chat})) e confere. Mais seguro que abre.mjs
// (a busca pelo nome chegou a abrir a conversa de outra pessoa quando a lista se reorganizou)
import {conectar, sleep} from "./lib.mjs";
const [cid] = process.argv.slice(2);
const s = await conectar(cid);
const r = await s.ev(`(async()=>{const C=require("WAWebCollections");const {Cmd}=require("WAWebCmd");const c=C.Chat.get("${cid}");
  await Cmd.openChatBottom({chat:c});await new Promise(r=>setTimeout(r,1500));const a=C.Chat.getActive();return {ativo:a&&a.id._serialized,titulo:a&&a.formattedTitle}})()`);
console.log(r && r.ativo === "${cid}".replace("${cid}", cid) ? "aberta: " + r.titulo : "NÃO abriu a conversa certa: " + JSON.stringify(r));
s.ws.close();

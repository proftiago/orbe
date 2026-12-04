// uso: node so-enter.mjs <cid> <arquivo com o texto esperado>  → confere a caixa e aperta Enter (não digita nada)
import fs from "fs"; import {conectar, sleep} from "./lib.mjs";
const [cid, file] = process.argv.slice(2);
const esperado = fs.readFileSync(file, "utf8").trim();
const s = await conectar(cid);
const ativo = await s.ev(`require("WAWebCollections").Chat.getActive()?.id?._serialized`);
if (ativo !== cid) { console.log("conversa errada aberta:", ativo); process.exit(1); }
const caixa = await s.ev(`document.querySelector('footer [contenteditable="true"]').innerText`);
if (caixa.replace(/\n+/g, "\n").trim() !== esperado) { console.log("TEXTO DIFERENTE — não enviei:", JSON.stringify(caixa)); process.exit(1); }
await s.ev(`document.querySelector('footer [contenteditable="true"]').focus()`);
await s.key("Enter", "Enter", 13); await sleep(3000);
console.log("última:", JSON.stringify(await s.ev(`(()=>{const m=require("WAWebCollections").Chat.get("${cid}").msgs.last();return {eu:m.id.fromMe,ack:m.ack,body:m.body}})()`)));
s.ws.close();

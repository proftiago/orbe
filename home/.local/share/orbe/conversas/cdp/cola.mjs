import fs from "fs"; import {conectar, sleep} from "/home/tiago/.local/share/orbe/conversas/cdp/lib.mjs";
const [cid, file] = process.argv.slice(2);
const txt = fs.readFileSync(file,"utf8").replace(/\n$/,"");
const s = await conectar(cid);
const ativo = await s.ev(`require("WAWebCollections").Chat.getActive()?.id?._serialized`);
if (ativo !== cid) { console.log("conversa errada:", ativo); process.exit(1); }
await s.ev(`document.querySelector('footer [contenteditable="true"]').focus()`);
await s.key("a","KeyA",65,2); await s.key("Delete","Delete",46); await sleep(400);
console.log("vazia:", JSON.stringify(await s.ev(`document.querySelector('footer [contenteditable="true"]').innerText`)));
await s.ev(`(()=>{const el=document.querySelector('footer [contenteditable="true"]');const dt=new DataTransfer();dt.setData("text/plain",${JSON.stringify(txt)});el.dispatchEvent(new ClipboardEvent("paste",{clipboardData:dt,bubbles:true,cancelable:true}))})()`);
await sleep(800);
console.log("na caixa:", JSON.stringify(await s.ev(`document.querySelector('footer [contenteditable="true"]').innerText`)));
s.ws.close();

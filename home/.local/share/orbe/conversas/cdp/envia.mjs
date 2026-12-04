import fs from "fs"; import {conectar, sleep} from "./lib.mjs";
const [cid, file] = process.argv.slice(2);
const linhas = fs.readFileSync(file,"utf8").replace(/\n$/,"").split("\n");
const s = await conectar(cid);
const ativo = await s.ev(`require("WAWebCollections").Chat.getActive()?.id?._serialized`);
if (ativo !== cid) { console.log("conversa errada aberta:", ativo); process.exit(1); }
await s.ev(`document.querySelector('footer [contenteditable="true"]').focus()`);
for (const [i, ln] of linhas.entries()) { if (i) await s.key("Enter","Enter",13,8); if (ln) await s.cmd("Input.insertText",{text:ln}); }
await sleep(600);
const caixa = await s.ev(`document.querySelector('footer [contenteditable="true"]').innerText`);
const esperado = linhas.join("\n");
console.log("na caixa:", JSON.stringify(caixa));
if (caixa.replace(/\n+/g,"\n").trim() !== esperado.trim()) { console.log("TEXTO DIFERENTE — não enviei"); process.exit(1); }
if (process.env.ENVIAR=="1") { await s.key("Enter","Enter",13); await sleep(3000);
  console.log("última:", JSON.stringify(await s.ev(`(()=>{const m=require("WAWebCollections").Chat.get("${cid}").msgs.last();return {eu:m.id.fromMe,ack:m.ack,body:m.body}})()`))); }
s.ws.close();

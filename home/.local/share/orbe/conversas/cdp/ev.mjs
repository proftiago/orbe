// uso: node ev.mjs <índice da aba whatsapp 1..3 | all> <arquivo.js>
import fs from "fs";
const [sel, file] = process.argv.slice(2);
const expr = fs.readFileSync(file, "utf8");
const l = await (await fetch("http://127.0.0.1:9233/json")).json();
const pages = l.filter(t => t.type == "page" && t.url.includes("whatsapp"));
for (const [i, t] of pages.entries()) {
  if (sel != "all" && +sel != i + 1) continue;
  const r = await new Promise(res => { const ws = new WebSocket(t.webSocketDebuggerUrl);
    ws.onopen = () => ws.send(JSON.stringify({id:1, method:"Runtime.evaluate", params:{expression:expr, returnByValue:true, awaitPromise:true}}));
    ws.onmessage = e => { res(JSON.parse(e.data).result); ws.close(); }; });
  console.log(`== WhatsApp ${i+1}`); console.log(JSON.stringify(r.result?.value ?? r, null, 1));
}

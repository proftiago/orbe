export async function conectar(cid){
  const l = await (await fetch("http://127.0.0.1:9233/json")).json();
  for (const t of l.filter(t => t.type=="page" && t.url.includes("whatsapp"))) {
    const s = await sessao(t);
    if (await s.ev(`(()=>{try{return !!require("WAWebCollections").Chat.get("${cid}")}catch(e){return false}})()`)) return s;
    s.ws.close();
  }
  throw new Error("nenhuma aba tem essa conversa");
}
async function sessao(t){
  const ws = new WebSocket(t.webSocketDebuggerUrl); let id=0; const pend={};
  ws.onmessage = e => { const m=JSON.parse(e.data); if(pend[m.id]){pend[m.id](m);delete pend[m.id];} };
  await new Promise(r => ws.onopen = r);
  const cmd = (method, params={}) => new Promise(r => { pend[++id]=r; ws.send(JSON.stringify({id, method, params})); });
  const ev = async expr => { const r=(await cmd("Runtime.evaluate",{expression:expr,returnByValue:true,awaitPromise:true})).result; return r?.exceptionDetails? "EXC "+r.exceptionDetails.exception?.description?.slice(0,200) : r?.result?.value; };
  const key = async (k, code, vk, mods=0) => { for (const type of ["rawKeyDown","keyUp"]) await cmd("Input.dispatchKeyEvent",{type,key:k,code,windowsVirtualKeyCode:vk,modifiers:mods}); };
  return {ws, cmd, ev, key, target:t.id};
}
export const sleep = ms => new Promise(r=>setTimeout(r,ms));

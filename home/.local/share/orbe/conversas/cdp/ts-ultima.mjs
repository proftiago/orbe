// uso: node ts-ultima.mjs <cid>  → horário (epoch s) da minha última mensagem nessa conversa
import {conectar} from "./lib.mjs";
const s = await conectar(process.argv[2]);
console.log(await s.ev(`require("WAWebCollections").Chat.get("${process.argv[2]}").msgs.getModelsArray().filter(m=>m.id.fromMe).pop().t`));
s.ws.close();

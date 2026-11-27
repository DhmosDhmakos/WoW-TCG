"use strict";
const app = document.querySelector("#app");
const statusLine = document.querySelector("#status");
const errorLine = document.querySelector("#error");
const key = new URLSearchParams(location.hash.slice(1)).get("seat") || sessionStorage.seat;
if (key) sessionStorage.seat = key;
if (location.hash) history.replaceState(null, "", location.pathname);
const decks = {elendril:"Elendril · Alliance Hunter",warrax:"Warrax · Alliance Warrior",tazo:"Ta’zo · Horde Mage",tinkers:"Tinkers · Blaine Roberts", vanguard:"Vanguard · Anduin Lothar", sentinels:"Sentinels · Anduin Lothar"};
const verbs = {first:"Go first", second:"Go second", keep:"Keep hand", mulligan:"Mulligan", play:"Play a card", resource:"Place face down", attack:"Attack", pass:"Pass priority", protect:"Protect", decline:"Decline protection", "Abbie trigger":"Choose Abbie’s targets", "Blaine flip":"Flip Blaine", "place quest":"Place quest face up", complete:"Complete quest", "battle cry":"Battle Cry", strength:"Strength", "throw weapon":"Pay by discarding a weapon", discard:"Discard", destroy:"Destroy equipment", strike:"Strike", skip:"Skip strike", "take damage":"Take damage", "use armor":"Use armor"};
const title = s => s.replaceAll("_"," ").replace(/^./, c=>c.toUpperCase());
let setCards = [], scans = new Map();
let state, catalog, busy = false, prefix = [], focus = "", stamp = "";
function el(tag, text, cls) {
  const n = document.createElement(tag);
  if (text !== undefined) n.textContent = text;
  if (cls) n.className = cls;
  return n;
}
function button(text, fn, cls) {
  const b = el("button",text,cls);
  b.type = "button"; b.onclick = fn; return b;
}
async function api(body) {
  const res = await fetch("/api",{method:"POST",headers:{"Content-Type":"application/json","X-Seat-Key":key || ""},body:JSON.stringify(body)});
  const data = await res.json();
  if (!res.ok) throw Error(data.error || "Connection failed");
  return data;
}
function update(data) {
  const sig = JSON.stringify([data.lobby,data.match,data.revision,data.seat]);
  if (sig === stamp) return;
  stamp = sig; state = data; prefix = data.phase === "trigger_targets" && data.actor === data.seat ? ["Abbie trigger"] : []; focus = ""; render();
}
async function send(body) {
  if (busy) return;
  busy = true;
  app.inert = true;
  try { update(await api(body)); errorLine.textContent = ""; }
  catch (e) { errorLine.textContent = e.message; }
  finally { busy = false; app.inert = false; }
}
function picker(label, values, initial) {
  const wrap = el("label",label); const select = el("select");
  for (const [k,v] of Object.entries(values)) { const o=el("option",v); o.value=k; select.append(o); }
  select.setAttribute("aria-label",label); select.value=initial; wrap.append(select); return [wrap,select];
}
function setup() {
  const box = el("section",undefined,"setup");
  box.append(el("small","PRIVATE PLAYTEST"),el("h2",state.seat===0?"Set the table":"Waiting for the host"));
  if (state.seat===1) { box.append(el("p","Your board will open when the host starts a two-player match.")); return box; }
  const [modeWrap,mode]=picker("Opponent",{bot:"Practice bot",friend:"Friend with a seat link"},"bot");
  const [ownWrap,own]=picker("Your deck",decks,"warrax");
  const [oppWrap,opp]=picker("Opponent’s deck",decks,"tazo");
  box.append(modeWrap,ownWrap,oppWrap,button("Start duel",()=>send({action:"start",mode:mode.value,decks:[own.value,opp.value]}),"primary"));
  return box;
}
function info(name) {
  const c = catalog[name];
  if (name === "Warrax") return "Pay 1 and flip • Warrax has Protector this turn.";
  if (name === "Ta’zo") return "On your turn, pay 3 and flip • Deal 3 fire damage to target hero or ally.";
  const powers={"Dizdemona":"On your turn: (3), Flip Dizdemona, put X damage on her → Dizdemona deals X shadow damage to target ally.","Elendril":"(1), Flip Elendril → Ranged weapons you control have +3 ATK this turn.","Graccus":"(3), Flip Graccus → Prevent the next 3 damage that would be dealt to target hero or ally this turn.","Grennan Stormspeaker":"On your turn: (5), Flip Grennan → Grennan deals 3 nature damage to target hero or ally and heals 3 damage from a second target hero or ally.","Kayleitha":"(2), Flip Kayleitha → While Kayleitha has Stealth, prevent all combat damage that would be dealt to her this turn.","Radak Doombringer":"On your turn: (X), Flip Radak, destroy a Pet you control with cost X → Radak deals X shadow damage to target hero or ally.","Sen’zir Beastwalker":"(3), Flip Sen’zir → Put a Pet from your graveyard into your hand.","Thangal":"If you control a Bear Form: (3), Flip Thangal → Ready Thangal.","Boris Brightbeard":"On your turn, pay X and flip to heal X damage from a character.","Moonshadow":"Pay 3 and flip to shuffle your hand into your deck and draw that many cards.","Omedus the Punisher":"Pay 3 and flip to deal 7 minus hand size in shadow damage to a hero.","Litori Frostburn":"Pay 2 and flip. Target character cannot attack this turn.","Timmo Shadestep":"On your turn, pay 5 and flip to destroy an exhausted ally.","Gorebelly":"Pay 1 and flip. Your next melee strike costs 3 less this turn."};
  if (powers[name]) return powers[name];
  if (!c) return name==="Blaine Roberts" ? "Pay 2 and flip • Destroy target armor or item." : "Basic, pay 3 and flip • Allies get +1 ATK this turn. Reverse side: once per game, pay 3 for +3 hero ATK this turn.";
  const text = c.enters==="shift" ? "Enters play: one target gets +1 ATK and a different target gets −1 ATK this turn." :
    c.enters==="draw" ? "Enters play: draw a card." : c.type==="quest" ? (c.rules || "Pay "+c.cost+" to complete.") :
    c.type==="weapon" ? c.attack+" ATK • Strike "+c.strike : c.type==="armor" ? c.defense+" DEF" :
    c.effect || (c.damage ? "Deal "+c.damage+" damage to "+(name==="Requite"?"a damaged hero or ally.":"a hero or ally.") : "");
  return [title(c.type),c.type==="quest"?"":"Cost "+c.cost,c.traits,(c.keywords||[]).join(", "),text].filter(Boolean).join(" · ");
}
function objects() { return [...state.players.flatMap(p=>[...p.field,...p.weapons,...p.armor,...(p.items||[])]), ...state.attachments, ...state.links.filter(l=>l.id).map(l=>({id:l.id,name:l.label}))]; }
function label(token) {
  if (token.includes("~")) return token.split("~").map(label).join(" + ");
  if (token.includes(":")) return token.split(":").map(label).join(" → ");
  const obj = objects().find(c=>c.id===token);
  return obj ? obj.name+" · "+token : verbs[token] || token;
}
function matches(parts) {return prefix.every((v,i)=>parts[i]===v);}
function selectToken(token) {
  const next = [...prefix,token], move=next.join("|");
  if (state.moves.includes(move)) { send({action:"move",match:state.match,revision:state.revision,move}); return; }
  prefix=next; focus=""; render();
}
function inspect(token) {
  if (prefix.length && state.moves.some(m=>{const a=m.split("|");return matches(a)&&a[prefix.length]===token;})) {selectToken(token); return;}
  prefix=[]; focus=token; render();
}
function card(name,token,kicker,stats,cls="",caption="") {
  const b=button("",()=>inspect(token),"card "+cls+(focus===token?" selected":""));
  const scan = scans.get(name);
  if (scan) { const img=el("img"); img.src=scan; img.alt=""; img.loading="lazy"; b.append(img); }
  b.append(el("small",kicker),el("strong",name));
  if(caption) b.append(el("span",caption,"muted"));
  b.append(el("span",stats,"stats")); b.title=info(name); return b;
}
function zone(i) {
  const p=state.players[i], own=i===state.seat;
  const box=el("section",undefined,"zone "+(own?"":"foe"));
  const bar=el("div",undefined,"bar");
  bar.append(el("h3",own?"Your battlefield":"Opponent’s battlefield"),el("span",p.available+"/"+p.resources+" resources ready · "+p.hand+" in hand · "+p.deck+" in deck","meta"));
  box.append(bar); const row=el("div",undefined,"row");
  for (const [n,c] of p.field.entries()) {
    const type=n?"ALLY":"HERO";
    const caption = n ? c.keys.join(", ") : c.name!=="Anduin Lothar" ? (p.power?"Flipped":"Front face") : ["Front face","Strength available","Strength spent"][p.power];
    row.append(card(c.name,c.id,type+" · "+c.id,Math.max(0,c.atk)+" ATK · "+(c.hp-c.damage)+" HP",(!n?"hero ":"")+(c.ready?"":"exhausted"),[caption,c.ready?"Ready":"Exhausted"].filter(Boolean).join(" · ")));
  }
  for(const a of state.attachments.filter(a=>a.host?p.field.some(c=>c.id===a.host):a.owner===i)) row.append(card(a.name,a.id,a.host?"ATTACHMENT":"ONGOING",a.host?"On "+label(a.host):"In play"));
  for (const e of [...p.weapons,...p.armor,...(p.items||[])]) row.append(card(e.name,e.id,catalog[e.name].type.toUpperCase(),e.ready?"Ready":"Exhausted"));
  for (const q of p.quests) row.append(card(q,q,"QUEST","Face up"));
  box.append(row);
  const hidden = own ? 0 : p.hand;
  const down = p.resources-p.quests.length;
  if(hidden || down){
    const backs=el("div",undefined,"backs");
    if(hidden) backs.append(el("span","Hand × "+hidden,"back"));
    if(down) backs.append(el("span","Face-down resources × "+down,"back"));
    box.append(backs);
  }
  const details=el("details",undefined,"details"); details.append(el("summary","Graveyard ("+p.grave.length+")"),el("p",p.grave.join(" · ") || "Empty"));
  box.append(details);
  if(own && state.resources.length){ const r=el("details",undefined,"details");r.append(el("summary","Your resource identities"),el("p",state.resources.join(" · ")));box.append(r); }
  return box;
}
function hand() {
  const box=el("section",undefined,"zone hand"); box.append(el("h3","Your hand"));
  const row=el("div",undefined,"row");
  for(const n of new Set(state.hand)){
    const c=catalog[n], count=state.hand.filter(x=>x===n).length;
    row.append(card(n,n,c.type.toUpperCase()+(count>1?" ×"+count:""),c.type==="ally"?c.attack+" ATK · "+c.health+" HP":title(c.type),"","Cost "+c.cost+(c.enters?" · Triggered power":"")));
  }
  box.append(row);return box;
}
function actions() {
  const box=el("section",undefined,"panel");
  if(state.result){box.append(el("h3",state.result)); if(!state.seat) box.append(button("Set up next duel",()=>{app.replaceChildren(setup());}));return box;}
  box.append(el("small",state.actor===state.seat?"YOUR DECISION":"PRIORITY"),el("h3",state.actor===state.seat?title(state.phase):"Opponent is deciding"));
  if(state.entry_name) box.append(el("p",state.entry_name+(state.entry_target?" → "+label(state.entry_target):" · Choose a target"),"notice"));
  if(state.combat) box.append(el("p",state.combat.map(label).join(" → "),"notice"));
  if(state.pending_damage) box.append(el("p",state.pending_damage.map(([id,n])=>label(id)+" takes "+n).join(" · ")));
  if(state.chain.length){
    box.append(el("p","Chain · top last","meta"));
    for(const l of state.links){
      const counter=state.moves.find(m=>m==="play|Counterspell|"+l.id);
      box.append(counter?button("Counter "+l.label,()=>send({action:"move",match:state.match,revision:state.revision,move:counter})):el("p",l.label,"meta"));
    }
  }
  const buttons=el("div",undefined,"buttons");
  const moves=state.moves.map(m=>m.split("|"));
  if(focus) {
    const obj=objects().find(c=>c.id===focus); const name=obj?obj.name:focus;
    if(scans.has(name)) box.append(button("Enlarge card",()=>zoom(name)));
    box.append(el("h3",label(focus)),el("p",info(name),"meta"));
    const ops=new Set(moves.filter(m=>m[1]===focus).map(m=>m[0]));
    for(const op of ops) buttons.append(button(label(op),()=>{prefix=[op];selectToken(focus);}));
    buttons.append(button("All actions",()=>{focus="";render();}));
  } else {
    if(prefix.length){
      let hint=prefix.map(label).join(" → ");
      if(prefix[0]==="Abbie trigger") hint+=" · Choose the "+(prefix.length===1?"+1":"−1")+" ATK target";
      box.append(el("p",hint,"notice"));
      buttons.append(button("Back",()=>{prefix.pop();render();}));
    }
    const options=new Set(moves.filter(matches).map(m=>m[prefix.length]));
    for(const next of options) buttons.append(button(label(next),()=>selectToken(next),next==="pass"?"primary":""));
  }
  box.append(buttons);return box;
}
function render(){
  app.replaceChildren();
  if(state.lobby){statusLine.textContent="Private table";app.append(setup());return;}
  statusLine.textContent=state.mode==="bot"?"Practice · Bot opponent":"Private · Two players";
  const head=el("div",undefined,"bar tablehead");
  head.append(el("h2","Turn "+state.turn+" · "+title(state.phase)),el("span",decks[state.decks[state.seat]]+" · Seat "+(state.seat+1),"meta"));app.append(head);
  const layout=el("div",undefined,"layout"), board=el("div",undefined,"board"),rail=el("aside",undefined,"rail");
  board.append(zone(1-state.seat),zone(state.seat),hand());
  const log=el("section",undefined,"panel history");log.append(el("h3","Table log"));const list=el("ol");state.log.forEach(t=>list.append(el("li",t)));log.append(list);
  rail.append(actions(),log);layout.append(board,rail);app.append(layout);
}
async function poll(){
  if(busy)return;
  await send({action:"view"});
}
async function init(){
  try{ [catalog,setCards]=await Promise.all(["/cards.json","/set.json"].map(async url=>(await fetch(url)).json())); scans=new Map(setCards.map(c=>[c.name,c.image]));await poll();setInterval(poll,1100); }
  catch(e){ errorLine.textContent=e.message; }
}
function modal(titleText){
  const d=el("dialog"),head=el("div",undefined,"bar");
  head.append(el("h2",titleText),button("Close",()=>d.close()));
  d.append(head);document.body.append(d);d.onclose=()=>d.remove();d.showModal();return d;
}
function zoom(name){
  const d=modal(name),img=el("img");img.src=scans.get(name);img.alt=name;img.className="largeScan";d.append(img);
}
function checklist(){
  const d=modal("Heroes of Azeroth"), search=el("input"), results=el("div");
  search.placeholder="Find by name or collector number";search.setAttribute("aria-label",search.placeholder);
  d.append(el("p",setCards.length+" printings · "+setCards.filter(c=>c.playable).length+" playable · "+setCards.filter(c=>c.image).length+" scans"),search,results);
  function filter(){
    results.replaceChildren();
    for(const c of setCards.filter(c=>(c.number+" "+c.name).toLowerCase().includes(search.value.toLowerCase()))){
      const row=el("div",undefined,"checkrow");row.append(el("span",c.number+" · "+c.name),el("span",c.playable?"Playable":"Pending","meta"));
      if(c.image)row.append(button("View",()=>zoom(c.name)));results.append(row);
    }
  }
  search.oninput=filter;filter();
}
document.querySelector("#checklist").onclick=checklist;
init();

"use strict";
const app = document.querySelector("#app");
const statusLine = document.querySelector("#status");
const errorLine = document.querySelector("#error");
const key = new URLSearchParams(location.hash.slice(1)).get("seat") || sessionStorage.seat;
if (key) sessionStorage.seat = key;
if (location.hash) history.replaceState(null, "", location.pathname);
const decks = {grennan:"Grennan Stormspeaker · Horde Shaman",graccus:"Graccus · Alliance Paladin",elendril:"Elendril · Alliance Hunter",warrax:"Warrax · Alliance Warrior",tazo:"Ta’zo · Horde Mage",moonshadow:"Moonshadow · Alliance Druid",omedus:"Omedus the Punisher · Horde Priest",timmo:"Timmo Shadestep · Alliance Rogue",radak:"Radak Doombringer · Horde Warlock"};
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
  if(data.saved_decks)syncDeckChoices(data.saved_decks);
  if (sig === stamp){
    const changed=JSON.stringify([state.friend_lobby,state.choices,state.ready,state.connected,state.tunnel])!==
      JSON.stringify([data.friend_lobby,data.choices,data.ready,data.connected,data.tunnel]);
    const multiplayerUpdate=state.friend_lobby || data.friend_lobby;
    state=data;
    if(changed && multiplayerUpdate && state.lobby && menuPage==="Play")app.querySelector(".setup")?.replaceWith(playSetup());
    if(!state.lobby)connectionStatus();
    return;
  }
  document.querySelectorAll("dialog.card-zone-window").forEach(d=>d.close());
  const old=state, rects=new Map([...app.querySelectorAll("[data-token]")].map(b=>[b.dataset.token,b.getBoundingClientRect()]));
  document.querySelectorAll("dialog.move-choice").forEach(d=>d.close());
  app.querySelectorAll(".own .hand [data-token]").forEach(b=>rects.set(b.dataset.token,b.getBoundingClientRect()));
  hidePreview(); finishDrag();
  stamp = sig; state = data; prefix = data.choice_prompt ? ["choose effect"] : data.phase === "trigger_targets" && data.actor === data.seat ? ["Abbie trigger"] : []; focus = ""; render(); if(data.players) animateChanges(old,data,rects); schedulePass();
  if(cardChoices().some(option=>option.name))openCardChoices();
}
async function send(body) {
  if (busy) return;
  busy = true;
  if(body.action!=="view") app.inert = true;
  try { update(await api(body)); errorLine.textContent = ""; }
  catch (e) { errorLine.textContent = e.message; if(body.move==="pass"){lastAuto="";setTimeout(()=>{poll();schedulePass();},1100);} }
  finally { busy = false; app.inert = false; }
}
function picker(label, values, initial) {
  const wrap = el("label",label); const select = el("select");
  for (const [k,v] of Object.entries(values)) { const o=el("option",v); o.value=k; select.append(o); }
  select.setAttribute("aria-label",label); select.value=initial; wrap.append(select); return [wrap,select];
}
function playSetup() {
  const box = el("section",undefined,"setup");
  box.append(el("small","PRIVATE PLAYTEST"),el("h2",state.seat===0?"Set the table":state.friend_lobby?"Choose your deck":"Waiting for the host"));
  if(state.seat===1 && !state.friend_lobby){
    box.append(el("p","Waiting for the host to choose multiplayer."));return box;
  }
  if(state.seat===0){
    const mode=el("fieldset",undefined,"opponent-mode");
    mode.append(el("legend","Opponent"));
    for(const [value,text] of [["bot","Practice bot"],["friend","Friend with a seat link"]]){
      const label=el("label"),radio=el("input");
      radio.type="radio";radio.name="opponent-mode";radio.checked=(value==="friend")===state.friend_lobby;
      radio.onchange=()=>send({action:value==="friend"?"host multiplayer":"practice lobby"});
      label.append(radio,text);mode.append(label);
    }
    box.append(mode);
  }
  if(state.friend_lobby){
    const seat=state.seat,other=1-seat;
    const own=deckGallery("Your deck","player",state.choices[seat]);
    own.onchange=e=>send({action:"choose deck",deck:e.target.value});
    const otherId=state.choices[other],custom=savedDecks.find(d=>d.id===otherId);
    const otherName=custom?.name || decks[otherId]?.split(" · ")[0];
    const opponent=el("section",undefined,"friend-seat"),img=el("img");
    img.src=faceImage(custom?.hero || starterHeroes[otherId]);img.alt=custom?.hero || starterHeroes[otherId];
    opponent.append(el("h3","Opponent’s deck"),img,el("strong",otherName),
      el("span",!state.connected[other]?"Waiting for connection":state.ready[other]?"Connected · Ready":"Connected · Choosing a deck"));
    const lists=el("div",undefined,"deck-matchup");lists.append(own,opponent);
    box.append(lists,button(state.ready[seat]?"Ready ✓ · Undo":"Ready",()=>send({action:"ready",deck:state.choices[seat],ready:!state.ready[seat]})));
    if(seat===0){
      const start=button("Start duel",()=>send({action:"start",mode:"friend"}),"primary");
      start.disabled=!state.ready.every(Boolean) || !state.connected.every(Boolean);box.append(start);
      const tunnel=state.tunnel;
      if(tunnel?.invite){
        box.append(button("Copy friend invite",async e=>{
          try{await navigator.clipboard.writeText(tunnel.invite);e.target.textContent="Invite copied";}
          catch{const d=modal("Copy friend invite"),field=el("input");field.value=tunnel.invite;field.readOnly=true;d.append(field);field.select();}
        }));
      }else if(tunnel){
        if(tunnel.status==="starting")box.append(el("p","Connecting to Cloudflare…"));
        else{
          if(tunnel.status!=="offline")box.append(el("p",tunnel.status));
          box.append(button("Host multiplayer online",()=>send({action:"open tunnel"})));
        }
      }
    }
    return box;
  }
  const own=deckGallery("Your deck","player",preferredDeck || "warrax");
  const opp=deckGallery("Opponent’s deck","opponent","tazo");
  const lists=el("div",undefined,"deck-matchup");lists.append(own,opp);
  box.append(lists,button("Start duel",()=>send({action:"start",mode:"bot",decks:[own.querySelector(":checked").value,opp.querySelector(":checked").value]}),"primary"));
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
  if(token==="P1" || token==="P2")return Number(token[1])-1===state.seat?"Self":"Opponent";
  if(catalog?.[token])return token;
  if(state.resource_labels?.[token])return state.resource_labels[token];
  if (token.includes("~")) return token.split("~").map(label).join(" + ");
  if (token.includes(":")) return token.split(":").map(label).join(" → ");
  const obj = objects().find(c=>c.id===token);
  return obj?.name || verbs[token] || (/^[AHEPL]\d+$/.test(token)?"Card":token);
}
function matches(parts) {return prefix.every((v,i)=>parts[i]===v);}
function moveSteps(move){
  const parts=move.split("|");
  if(parts.length===3 && ["complete","play","consume resources"].includes(parts[0]) && parts[2].includes("~"))return [...parts.slice(0,2),...parts[2].split("~")];
  if(parts.length===3 && /^(?:[AHPE]\d+|damage|heal)(?::(?:[AHPE]\d+|\d+))+$/.test(parts[2]))
    return [...parts.slice(0,2),...parts[2].split(":")];
  return parts;
}
function selectToken(token) {
  const next=[...prefix,token];
  const options=state.moves.filter(m=>next.every((v,i)=>v===moveSteps(m)[i]));
  if(!options.length)return;
  if(options.length===1 && moveSteps(options[0]).length===next.length)return submit(options[0]);
  prefix=next;focus="";render();
}
function faceImage(name,token){
  const front=scans.get(name) || ({"Anduin Lothar":"/scans/timewalkers/1.jpg","Blaine Roberts":"/scans/illidan/2.jpg"})[name];
  const owner=state.players?.find(p=>p.field[0].id===token);
  return front && owner?.power>0 ? front.replace(/\.jpg$/,"-back.jpg") : front;
}
function inspect(token) {
  if (!state.choice_prompt && prefix.length && state.moves.some(m=>{const a=moveSteps(m);return matches(a)&&a[prefix.length]===token;})) {selectToken(token); return;}
  const obj=objects().find(c=>c.id===token); const name=obj?.name||token;
  if(faceImage(name,token))zoom(name,faceImage(name,token));
}
function card(name,token,kicker,stats,cls="",caption="") {
  const b=button("",()=>inspect(token),"card "+cls+(focus===token?" selected":""));
  const scan = faceImage(name,token);
  if (scan) { b.classList.add("scan-face"); const img=el("img"); img.onerror=()=>{b.classList.remove("scan-face");img.remove();}; img.src=scan; img.draggable=false; img.alt=""; img.loading=kicker==="HERO"?"eager":"lazy"; b.append(img); }
  b.append(el("small",kicker),el("strong",name));
  if(caption) b.append(el("span",caption,"muted"));
  b.append(el("span",stats,"stats")); b.dataset.token=token;
  bindCardPreview(b,name);
  b.draggable=state.moves.some(m=>{const [op,x]=m.split("|");return x===token && ["play","resource","place quest","attack"].includes(op);});
  b.ondragstart=e=>{
    hidePreview(); drag={token,node:b,hand:!!b.closest(".hand"),revision:state.revision};
    e.dataTransfer.setData("text/plain",token);e.dataTransfer.effectAllowed="move";
    app.querySelectorAll("[data-area],[data-token]").forEach(n=>{if(dropMoves(n).length)n.classList.add("can-drop");});
  };
  b.ondragend=finishDrag;
  if(cls.includes("exhausted")) b.append(el("span","↷ Exhausted","resting"));
  return b;
}
let drag = null, preview = null, passTimer, lastAuto = "";
let auto = sessionStorage.getItem("autoPass") === "on";
const pauseLabels={combat:"Before combat",end:"End of turn",chain:"Opponent adds to chain"};
function pauseSettings(){
  return new Set((sessionStorage.getItem("pause-"+state.seat) || "").split(",").filter(Boolean));
}
function activePause(){
  const enabled=pauseSettings(),top=state.links?.at(-1);
  if(enabled.has("combat") && (state.phase==="attack" || top?.label.startsWith("attack ")))return pauseLabels.combat;
  if(enabled.has("end") && state.phase==="end")return pauseLabels.end;
  if(enabled.has("chain") && top?.owner===1-state.seat)return pauseLabels.chain;
}
function editPauses(){
  const d=modal("Pause auto-pass"),enabled=pauseSettings();
  for(const [key,label] of Object.entries(pauseLabels)){
    const row=el("label",undefined,"pause-option"),input=el("input");
    input.type="checkbox";input.checked=enabled.has(key);
    input.onchange=()=>{
      if(input.checked)enabled.add(key);else enabled.delete(key);
      sessionStorage.setItem("pause-"+state.seat,[...enabled].join(","));render();schedulePass();
    };
    row.append(input,label);d.append(row);
  }
}
function reportIssue(){
  const d=modal("Report issue"),card=el("input"),note=el("textarea");
  card.setAttribute("aria-label","Card name");card.placeholder="Card name";
  card.value=state.scenario?.card || state.links.at(-1)?.name || state.entry_name || "";
  note.setAttribute("aria-label","What happened?");note.placeholder="What happened?";
  const snapshot={turn:state.turn,phase:state.phase,seat:state.seat,priority:state.actor,revision:state.revision,
    scenario:state.scenario,chain:state.links,prompt:state.choice_prompt,selection:[...prefix],eligibleMoves:state.moves,
    combat:state.combat,log:state.log,recentActions:state.recent_actions};
  d.append(card,note,button("Download report",()=>{
    const blob=new Blob([JSON.stringify({...snapshot,card:card.value,notes:note.value},null,2)],{type:"application/json"});
    const url=URL.createObjectURL(blob),a=el("a");a.href=url;a.download="wow-playtest-turn-"+snapshot.turn+".json";a.click();
    setTimeout(()=>URL.revokeObjectURL(url),1000);d.close();
  }));
}
function schedulePass() {
  clearTimeout(passTimer);
  if (!auto || !state || state.lobby || activePause() || state.result || state.actor!==state.seat ||
      state.moves?.length!==1 || state.moves[0]!=="pass" || lastAuto===stamp) return;
  passTimer=setTimeout(()=>{
    if (busy || document.querySelector("dialog[open]")) return schedulePass();
    lastAuto=stamp;
    submit("pass");
  },550);
}
function submit(move) {
  if (state.moves.includes(move)) send({action:"move",match:state.match,revision:state.revision,move});
}
function hidePreview() { preview?.remove(); preview=null; }
function bindCardPreview(b,name,src) {
  b.addEventListener("pointerenter",e=>{if(e.pointerType==="mouse")showPreview(b,name,src);});
  b.addEventListener("pointerleave",hidePreview);
  b.addEventListener("focus",()=>showPreview(b,name,src)); b.addEventListener("blur",hidePreview);
}
function showPreview(b,name,src=faceImage(name,b.dataset.token)) {
  hidePreview();
  if (drag) return;
  preview=el("aside",undefined,"card-preview");
  if (src) {
    const img=el("img"); img.width=312;img.height=440;img.src=src; img.alt=name; preview.append(img);
  } else preview.append(el("strong",name),el("p",info(name)));
  const dialog=b.closest("dialog[open]");
  if(dialog){
    preview.classList.add("dialog-card-preview");
    dialog.append(preview);
    if(typeof preview.showPopover==="function"){
      preview.setAttribute("popover","manual");
      preview.showPopover();
    }
  }else{
    document.body.append(preview);
  }
  const r=b.getBoundingClientRect(), w=preview.offsetWidth;
  preview.style.left=Math.max(4,r.right+w+12<innerWidth?r.right+8:r.left-w-8)+"px";
  preview.style.top=Math.max(4,Math.min(r.top,innerHeight-preview.offsetHeight-4))+"px";
}
function dropMoves(dst) {
  if (!drag || !dst || dst===drag.node || drag.revision!==state.revision) return [];
  const ops=state.moves.filter(move=>{
    const [op,source,target]=move.split("|");
    if (source!==drag.token) return false;
    if (drag.hand) {
      if (dst.dataset.area==="resources") return op==="resource" || op==="place quest";
      if (dst.dataset.area==="battlefield") return op==="play";
      return op==="play" && moveSteps(move)[2]===dst.dataset.token;
    }
    return op==="attack" && target===dst.dataset.token;
  });
  return ops;
}
function destination(node) {
  const target=node.closest("[data-token]");
  if (target && !target.closest(".resources")) return target;
  return node.closest("[data-area]");
}
function finishDrag() {
  drag=null;
  app.querySelectorAll(".can-drop,.over-drop").forEach(n=>n.classList.remove("can-drop","over-drop"));
}
app.addEventListener("dragover",e=>{
  const dst=destination(e.target);
  app.querySelector(".over-drop")?.classList.remove("over-drop");
  if (dropMoves(dst).length) { e.preventDefault(); dst.classList.add("over-drop"); }
});
app.addEventListener("drop",e=>{
  const dst=destination(e.target);
  const moves=dropMoves(dst);
  finishDrag();
  if (!moves.length) return;
  e.preventDefault();
  if(moves.every(m=>m.startsWith("play|")) && moves.some(m=>moveSteps(m).length>2)){
    prefix=moveSteps(moves[0]).slice(0,2);
    if(dst.dataset.token)return selectToken(dst.dataset.token);
    render();return;
  }
  if (moves.length===1) return submit(moves[0]);
  if(questPlacement(moves))return;
  const d=modal("Choose an action"); d.classList.add("move-choice");
  for (const move of moves) d.append(button(move.split("|").map(label).join(" → "),()=>{d.close();submit(move);}));
});
function area(name,cls) {
  const a=el("section",undefined,"mat-zone "+cls);
  a.append(el("h4",name));return a;
}
function zone(i) {
  const p=state.players[i], own=i===state.seat;
  const box=el("section",undefined,"zone mat "+(own?"own":"foe")+(i===state.actor&&!state.result?" priority":""));
  box.dataset.seat=i;
  const bar=el("div",undefined,"bar mat-bar");
  bar.append(el("strong",(own?"You":"Opponent")+" · "+p.field[0].name));
  if(i===state.active && state.turn) bar.append(el("span","Turn player","turn-tag"));
  if(i===state.actor&&!state.result) bar.append(el("span","Has priority","priority-tag"));
  const hero=area("Hero","hero-zone"),field=area("Battlefield","battlefield"),resources=area("Resources","resources");
  if(own){field.dataset.area="battlefield";resources.dataset.area="resources";}
  const gear=area("Hero equipment & abilities","gear"),gearRow=el("div",undefined,"row");
  gear.append(gearRow);
  function attachments(id){return state.attachments.filter(a=>a.host===id).map(a=>card(a.name,a.id,"ATTACHMENT","On "+label(id)));}
  function stack(face,id){
    const cards=attachments(id);
    if(!cards.length)return face;
    const group=el("div",undefined,"attached-stack");
    group.append(face,...cards);return group;
  }
  const row=el("div",undefined,"row");field.append(row);
  for(const [n,c] of p.field.entries()){
    const face=card(c.name,c.id,n?"ALLY":"HERO",c.atk+" ATK · "+(c.hp-c.damage)+" HP",
      (n?"":"hero ")+(c.ready?"":"exhausted"),n?(c.sheep?"Sheep · powers disabled":c.keys.join(", ")):(p.power?"Flipped":"Front face"));
    (n?row:hero).append(n?stack(face,c.id):face);
    if(!n && p.power>0){
      const back=faceImage(c.name,c.id);
      face.classList.add("flipped-hero");
      hero.append(button("View flipped hero",()=>zoom(c.name,back),"show-reverse"));
    }
  }
  gearRow.append(...attachments(p.field[0].id));
  for(const a of state.attachments.filter(a=>!a.host && a.owner===i))
    row.append(card(a.name,a.id,"ABILITY",a.ready===false?"Exhausted":"Ongoing",a.ready===false?"exhausted":"",a.counters==null?"":a.counters+" counters"));
  for(const e of [...p.armor,...p.weapons,...p.items||[]]) gearRow.append(stack(card(e.name,e.id,catalog[e.name].type.toUpperCase(),e.ready?"Ready":"Exhausted",e.ready?"":"exhausted"),e.id));
  resources.append(el("span",p.available+" / "+p.resources+" ready","meta"));
  if(own){
    const placements=state.moves.filter(m=>m.startsWith("resource|") || m.startsWith("place quest|"));
    if(placements.length)resources.append(button("Place resource",()=>{
      const d=modal("Place a resource");d.classList.add("move-choice");
      for(const m of placements){
        const [op,name]=m.split("|");
        d.append(button(name+(op==="resource"?" · Face down":" · Face-up quest"),()=>{d.close();submit(m);}));
      }
    }));
  }
  for(const q of p.quests) resources.append(card(q,q,"QUEST","Face up"));
  if(own && state.resources.length){
    const d=el("details");d.append(el("summary","Resource identities"),el("p",state.resources.join(" · ")));resources.append(d);
  }
  const piles=el("div",undefined,"piles"), deck=area("Deck","deck"),grave=area("Graveyard","grave");
  if(p.top_card){
    deck.append(card(p.top_card,p.top_card,"TOP CARD","Face up"));
  }else if(p.deck){
    deck.append(el("span",undefined,"deck-back"));
  }
  deck.append(el("strong",p.deck+" cards","deck-count"));
  grave.append(button(p.grave.length+" cards · View",()=>openCardZones(i),"pile-button"));
  piles.append(deck,grave);
  const h=own?hand():area("Opponent’s hand","hand");
  if(!own && p.revealed_hand)for(const n of p.revealed_hand)h.append(card(n,n,"HAND","Revealed"));
  else if(!own)h.append(el("span",p.hand+" hidden cards","back"));
  box.append(bar,h,resources,hero,gear,field,piles);return box;
}
function animateChanges(old,next,oldRects) {
  if(!old?.players || old.match!==next.match || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  function travel(from,to,text){
    if(!from || !to)return;
    const chip=el("span",text,"moving-card");document.body.append(chip);
    chip.style.left=from.x+"px";chip.style.top=from.y+"px";
    chip.animate([{opacity:.9,transform:"translate(0,0)"},{opacity:.2,transform:"translate("+(to.x-from.x)+"px,"+(to.y-from.y)+"px)"}],{duration:450,easing:"ease-out"}).onfinish=()=>chip.remove();
  }
  for(const event of (next.plays||[]).filter(e=>e.revision>old.revision)){
    const mat=app.querySelector('[data-seat="'+event.seat+'"]');
    const from=(event.seat===next.seat && oldRects.get(event.name))||mat.querySelector(".hand").getBoundingClientRect();
    const to=mat.querySelector(".battlefield").getBoundingClientRect();
    const ghost=el("div",undefined,"played-card");
    if(scans.get(event.name)){const img=el("img");img.src=scans.get(event.name);img.alt="";ghost.append(img);}
    ghost.append(el("strong",event.name));document.body.append(ghost);
    const pos=(x,y,k)=>({transform:"translate("+x+"px,"+y+"px) scale("+k+")"});
    const end=pos(to.left+to.width/2-45,to.top,1);
    ghost.animate([pos(from.left,from.top,.55),{...end,offset:.68},{...end,opacity:0}],{duration:850,easing:"ease-out"}).onfinish=()=>ghost.remove();
  }
  for(const [i,p] of next.players.entries()){
    const prev=old.players[i], mat=app.querySelector('[data-seat="'+i+'"]');
    const rect=s=>mat.querySelector(s)?.getBoundingClientRect();
    if(p.deck<prev.deck && p.hand>prev.hand) travel(rect(".deck"),rect(".hand"),"Draw");
    if(p.resources>prev.resources) travel(rect(".hand"),rect(".resources"),"Resource");
    const before=[...prev.field,...prev.armor,...prev.weapons,...prev.items||[]], after=[...p.field,...p.armor,...p.weapons,...p.items||[]];
    for(const c of after) if(!before.some(b=>b.id===c.id)){
      mat.querySelector('[data-token="'+c.id+'"]')?.animate([{opacity:.25,transform:"translateY(10px)"},{opacity:1,transform:"translateY(0)"}],{duration:350});
    }
    for(const c of before) if(!after.some(a=>a.id===c.id) && p.grave.filter(n=>n===c.name).length>prev.grave.filter(n=>n===c.name).length)
      travel(oldRects.get(c.id),rect(".grave"),c.name);
  }
  if(next.combat && String(next.combat)!==String(old.combat)){
    const [a,b]=next.combat.map(id=>app.querySelector('[data-token="'+id+'"]')?.getBoundingClientRect());
    travel(a,b,"Attack");
  }
}
function hand() {
  const box=el("section",undefined,"zone hand"); box.append(el("h3","Your hand ("+state.hand.length+")"));
  const row=el("div",undefined,"row");
  for(const n of state.hand){
    const c=catalog[n];
    row.append(card(n,n,c.type.toUpperCase(),c.type==="ally"?c.attack+" ATK · "+c.health+" HP":title(c.type),"","Cost "+c.cost+(c.enters?" · Triggered power":"")));
  }
  box.append(row);return box;
}
const handOps=new Set(["play","place quest","resource","discard","effect discard","quest discard","throw weapon"]);
const heroOps=new Set(["hero power","Warrax flip","Ta’zo flip","Blaine flip","battle cry","strength"]);
function sourceNode(parts){
  const [op,x]=parts, mat=app.querySelector(".mat.own");
  if(!mat)return null;
  if(heroOps.has(op))return mat.querySelector(".hero-zone .card");
  if(op==="strike" && !x){
    const ready=state.players[state.seat].weapons.filter(w=>w.ready);
    if(ready.length!==1)return null;
    return mat.querySelector('.card[data-token="'+ready[0].id+'"]');
  }
  if(op==="use armor" && !x)return mat.querySelector('.card[data-token="'+state.players[state.seat].armor.find(a=>a.ready)?.id+'"]');
  if(!x || ["quest choice","recover pet","choose effect"].includes(op))return null;
  const zone=handOps.has(op)?mat.querySelector(".hand"):op==="complete"?mat.querySelector(".resources"):app;
  return [...zone.querySelectorAll(".card")].find(b=>b.dataset.token===x && (handOps.has(op)||op==="complete"||!b.closest(".hand,.resources")));
}
function chooseForCard(b,parts){
  const op=parts[0], start=heroOps.has(op)&&op!=="hero power"?1:2;
  prefix=parts.slice(0,start);
  if(state.moves.includes(prefix.join("|")))return submit(prefix.join("|"));
  render();
}
function boardChoice(b){
  // Named hand and quest choices can also refer to hidden zones. Only object IDs
  // uniquely identify a visible target across the table.
  return /^[A-Z]+\d+$/.test(b.dataset.token) && !b.closest(".hand,.resources");
}
function bindCards(){
  const moves=state.moves.map(moveSteps);
  const buttons=[...app.querySelectorAll(".mat .card")];
  for(const b of buttons){
    const options=prefix.length?moves.filter(m=>matches(m)&&m[prefix.length]===b.dataset.token && (!state.choice_prompt || boardChoice(b))):moves.filter(m=>sourceNode(m)===b || (handOps.has(m[0]) && b.closest(".own .hand") && b.dataset.token===m[1]));
    if(!options.length)continue;
    const ops=[...new Set(options.map(m=>m[0]))];
    b.classList.add("actionable");
    b.append(el("span",prefix.length?"Select target":ops.map(op=>({"resource":"Resource","play":"Play","place quest":"Quest","use ally":"Activate","use equipment":"Activate","hero power":"Activate"})[op]||title(op)).join(" · "),"action-badge"));
    b.onclick=()=>{
      hidePreview();
      if(prefix.length)return selectToken(b.dataset.token);
      if(ops.length===1)return chooseForCard(b,options[0]);
      if(questPlacement(options.map(parts=>parts.join("|"))))return;
      const d=modal(b.querySelector("strong").textContent); d.classList.add("move-choice");
      for(const op of ops)d.append(button(label(op),()=>{d.close();chooseForCard(b,options.find(m=>m[0]===op));}));
    };
  }
}

function markStack(focused=null){
  const links=[...(state.links || [])];
  if(state.combat){
    const [source,target]=state.combat;
    links.push({source,targets:[target]});
  }
  if(prefix[0]==="play" && prefix[1]==="Chain Lightning"){
    links.push({name:prefix[1],targets:prefix.slice(2)});
  }
  for(const node of app.querySelectorAll(".mat .card[data-token]")){
    const id=node.dataset.token;
    const source=links.some(link=>link.source===id);
    const target=links.some(link=>link.targets.includes(id));
    node.classList.toggle("chain-origin",source);
    node.classList.toggle("chain-target",target);
    node.classList.toggle("chain-focus",!!focused && (focused.source===id || focused.targets.includes(id)));
    node.querySelector(".chain-mark")?.remove();
    const marked=focused?.targets.includes(id)?focused:links.findLast(link=>link.targets.includes(id));
    if(marked){
      const step=marked.targets.indexOf(id);
      const badge=marked.name==="Chain Lightning"?String(3-step):"Target";
      node.append(el("span",badge,"chain-mark"));
    }else if(source){
      node.append(el("span","Source","chain-mark"));
    }
  }
}
function actions() {
  const box=el("section",undefined,"panel turn-controls");
  if(state.result){box.append(el("h3",state.result)); if(!state.seat) box.append(button("Rematch",()=>send({action:"rematch",match:state.match})));return box;}
  box.append(el("small",state.actor===state.seat?"YOUR DECISION":"PRIORITY"),el("h3",state.actor===state.seat?title(state.phase):"Opponent is deciding"));
  if(state.entry_name) box.append(el("p",state.entry_name+(state.entry_target?" → "+label(state.entry_target):" · Choose a target"),"notice"));
  if(state.combat) box.append(el("p",state.combat.map(label).join(" → "),"notice"));
  if(state.pending_damage) box.append(el("p",state.pending_damage.map(([id,n])=>label(id)+" takes "+n).join(" · ")));
  if(state.chain.length){
    box.append(el("p","Chain · top last","meta"));
    for(const l of state.links){
      const counter=state.moves.find(m=>m==="play|Counterspell|"+l.id);
      const row=el("div",undefined,"chain-link");row.tabIndex=0;
      if(l.id && state.links.some(link=>link.targets.includes(l.id)))row.classList.add("targeted-chain-link");
      const sourceName=l.name && (scans.has(l.name) || catalog[l.name]) ? l.name : null;
      row.append(el("strong",sourceName || l.label));
      if(sourceName)bindCardPreview(row,sourceName);
      if(l.name && l.label!==l.name)row.title=l.label;
      if(l.targets.length)row.append(el("span",l.targets.map((id,i)=>label(id)+(l.name==="Chain Lightning"?" ("+(3-i)+" damage)":"")).join(" → ")));
      if(counter)row.append(button("Counter "+l.label,()=>submit(counter)));
      row.onpointerenter=row.onfocus=()=>markStack(l);
      row.onpointerleave=row.onblur=()=>markStack();
      box.append(row);
    }
  }
  const buttons=el("div",undefined,"buttons");
  const moves=state.moves.map(moveSteps);
  if(cardChoices().some(option=>option.name)){
    buttons.append(button("Show card choices",openCardChoices,"primary"));
  }else if(state.choice_prompt){
    box.append(el("p",state.choice_prompt,"notice"));
    const shown=new Set([...app.querySelectorAll(".mat .card")].filter(boardChoice).map(b=>b.dataset.token));
    for(const move of state.moves){
      const token=move.split("|")[1];
      if(!shown.has(token))buttons.append(button(label(token),()=>submit(move)));
    }
  }else if(prefix.length){
    const candidates=moves.filter(matches);
    const tokens=candidates.map(m=>m[prefix.length]).filter(Boolean);
    const kind=tokens.every(v=>/^A\d+$/.test(v))?"an ally":tokens.every(v=>/^H\d+$/.test(v))?"a hero":tokens.every(v=>/^[AH]\d+$/.test(v))?"a hero or ally":"an option";
    const isAbbie=prefix[0]==="Abbie trigger";
    const name=isAbbie?"Abbie Whizzleblade":["use ally","invoke"].includes(prefix[0])?objects().find(c=>c.id===prefix[1])?.name:prefix[1];
    const stages={
      "Chain Lightning":["3 damage","2 damage","1 damage"],
      "Multi-Shot":["2 damage","2 damage","2 damage"],
      "Cleave":["first ally","second ally"],
      "Lie in Wait":["+1 ATK","−1 ATK"],
      "Ravenous Bite":["+3 ATK","−3 ATK"],
      "Abbie Whizzleblade":["+1 ATK","−1 ATK"],
      "Hierophant Caydiem":["1 damage","heal 1"],
      "Grennan Stormspeaker":["3 damage","heal 3"],
      "Radak Doombringer":["Pet to destroy","damage target"],
      "Sever the Cord":["ally to sacrifice","ally to destroy"],
      "Mezzik Darkspark":["ally to sacrifice","damage target"],
      "Besh’iah":["ally to sacrifice","ability to destroy"],
      "The Love Potion":["first ally to exhaust","second ally to exhaust"],
      "Battle of Darrowshire":["first ally to remove","second ally to remove","third ally to remove"]
    }[name];
    const chosen=prefix.slice(isAbbie?1:2);
    const prompt=stages
      ? name+" · Choose target "+(chosen.length+1)+" of "+stages.length+" ("+stages[chosen.length]+")"
      : prefix.map(label).join(" → ")+" · Choose "+kind;
    box.append(el("p",prompt,"notice"));
    if(stages && chosen.length)
      box.append(el("span",chosen.map((id,i)=>label(id)+" ("+stages[i]+")").join(" → "),"meta"));
    const complete=state.moves.find(m=>moveSteps(m).length===prefix.length && matches(moveSteps(m)));
    if(complete)buttons.append(button("Finish targeting",()=>submit(complete),"primary"));
    buttons.append(button("Back",()=>{prefix=prefix.length>2?prefix.slice(0,-1):[];render();}));
    for(const token of new Set(tokens)){
      if(stages || ![...app.querySelectorAll(".mat .card")].some(b=>b.dataset.token===token))
        buttons.append(button(label(token),()=>selectToken(token)));
    }
  }else{
    for(const op of new Set(moves.filter(m=>!sourceNode(m)).map(m=>m[0])))
      buttons.append(button(label(op),()=>selectToken(op),op==="pass"?"primary":""));
  }
  box.append(buttons);return box;
}
function turnTitle(){
  if(state.active==null || !state.turn)return "Match setup";
  return (state.active===state.seat?"Your turn":"Opponent’s turn")+" · "+state.turn;
}
function confirmExit(){
    const d=modal("Exit this game?");d.classList.add("leave-dialog");
    d.append(el("p","This ends the current match and returns both seats to the lobby."),
      button("Keep playing",()=>d.close()),button("Exit game",()=>{d.close();send({action:"leave",match:state.match});}));
  }
document.querySelector("#exit-game").onclick=confirmExit;
function connectionStatus(){
  statusLine.textContent=state.mode==="bot"?"Practice · Bot opponent":
    state.connected?.[1-state.seat]?"Friend connected":"Waiting for friend to reconnect";
}
function render(){
  document.querySelector("#exit-game").disabled=!!state.lobby;
  hidePreview();
  document.body.classList.toggle("in-duel",!state.lobby);
  app.replaceChildren();
  if(state.lobby){document.querySelector(".leave-dialog")?.close();statusLine.textContent="Private table";app.append(setup());return;}
  connectionStatus();
  const head=el("div",undefined,"bar tablehead");
  head.append(el("h2",turnTitle()+" · "+title(state.phase)),el("span",(state.deck_labels?.[state.seat] || decks[state.decks[state.seat]])+" · Seat "+(state.seat+1),"meta"));const toggle=button("Auto-pass "+(auto?"on":"off"),()=>{auto=!auto;sessionStorage.setItem("autoPass",auto?"on":"off");render();schedulePass();});
  toggle.setAttribute("aria-pressed",String(auto));toggle.title="Pass only when passing is your sole legal move";
  head.append(el("strong",state.result?"Match complete":state.actor===state.seat?"You have priority":"Opponent has priority"),toggle,button("Pause settings",editPauses));
  if(auto && state.actor===state.seat && activePause())head.append(el("span","Paused · "+activePause(),"notice"));
  if(state.scenario)head.append(button("Restart scenario",()=>send({action:"restart practice",match:state.match})));
  app.append(head);
  const layout=el("div",undefined,"layout"), board=el("div",undefined,"board");
  board.append(zone(1-state.seat),zone(state.seat));
  const log=el("section",undefined,"panel history");log.append(el("h3","Table log"));const list=el("ol");state.log.forEach(t=>list.append(el("li",t)));log.append(list,button("Report issue",reportIssue));
  layout.append(board,log);app.append(layout);board.children[0].after(actions());bindCards();markStack();
}
let polling=false;
async function poll(){
  if(busy || drag || polling)return;
  const previous=stamp;
  polling=true;
  try {
    const data=await api({action:"view"});
    if (!busy && !drag && previous===stamp){update(data);if(errorLine.dataset.connection){errorLine.textContent="";delete errorLine.dataset.connection;}}
  } catch(e){ errorLine.dataset.connection="1";errorLine.textContent="Reconnecting… Check that the host server and tunnel are still running. "+e.message; }
  finally {polling=false;}
}
async function init(){
  try{ [catalog,setCards]=await Promise.all(["/cards.json","/set.json"].map(async url=>(await fetch(url)).json())); scans=new Map(setCards.filter(c=>c.image).map(c=>[c.name,c.image]));
    for(const [name,card] of Object.entries(catalog))if(card.image && !scans.has(name))scans.set(name,card.image);
    for(const card of setCards)if(card.set==="outland" && card.image)scans.set(card.name,card.image);
    await poll();setInterval(poll,1100); }
  catch(e){ errorLine.textContent=e.message; }
}
function questPlacement(moves){
  const name=moves[0].split("|")[1];
  if(moves.length!==2 || !moves.includes("resource|"+name) || !moves.includes("place quest|"+name))return false;
  const d=modal(name);d.classList.add("move-choice","quest-placement");
  for(const [text,action] of [["Face up","place quest"],["Face down","resource"]]){
    d.append(button(text,()=>{d.close();submit(action+"|"+name);}));
  }
  return true;
}
function modal(titleText){
  const d=el("dialog"),head=el("div",undefined,"bar");
  head.append(el("h2",titleText),button("Close",()=>d.close()));
  function onBackdrop(e){
    const r=d.getBoundingClientRect();
    return e.target===d && (e.clientX<r.left || e.clientX>=r.right || e.clientY<r.top || e.clientY>=r.bottom);
  }
  let startedOutside=false;
  d.onpointerdown=e=>{startedOutside=e.button===0 && onBackdrop(e);};
  d.onclick=e=>{if(startedOutside && onBackdrop(e))d.close();startedOutside=false;};
  d.append(head);document.body.append(d);
  d.onclose=()=>{if(preview && d.contains(preview))hidePreview();d.remove();};
  d.showModal();return d;
}
function cardTile(name,action){
  const tile=button("",action,"card-gallery-tile");
  const src=scans.get(name);
  if(src){
    const img=el("img");img.src=src;img.alt="";img.loading="lazy";
    img.onerror=()=>img.remove();
    tile.append(img);
    bindCardPreview(tile,name,src);
  }
  tile.append(el("span",name));
  return tile;
}
function cardChoices(){
  if(!state || !["quest_choice","quest_bottom","card_choice"].includes(state.phase))return [];
  const operation=state.phase==="card_choice"?"choose effect":"quest choice";
  return state.moves.filter(move=>move.startsWith(operation+"|")).map(move=>{
    const token=move.slice(operation.length+1);
    // Some effects include the origin zone or a graveyard identity in the choice.
    const decoded=token.replace(/^(?:(?:P[12] )|(?:(?:deck|grave|P\d+) · ))/,"").replace(/ #\d+$/,"");
    const name=Object.hasOwn(catalog,token)?token:Object.hasOwn(catalog,decoded)?decoded:null;
    return {move,token,name};
  });
}
function openCardChoices(){
  if(document.querySelector(".card-choice-window[open]"))return;
  const choices=cardChoices();
  if(!choices.some(option=>option.name))return;
  const d=modal(state.quest_reward || state.choice_prompt || "Choose a card");
  d.classList.add("move-choice","card-choice-window");
  const prompt=state.phase==="quest_bottom"?"Choose which card to put on the bottom next.":
    state.quest_reward==="It’s a Secret to Everybody"?"Choose a card to put on top of your deck.":"Choose a card.";
  const grid=el("div",undefined,"card-gallery"), controls=el("div",undefined,"buttons");
  for(const {move,token,name} of choices){
    const select=()=>{d.close();submit(move);};
    if(name){
      const tile=cardTile(name,select);
      if(token!==name)tile.append(el("small",token));
      grid.append(tile);
    }else{
      controls.append(button(label(token),select));
    }
  }
  d.append(el("p",prompt),grid);
  if(controls.childElementCount)d.append(controls);
}
function openCardZones(seat){
  const player=state.players[seat];
  const d=modal(seat===state.seat?"Your card zones":"Opponent’s card zones");
  d.classList.add("card-zone-window");
  const controls=el("div",undefined,"buttons"),grid=el("div",undefined,"card-gallery");
  const zones=[["Graveyard",player.grave],["Exiled",player.exiled||[]]];
  const tabs=zones.map(([title,cards],i)=>button(title+" ("+cards.length+")",()=>show(i)));
  function show(index){
    tabs.forEach((tab,i)=>tab.setAttribute("aria-pressed",String(index===i)));
    grid.replaceChildren();
    const cards=zones[index][1];
    for(const name of cards){
      grid.append(cardTile(name,()=>{
        if(scans.get(name))zoom(name);
        else modal(name).append(el("p",info(name)));
      }));
    }
    if(!cards.length)grid.append(el("p","No cards here."));
  }
  controls.append(...tabs);d.append(controls,grid);show(0);
}
function zoom(name,src=scans.get(name)){
  hidePreview();
  const d=modal(name),img=el("img");img.src=src;img.alt=name;img.className="largeScan";d.append(img);return d;
}
let checklistRequest;
async function checklist(){
  const d=modal("Set checklist");
  const summary=el("p","Loading sets…");
  d.append(summary);
  let rows;
  try {
    checklistRequest ||= fetch("/checklist.json").then(response=>{
      if(!response.ok)throw Error("Could not load the set checklist.");
      return response.json();
    });
    rows=await checklistRequest;
  }catch(error){
    checklistRequest=undefined;
    summary.textContent=error.message;
    return;
  }
  if(!d.open)return;

  const search=el("input"),results=el("div"),set=el("select");
  search.placeholder="Find by name or collector number";
  search.setAttribute("aria-label",search.placeholder);
  set.setAttribute("aria-label","Choose set");
  const sets=new Map();
  for(const row of rows){
    if(!sets.has(row.set))sets.set(row.set,[]);
    sets.get(row.set).push(row);
  }
  for(const [id,cards] of sets)set.add(new Option(cards[0].title,id));
  if(sets.has("azeroth"))set.value="azeroth";
  d.insertBefore(set,summary);
  d.append(search,results);
  function filter(){
    const cards=sets.get(set.value)||[];
    const playable=cards.filter(card=>card.playable).length;
    summary.textContent=playable+" of "+cards.length+" playable · "+(cards.length-playable)+" pending";
    const query=search.value.trim().toLowerCase();
    const matches=cards.filter(card=>(card.number+" "+card.name).toLowerCase().includes(query));
    results.replaceChildren();
    for(const card of matches){
      const row=el("div",undefined,"checkrow");
      row.append(el("span",card.number+" · "+card.name),el("span",card.playable?"Playable":"Pending","meta"));
      if(card.image)row.append(button("View",()=>zoom(card.name,card.image)));
      results.append(row);
    }
    if(!matches.length)results.append(el("p","No matching cards."));
  }
  set.onchange=filter;search.oninput=filter;filter();
}
document.querySelector("#checklist").onclick=checklist;
init();

"use strict";
let menuPage="Play", savedDecks=[], preferredDeck="", editorData, editorRequest, editorGeneration=0;
let draft, listMode="Pictures", query="", typeFilter="", costFilter="", setFilter="azeroth", factionFilter="", compatibleOnly=false;
const draftKey=()=>"wow-duel.deck-draft."+state.seat;
const starterHeroes={grennan:"Grennan Stormspeaker",graccus:"Graccus",elendril:"Elendril",warrax:"Warrax",tazo:"Ta’zo",moonshadow:"Moonshadow",omedus:"Omedus the Punisher",timmo:"Timmo Shadestep",radak:"Radak Doombringer"};

function deckGallery(label,seat,initial){
  const group=el("fieldset",undefined,"deck-gallery");
  group.append(el("legend",label));
  const grid=el("div",undefined,"deck-tiles");group.append(grid);
  function refresh(){
    const starters=Object.entries(decks).map(([id,title])=>({id,name:title.split(" · ")[0],hero:starterHeroes[id]}));
    const choices=[...savedDecks,...starters];
    const previous=grid.querySelector(":checked")?.value || initial;
    const selected=choices.some(d=>d.id===previous)?previous:(seat==="player"?"warrax":"tazo");
    const focused=grid.contains(document.activeElement)?document.activeElement.value:null;
    grid.replaceChildren();
    for(const deck of choices){
      if(deck===savedDecks[0] || deck===starters[0])grid.append(el("h4",deck===starters[0]?"Starter decks":"Player-made decks","deck-group-title"));
      const tile=el("label"),radio=el("input"),img=el("img");
      radio.type="radio";radio.name="deck-"+seat;radio.value=deck.id;radio.checked=deck.id===selected;
      radio.setAttribute("aria-label",deck.name);img.src=faceImage(deck.hero);img.alt=deck.hero;tile.title=deck.hero;
      tile.append(radio,img,el("span",deck.name));grid.append(tile);
      if(deck.id===focused)radio.focus({preventScroll:true});
    }
  }
  group.addEventListener("decksupdated",refresh);refresh();return group;
}
function syncDeckChoices(rows){
  if(JSON.stringify(savedDecks)===JSON.stringify(rows))return;
  savedDecks=rows;
  document.querySelectorAll(".deck-gallery").forEach(group=>group.dispatchEvent(new Event("decksupdated")));
  const select=document.querySelector('select[aria-label="Open deck"]');
  if(!select)return;
  const value=select.value;
  select.querySelectorAll('option[value^="custom-"]').forEach(o=>o.remove());
  for(const d of rows.filter(d=>d.cards))select.add(new Option(d.name+" · "+d.hero,d.id));
  select.value=value;
}
function setup(){
  const shell=el("div",undefined,"lobby-shell"), nav=el("nav",undefined,"menu-tabs"), content=el("div");
  nav.setAttribute("aria-label","Main menu");
  function open(page){
    menuPage=page;
    for(const b of nav.children)b.setAttribute("aria-current",b.textContent===page?"page":"false");
    content.replaceChildren();
    if(page==="Play")content.append(playSetup());
    else openEditor(content);
  }
  for(const page of ["Play","Deck Editor"])nav.append(button(page,()=>open(page)));
  shell.append(nav,content);open(menuPage);return shell;
}
function persistDraft(){
  try{localStorage.setItem(draftKey(),JSON.stringify(draft));return true;}catch{return false;}
}
function makeDraft(entry={},id=null){
  draft={id,version:entry.version,hero:entry.hero || "Warrax",name:entry.name || "Untitled deck",cards:{...entry.cards},dirty:true};
  persistDraft();
}
async function openEditor(root){
  const generation=++editorGeneration;
  if(!editorData){
    root.textContent="Loading cards…";
    try{
      editorRequest ||= api({action:"editor"});
      editorData=await editorRequest;
    }catch(e){editorRequest=null;root.replaceChildren(el("p",e.message),button("Retry",()=>openEditor(root)));return;}
  }
  if(generation!==editorGeneration || menuPage!=="Deck Editor")return;
  if(!draft){
    try{draft=JSON.parse(localStorage.getItem(draftKey()));}catch{}
    if(!draft || !editorData.heroes[draft.hero] || !draft.cards || typeof draft.cards!=="object")makeDraft();
  }
  root.replaceChildren();buildEditor(root);
}
function parseDeckList(text,heroes,library){
  const key=s=>s.trim().normalize("NFC").replace(/[’‘]/g,"'").replace(/\s+/g," ").toLowerCase();
  const lookup=names=>new Map(names.map(n=>[key(n),n]));
  const heroNames=lookup(heroes),cardNames=lookup(library);
  const cards={},issues=[];
  let name="Imported deck",hero="",section="",blocked=false;
  if(text.trimStart().startsWith("{")){
    try{
      const data=JSON.parse(text),lines=[];
      function collect(obj,side=false){
        if(!obj || typeof obj!=="object")throw Error();
        const title=String(obj.Nickname || "").trim();
        if(Array.isArray(obj.ContainedObjects)){
          const reserve=side || /side\s*(deck|board)/i.test(title);
          for(const child of obj.ContainedObjects)collect(child,reserve);
        }else if(/^Card(?:Custom)?$/.test(obj.Name)){
          if(!title)throw Error();
          if(side)issues.push("Side deck · "+title);
          else lines.push(title);
        }
      }
      for(const item of data.ObjectStates)collect(item);
      if(!lines.length)throw Error();
      text=lines.join("\n");
    }catch{
      return {name,hero,cards,issues:["Expected a Tabletop Simulator saved object containing named cards."],blocked:true};
    }
  }
  for(const raw of text.split(/\r?\n/)){
    const line=raw.trim();
    if(!line)continue;
    if(/^Deck name:/i.test(line)){name=line.slice(10).trim() || name;continue;}
    if(/^(Print images|Print Text only|\(Remove top and bottom margins|Total cards in deck:)/i.test(line))continue;
    if(/^side\s*(deck|board)\b/i.test(line)){section="side";continue;}
    if(section==="side"){issues.push("Side deck · "+line);continue;}
    if(/^Hero:?$/i.test(line)){section="hero";continue;}
    if(/^(Ability\s*\/\s*Ally\s+Cards|Abilities|Allies|Weapons|Armor|Armors|Equipment|Items|Quests|Locations|Master Heroes|Main deck)(?:\s*\(\d+\))?:?$/i.test(line)){section="main";continue;}
    const entry=line.replace(/^Hero:\s*/i,"").match(/^(?:(\d+)\s*x?\s+)?(.+)$/i);
    const qty=Number(entry[1] || 1),printed=entry[2],id=key(printed);
    if(section==="hero" || /^Hero:/i.test(line) || heroNames.has(id)){
      if(hero || !heroNames.has(id) || qty!==1){issues.push("Unsupported or duplicate hero · "+printed);blocked=true;}
      else hero=heroNames.get(id);
      section="main";continue;
    }
    const card=cardNames.get(id);
    if(!card){issues.push("Unavailable · "+line);continue;}
    if(!Number.isSafeInteger(qty) || qty<1 || !Number.isSafeInteger(qty+(cards[card]||0))){
      issues.push("Invalid quantity · "+line);blocked=true;continue;
    }
    cards[card]=(cards[card] || 0)+qty;
  }
  if(!hero){issues.push("Include a supported hero.");blocked=true;}
  return {name,hero,cards,issues,blocked};
}
function printDeckList(deck){
  const groups={ally:"Allies",ability:"Abilities",instant:"Abilities",armor:"Armor",weapon:"Weapons",item:"Items",quest:"Quests"};
  const lines=["Deck name: "+deck.name,"Hero",deck.hero];
  for(const title of new Set(Object.values(groups))){
    const entries=Object.entries(deck.cards).filter(([n])=>groups[catalog[n]?.type]===title).sort(([a],[b])=>a.localeCompare(b));
    if(entries.length)lines.push("",title+" ("+entries.reduce((s,[,q])=>s+q,0)+")",...entries.map(([n,q])=>q+"x "+n));
  }
  return lines.join("\n");
}
function buildEditor(root){
  const frame=el("section",undefined,"deck-editor"), browse=el("section",undefined,"card-library"), right=el("section",undefined,"deck-workbench");
  const heading=el("div",undefined,"editor-heading");
  heading.append(el("h2","Card navigator"),el("span","Card collection","edition"));
  const search=el("input"); search.type="search";search.placeholder="Search by name, class, race, faction, damage type, rarity, slot…";search.setAttribute("aria-label","Search cards");search.value=query;
  const searchBox=el("div",undefined,"card-search");searchBox.append(search);
  const filters=el("div",undefined,"catalog-filters");
  const [tw,type]=picker("Type",{"":"All types",ally:"Ally",ability:"Ability",instant:"Instant",weapon:"Weapon",armor:"Armor",item:"Item",quest:"Quest"},typeFilter);
  const [cw,cost]=picker("Cost",Object.fromEntries([["","Any cost"],...[0,1,2,3,4,5,6,"7+"].map(n=>[n,String(n)])]),costFilter);
  const checkLabel=el("label",undefined,"compat-check"),check=el("input");check.type="checkbox";check.checked=compatibleOnly;checkLabel.append(check," Hero-compatible");
  const [fw,faction]=picker("Faction",{"":"Any faction",Alliance:"Alliance",Horde:"Horde",neutral:"Neutral"},factionFilter);
  const [sw,set]=picker("Set",{"":"All supported",azeroth:"Heroes of Azeroth","dark-portal":"Through the Dark Portal",outland:"Fires of Outland",other:"Other printings"},setFilter);
  filters.append(tw,cw,fw,sw,checkLabel);
  const libraryCount=el("span",undefined,"library-count"),grid=el("div",undefined,"catalog-grid");
  browse.append(heading,searchBox,filters,libraryCount,grid);

  const tools=el("div",undefined,"deck-tools");
  const [ow,open]=picker("Open deck",{"":"Choose a deck…",...decks,...Object.fromEntries(savedDecks.filter(d=>d.cards).map(d=>[d.id,d.name+" · "+d.hero]))},"");
  const reset=button("New deck",()=>replaceDraft(()=>makeDraft()),"action-create");
  tools.append(ow,reset,button("Import",()=>exchange(true),"action-transfer"),button("Export",()=>exchange(false),"action-transfer"));
  function exchange(importing){
    const d=modal(importing?"Import deck list":"Export deck list"),area=el("textarea");
    area.rows=15;area.cols=48;area.setAttribute("aria-label","Deck list");
    area.style.maxWidth="100%";
    d.append(el("p",importing?"In WoW TCG Browser, open the deck and choose Print the deck. Paste the list from the print window.":"Copy the printable deck list or save it as a text file."),area);
    if(!importing){
      area.value=printDeckList(draft);area.readOnly=true;area.select();
      const file=el("a","Download .txt");
      const url=URL.createObjectURL(new Blob([area.value],{type:"text/plain;charset=utf-8"}));
      file.href=url;file.download=draft.name+".txt";d.append(file);
      d.addEventListener("close",()=>URL.revokeObjectURL(url),{once:true});return;
    }
    const report=el("div"),apply=button("Import supported cards",()=>{
      const result=read();if(result.blocked)return;
      replaceDraft(()=>{makeDraft(result);d.close();});
    });
    function read(){return parseDeckList(area.value,Object.keys(editorData.heroes),available);}
    function review(){
      const result=read();
      report.replaceChildren(el("strong",(result.hero || "Choose a supported hero")+" · "+Object.values(result.cards).reduce((a,b)=>a+b,0)+" supported cards"));
      for(const issue of result.issues)report.append(el("div",issue));
      apply.disabled=result.blocked;
    }
    const file=el("input");file.type="file";file.accept=".txt,.json";file.setAttribute("aria-label","Open deck file");
    file.onchange=async()=>{
      if(!file.files.length)return;
      try{area.value=await file.files[0].text();review();}
      catch{report.textContent="Could not read the file.";apply.disabled=true;}
    };
    area.oninput=review;d.append(file,report,apply);review();area.focus();
  }
  const heroStrip=el("div",undefined,"deck-identity"),portrait=el("div",undefined,"hero-portrait");
  const identity=el("div",undefined,"identity-fields"),nameLabel=el("label","Deck name"),name=el("input");
  name.maxLength=80;name.value=draft.name;nameLabel.append(name);
  const [hw,hero]=picker("Hero",Object.fromEntries(Object.entries(editorData.heroes).sort().map(([n,[f,c]])=>[n,n+" · "+f+" "+c])),draft.hero);
  identity.append(nameLabel,hw);heroStrip.append(portrait,identity);
  const strip=el("div",undefined,"deck-list-head"),count=el("strong"),modes=el("div",undefined,"view-switch");
  const list=el("div",undefined,"deck-entries"),footer=el("div",undefined,"deck-footer"),validation=el("div",undefined,"deck-validation");
  validation.setAttribute("aria-live","polite");
  const save=button("Save deck",()=>saveDeck(false),"primary action-save"),copy=button("Duplicate deck",()=>saveDeck(true),"action-copy");
  const remove=button("Delete deck",deleteDeck,"action-delete");
  const message=el("span",undefined,"save-status");message.setAttribute("role","status");
  const saveButtons=el("div",undefined,"save-actions");saveButtons.append(message,remove,copy,save);
  footer.append(validation,saveButtons);strip.append(count,modes);
  right.append(tools,heroStrip,strip,list,footer);frame.append(browse,right);root.append(frame);

  const rows=new Map(setCards.map(c=>[c.name,c]));
  const namesBySet=new Map();
  for(const row of setCards){
    if(!namesBySet.has(row.set))namesBySet.set(row.set,new Set());
    namesBySet.get(row.set).add(row.name);
  }
  const available=Object.keys(catalog).filter(n=>!catalog[n].token).sort((a,b)=>a.localeCompare(b));
  function words(value){
    return String(value).normalize("NFD").replace(/[\u0300-\u036f]/g,"").toLowerCase()
      .replace(/[’']/g,"").match(/[a-z0-9]+/g) || [];
  }
  const searchIndex=new Map(available.map(name=>{
    const c=catalog[name],row=rows.get(name);
    const fields=[name,row?.number,c.printing,c.type,c.cost,c.classes,c.traits,c.faction || "neutral",
      c.school,c.damage_school,c.rarity,c.slot,c.search_tags,c.ability_tag,c.keywords,
      c.instant && "instant",c.totem && "totem",c.pet && "pet",c.unlimited && "unlimited"];
    return [name,words(fields.flat().filter(v=>v || v===0).join(" "))];
  }));
  grid.addEventListener("scroll",hidePreview);
  list.addEventListener("scroll",hidePreview);
  let timer,revision=0,saving=false,legal=false;
  function replaceDraft(fn){
    if(draft.dirty && Object.keys(draft.cards).length && !window.confirm("Replace this draft? Saved decks will still be available.")){open.value="";return;}
    fn();root.replaceChildren();buildEditor(root);
  }
  open.onchange=()=>{
    if(!open.value)return;
    const id=open.value, entry=savedDecks.find(d=>d.id===id) || editorData.starters[id];
    replaceDraft(()=>{
      const owned=entry.owner===state.seat;
      makeDraft({...entry,name:entry.name || decks[id].split(" · ")[0]+" deck"},owned?id:null);
      draft.dirty=!owned;persistDraft();
    });
  };
  const reason=n=>editorData.restrictions[draft.hero]?.[n];
  function imageFor(n){
    return scans.get(n) || catalog[n]?.image || ({"Anduin Lothar":"/scans/timewalkers/1.jpg","Blaine Roberts":"/scans/illidan/2.jpg"})[n];
  }
  function artwork(n){
    const src=imageFor(n);
    if(!src)return el("div",n,"no-scan");
    const img=el("img");img.src=src;img.alt=n;img.loading="lazy";img.decoding="async";
    img.onerror=()=>{
      const fallback=catalog[n]?.image;
      if(fallback && fallback!==img.src){img.onerror=null;img.src=fallback;return;}
      img.replaceWith(el("div",n,"no-scan"));
    };
    return img;
  }
  function change(n,delta){
    const next=(draft.cards[n] || 0)+delta;
    if(next<0 || (delta>0 && (reason(n) || (!catalog[n].unlimited && next>4))))return;
    if(next)draft.cards[n]=next;else delete draft.cards[n];
    edited();renderCatalog();renderList();
  }
  function controls(n){
    const row=el("div",undefined,"copy-controls"),qty=draft.cards[n] || 0;
    const minus=button("−",()=>change(n,-1)),plus=button("+",()=>change(n,1));
    minus.setAttribute("aria-label","Remove one "+n);plus.setAttribute("aria-label","Add one "+n);
    minus.disabled=!qty;plus.disabled=!!reason(n) || (!catalog[n].unlimited && qty>=4);
    plus.title=reason(n) || (plus.disabled?"Four-copy limit":"Add one copy");
    row.append(minus,el("span",String(qty)),plus);return row;
  }
  function practice(n){return send({action:"practice",card:n,hero:draft.hero});}
  function previewCard(n){
    const d=zoom(n,imageFor(n));
    if(state.seat===0)d.querySelector(".bar").append(button("Test this card",()=>{d.close();practice(n);}));
  }
  function tile(n){
    const box=el("article",undefined,"deck-card"),art=button("",()=>previewCard(n),"art-button");
    art.disabled=!imageFor(n);art.setAttribute("aria-label","Preview "+n);art.append(artwork(n));bindCardPreview(art,n,imageFor(n));
    const label=el("div",n,"deck-card-name");label.title=n;
    box.append(art,label,controls(n));
    return box;
  }
  function renderCatalog(){
    hidePreview();
    const terms=words(query);
    const names=available.filter(n=>{
      const c=catalog[n];
      return (!setFilter || (setFilter==="other" ? !rows.has(n) : namesBySet.get(setFilter)?.has(n))) &&
        (!factionFilter || (c.faction || "neutral")===factionFilter) && (!compatibleOnly || !reason(n)) && (!typeFilter || c.type===typeFilter || typeFilter==="ability" && (c.type==="instant" || c.totem) || typeFilter==="instant" && c.instant) &&
        (!costFilter || (costFilter==="7+" ? c.cost>=7 : c.cost===Number(costFilter))) &&
        terms.every(term=>searchIndex.get(n).some(word=>word.startsWith(term)));
    });
    libraryCount.textContent=names.length+" cards";
    grid.replaceChildren(...names.map(tile));
    if(!names.length)grid.append(el("p","No cards match these filters.","meta"));
  }
  function renderList(){
    const items=Object.keys(draft.cards).sort((a,b)=>a.localeCompare(b));
    count.textContent="Main deck · "+items.reduce((s,n)=>s+draft.cards[n],0);
    list.replaceChildren();modes.replaceChildren();
    for(const view of ["Pictures","Text"]){
      const b=button(view,()=>{listMode=view;renderList();});b.setAttribute("aria-pressed",String(view===listMode));modes.append(b);
    }
    if(!items.length)list.append(el("p","Add cards from the navigator to build your deck.","deck-empty"));
    const entries=listMode==="Text"?el("div",undefined,"deck-columns"):list;
    if(entries!==list)list.append(entries);
    for(const kind of ["ally","ability","instant","weapon","armor","item","quest"]){
      const group=items.filter(n=>catalog[n]?.type===kind);
      if(!group.length)continue;
      entries.append(el("h3",({ally:"Allies",ability:"Abilities",instant:"Instants",weapon:"Weapons",armor:"Armor",item:"Items",quest:"Quests"})[kind]+" · "+group.reduce((s,n)=>s+draft.cards[n],0)));
      const body=el("div",undefined,listMode==="Pictures"?"deck-pictures":"deck-text");
      for(const n of group){
        if(listMode==="Pictures")body.append(tile(n));
        else {const row=el("div",undefined,"deck-text-row");const label=button(n,()=>previewCard(n),"text-card-name");label.disabled=!imageFor(n);bindCardPreview(label,n,imageFor(n));row.append(label,controls(n));body.append(row);}
      }
      entries.append(body);
    }
    const heroName=draft.hero,src=imageFor(heroName);
    const face=button("",()=>zoom(heroName,src),"hero-preview");
    face.setAttribute("aria-label","Preview "+heroName);face.append(artwork(heroName));
    bindCardPreview(face,heroName,src);portrait.replaceChildren(face);
  }
  function buttonState(){
    save.disabled=copy.disabled=saving || !legal || !draft.name.trim();
    remove.hidden=!draft.id;remove.disabled=saving;
  }
  function validate(){
    const rev=++revision;
    clearTimeout(timer);legal=false;buttonState();validation.textContent="Checking deck…";
    timer=setTimeout(async()=>{
      try{
        const {errors}=await api({action:"validate deck",hero:draft.hero,cards:draft.cards});
        if(rev!==revision || !root.contains(frame))return;
        legal=!errors.length;
        validation.classList.toggle("is-legal",legal);
        validation.replaceChildren(el("strong",legal?(Object.values(draft.cards).reduce((a,b)=>a+b,0)<60?"✓ Official starter list":"✓ Legal deck"):"Deck needs changes"));
        for(const error of errors)validation.append(el("div",error));
        buttonState();
      }catch(e){if(rev===revision)validation.textContent=e.message;}
    },90);
  }
  function edited(){
    draft.dirty=true;message.textContent=persistDraft()?"Draft saved in this browser":"Draft is open in this tab";validate();
  }
  async function deleteDeck(){
    if(!draft.id || saving || !confirm("Delete this saved deck and discard any changes?"))return;
    saving=true;frame.inert=true;
    try{
      const result=await api({action:"delete deck",id:draft.id,version:draft.version});
      if(preferredDeck===draft.id)preferredDeck="";
      syncDeckChoices(result.saved_decks);makeDraft();root.replaceChildren();buildEditor(root);
    }catch(e){message.textContent=e.message;}
    finally{saving=false;frame.inert=false;}
  }
  async function saveDeck(asCopy){
    if(!legal || saving)return;
    saving=true;buttonState();frame.inert=true;
    try{
      const payload={...draft,id:asCopy?null:draft.id,name:asCopy?draft.name.slice(0,73)+" (copy)":draft.name,action:"save deck"};
      const saved=await api(payload);
      syncDeckChoices([...savedDecks.filter(d=>d.id!==saved.id),saved]);
      draft={...saved,dirty:false};name.value=draft.name;persistDraft();preferredDeck=saved.id;
      message.textContent="Saved · Available in Play";
    }catch(e){message.textContent=e.message;}
    finally{saving=false;frame.inert=false;buttonState();}
  }
  search.oninput=()=>{query=search.value;grid.scrollTop=0;renderCatalog();};
  set.onchange=()=>{setFilter=set.value;renderCatalog();};
  faction.onchange=()=>{factionFilter=faction.value;renderCatalog();};
  type.onchange=()=>{typeFilter=type.value;renderCatalog();};
  cost.onchange=()=>{costFilter=cost.value;renderCatalog();};
  check.onchange=()=>{compatibleOnly=check.checked;renderCatalog();};
  name.oninput=()=>{draft.name=name.value;edited();};
  hero.onchange=()=>{draft.hero=hero.value;edited();renderCatalog();renderList();};
  renderCatalog();renderList();validate();
}

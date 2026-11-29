"use strict";
let menuPage="Play", savedDecks=[], preferredDeck="", editorData, editorRequest, editorGeneration=0;
let draft, listMode="Pictures", query="", typeFilter="", costFilter="", setFilter="azeroth", factionFilter="", compatibleOnly=true;
const draftKey=()=>"wow-duel.deck-draft."+state.seat;
const deckOptions=()=>({...decks,...Object.fromEntries(savedDecks.map(d=>[d.id,d.name+" · "+d.hero]))});

function syncDeckChoices(rows){
  if(JSON.stringify(savedDecks)===JSON.stringify(rows))return;
  savedDecks=rows;
  for(const field of ["Your deck","Opponent’s deck","Open deck"]){
    const select=document.querySelector('select[aria-label="'+field+'"]');
    if(!select)continue;
    const value=select.value;
    select.querySelectorAll('option[value^="custom-"]').forEach(o=>o.remove());
    for(const d of rows.filter(d=>field!=="Open deck" || d.cards))select.add(new Option(d.name+" · "+d.hero,d.id));
    select.value=value;
  }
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
  const [sw,set]=picker("Set",{"":"All supported",azeroth:"Heroes of Azeroth",other:"Other printings"},setFilter);
  filters.append(tw,cw,fw,sw,checkLabel);
  const libraryCount=el("span",undefined,"library-count"),grid=el("div",undefined,"catalog-grid");
  browse.append(heading,searchBox,filters,libraryCount,grid);

  const tools=el("div",undefined,"deck-tools");
  const [ow,open]=picker("Open deck",{"":"Choose a deck…",...decks,...Object.fromEntries(savedDecks.filter(d=>d.cards).map(d=>[d.id,d.name+" · "+d.hero]))},"");
  const reset=button("New deck",()=>replaceDraft(()=>makeDraft()));
  tools.append(ow,reset);
  const heroStrip=el("div",undefined,"deck-identity"),portrait=el("div",undefined,"hero-portrait");
  const identity=el("div",undefined,"identity-fields"),nameLabel=el("label","Deck name"),name=el("input");
  name.maxLength=80;name.value=draft.name;nameLabel.append(name);
  const [hw,hero]=picker("Hero",Object.fromEntries(Object.entries(editorData.heroes).sort().map(([n,[f,c]])=>[n,n+" · "+f+" "+c])),draft.hero);
  identity.append(nameLabel,hw);heroStrip.append(portrait,identity);
  const strip=el("div",undefined,"deck-list-head"),count=el("strong"),modes=el("div",undefined,"view-switch");
  const list=el("div",undefined,"deck-entries"),footer=el("div",undefined,"deck-footer"),validation=el("div",undefined,"deck-validation");
  validation.setAttribute("aria-live","polite");
  const save=button("Save deck",()=>saveDeck(false),"primary"),copy=button("Save as copy",()=>saveDeck(true));
  const message=el("span",undefined,"save-status");message.setAttribute("role","status");
  const saveButtons=el("div",undefined,"save-actions");saveButtons.append(message,copy,save);
  footer.append(validation,saveButtons);strip.append(count,modes);
  right.append(tools,heroStrip,strip,list,footer);frame.append(browse,right);root.append(frame);

  const rows=new Map(setCards.map(c=>[c.name,c]));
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
    return rows.get(n)?.image || ({"Anduin Lothar":"/scans/timewalkers/1.jpg","Blaine Roberts":"/scans/illidan/2.jpg"})[n];
  }
  function artwork(n){
    const src=imageFor(n);
    if(!src)return el("div",n,"no-scan");
    const img=el("img");img.src=src;img.alt=n;img.loading="lazy";img.decoding="async";return img;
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
  function tile(n){
    const box=el("article",undefined,"deck-card"),art=button("",()=>zoom(n,imageFor(n)),"art-button");
    art.disabled=!imageFor(n);art.setAttribute("aria-label","Preview "+n);art.append(artwork(n));bindCardPreview(art,n,imageFor(n));
    const label=el("div",n,"deck-card-name");label.title=n;
    box.append(art,label,controls(n));return box;
  }
  function renderCatalog(){
    hidePreview();
    const terms=words(query);
    const names=available.filter(n=>{
      const c=catalog[n];
      return (!setFilter || (setFilter==="azeroth" ? rows.has(n) : !rows.has(n))) &&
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
    count.textContent="Main deck · "+items.reduce((s,n)=>s+draft.cards[n],0)+" / 60 min";
    list.replaceChildren();modes.replaceChildren();
    for(const view of ["Pictures","Text"]){
      const b=button(view,()=>{listMode=view;renderList();});b.setAttribute("aria-pressed",String(view===listMode));modes.append(b);
    }
    if(!items.length)list.append(el("p","Add cards from the navigator to build your deck.","deck-empty"));
    for(const kind of ["ally","ability","instant","weapon","armor","item","quest"]){
      const group=items.filter(n=>catalog[n]?.type===kind);
      if(!group.length)continue;
      list.append(el("h3",({ally:"Allies",ability:"Abilities",instant:"Instants",weapon:"Weapons",armor:"Armor",item:"Items",quest:"Quests"})[kind]+" · "+group.reduce((s,n)=>s+draft.cards[n],0)));
      const body=el("div",undefined,listMode==="Pictures"?"deck-pictures":"deck-text");
      for(const n of group){
        if(listMode==="Pictures")body.append(tile(n));
        else {const row=el("div",undefined,"deck-text-row");const label=el("span",n);label.tabIndex=0;bindCardPreview(label,n,imageFor(n));row.append(label,controls(n));body.append(row);}
      }
      list.append(body);
    }
    portrait.replaceChildren(artwork(draft.hero));
  }
  function buttonState(){
    save.disabled=copy.disabled=saving || !legal || !draft.name.trim();
    copy.hidden=!draft.id;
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
        validation.replaceChildren(el("strong",legal?"✓ Legal deck":"Deck needs changes"));
        for(const error of errors)validation.append(el("div",error));
        buttonState();
      }catch(e){if(rev===revision)validation.textContent=e.message;}
    },90);
  }
  function edited(){
    draft.dirty=true;message.textContent=persistDraft()?"Draft saved in this browser":"Draft is open in this tab";validate();
  }
  async function saveDeck(asCopy){
    if(!legal || saving)return;
    saving=true;buttonState();frame.inert=true;
    try{
      const payload={...draft,id:asCopy?null:draft.id,action:"save deck"};
      const saved=await api(payload);
      syncDeckChoices([...savedDecks.filter(d=>d.id!==saved.id),saved]);
      draft={...saved,dirty:false};persistDraft();preferredDeck=saved.id;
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

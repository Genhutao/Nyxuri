// Local command palette. Opening a package always goes to its details.
const quickState={query:"",at:0,rows:[],hotkey:false};
function quickResults(query) {
  const words=tokens(query), empty=!words.length;
  const candidates=[];
  const value=words.join(" ");
  function offer(kind,key,title,note,glyph,extra="",pinned=false) {
    const label=title.normalize("NFKC").toLocaleLowerCase();
    if(!empty&&!matches(words,label,note,extra))return;
    const score=(empty?0:label===value?10:label.startsWith(value)?8:label.includes(value)?6:0)+(pinned?2:0);
    candidates.push({kind,key,title,note,glyph,score});
  }
  if(host.active) {
    const local=empty?appData.pins.map(id=>appData.byId.get(id)).filter(Boolean).slice(0,5):appData.items;
    local.forEach(a=>offer("launch",a.id,appName(a),[tr("打开","Open"),appKind(a),appGroup(a)].filter(Boolean).join(" · "),
      "",a.name+" "+a.keywords+" "+a.folder,pinnedApp(a.id)));
  }
  const common=[
    ["home","桌面设计","Desktop","home"],["spatial","空间","Spatial","cube"],["store","程序商店","App store","store"],
    ["library","插件库","Plugin library","library"],["keys","快捷键","Keyboard shortcuts","keys"],
    ["appearance","定制界面","Customize interface","tuning"],["collection","我的清单","My app list","bookmark"],
    ["kits","工具组合","Toolkits","layers"]
  ];
  if(host.active) common.unshift(["apps","程序库","My Windows apps","apps"]);
  for(const [key,cn,en,glyph] of common)offer("page",key,tr(cn,en),tr("前往","Go to"),icon(glyph),cn+" "+en);
  if(!empty) {
    for(const a of apps) offer("app",a.id,a.name,tr("商店","Store")+" · "+groupName(a.category),"",
      indexedApps.get(a.id));
    for(const plugin of catalog) offer("plugin",plugin.id,labelOf(plugin),tr("插件","Plugin")+" · "+plugin.id,
      icon(glyphOf(plugin.id)),plugin.label);
    for(const [i,item] of shortcuts.entries())offer("key",i,tr(item.zh,item.en),item.keys,icon("keys"),
      item.en+" "+item.zh+" "+item.keys.replaceAll("+"," "));
    candidates.sort((a,b)=>b.score-a.score);
  }
  return candidates.slice(0,24);
}
function highlightQuick() {
  if(modal!=="quick")return;
  const field=$("quick-search");
  for(const node of $("quick-entry").children) {
    node.setAttribute("aria-selected",String(Number(node.dataset.qrow)===quickState.at));
  }
  const active=$("qrow-"+quickState.at);
  if(active) {
    field.setAttribute("aria-activedescendant",active.id);active.scrollIntoView({block:"nearest"});
  } else field.removeAttribute("aria-activedescendant");
}
function refreshQuick() {
  if(modal!=="quick")return;
  const q=quickState;
  const previous=q.rows[q.at];
  q.rows=quickResults(q.query);
  q.at=Math.max(0,q.rows.findIndex(r=>r.key===previous?.key&&r.kind===previous?.kind));
  $("quick-entry").innerHTML=q.rows.map((r,i)=>
    `<button role="option" data-qrow="${i}" id="qrow-${i}" tabindex="-1">
      ${r.kind==="app"?logo(shopIndex.get(r.key)):r.kind==="launch"?localIcon(appData.byId.get(r.key)):r.glyph}
      <span>${esc(r.title)}</span><small>${esc(r.note)}</small></button>`).join("");
  $("quick-info").textContent=host.active && appData.status==="loading"?tr("正在读取本机程序…","Loading local apps…"):
    host.active && appData.status==="error"?tr("程序库读取失败，请在程序库刷新。","App scan failed. Refresh the Apps page."):
    q.rows.length?tr("↑↓ 选择　回车打开　Esc 关闭","↑↓ Select   Enter Open   Esc Close"):tr("没有匹配的结果","No results");
  highlightQuick();
  watchIcons();
}
function openQuick() {
  if(dialog.open){
    if(modal==="quick") $("quick-search").select();
    return;
  }
  Object.assign(quickState,{query:"",at:0,rows:[]});
  const hint=host.active?tr("查找本机程序、页面、插件或快捷键","Find apps, pages, plugins or shortcuts"):tr("查找商店应用、页面、插件或快捷键","Find store apps, pages, plugins or shortcuts");
  const key=host.active?`<div class="key-opt"><label class="control"><span>${tr("本次运行中用 Ctrl+Alt+空格 唤起","Use Ctrl+Alt+Space while open")}</span>
    ${toggleHotkey()}</label><small role="status" id="key-info"></small></div>`:"";
  show("quick",tr("快速查找","Quick search"),`<label class="search quick-box">${icon("search")}
    <input id="quick-search" type="search" placeholder="${hint}" aria-label="${hint}" role="combobox" aria-expanded="true" aria-autocomplete="list" aria-controls="quick-entry" autocomplete="off" maxlength="150"></label>
    <div role="listbox" id="quick-entry" aria-label="${tr("结果","Results")}"></div>
    <small id="quick-info" role="status"></small>${key}`);
  $("quick-search").focus();refreshQuick();
  if(host.active&&appData.status==="idle")scanApps();
}
function toggleHotkey() {
  return `<button id="key-switch" role="switch" class="switch" aria-checked="${quickState.hotkey}" aria-label="${tr("全局快速查找","Global shortcut")}" data-action="hotkey"></button>`;
}
async function hotkey() {
  if(!host.active||modal!=="quick")return;
  const on=!quickState.hotkey;
  const button=$("key-switch");
  button.disabled=true;
  try {
    const result=await host.request("hotkey",on?"on":"off");
    quickState.hotkey=!!result.enabled;
    if (on!==quickState.hotkey)throw Error("busy");
    if(modal==="quick")$("key-info").textContent=on?tr("关闭 Nyxuri 后自动释放。","Released when Nyxuri closes."):"";
  } catch {
    if(modal==="quick") $("key-info").textContent=tr("无法更改快捷键，它可能已被占用。","Shortcut unavailable. It may be in use.");
  } finally {
    button.disabled=false;
    button.setAttribute("aria-checked",String(quickState.hotkey));
  }
}
function runQuick(index) {
  const r=quickState.rows[index];
  if(!r||modal!=="quick")return;
  const {kind,key}=r;
  closeDialog();
  if(kind==="page") {
    if(key==="appearance")skinDialog();
    else if(key==="collection"){navigate("store");showCollection();}
    else if(key==="kits"){navigate("store");actions.kits();}
    else navigate(key);
  } else if(kind==="launch")nativeAction("launch",key);
  else if(kind==="app"){navigate("store");shopDetails(key);}
  else if(kind==="plugin") {
    filter="all";query=key;current=key;navigate("library");
    if(mobile.matches)show("plugin",tr("插件详情","Plugin details"),pluginDetail(key));
  } else if(kind==="key") {keyQuery=shortcuts[key].keys;navigate("keys");}
}
Object.assign(actions,{find:openQuick,hotkey});
document.addEventListener("click",event=>{
  const row=event.target.closest("[data-qrow]");
  if(row)runQuick(Number(row.dataset.qrow));
});
document.addEventListener("input",event=>{
  if(event.target.id!=="quick-search")return;
  Object.assign(quickState,{query:event.target.value,at:0,rows:[]});refreshQuick();
});
document.addEventListener("keydown",event=>{
  if (event.target.id!=="quick-search"||event.isComposing)return;
  const {key}=event, q=quickState, n=q.rows.length;
  if(key==="Enter"&&!event.repeat){event.preventDefault();runQuick(q.at);}
  if(!n||!["ArrowDown","ArrowUp","PageDown","PageUp"].includes(key))return;
  event.preventDefault();
  if(key==="ArrowDown")q.at=(q.at+1)%n;
  else if(key==="ArrowUp")q.at=(q.at+n-1)%n;
  else if(key==="PageUp")q.at=Math.max(0,q.at-6);
  else q.at=Math.min(n-1,q.at+6);
  highlightQuick();
});

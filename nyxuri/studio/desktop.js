// Windows companion. Local and browser-only pages share the same renderer.
// A page opened outside the compiled application has no native capabilities.
const host = (() => {
  const transport = globalThis.location?.origin==="https://nyxuri.invalid" && globalThis.chrome?.webview;
  const inflight = new Map();
  let serial = Math.floor(Math.random()*1000000)+1;
  function request(op,key="",timeout=20000) {
    if (!transport) return Promise.reject(Error("unavailable"));
    const seq=++serial;
    return new Promise((resolve,reject) => {
      const timer=setTimeout(()=>{inflight.delete(seq);reject(Error("timeout"));},timeout);
      inflight.set(seq,{resolve,reject,timer});
      try {transport.postMessage({seq,op,key,zh});}
      catch {clearTimeout(timer);inflight.delete(seq);reject(Error("failed"));}
    });
  }
  if (transport) {
    page="store";
    transport.addEventListener("message",({data})=>{
      if (data?.type==="ready") {
        quickState.hotkey=!!data.hotkey;
        appData.portable=!!data.portable;
        if (["apps","home","store","spatial","motion"].includes(data.page)) navigate(data.page);
      } else if (data?.type==="quick") openQuick();
      else if (data?.type==="finished") packageFinished(data.result);
      else {
        const entry=inflight.get(data?.seq);
        if (!entry) return;
        clearTimeout(entry.timer);
        inflight.delete(data.seq);
        if (data.error) entry.reject(Error(data.error));
        else entry.resolve(data.result);
      }
    });
  }
  return {active:!!transport,request};
})();

function stored(key,fallback) {
  try {return JSON.parse(localStorage.getItem("nyxuri."+key))??fallback;}
  catch {return fallback;}
}
function keep(key,value) {
  try {localStorage.setItem("nyxuri."+key,JSON.stringify(value));}
  catch {toast(tr("浏览器未允许保存。更改仅在本次会话中有效。","Storage is unavailable. Changes last for this session."));}
}
function localDownload(filename,payload,kind="application/json") {
  const href=URL.createObjectURL(new Blob([payload],{type:kind}));
  const link=document.createElement("a");
  link.href=href;link.download=filename;
  document.body.append(link);link.click();link.remove();
  setTimeout(()=>URL.revokeObjectURL(href),30000);
}
async function copyText(source) {
  let ok=false;
  try {await navigator.clipboard.writeText(source);ok=true;} catch {}
  if (!ok) {
    const field=document.createElement("textarea");
    const previous=document.activeElement;
    field.value=source;field.readOnly=true;field.className="clipfield";
    (dialog.open?dialog:document.body).append(field);
    try {field.focus();field.select();ok=document.execCommand("copy");} catch {}
    field.remove();previous?.focus({preventScroll:true});
  }
  toast(ok?tr("已复制","Copied"):tr("请选中文字后按 Ctrl+C","Select the text and press Ctrl+C"));
}
const errors={
  busy:["正在处理上一个请求，请稍候。","Another request is in progress. Try again shortly."],
  timeout:["等待超时，请重试。","Request timed out. Please retry."],
  invalid_id:["入口已失效，请刷新程序库。","Refresh the library to find this app."],
  stale:["文件或快捷方式有变化，请刷新或重新添加。","The shortcut or file changed. Refresh or add it again."],
  launch_failed:["无法启动。请检查程序是否已移动，或需要额外权限。","Could not launch. Check the file location and permissions."],
  invalid_file:["请选择本地或移动盘上的 EXE，勿选链接。","Select a local or removable-drive EXE, not a link."],
  unreadable:["无法读取便携程序记录，已保留原文件。","Unable to read the portable app index. The file is untouched."],
  limit:["已添加 128 个便携程序。","The portable app limit is 128."],
  unavailable:["未检测到 WinGet，可在软件官网查看获取方式。","WinGet unavailable. Visit the software website for other options."],
  start_failed:["无法启动 WinGet，请检查应用安装程序。","Could not start WinGet. Check App Installer."],
  failed:["没有完成操作，请重试。","Something went wrong. Try again."]
};
function problem(code) {return tr(...(Object.hasOwn(errors,code)?errors[code]:errors.failed));}

function programFooter() {
  const library=page==="apps";
  return `<div class="row">${icon("shield")}<span>${library
    ?(appData.portable?tr("便携模式 · 数据在 Nyxuri-Data","Portable · Saved in Nyxuri-Data"):tr("程序索引仅在本机使用","Local program index"))
    :tr("内置目录 · 不会自动安装","Built-in catalog · No automatic installs")}</span></div>
    ${button(library?"appHelp":"storeHelp",tr("使用说明","Guide"),"info","link")}`;
}

const validAppId=s=>typeof s==="string" && /^(?:app|exe)-[a-f0-9]{32}$/.test(s);
const cleanLabel=s=>typeof s==="string" && !/[\p{C}]/u.test(s) ? s.trim().slice(0,60) : "";
const appData=(()=>{
  const data=stored("library.v1",{});
  const pins=Array.isArray(data.pins)?[...new Set(data.pins.filter(validAppId))].slice(0,512):[];
  const extra=new Map();
  for(const [key,value] of Object.entries(data.labels||{})) {
    if(validAppId(key) && value) extra.set(key,{alias:cleanLabel(value.alias),group:cleanLabel(value.group)});
  }
  return {pins,extra,mode:data.mode==="list"?"list":"grid",query:"",section:"all",
    portable:false,status:"idle",items:[],byId:new Map(),warnings:[],icons:new Map(),error:""};
})();
function saveLibrary() {
  const {pins,extra,mode}=appData;
  keep("library.v1",{pins,labels:Object.fromEntries(extra),mode});
}
const appName=a=>appData.extra.get(a.id)?.alias||a.name;
const appGroup=a=>appData.extra.get(a.id)?.group||"";
const appKind=a=>a.source==="store"?"Microsoft Store":a.source==="portable"?tr("便携程序","Portable"):tr("桌面程序","Desktop");
const pinnedApp=id=>appData.pins.includes(id);

let iconWatcher=null, iconJobs=0;
const iconQueue=new Set(), iconPending=new Set();
function unwatchIcons() {iconWatcher?.disconnect();iconQueue.clear();}
function watchIcons() {
  if (!host.active || (page!=="apps" && modal!=="quick")) return;
  unwatchIcons();
  iconWatcher??=new IntersectionObserver(entries=>{
    for (const entry of entries) {
      const node=entry.target;
      if (!node.isConnected) continue;
      if (entry.isIntersecting) iconQueue.add(node);
      else iconQueue.delete(node);
    }
    fetchIcons();
  },{rootMargin:"140px 0px"});
  const root=dialog.open?dialog:document;
  root.querySelectorAll("[data-icon-app]").forEach(el=>iconWatcher.observe(el));
}
function fetchIcons() {
  while (iconJobs<4 && iconQueue.size && (page==="apps" || modal==="quick")) {
    const node=iconQueue.values().next().value;
    iconQueue.delete(node);
    const id=node.dataset.iconApp;
    if (!id || !node.isConnected || iconPending.has(id)) continue;
    iconPending.add(id);iconJobs++;
    const cache=appData.icons;
    host.request("icon",id,9000).then(data=>{
      if (cache!==appData.icons) {
        // A rescan replaced the cache while this icon was in flight.
        const current=(dialog.open?dialog:document).querySelector(`[data-icon-app="${id}"]`);
        if(current)iconQueue.add(current);
        return;
      }
      const image=typeof data==="string" && data.startsWith("data:image/png;base64,") ? data : "";
      if (cache.size>=384) cache.delete(cache.keys().next().value);
      cache.set(id,image);
      for(const target of document.querySelectorAll(`[data-icon-app="${id}"]`)) {
        iconWatcher?.unobserve(target);
        target.removeAttribute("data-icon-app");
        if (image) {
          let img=new Image();
          img.alt="";img.src=image;target.replaceChildren(img);target.classList.add("has-icon");
        }
      }
    }).catch(()=>{}).finally(()=>{
      iconPending.delete(id);iconJobs--;fetchIcons();
    });
  }
}

async function scanApps() {
  if (!host.active || appData.status==="loading") return;
  appData.status="loading";
  if (page==="apps") renderApps();
  try {
    const result=await host.request("programs","",45000);
    const current=result.apps.filter(app=>validAppId(app.id) && typeof app.name==="string");
    appData.items=current;
    sortPrograms();
    appData.byId=new Map(current.map(a=>[a.id,a]));
    appData.warnings=result.warnings||[];
    appData.icons=new Map();
    appData.error="";appData.status="ready";
  } catch(e) {appData.status="error";appData.error=e.message;}
  if(modal==="quick")refreshQuick();
  if (page==="apps") {
    const focused=document.activeElement?.dataset.search==="programs";
    renderApps();
    if (focused) { const field=document.querySelector('#apps input[type=search]');field.focus({preventScroll:true});field.setSelectionRange(field.value.length,field.value.length); }
  }
}
function localIcon(a) {
  const data=appData.icons.get(a.id);
  return `<span class="program-icon${data?" has-icon":""}" ${data===undefined?'data-icon-app="'+a.id+'"':""}>
    ${data?'<img alt="" src="'+esc(data)+'">':icon(a.source==="portable"?"folder":"apps")}</span>`;
}
function appTile(a) {
  const id=a.id,name=appName(a),pinned=pinnedApp(id);
  const more=tr("管理 "+name,"Manage "+name);
  return `<div class="program-entry">
    <button data-start="${id}" title="${esc(name)}" aria-label="${esc(tr("打开 ","Open ")+name)}">
      ${localIcon(a)}<span class="program-copy"><strong>${esc(name)}</strong>
      <small>${esc(appGroup(a)||a.folder||appKind(a))}</small></span></button>
    <button class="program-more" data-manage="${id}" title="${esc(more)}" aria-label="${esc(more)}">
    ${icon(pinned?"pin":"more")}</button></div>`;
}
const nameOrder=new Intl.Collator(undefined,{numeric:true,sensitivity:"base"});
// Keep full search results in memory, but construct only the first screens.
const programBatch=96;
let visibleRows=[], batchCount=0, batchWatcher;
function moreProgramsButton() {
  if(batchCount>=visibleRows.length)return "";
  const n=visibleRows.length-batchCount;
  return button("morePrograms",tr("继续显示 · 剩余 "+n+" 项","More apps · "+n+" left"),"down","btn tonal");
}
function watchMore() {
  batchWatcher?.disconnect();
  if (!globalThis.IntersectionObserver || batchCount>=visibleRows.length)return;
  batchWatcher??=new IntersectionObserver(entries=>{
    for(const e of entries)if(e.isIntersecting && e.target.isConnected &&
        !dialog.open && page==="apps" && !e.target.contains(document.activeElement))loadBatch(false);
  },{rootMargin:"420px 0px"});
  batchWatcher.observe($("app-batch"));
}
function loadBatch(focus) {
  const grid=$("program-grid"),start=batchCount;
  if(!grid||page!=="apps"||dialog.open||start>=visibleRows.length)return;
  const rows=visibleRows.slice(start,start+programBatch);
  batchCount+=rows.length;
  grid.insertAdjacentHTML("beforeend",rows.map(appTile).join(""));
  $("app-batch").innerHTML=moreProgramsButton();
  for(let i=start;i<batchCount;i++){
    const node=grid.children[i].querySelector("[data-icon-app]");
    if (node) iconWatcher?.observe(node);
  }
  if(focus)grid.children[start].querySelector("[data-start]").focus();
  watchMore();
}
document.addEventListener("keydown",event=>{
  if (page!=="apps" || dialog.open || event.altKey || event.ctrlKey || event.metaKey || event.isComposing) return;
  const item=event.target.closest("[data-start]");
  if(!item)return;
  if(event.key==="F2"||event.key==="ContextMenu"||(event.key==="F10"&&event.shiftKey)) {
    event.preventDefault();manageApp(item.dataset.start);return;
  }
  if(!["ArrowRight","ArrowLeft","ArrowDown","ArrowUp","Home","End"].includes(event.key))return;
  event.preventDefault();
  const cell=item.parentElement,grid=cell.parentElement;
  const index=Array.prototype.indexOf.call(grid.children,cell);
  const columns=Math.max(1,getComputedStyle(grid).gridTemplateColumns.split(" ").length);
  const delta={ArrowRight:1,ArrowLeft:-1,ArrowDown:columns,ArrowUp:-columns,Home:-index,End:grid.children.length-1-index};
  let target=index+delta[event.key];
  if(target<0){
    if(grid.id==="program-grid"&&document.querySelector(".pinrow")) {
      const row=document.querySelector(".pinrow").children;
      row[Math.min(row.length-1,index)].querySelector("[data-start]").focus();
    } else document.querySelector('[data-search="programs"]')?.focus();
    return;
  }
  if(target>=grid.children.length) {
    if(grid.id!=="program-grid"){
      $("program-grid")?.querySelector("[data-start]")?.focus();
      return;
    }
    loadBatch(false);target=Math.min(target,grid.children.length-1);
  }
  grid.children[target]?.querySelector("[data-start]")?.focus();
});
document.addEventListener("contextmenu",event=>{
  if(page!=="apps"||dialog.open)return;
  const item=event.target.closest("[data-start]");
  if(item){event.preventDefault();item.focus({preventScroll:true});manageApp(item.dataset.start);}
});
function sortPrograms() {
  appData.items.sort((a,b)=>nameOrder.compare(appName(a),appName(b)));
}
function visiblePrograms() {
  const d=appData,words=tokens(d.query);
  const source=d.section==="pinned"?d.pins.map(id=>d.byId.get(id)).filter(Boolean):d.items;
  return source.filter(app=>
    (["all","pinned"].includes(d.section)||d.section===app.source||d.section==="group/"+appGroup(app))
    && (!words.length || matches(words,appName(app),app.name,app.folder,app.keywords,appGroup(app),appKind(app))));
}
function showPrograms() {
  const d=appData;
  const rows=visiblePrograms();
  const n=rows.length;
  const pinned=d.pins.map(id=>d.byId.get(id)).filter(Boolean);
  const showPins=d.section==="all" && pinned.length>0 && !tokens(d.query).length;
  const title=tr(n+" 个程序",n+" app"+(n===1?"":"s"));
  visibleRows=rows;
  batchCount=Math.min(programBatch,rows.length);
  const missing=d.warnings.includes("unreadable")?problem("unreadable"):
    d.warnings.includes("truncated")?tr("本次只读取了部分程序，请稍后刷新。","Some apps were skipped. Refresh to retry the scan."):
    tr("部分开始菜单或应用入口暂时无法读取。","Some app sources could not be read.");
  $("appBody").innerHTML=
    (d.status==="error"?`<p class="status-line">${problem(d.error)} ${button("rescan",tr("重试","Retry"),"refresh","link")}</p>`:"")+
    (d.warnings.length?`<p class="status-line">${missing}</p>`:"")+
    (showPins?`<div class="group-label line"><h2>${tr("已固定","Pinned")}</h2>
      ${button("onlyPins",tr("全部固定","All pinned"),"next","link")}</div>
      <div class="app-pane pinrow">${pinned.slice(0,8).map(appTile).join("")}</div>`:"")+
    `<div class="group-label line"><h2>${tokens(d.query).length?tr("搜索结果","Search results"):tr("程序","Apps")}</h2>
      <small role="status">${d.status==="loading"?tr("正在读取本机程序…","Reading apps…"):title}</small></div>
      ${n?`<div id="program-grid" class="app-pane ${d.mode}">${rows.slice(0,batchCount).map(appTile).join("")}</div>
        <div id="app-batch">${moreProgramsButton()}</div>`:
        d.status==="loading"?`<div class="app-pane grid" aria-hidden="true">${'<div class="skeleton"></div>'.repeat(12)}</div>`:
        `<div class="empty-list">${icon("apps")}<h2>${d.section==="pinned"?tr("还没有固定程序","No pinned apps"):tr("没有找到程序","No apps found")}</h2>
          <p>${d.section==="pinned"?tr("打开程序右上角的菜单即可固定。","Open an app’s menu to pin it."):tr("试试其他关键词，或添加便携程序。","Try a different search, or add a portable app.")}</p>
          ${button("clearApps",tr("显示全部","Show all"),"refresh","btn tonal")}</div>`}`;
  watchIcons();watchMore();
}
function renderApps() {
  const d=appData;
  if (d.status==="idle") {scanApps();return;}
  const options=[["all",tr("全部","All")],["pinned",tr("已固定","Pinned")],["desktop",tr("桌面程序","Desktop")],
    ["store","Microsoft Store"],["portable",tr("便携程序","Portable")]];
  const groups=[...new Set(d.items.map(appGroup).filter(Boolean))].sort();
  for(const name of groups) options.push(["group/"+name,name]);
  if(!options.some(([id])=>id===d.section)) d.section="all";
  $("apps").innerHTML=`<div class="shop-head line"><h1>${tr("程序库","My apps")}</h1>
    ${search("programs",tr("搜索程序、别名或分组","Search apps, aliases and groups"),d.query)}
    <div class="row">${button("rescan",tr("刷新程序库","Refresh apps"),"refresh","round",d.status==="loading"?"disabled":"")}
    ${button("addApp",tr("添加程序","Add app"),"add","btn primary",d.status==="loading"?"disabled":"")}</div></div>
    <div class="app-options line">${drop("app-section",tr("来源与分组","Sources & groups"),options,d.section)}
      <div class="view-switch row">${tabs("display",[["grid",tr("网格","Grid"),"library"],["list",tr("列表","List"),"list"]],d.mode)}</div></div>
    <div id="appBody"></div>`;
  showPrograms();
}
function manageApp(id) {
  const a=appData.byId.get(id);
  if (!a) return;
  const pinned=pinnedApp(id);
  const position=appData.pins.indexOf(id);
  const groups=[...new Set(appData.items.map(appGroup).filter(Boolean))];
  show("manage",tr("管理程序","Manage app"),`<div class="row store-identity">${localIcon(a)}
    <div><h2>${esc(a.name)}</h2><small>${esc([appKind(a),a.folder].filter(Boolean).join(" · "))}</small></div></div>
    <label class="setting">${tr("显示别名","Display alias")}<input id="alias" class="field" maxlength="60" value="${esc(appData.extra.get(id)?.alias||"")}" placeholder="${esc(a.name)}"></label>
    <label class="setting">${tr("分组","Group")}<input id="group" list="appGroups" class="field" maxlength="60" value="${esc(appGroup(a))}" placeholder="${tr("选择或输入新分组","Choose or type a new group")}"></label>
    <datalist id="appGroups">${groups.map(s=>`<option value="${esc(s)}"></option>`).join("")}</datalist>
    <div class="line">${button("pinApp",pinned?tr("取消固定","Unpin"):tr("固定到顶部","Pin to top"),"pin","btn tonal")}
      ${a.source==="portable"?button("forgetApp",tr("移除入口","Forget shortcut"),"","link warn"):""}</div>
    ${pinned && appData.pins.length>1 ? `<div class="line"><span>${tr("固定顺序","Pin order")}</span>
      <div class="row">${button("earlierPin",tr("前移","Earlier"),"prev","round sm",position===0?"disabled":"")}
      <small id="pin-place" role="status">${position+1} / ${appData.pins.length}</small>
      ${button("laterPin",tr("后移","Later"),"next","round sm",position===appData.pins.length-1?"disabled":"")}</div></div>`:""}`,
    button("saveApp",tr("保存","Save"),"check","btn primary"));
  dialog.dataset.app=id;
  dialog.dataset.position=String(position);
  watchIcons();
}
function movePin(delta) {
  const next=Number(dialog.dataset.position)+delta;
  if(next<0||next>=appData.pins.length)return;
  dialog.dataset.position=String(next);
  $("pin-place").textContent=(next+1)+" / "+appData.pins.length;
  dialog.querySelector('[data-action="earlierPin"]').disabled=next===0;
  dialog.querySelector('[data-action="laterPin"]').disabled=next===appData.pins.length-1;
}
async function nativeAction(op,id="") {
  const map={added:["已添加到程序库","Added to your library"],forgotten:["已移除入口，程序文件已保留","Shortcut removed. The program file is unchanged."]};
  try {
    const result=await host.request(op,id,op==="add"?300000:15000);
    if(result.code==="cancelled")return;
    if(!result.ok) return toast(problem(result.code));
    if(op==="launch")return toast(tr("已发出启动请求","Launch requested"));
    if(op==="forget") {
      appData.extra.delete(id);appData.pins=appData.pins.filter(v=>v!==id);saveLibrary();
    }
    toast(tr(...map[result.code]));
    appData.query="";appData.section="portable";scanApps();
  } catch(e) {toast(problem(e.message));}
}
Object.assign(actions,{
  rescan:scanApps,addApp(){nativeAction("add");},
  morePrograms(){loadBatch(true);},
  onlyPins(){appData.section="pinned";renderApps();},
  clearApps(){appData.query="";appData.section="all";renderApps();},
  earlierPin(){movePin(-1);},laterPin(){movePin(1);},
  pinApp(){
    const id=dialog.dataset.app;
    if (!pinnedApp(id) && appData.pins.length>=512) return toast(tr("最多可固定 512 项。","Pin up to 512 apps."));
    appData.pins=pinnedApp(id)?appData.pins.filter(v=>v!==id):[id,...appData.pins];
    actions.saveApp();
  },
  saveApp(){
    const id=dialog.dataset.app,alias=cleanLabel($("alias").value),group=cleanLabel($("group").value);
    const previous=appData.pins.indexOf(id),next=Number(dialog.dataset.position);
    if(previous>=0 && next>=0 && next<appData.pins.length && previous!==next) {
      appData.pins.splice(previous,1);appData.pins.splice(next,0,id);
    }
    if (alias || group) appData.extra.set(id,{alias,group});
    else appData.extra.delete(id);
    sortPrograms();saveLibrary();closeDialog();renderApps();
  },
  forgetApp(){
    show("forget",tr("移除便携程序入口？","Forget this shortcut?"),
      `<p>${tr("只从本机程序库移除该入口及其别名和分组，原程序文件会保留。","The local alias and shortcut are removed. The program file stays where it is.")}</p>`,
      button("close",tr("取消","Cancel"),"","btn border")+button("confirmForget",tr("移除入口","Forget"),"","btn primary"));
  },
  confirmForget(){closeDialog();nativeAction("forget",dialog.dataset.app);},
  appHelp(){
    show("appHelp",tr("在 Windows 使用程序库","Using the Windows library"),
      `<p>${tr("单击程序即可打开。点右上角的菜单设置别名、分组或固定到顶部。按 / 搜索，回车打开首个匹配项。方向键可在程序间移动，F2 管理当前项。","Click to open. Use each app’s menu to pin, rename or group it. Press / to search, then Enter to launch the first match. Move with the arrows and press F2 to edit.")}</p>
      <p>${tr("程序库读取开始菜单和系统登记的应用。用「添加程序」选择其他可信的本地 EXE。文件更改或移动后请重新选择。","The library reads the Start menu and registered apps. Add a trusted local EXE manually. Re-select moved or updated files.")}</p>
      <p>${appData.portable
          ?tr("当前为便携模式。固定项、别名、程序路径和浏览器数据保存在同目录的 Nyxuri-Data，请勿分享该目录。","Portable mode saves pins, aliases, app paths and browser data in the adjacent Nyxuri-Data folder. Keep it private.")
          :tr("固定项、别名和程序路径保存在本机，不随桌面方案导出。用 Nyxuri.exe --portable 可单独使用随盘数据。","Pins, aliases and paths stay on this PC, outside exported profiles. Run Nyxuri.exe --portable to use a separate folder beside the app.")}</p>`);
  }
});
document.addEventListener("click",event=>{
  const el=event.target.closest("button");
  if (!el||el.disabled||page!=="apps") return;
  if(el.dataset.display) {appData.mode=el.dataset.display;saveLibrary();renderApps();}
  if(el.dataset.manage) manageApp(el.dataset.manage);
  if(el.dataset.start) nativeAction("launch",el.dataset.start);
});
document.addEventListener("input",event=>{
  if(event.target.dataset.search==="programs") {appData.query=event.target.value;showPrograms();}
});
document.addEventListener("keydown",event=>{
  if (event.isComposing || event.repeat || dialog.open || event.target.dataset.search!=="programs") return;
  if (event.key==="ArrowDown"){
    const first=$("program-grid")?.querySelector("[data-start]");
    if(first){event.preventDefault();first.focus();}
  }
  if (event.key==="Enter" && appData.query.trim()) {
    event.preventDefault();
    const a=visiblePrograms()[0];
    if(a) nativeAction("launch",a.id);
  }
  if (event.key==="Escape") {event.preventDefault();appData.query="";event.target.value="";showPrograms();}
});

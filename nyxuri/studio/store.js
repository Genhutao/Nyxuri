// Built-in catalog. Input files can only select existing IDs, never a
// package name, command, path or site. Platform choices do not affect Linux
// desktop profiles. Only the companion can identify or invoke WinGet.
const shopIndex=new Map(apps.map(a=>[a.id,a]));
const shopGroups={
  all:["全部","All","apps"],creative:["创意","Creative","palette"],development:["开发","Development","code"],
  office:["办公","Productivity","book"],utilities:["工具","Utilities","tuning"],media:["媒体","Media","music"],
  browser:["浏览","Browsers","globe"],communication:["通讯","Communication","messages"]
};
const groupName=id=>tr(...shopGroups[id]);
// Starter sets reference the same catalog as individual cards. They only
// add bookmarks, so a selection never becomes a batch installation request.
const starterSets={
  creative:[
    ["插画与排版","Draw & publish",["krita","inkscape","scribus","gimp"]],
    ["摄影后期","Photo studio",["darktable","rawtherapee","gimp","syncthing"]],
    ["独立游戏","Indie games",["godot","blender","krita","audacity","git"]]
  ],
  development:[
    ["开发起步","Developer basics",["git","zed","github-cli","nodejs"]],
    ["终端工具","Terminal tools",["wezterm","neovim","ripgrep","fd","fzf","bat"]],
    ["编译工具","Build tools",["git","cmake","go","rustup"]]
  ],
  media:[
    ["录制与剪辑","Record & edit",["obs","kdenlive","audacity","handbrake"]],
    ["影音资料库","Media library",["vlc","picard","kodi","ffmpeg"]],
    ["音乐创作","Make music",["musescore","audacity","ffmpeg"]]
  ],
  office:[
    ["装机常用","Everyday essentials",["firefox","7zip","libreoffice","vlc","keepassxc"]],
    ["阅读与研究","Read & research",["zotero","obsidian","xournalpp","calibre","okular"]],
    ["跨设备协作","Across devices",["syncthing","kdeconnect","bitwarden","thunderbird"]]
  ]
};
let choosingSet="office", kitSelection=new Set();
function kitItems(group) {
  return [...new Set(starterSets[group].flatMap(row=>row[2]))];
}
function chooseSet(group) {
  choosingSet=group;
  kitSelection=new Set();
  const options=Object.keys(starterSets).map(key=>`<button data-setgroup="${key}" aria-pressed="${key===group}">
    ${groupName(key)}</button>`).join("");
  const tabs=`<div class="seg kit-tabs">${options}</div>`;
  const sections=starterSets[group].map(([cn,en,ids],i)=>{
    const cards=ids.map(id=>{
      const app=shopIndex.get(id),saved=shop.saved.has(id);
      return `<button class="kit-app" data-kit="${id}" aria-pressed="${saved}" ${saved?"disabled":""}>
        ${logo(app)}<span><b>${esc(app.name)}</b><small>${saved?tr("已在清单中","Already saved"):esc(app.tags[zh?0:1])}</small></span>
        <i>${icon("check")}</i></button>`;
    }).join("");
    return `<section><div class="line"><h3>${tr(cn,en)}</h3>
      <button class="link" data-allset="${i}"></button></div><div class="kit-grid">${cards}</div></section>`;
  }).join("");
  const photo=group==="office"?"":`<div class="kit-photo"><img src="${banners[group]}" alt=""></div>`;
  show("kit",tr("挑选工具组合","Choose a toolkit"),
    `${tabs}${photo}<p class="muted">${tr("每款都支持 Windows 和 Arch。勾选后加入清单，不会安装。","All work on Windows and Arch. Select apps to save them without installing.")}</p>
    <div class="kit-sections">${sections}</div>`,
    button("browseGroup",tr("浏览分类","See category"),"arrow","btn border")+
    button("addKit",tr("加入清单","Save to list"),"bookmark","btn primary",'disabled'));
  dialog.scrollTop=0;
  updateSet();
}
function updateSet() {
  const size=kitSelection.size;
  const confirm=dialog.querySelector('[data-action="addKit"]');
  confirm.disabled=!size;
  confirm.querySelector("span").textContent=tr("加入清单","Save to list")+(size?" · "+size:"");
  for(const item of dialog.querySelectorAll("[data-kit]"))
    item.setAttribute("aria-pressed",String(item.disabled||kitSelection.has(item.dataset.kit)));
  for(const b of dialog.querySelectorAll("[data-allset]")) {
    const keys=starterSets[choosingSet][Number(b.dataset.allset)][2].filter(key=>!shop.saved.has(key));
    const selected=keys.every(key=>kitSelection.has(key));
    b.disabled=!keys.length;b.dataset.checked=String(selected);
    b.textContent=!keys.length?tr("已收藏","Saved"):selected?tr("取消全选","Deselect all"):tr("全选","Select all");
  }
}
document.addEventListener("click",event=>{
  if(modal!=="kit")return;
  const b=event.target.closest("button");
  if(!b||b.disabled)return;
  const {setgroup,kit,allset}=b.dataset;
  if(setgroup && setgroup!==choosingSet && Object.hasOwn(starterSets,setgroup)) {
    const saved=kitSelection;
    chooseSet(setgroup);kitSelection=saved;updateSet();
    dialog.querySelector(`[data-setgroup="${setgroup}"]`).focus({preventScroll:true});
  } else if (kit) {
    if(kitSelection.has(kit))kitSelection.delete(kit);else kitSelection.add(kit);
    updateSet();
  } else if(allset!=null) {
    for(const id of starterSets[choosingSet][Number(allset)][2]) {
      if(b.dataset.checked==="true")kitSelection.delete(id);
      else if(!shop.saved.has(id))kitSelection.add(id);
    }
    updateSet();
  }
});
const features=[
  ["creative","创意工作室","Creative studio","从手绘、修图到三维建模，给灵感备齐工具。","Draw, retouch and model in three dimensions."],
  ["development","开发工作台","Developer desk","挑选编辑器、终端和版本管理工具。","Pick your editor, terminal and version control tools."],
  ["media","影音制作间","Sound & screen","录制、剪辑、转码，完成下一部作品。","Capture, edit and encode your next production."]
];
const leadApps=["krita","firefox","vscode","obsidian","blender","vlc","telegram","7zip","inkscape","git","thunderbird","obs","keepassxc","libreoffice","zed","audacity"];
const shop={
  category:"all",target:host.active?"winget":"all",query:"",slide:0,sort:"featured",
  saved:new Set(),pending:[],view:"cards",status:"all",packages:new Map(),
  checking:false,checked:false,result:"",ongoing:new Map(),notice:"",infoId:""
};
const savedShop=stored("store.v1",{});
if(Array.isArray(savedShop.ids)) shop.saved=new Set(savedShop.ids.filter(id=>shopIndex.has(id)));
if(["rows","cards"].includes(savedShop.view)) shop.view=savedShop.view;
if(["winget","arch","both","all"].includes(savedShop.target)) shop.target=savedShop.target;
function rememberShop() {
  keep("store.v1",{ids:[...shop.saved],view:shop.view,target:shop.target});
}
const markFallback={
  qutebrowser:["globe","2570BC"],chromium:["globe","4274C6"],darktable:["sun","675095"],
  scribus:["edit","135FCA"],rawtherapee:["image","536DBC"],synfig:["layers","3779C0"],
  okular:["book","086ECC"],xournalpp:["edit","B3542F"],calibre:["book","82441D"],
  vscode:["code","087AC1"],"code-oss":["code","24659E"],geany:["code","99702C"],alacritty:["term","CC432E"],
  ripgrep:["search","4D59B8"],fzf:["search","26745A"],"7zip":["7z","282B35"],kdeconnect:["home","0879C8"],
  fd:["folder","176C99"],bat:["list","5048B0"],fastfetch:["term","247995"],powertoys:["tuning","6B5EBC"],
  "windows-terminal":["term","242933"],qq:["QQ","247DBA"],handbrake:["play","CF5D0D"],
  shotcut:["layers","048390"],picard:["music","8B4A9B"],audacious:["music","17699F"]
};
const logoCache=new Map();
function logo(app) {
  if(logoCache.has(app.id))return logoCache.get(app.id);
  const mark=marks[app.id];
  const [symbol,color]=markFallback[app.id]||[shopGroups[app.category][2],"6269C6"];
  const paint=mark?.hex||color;
  const [r,g,b]=[0,2,4].map(i=>parseInt(paint.slice(i,i+2),16));
  const light=(r*299+g*587+b*114)/1000>188;
  const art=mark ? `<svg viewBox="0 0 24 24" fill="currentColor"><path d="${esc(mark.path)}"/></svg>`
    : Object.hasOwn(paths,symbol)?icon(symbol):`<b>${esc(symbol)}</b>`;
  const image=`<span class="mark" aria-hidden="true" style="--logo:#${paint};--tile-ink:${light?"#1d243a":"#fff"}">${art}</span>`;
  logoCache.set(app.id,image);
  return image;
}
function sourceLine(app) {
  return (app.winget?`<span>${icon("windows")}Windows</span>`:"")+
    (app.arch?`<span>${icon("arch")}Arch</span>`:"");
}
function currentStatus(a) {
  if (shop.ongoing.has(a.winget)) return "pending";
  return shop.packages.get(a.winget)?.state||"unknown";
}
function stateTitle(s) {
  return ({
    pending:tr("已发起","Requested"), installed:tr("已安装","Installed"), update:tr("可更新","Update available"),
    absent:tr("未检测到","Not detected"),unknown:tr("尚未确认","Unverified")
  })[s]||"";
}
const order=new Map(leadApps.map((id,n)=>[id,n]));
const indexedApps=new Map(apps.map(a=>[a.id,
  [a.name,a.id,a.zh,a.en,a.arch,a.winget,...a.tags,...shopGroups[a.category].slice(0,2)]
    .join(" ").normalize("NFKC").toLocaleLowerCase()]));
function shopList() {
  const words=tokens(shop.query);
  const rows=apps.filter(app=>{
    if(shop.target==="both" && (!app.arch||!app.winget)) return false;
    if(["winget","arch"].includes(shop.target) && !app[shop.target]) return false;
    if(shop.category!=="all" && shop.category!==app.category) return false;
    if(shop.status==="saved" && !shop.saved.has(app.id)) return false;
    if(shop.status==="installed" && !["installed","update"].includes(currentStatus(app))) return false;
    if(shop.status==="update" && currentStatus(app)!=="update") return false;
    return words.every(word=>indexedApps.get(app.id).includes(word));
  });
  if (shop.sort==="name") rows.sort((a,b)=>nameOrder.compare(a.name,b.name));
  else if (shop.category==="all") rows.sort((a,b)=>(order.get(a.id)??999)-(order.get(b.id)??999));
  return rows;
}
function shopBookmark(app) {
  const on=shop.saved.has(app.id);
  return button("bookmark",(on?tr("从清单移除 ","Remove from list · "):tr("加入清单 ","Save to list · "))+app.name,"bookmark",
    "round sm save-item"+(on?" active":""),`data-app="${app.id}" aria-pressed="${on}"`);
}
function shopCard(a) {
  const status=currentStatus(a);
  const short=host.active && status!=="unknown" && status!=="absent";
  return `<article class="shop-card" data-app-id="${a.id}">
    <button class="card-open" data-shop="${a.id}" aria-label="${esc(a.name+" · "+tr("查看详情","View details"))}">
      <span class="store-identity row">${logo(a)}<span class="store-title">
        <strong>${esc(a.name)}</strong><small>${esc(a.tags[zh?0:1]||groupName(a.category))}</small></span></span>
      <span class="store-caption">${esc(zh?a.zh:a.en)}</span>
      <span class="card-meta"><span class="platforms">${sourceLine(a)}</span>
        <span class="inspect${short?" status-"+status:""}">${short?stateTitle(status):tr("详情","Details")}${icon("next")}</span></span>
    </button>${shopBookmark(a)}</article>`;
}
function drawFeature() {
  const item=features[shop.slide], [category,title,en,caption,subtitle]=item;
  const box=$("feature");
  box.className="feature "+category;
  box.innerHTML=`<img src="${banners[category]}" alt="">
    <div class="feature-text">
      <small>${icon("spark")}${tr("本期精选","CURATED FOR YOU")}</small>
      <h2>${tr(title,en)}</h2><p>${tr(caption,subtitle)}</p>
      ${button("explore",tr("浏览专题","Explore collection"),"arrow","btn feature-go")}
    </div><div class="carousel row">
      ${button("backFeature",tr("上一专题","Previous collection"),"prev","round sm")}
      <span>${shop.slide+1} / ${features.length}</span>
      ${button("nextFeature",tr("下一专题","Next collection"),"next","round sm")}</div>`;
}
const groupButtons=()=>Object.entries(shopGroups).map(([key,value])=>`<button data-category="${key}"
  aria-pressed="${shop.category===key}" class="category${shop.category===key?" active":""}">${icon(value[2])}${groupName(key)}</button>`).join("");
// Keep the 75 built-in cards for this render only. Searching and sorting
// reuse parsed DOM (including vector marks). A status/locale refresh clears it.
const cardNodes=new Map();
function fillShop(rows) {
  const results=$("results");
  const missing=rows.filter(a=>!cardNodes.has(a.id));
  if(missing.length) {
    const factory=document.createElement("template");
    factory.innerHTML=missing.map(shopCard).join("");
    for(const card of factory.content.children)cardNodes.set(card.dataset.appId,card);
  }
  const cards=rows.map(a=>cardNodes.get(a.id));
  if(cards.length===results.childElementCount && cards.every((node,i)=>node===results.children[i]))return;
  results.replaceChildren(...cards);
}
function shopRows() {
  if(page!=="store")return;
  const rows=shopList();
  const show=shop.category==="all" && !shop.query.trim() && shop.status==="all";
  const banner=$("feature");
  banner.hidden=!show;
  if(show && !banner.children.length)drawFeature();
  $("shop-count").textContent=tr("共 "+rows.length+" 款",rows.length+(rows.length===1?" app":" apps"));
  $("results").className="shop-list "+shop.view;
  if(rows.length)fillShop(rows);
  else $("results").innerHTML=
    `<div class="empty-list">${icon("search")}<h2>${tr("没有符合条件的程序","No matching apps")}</h2>
    <p>${tr("换个关键词，或者清除平台和分类筛选。","Try another term or clear the filters.")}</p>
    ${button("clearShop",tr("清除筛选","Clear filters"),"refresh","btn tonal")}</div>`;
  const clear=$("clear-search");
  clear.hidden=!shop.query;
  const other=$("online-search");
  if (other) {
    const canSearch=!!shop.query.trim() && shop.target!=="arch";
    other.hidden=!canSearch;
    other.innerHTML=canSearch?button("searchSource",tr("在 WinGet 中搜索更多","Search more on WinGet"),"globe","btn tonal",shop.checking?"disabled":""):"";
  }
}
function refreshShop() {
  const mark=remember();
  renderStore();
  returnFocus(mark);
}
function renderStore() {
  cardNodes.clear();
  const systems=[["all",tr("所有平台","All platforms")],["winget","Windows"],["arch","Arch Linux"],["both",tr("双平台","Both platforms")]];
  const states=[["all",tr("全部状态","All statuses")],["saved",tr("已收藏","Saved")]];
  if(host.active && shop.checked) states.push(["installed",tr("已安装","Installed")],["update",tr("可更新","Updatable")]);
  const listLabel=tr("我的清单","My list");
  $("store").innerHTML=`<div class="shop-head line">
    <h1>${tr("程序商店","App store")}</h1>
    <div class="shop-search">${search("shop",tr("搜索应用、用途或包名","Search by app, task or package ID"),shop.query)}
    <button type="button" id="clear-search" data-action="eraseQuery" aria-label="${tr("清除搜索","Clear search")}">${icon("close")}</button></div>
    <div class="row">
      ${host.active?button("checkApps",shop.checking?tr("检查中…","Checking…"):tr("检查安装状态","Check installs"),"refresh","btn border query-button",shop.checking?"disabled":""):""}
      <button data-action="collection" class="btn primary">${icon("bookmark")}${listLabel}<span class="counter" id="saved-count">${shop.saved.size}</span></button>
    </div></div>
    <div id="feature" hidden></div>
    <div class="categories">${groupButtons()}</div>
    <div class="shop-tools line"><small id="shop-count" role="status"></small>
      <div class="row list-tools">
        ${drop("shop/target",tr("平台","OS"),systems,shop.target)}
        ${drop("shop/status",tr("状态","Status"),states,shop.status)}
        ${drop("shop/sort",tr("排序","Order"),[["featured",tr("推荐顺序","Featured")],["name",tr("名称排序","Name")]],shop.sort)}
        <div class="view-switch row">
          ${button("cards",tr("卡片","Cards"),"library","round sm"+(shop.view==="cards"?" active":""),'aria-pressed="'+(shop.view==="cards")+'"')}
          ${button("rows",tr("列表","List"),"list","round sm"+(shop.view==="rows"?" active":""),'aria-pressed="'+(shop.view==="rows")+'"')}
        </div>
      </div>
    </div>
    <div id="pkgstatus" aria-live="polite"></div>${host.active?'<div id="online-search" hidden></div>':""}
    <div id="results"></div>`;
  updatePackageNotice();
  shopRows();
}
function updatePackageNotice() {
  const target=$("pkgstatus");
  if(!target)return;
  const progress=[...shop.ongoing.values()].join(" · ");
  const text=shop.checking?tr("正在读取 WinGet 返回的安装状态…","Checking WinGet for installed packages…"):
    progress?tr("请在安装窗口继续操作。","Continue in the installer. ")+progress:shop.notice;
  target.innerHTML=text?`<div class="line status-line">${esc(text)}
    ${shop.checking||progress?"":button("closeStatus",tr("关闭","Dismiss"),"close","round sm")}</div>`:"";
}
function cmdFor(a,os) {
  if(os==="arch") return a.arch?"sudo pacman -S --needed "+a.arch:"";
  if (!a.winget) return "";
  const upgrade=currentStatus(a)==="update";
  return "winget "+(upgrade?"upgrade":"install")+" --id "+a.winget+" --exact --source winget --interactive"+(upgrade?"":" --no-upgrade");
}
function platformBlock(a,os) {
  if(!a[os])return "";
  const win=os==="winget", state=currentStatus(a), meta=shop.packages.get(a.winget);
  const action=state==="update"?"upgrade":"install";
  const ctl=host.active && win && !["installed","pending"].includes(state);
  const status=win && host.active?`<div class="row pkg-state"><b>${stateTitle(state)}</b>
    <small>${esc([meta?.version,meta?.availableVersion].filter(Boolean).join(" → "))}</small></div>`:"";
  return `<div class="package-row">
    <div class="line"><strong class="row">${icon(win?"windows":"arch")}${win?"Windows · WinGet":"Arch Linux · pacman"}</strong>
      ${ctl?button(action,tr(action==="upgrade"?"更新":"安装",action==="upgrade"?"Update":"Install"),"download","btn primary",shop.checking?"disabled":""):""}</div>
    <small>${esc(a[os])}</small>${status}
    <div class="cmdline"><code>${esc(cmdFor(a,os))}</code>
      ${button("copyCmd",tr("复制命令","Copy command"),"copy","round sm",'data-source="'+os+'"')}</div>
    </div>`;
}
function shopDetails(id) {
  const a=shopIndex.get(id);
  if(!a)return;
  shop.infoId=id;
  const saved=shop.saved.has(id);
  const web=host.active?button("website",tr("官方网站","Website"),"external","link"):
    `<a class="link row" href="${esc(a.website)}" target="_blank" rel="noopener noreferrer">${icon("external")}${tr("官方网站","Website")}</a>`;
  const tag=marks[a.id];
  const credits=tag?`<details><summary>${tr("图标出处","Icon credit")}</summary><small>${esc(tag.credit||tag.title)} · Simple Icons 15.20.0
    ${esc(tag.license||"")}<br>${esc(tag.source)}</small></details>`:"";
  const hint=host.active?tr("安装会再显示系统确认窗口。实际下载和许可由安装程序处理。","Installation requires a second confirmation. The installer handles downloads and licenses."):
    tr("浏览器无法安装程序。请在对应系统检查来源和命令后再运行。","Review the source and command on the target platform. Your browser cannot install apps.");
  const first=shop.target==="arch"?"arch":"winget";
  show("shop",groupName(a.category),`<div class="store-identity row">${logo(a)}<div class="store-title">
    <h2>${esc(a.name)}</h2>${web}</div></div>
    <p>${esc(zh?a.zh:a.en)}</p>
    ${platformBlock(a,first)}${platformBlock(a,first==="arch"?"winget":"arch")}
    <small>${hint}</small>${credits}`,
    button("toggleSaved",saved?tr("移出清单","Remove from list"):tr("加入清单","Save to list"),saved?"check":"bookmark","btn tonal")+
    button("close",tr("完成","Done"),"","btn border"));
}
function queryDialog() {
  show("checkApps",tr("检查安装状态","Check installation status"),
    `<p>${tr("使用本机 WinGet 核对商店中的 Windows 软件。WinGet 可能联网刷新软件源。不会安装程序或自动接受许可。","WinGet may contact its source to identify installed catalog apps. This does not install anything or accept licenses.")}</p>
    <div class="cmdline"><code>winget list --source winget --disable-interactivity</code></div>
    <small>${tr("只在当前窗口保存状态。无法可靠识别的版本会标为未确认。","Only this window retains the result. Ambiguous entries remain unverified.")}</small>`,
    button("close",tr("取消","Cancel"),"","btn border")+button("scanPackages",tr("开始检查","Check now"),"refresh","btn primary"));
}
async function inspectPackages() {
  closeDialog();
  if (!host.active||shop.checking) return;
  shop.checking=true;shop.notice="";refreshShop();
  try {
    const result=await host.request("packages","",75000);
    shop.packages=new Map(result.items.map(row=>[row.id,row]));
    const labels={
      source_agreement:tr("请先在终端运行 winget list --source winget，核对软件源协议。","Review the source agreement by running winget list --source winget in a terminal."),
      source_unavailable:tr("无法连接 WinGet 源，请检查网络或软件源设置。","Could not reach WinGet. Check the network and source settings."),
      partial:tr("只识别了部分包，其余状态尚未确认。","Partial results. Unrecognized packages remain unverified."),
      unsupported_output:tr("无法识别 WinGet 的输出格式。","WinGet returned an unrecognized format."),
      query_failed:tr("查询失败。请先在终端检查 WinGet 软件源及协议状态。","Query failed. Review WinGet sources and agreements in a terminal.")
    };
    shop.result=result.code;
    shop.checked=["ok","partial"].includes(shop.result);
    const list=[...shop.packages.values()];
    const installed=list.filter(a=>["installed","update"].includes(a.state)).length;
    const updates=list.filter(a=>a.state==="update").length;
    shop.notice=shop.result==="ok"?tr(`已识别 ${installed} 款已安装软件，其中 ${updates} 款可更新。`,
      `Detected ${installed} installed apps including ${updates} updates.`):labels[shop.result]||problem(shop.result);
  } catch(e) {shop.notice=problem(e.message);shop.checked=false;shop.packages.clear();}
  finally {
    shop.checking=false;
    if (!shop.checked && !["all","saved"].includes(shop.status))shop.status="all";
    if(page==="store") refreshShop();
  }
}
async function packageOperation(op) {
  const a=shopIndex.get(shop.infoId);
  if(!a||!host.active)return;
  if(op!=="website" && shop.ongoing.has(a.winget))return;
  if(op!=="website"){shop.ongoing.set(a.winget,a.name);closeDialog();refreshShop();}
  try {
    const result=await host.request(op,a.id,300000);
    if(!result.ok) {
      if(op!=="website")shop.ongoing.delete(a.winget);
      if(result.code!=="cancelled") toast(problem(result.code));
    }
  } catch(e) {if(op!=="website")shop.ongoing.delete(a.winget);toast(problem(e.message));}
  if(page==="store"&&op!=="website") refreshShop();
}
function packageFinished(info) {
  shop.ongoing.delete(info.id);
  shop.packages.delete(info.id);
  const a=apps.find(a=>a.winget===info.id)||sourceSearch.rows.find(row=>row.id===info.id);
  const text=info.code==="exit_ok"?tr("安装程序已退出，请重新检查安装状态。","Installer exited. Check installs again."):
    info.code==="exit_failed"?tr("安装未完成，请查看 WinGet 窗口。","Installation did not complete. Check the WinGet window."):
      tr("无法确认安装结果，请重新检查。","Could not confirm the result. Check again.");
  shop.notice=(a?a.name+" · ":"")+text;
  if(page==="store")refreshShop();
  if(modal==="shop" && a?.id===shop.infoId)shopDetails(a.id);
  if(modal==="online")paintSource();
  if(info.code==="exit_ok" && appData.status==="ready") {
    appData.status="idle";if(page==="apps")scanApps();
  }
  toast(shop.notice);
}

function saveFavorite(id) {
  cardNodes.delete(id);
  if (!shopIndex.has(id))return;
  if (shop.saved.has(id))shop.saved.delete(id);else shop.saved.add(id);
  rememberShop();
  const counter=$("saved-count");
  if(counter)counter.textContent=shop.saved.size;
  if(shop.status==="saved")shopRows();
  else {
    const old=document.querySelector(`.save-item[data-app="${id}"]`);
    const focus=old===document.activeElement;
    if(old)old.outerHTML=shopBookmark(shopIndex.get(id));
    if(focus)document.querySelector(`.save-item[data-app="${id}"]`)?.focus({preventScroll:true});
  }
}
function selectionText() {
  const lines=["Nyxuri · "+tr("程序清单","App list"),"",
    tr("这些是供核对的命令。按需单独执行，先检查软件来源、权限和许可。","Review sources, permissions and licenses before running individual commands."),""];
  for (const id of shop.saved) {
    const a=shopIndex.get(id);
    lines.push(a.name,"  "+a.website);
    if(a.winget) lines.push("  Windows   "+cmdFor(a,"winget"));
    if(a.arch) lines.push("  Arch      "+cmdFor(a,"arch"));
    lines.push("");
  }
  return lines.join("\r\n");
}
function showCollection() {
  const saved=[...shop.saved].map(id=>shopIndex.get(id));
  const count=saved.length;
  const label=tr("我的清单","My list");
  const rows=saved.map(a=>`<div class="line wish-item"><div class="row">${logo(a)}
    <div><strong>${esc(a.name)}</strong><small class="platforms">${sourceLine(a)}</small></div></div>
    ${button("removeSaved",tr("移除 ","Remove ")+a.name,"close","round sm",'data-app="'+a.id+'"')}</div>`).join("");
  show("collection",label+" · "+count,`<p>${count?tr("保存清单可以在其他电脑上继续挑选。导入只合并这里的收藏。","Take your list to another PC. Imports only merge saved apps."):
    tr("在应用卡片上点击书签，就能把需要的程序集中到这里。","Use the bookmark on an app to save it here.")}</p>
    ${count?'<div class="wish-items">'+rows+'</div>':""}
    <div class="row wish-actions">${button("kits",tr("工具组合","Toolkits"),"layers","link")}
      ${button("loadList",tr("导入清单","Import list"),"upload","link")}
      ${count?button("saveList",tr("导出清单","Export list"),"download","link"):""}
      ${count?button("savePlan",tr("保存命令清单","Save commands"),"list","link"):""}</div>
    <small>${tr("JSON 清单只记录软件编号。TXT 记录官网和可单独运行的命令。不会自动安装。","JSON stores catalog IDs. TXT includes websites and individual commands. Neither installs software.")}</small>`,
    count?button("viewSaved",tr("查看收藏","Browse saved"),"bookmark","btn primary"):button("close",tr("继续浏览","Browse"),"next","btn primary"));
}
function parseSelection(text) {
  const data=uniqueJSON(text);
  if(!data||data.nyxuriApps!==1||Object.keys(data).length!==2||!Array.isArray(data.apps)||
    data.apps.length>shopIndex.size||data.apps.some(id=>!shopIndex.has(id))||new Set(data.apps).size!==data.apps.length)
    throw Error("Invalid collection");
  return data.apps;
}
async function importSelection(file) {
  if(!file)return;
  try {
    if(file.size>65536)throw Error();
    const names=parseSelection(new TextDecoder("utf-8",{fatal:true}).decode(await file.arrayBuffer()));
    shop.pending=names.filter(id=>!shop.saved.has(id));
    if(!shop.pending.length) return show("sameList",tr("清单没有变化","List unchanged"),
      `<p>${tr("没有需要添加的程序。","There are no new apps to save.")}</p>`,button("collection",tr("返回清单","Back to list"),"prev","btn tonal"));
    show("listMerge",tr("合并清单","Merge lists"),
      `<p>${tr("保留已有收藏，并加入以下程序。","Keep your saved apps and add these entries.")}</p>
      <div class="wish-items">${shop.pending.map(id=>`<div class="wish-item">${esc(shopIndex.get(id).name)}</div>`).join("")}</div>`,
      button("collection",tr("取消","Cancel"),"","btn border")+button("addSelection",tr("加入清单","Merge"),"check","btn primary"));
  } catch {
    show("invalidList",tr("无法读取清单","Could not load list"),
      `<p>${tr("请使用由程序商店导出的 Nyxuri-Apps.json，不能包含未知的程序。","Use a Nyxuri-Apps.json file containing only recognized app IDs.")}</p>`,
      button("collection",tr("返回清单","Back to list"),"prev","btn tonal"));
  }
}
function setFeature(step) {
  shop.slide=(shop.slide+features.length+step)%features.length;
  drawFeature();
  $("feature").querySelector(step>0?'[data-action="nextFeature"]':'[data-action="backFeature"]')?.focus({preventScroll:true});
}
function resetShop() {Object.assign(shop,{target:"all",category:"all",query:"",status:"all",sort:"featured"});}
Object.assign(actions,{
  checkApps:queryDialog,scanPackages:inspectPackages,
  closeStatus(){shop.notice="";updatePackageNotice();},
  eraseQuery(){shop.query="";document.querySelector('[data-search="shop"]').value="";shopRows();focusSearch();},
  cards(){shop.view="cards";rememberShop();refreshShop();},
  rows(){shop.view="rows";rememberShop();refreshShop();},
  collection:showCollection,
  addSelection(){shop.pending.forEach(id=>shop.saved.add(id));shop.pending=[];rememberShop();refreshShop();showCollection();},
  loadList(){$("wishlistfile").click();},
  saveList(){localDownload("Nyxuri-Apps.json",JSON.stringify({nyxuriApps:1,apps:[...shop.saved]},null,2)+"\n");},
  savePlan(){localDownload("Nyxuri-Apps.txt","\uFEFF"+selectionText(),"text/plain;charset=utf-8");},
  viewSaved(){closeDialog();resetShop();shop.status="saved";renderStore();},
  clearShop(){resetShop();rememberShop();renderStore();},
  nextFeature(){setFeature(1);},backFeature(){setFeature(-1);},
  explore(){chooseSet(features[shop.slide][0]);},
  kits(){chooseSet("office");},
  browseGroup(){
    closeDialog();shop.category=choosingSet;shop.query="";shop.status="all";
    renderStore();document.querySelector(".category.active")?.focus({preventScroll:true});
  },
  addKit(){
    if(modal!=="kit"||!kitSelection.size)return;
    const supported=new Set(Object.keys(starterSets).flatMap(kitItems));
    for(const id of kitSelection)if(shopIndex.has(id)&&supported.has(id))shop.saved.add(id);
    kitSelection.clear();rememberShop();refreshShop();showCollection();dialog.scrollTop=0;
  },
  toggleSaved(){saveFavorite(shop.infoId);shopDetails(shop.infoId);},
  install(){packageOperation("install");},upgrade(){packageOperation("upgrade");},website(){packageOperation("website");},
  storeHelp(){
    show("storeHelp",tr("程序商店","App store"),`<p>${tr("目录随 Nyxuri 发布，搜索与收藏完全离线。目录中的 Windows 软件来自 WinGet，Arch 软件来自官方仓库。请在安装前核对发布者和来源。",
      "The built-in catalog works offline. Package references are from WinGet and the official Arch repositories. Review sources and publishers before installing.")}</p>
      <p>${host.active?tr("检查安装状态会调用本机 WinGet。没有包 ID 的本机程序可能无法匹配，请同时查看程序库。","Checking status uses WinGet. Programs without matching package IDs may still be present in your library."):
      tr("离线网页可以导出清单或复制命令。使用 Windows 版 Nyxuri.exe 可查看本机程序、检查状态和发起安装。","Export lists or copy commands from this offline page. Use Nyxuri.exe for Windows to launch local apps, check packages and start installs.")}</p>
      <p>${tr("按 / 搜索，Ctrl+S 打开清单。桌面插件与软件清单分别保存。","Press / to search or Ctrl+S to open your list. Desktop plugins and app lists are separate.")}</p>
      <small>${tr("部分标识取自 Simple Icons 15.20.0。标识属于各自权利人。来源见应用详情。","Selected marks from Simple Icons 15.20.0. All marks belong to their owners. See each app for credits.")}</small>`);
  }
});
document.addEventListener("input",event=>{
  if(event.target.dataset.search==="shop"){shop.query=event.target.value;shopRows();}
});
document.addEventListener("change",event=>{
  if(event.target.id==="wishlistfile"){
    const file=event.target.files[0];event.target.value="";importSelection(file);
  }
  const key=event.target.dataset.select?.slice(5);
  if(event.target.dataset.select?.startsWith("shop/") && ["target","status","sort"].includes(key)){
    shop[key]=event.target.value;
    if(key==="target")rememberShop();
    shopRows();
  }
});
document.addEventListener("click",event=>{
  const b=event.target.closest("button");
  if(!b||b.disabled||page!=="store")return;
  if(b.dataset.category) {
    shop.category=b.dataset.category;
    document.querySelectorAll("[data-category]").forEach(node=>{
      const active=node.dataset.category===shop.category;
      node.classList.toggle("active",active);node.setAttribute("aria-pressed",String(active));
    });
    shopRows();
  } else if(b.dataset.shop) shopDetails(b.dataset.shop);
  else if(b.dataset.action==="bookmark")saveFavorite(b.dataset.app);
  else if(b.dataset.action==="removeSaved"){saveFavorite(b.dataset.app);showCollection();}
  else if(b.dataset.action==="copyCmd")copyText(cmdFor(shopIndex.get(shop.infoId),b.dataset.source));
});
document.addEventListener("keydown",event=>{
  if (dialog.open||event.isComposing||event.target.dataset.search!=="shop")return;
  if(event.key==="Escape"){event.preventDefault();actions.eraseQuery();}
  if(event.key==="Enter"){
    // Opening a dialog moves focus. The same Enter would also click Close.
    event.preventDefault();
    if(!event.repeat){const first=shopList()[0];if(first)shopDetails(first.id);}
  }
});

// WinGet search is explicit and ephemeral. Results never become part of a
// portable wish list. The host recognizes one-use tokens only for this query.
const sourceSearch={q:"",loading:false,code:"",rows:[],used:new Set()};
function paintSource() {
  const lookup=sourceSearch;
  const text={
    source_agreement:tr("请在终端运行 winget list --source winget 核对软件源协议。","Review source agreements in a terminal using winget list --source winget."),
    source_unavailable:tr("无法连接 WinGet 源。请检查网络和软件源设置。","WinGet is unreachable. Check your network and sources."),
    invalid_query:tr("请输入不超过 80 个字符的名称或包名，勿输入命令。","Enter an app or package name up to 80 characters, not a command."),
    empty:tr("没有找到对应的软件包。","No matching packages."),
    unsupported_output:tr("无法识别当前 WinGet 输出，请尝试更新应用安装程序。","WinGet output was not recognized. Check App Installer."),
    partial:tr("只显示名称、标识和版本完整的部分结果。","Only results with complete fields are shown."),
    ok:tr("请核对包名。结果在重新搜索或十分钟后失效。","Check the package ID. Results expire after ten minutes or a new search."),
    query_failed:tr("查询失败。请在终端核对 WinGet 的来源和协议。","Could not search. Check your WinGet source and agreements."),
    expired:tr("这项结果已失效，请重新搜索。","This result expired. Search again.")
  };
  const message=lookup.loading?tr("正在查询 WinGet…","Searching WinGet…"):lookup.code?
    text[lookup.code]||problem(lookup.code):tr("只在点击搜索后向 WinGet 提交下方关键词。返回的是软件源结果，请自行核对发布者与权限。","Only the search term below is submitted to WinGet when you choose Search. Review the publisher and permissions before installing.");
  const results=lookup.rows.map(item=>{
    const used=lookup.used.has(item.id);
    return `<div class="online-row"><div><strong>${esc(item.name)}</strong><small>${esc(item.packageId)} · ${esc(item.version)}</small></div>
    ${button("getResult",used?tr("已发起","Requested"):tr("安装…","Install…"),"","btn tonal",'data-result="'+item.id+'" '+(used?"disabled":""))}</div>`;
  }).join("");
  show("online",tr("搜索 WinGet 软件源","Search the WinGet source"),
    `<div class="row search-line"><input id="source-query" class="field" maxlength="80"
       aria-label="${tr("包名或名称","Package ID or name")}" value="${esc(lookup.q)}" ${lookup.loading?"disabled":""}>
     ${button("submitSource",tr("搜索","Search"),"search","btn primary",lookup.loading?"disabled":"")}</div>
     <p class="muted" role="status">${esc(message)}</p>
     ${results?'<div class="source-results">'+results+'</div>':""}`,
    button("close",tr("关闭","Close"),"","btn border"));
}
async function submitSource() {
  const current=sourceSearch;
  if(!host.active||current.loading || modal!=="online")return;
  const q=$("source-query").value.trim();
  current.q=q;current.rows=[];current.used.clear();
  if(!/^[\p{L}\p{N}._+][\p{L}\p{M}\p{N} ._+-]{0,79}$/u.test(q)||q.includes(" -")||q.length>80) {
    current.code="invalid_query";paintSource();return;
  }
  current.loading=true;paintSource();
  try {
    const scan=await host.request("search",q,75000);
    current.code=scan.code;
    current.rows=scan.items.filter(r=>/^pkg-[a-f0-9]{32}$/.test(r.id));
  } catch(e){current.code=e.message;}
  finally {current.loading=false;if(modal==="online")paintSource();}
}
async function requestPackage(id) {
  const current=sourceSearch;
  const row=current.rows.find(item=>item.id===id);
  if(!host.active||!row || current.used.has(id))return;
  current.used.add(id);shop.ongoing.set(id,row.name);
  paintSource();updatePackageNotice();
  try {
    const result=await host.request("get",id,300000);
    if(!result.ok)throw Error(result.code);
  } catch(e) {
    shop.ongoing.delete(id);current.used.delete(id);
    if(e.message!=="cancelled")current.code=e.message;
    if(modal==="online")paintSource();
    updatePackageNotice();
  }
}
Object.assign(actions,{
  searchSource() {
    if (!sourceSearch.loading && sourceSearch.q!==shop.query.trim()) {
      Object.assign(sourceSearch,{q:shop.query.trim().slice(0,80),rows:[],code:""});
    }
    paintSource();$("source-query")?.focus();
  },submitSource
});
document.addEventListener("keydown",event=>{
  if(!event.isComposing && event.key==="Enter" && event.target.id==="source-query") {
    event.preventDefault();submitSource();
  }
});
document.addEventListener("click",event=>{
  const el=event.target.closest("[data-result]");
  if(el&&!el.disabled&&modal==="online")requestPackage(el.dataset.result);
});

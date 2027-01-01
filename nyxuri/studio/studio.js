"use strict";

// Offline in a browser. The Windows companion talks to its embedded copy
// through an ID-only bridge. Escape all text at the HTML boundary.
const $ = id => document.getElementById(id);
const { catalog, scenes, shortcuts, tones, apps, banners, marks, styles } = JSON.parse($("bundle").textContent);
const byId = new Map(catalog.map(item => [item.id, item]));
const esc = value => String(value).replace(/[&<>"']/g, ch => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
})[ch]);
const paths = {
  cube:"M12 2 2.8 7v10L12 22l9.2-5V7Z M3 7l9 5 9-5 M12 12v10 M7.4 4.5l9.2 5",
  store:"M3 10l2-7h14l2 7 M4 13v7h16v-7 M9 20v-6h6v6 M3 10q3 4 6 0 3 4 6 0 3 4 6 0 M9 10l1-7 M15 10l-1-7",
  apps:"M3 3h8v8H3z M15 3h6v6h-6z M3 15h6v6H3z M13 13h8v8h-8z",
  list:"M4 5h.1M4 12h.1M4 19h.1M8 5h12M8 12h12M8 19h12",
  pin:"M8 3h8l-1 7 4 4v1H5v-1l4-4Z M12 15v6",
  add:"M3 12h18M12 3v18",
  more:"M5 12h.4M11.8 12h.4M18.6 12h.4",
  bookmark:"M6 4q0-1 1-1h10q1 0 1 1v17l-6-4-6 4Z",
  heart:"M12 21 4 13C-2 7 6 0 12 6 18 0 26 7 20 13Z",
  external:"M14 4h6v6M11 13l9-9M10 5H4v15h15v-6",
  windows:"M3 5l8-1v7H3z M14 3.8 21 3v8h-7z M3 14h8v6l-8-1z M14 14h7v7l-7-1z",
  arch:"M3 21 12 3l9 18-6-4c-1-5-5-5-6 0z",
  prev:"M15 5l-7 7 7 7",
  arrow:"M4 12h16m-7-7 7 7-7 7",
  refresh:"M4 10a8 8 0 0 1 14-4l2 3M20 4v5h-5M20 14a8 8 0 0 1-14 4l-2-3M4 20v-5h5",
  music:"M9 17V6l11-3v12M9 17a3 3 0 1 1-3-3h3m11 1a3 3 0 1 1-3-3h3",
  messages:"M3 17V6q0-2 2-2h14q2 0 2 2v10q0 2-2 2H9l-5 3Z M8 9h8M8 13h5",
  book:"M5 3h14v18H5q-2 0-2-2V5q0-2 2-2 M3 18q0-2 2-2h14 M8 7h7",
  star:"M12 2l3 6 7 1-5 5 1 7-6-3-6 3 1-7-5-5 7-1Z",
  flag:"M5 21V4q3-2 7 0t8 0v10q-3 2-8 0t-7 0",
  sort:"M9 5h12M9 10h9M9 15h6 M4 4v16m-2-3 2 3 3-3",
  adjust:"M4 4h16v16H4z M10 4v16 M4 9h6",
  home: "M3 4h18v13H3z M8 21h8 M12 17v4",
  library: "M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z",
  keys: "M4 5h16q2 0 2 2v10q0 2-2 2H4q-2 0-2-2V7q0-2 2-2 M6 9h.1M10 9h.1M14 9h.1M18 9h.1M6 12h.1M10 12h.1M14 12h.1M18 12h.1M8 15.5h8",
  upload:"M12 16V3m-5 5 5-5 5 5 M4 15v4q0 2 2 2h12q2 0 2-2v-4",
  download:"M12 3v13m-5-5 5 5 5-5 M4 16v3q0 2 2 2h12q2 0 2-2v-3",
  sun:"M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0 M12 2v2 M12 20v2 M2 12h2 M20 12h2 M5 5l1.5 1.5 M17.5 17.5 19 19 M5 19l1.5-1.5 M17.5 6.5 19 5",
  moon:"M20.5 14.5A9 9 0 0 1 9.5 3.4a9 9 0 1 0 11 11.1Z",
  edit:"M14.5 5.5l4 4 M4 20l5-1L21 7q.5-.8-.2-1.8l-2-2Q18 2.5 17 3L5 15Z",
  undo:"M9 5 3 11l6 6 M3 11h10q7 0 7 8",
  redo:"M15 5l6 6-6 6 M21 11H11q-7 0-7 8",
  reset:"M4 10a8 8 0 1 1 1 7 M4 4v6h6",
  expand:"M4 9V4h5 M15 4h5v5 M20 15v5h-5 M9 20H4v-5",
  shrink:"M9 4v5H4 M20 9h-5V4 M15 20v-5h5 M4 15h5v5",
  play:"M6 4v16l14-8Z",
  check:"M4 12l5 5L20 6",
  close:"M6 6l12 12M6 18 18 6",
  next:"M9 5l7 7-7 7",
  down:"M5 9l7 7 7-7",
  search:"M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0 M15.5 15.5 21 21",
  image:"M5 3h14q2 0 2 2v14q0 2-2 2H5q-2 0-2-2V5q0-2 2-2 M3 17l5-5 4 4 4-6 5 5 M11 8a2 2 0 1 1-4 0 2 2 0 1 1 4 0",
  wifi:"M2 8a15.5 15.5 0 0 1 20 0 M5.5 12a10 10 0 0 1 13 0 M9 16a5 5 0 0 1 6 0 M12 19h.1",
  volume:"M3 9h4l5-4v14l-5-4H3Z M16 9q3 3 0 6 M19 6q6 6 0 12",
  battery:"M3 6h14q2 0 2 2v8q0 2-2 2H3q-1 0-1-2V8q0-2 1-2 M22 10v4 M5 9v6m3-6v6m3-6v6m3-6v6",
  folder:"M3 6q0-2 2-2h5l3 3h6q2 0 2 2v9q0 2-2 2H5q-2 0-2-2Z M3 10h18",
  term:"M4 6l6 6-6 6 M12 18h8",
  code:"M7 7l-5 5 5 5 M17 7l5 5-5 5 M14 4l-4 16",
  globe:"M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0 M3 12h18 M12 3q-8 9 0 18 8-9 0-18",
  tuning:"M3 6h9m4 0h5 M3 12h3m4 0h11 M3 18h11m4 0h3 M16 6a2 2 0 1 1-4 0 2 2 0 1 1 4 0 M10 12a2 2 0 1 1-4 0 2 2 0 1 1 4 0 M18 18a2 2 0 1 1-4 0 2 2 0 1 1 4 0",
  bell:"M4 17q2-2 2-8a6 6 0 1 1 12 0q0 6 2 8H4 M10 20q2 3 4 0",
  layers:"M2 8l10-5 10 5-10 5Z M2 12l10 5 10-5 M2 16l10 5 10-5",
  shield:"M12 2L4 5v6q0 7 8 11 8-4 8-11V5Z M9 12l2 2 4-4",
  copy:"M9 9h12v12H9z M5 15H3V3h12v2",
  save:"M3 4h14l4 4v12H3Z M7 4v6h9V4 M7 20v-6h10v6",
  info:"M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0 M12 11v5m0-9v.3",
  clock:"M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0 M12 7v5l3 2",
  power:"M12 3v9 M6 6a8.5 8.5 0 1 0 12 0",
  crop:"M6 2v16h16 M2 6h16v16",
  spark:"M11 3q.8 8.4 8 9-7.2.6-8 9-.8-8.4-8-9 7.2-.6 8-9Z M19 3v4 M17 5h4",
  palette:"M12 21a9 9 0 1 1 9-9q0 4-4 4h-2q-2 0-1 2 1 3-2 3 M7 12h.2 M9 8h.2 M13 7h.2 M17 10h.2"
};
function icon(key) {
  return `<svg class="ico" aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="${paths[key] || paths.layers}"/></svg>`;
}
const storageKey = "nyxuri.studio.v1";
let zh = !navigator.language || navigator.language.toLowerCase().startsWith("zh");
const tr = (cn, en) => zh ? cn : en;
const wallNames = {vesper:["月下渡船","Moon ferry"],dawn:["晨光灯塔","First light"],valley:["山谷列车","Green valley"]};
const palettes = {
  "scheme-content":       ["自然","Natural"],
  "scheme-vibrant":       ["鲜明","Vibrant"],
  "scheme-tonal-spot":    ["柔和","Tonal"],
  "scheme-expressive":    ["灵动","Expressive"],
  "scheme-neutral":       ["中性","Neutral"],
  "scheme-monochrome":    ["单色","Mono"],
  "scheme-fidelity":      ["保真","Fidelity"],
  "scheme-fruit-salad":   ["缤纷","Fruit salad"],
  "scheme-rainbow":       ["彩虹","Rainbow"]
};
const systemPlugins = ["shell.bar","shell.launcher","shell.dock","shell.wallpaper","shell.notifications","shell.settings","shell.sidebars","shell.lock","shell.power","shell.clipboard","shell.regionselector","shell.niri"];
const everyday = ["niri","kitty","fish","starship","theme","xdg-desktop-portal", ...systemPlugins];
const presets = {
  daily:[["日常桌面","Everyday"], everyday],
  quiet:[["轻量桌面","Essential"], ["niri","kitty","shell.bar","shell.wallpaper","shell.niri","shell.launcher","shell.settings","shell.lock"]],
  work:[["开发环境","Development"], [...everyday,"zed","fastfetch","fcitx5-rime"]],
  empty:[["空白方案","Blank profile"], []]
};
const legacyPrefs = {scene:"vesper", dark:true, scheme:"scheme-content", opacity:88, corners:100, blur:true,
  clock12:false, dock:"bottom", iconSize:40, launcher:"spotlight", grid:false, notice:"top-right", seconds:5};
const defaults={...legacyPrefs,density:100,fontScale:100,strong:false,edge:false,edgeOpacity:35,
  contentFade:90,motion:"expressive",speed:100,reduce:false};
const options = {motion:["expressive","standard"],
  scene:Object.keys(wallNames),scheme:Object.keys(palettes), dock:["left","bottom","right"],
  launcher:["spotlight","edge"],notice:["top-left","top-right","bottom-left","bottom-right"]
};
const limits = {opacity:[0,100], corners:[0,200], iconSize:[28,60], seconds:[1,30],density:[75,125],
  fontScale:[75,150],edgeOpacity:[0,100],contentFade:[0,95],speed:[50,200]};
const clone = value => JSON.parse(JSON.stringify(value));
const ids = list => list.filter(id => byId.has(id)).map(id => ({id}));
const profile = (name, plugins) => ({schemaVersion:1,name,plugins});
const initial = () => ({profile:profile(tr("我的桌面","My desktop"),ids(everyday)),prefs:{...defaults}});
let state = initial(), page = "home", tab = "appearance", modal = "", view = "desktop";
let filter = "all", query = "", keyQuery = "", current = "", dark = false, saved = false;
let before = [], after = [], toastTimer, frame;
const mobile = matchMedia("(max-width:810px)");
const validName = name => typeof name === "string" && name.trim() === name && name && name !== "." && name !== ".."
  && !/[\p{C}/\\]/u.test(name) && new TextEncoder().encode(name).length <= 255;

function checkedProfile(data) {
  const invalid = () => {throw Error(tr("这不是有效的 Nyxuri 方案。","This file is not a valid Nyxuri profile."));};
  if (!data || data.schemaVersion !== 1 || !Array.isArray(data.plugins) || data.plugins.length > 1024
      || Object.keys(data).some(k=> !["schemaVersion","plugins","name"].includes(k))
      || ("name" in data && !validName(data.name))) invalid();
  const seen = new Set();
  for (const item of data.plugins) {
    if (!item || !validName(item.id) || seen.has(item.id)
        || Object.keys(item).some(k=> !["id","form","slots"].includes(k))) invalid();
    const m = byId.get(item.id);
    if (!m) throw Error(tr(`内置目录中没有 ${item.id}，请在目标主机用 profile plan 核对。`,
                            `${item.id} is not bundled. Use profile plan on the target host.`));
    if ("form" in item && !m.forms.includes(item.form)) invalid();
    if ("slots" in item && (!item.slots || typeof item.slots!=="object" || Array.isArray(item.slots))) invalid();
    for (const [key,value] of Object.entries(item.slots || {})) {
      if (!Object.hasOwn(m.slots,key) || !m.slots[key].variants.includes(value)) invalid();
    }
    seen.add(item.id);
  }
  return profile(data.name || tr("导入的桌面","Imported desktop"),clone(data.plugins));
}
function checkedPrefs(raw) {
  const prefs = {...defaults};
  if (!raw) return prefs;
  for (const [k,d] of Object.entries(defaults)) {
    const v = raw[k];
    if (typeof d !== typeof v) continue;
    if (options[k] && !options[k].includes(v)) continue;
    if (limits[k] && (!Number.isInteger(v) || v<limits[k][0] || v>limits[k][1])) continue;
    prefs[k] = v;
  }
  const spatial=spatialOverrides(raw);
  if (spatial) prefs.spatial=spatial;
  return prefs;
}
function restore() {
  try {
    const draft = JSON.parse(localStorage.getItem(storageKey));
    if (draft) {
      zh = draft.zh !== false;
      dark = draft.dark === true;
      state = {profile:checkedProfile(draft.profile),prefs:checkedPrefs(draft.prefs)};
      saved = true;
    }
  } catch { /* A sandboxed file or private browser can work without storage. */ }
  initUI();
}
function save() {
  try { localStorage.setItem(storageKey,JSON.stringify({...state,zh,dark})); saved=true; }
  catch { saved=false; }
}
function update(mutator, redraw=true) {
  const old = clone(state);
  mutator(state);
  if (JSON.stringify(old) === JSON.stringify(state)) return;
  before.push(old); if (before.length>60) before.shift();
  after = []; save();
  if (redraw) render();
}
function step(undo) {
  const from = undo?before:after;
  if (!from.length) return;
  (undo?after:before).push(state);
  state=from.pop();
  save(); render();
}
const selected = id => state.profile.plugins.find(item=>item.id === id);
function choosePlugin(id,on) {
  if (!byId.has(id)) return;
  update(({profile:p})=>{
    if (on) {
      const add = uid => {
        if (!byId.has(uid) || selected(uid)) return;
        p.plugins.push({id:uid});
        byId.get(uid).dependencies.forEach(add);
      };
      add(id);
    } else {
      const parent=p.plugins.find(item=>byId.get(item.id).dependencies.includes(id));
      if (parent) return toast(tr(`请先取消 ${parent.id}`,`Deselect ${parent.id} first`));
      p.plugins=p.plugins.filter(item=>item.id!==id);
    }
  });
}
function toast(message) {
  clearTimeout(toastTimer);
  const node=dialog.open ? $("dialog-feedback") : $("toast");
  $("toast").textContent="";
  node.textContent=message;
  toastTimer=setTimeout(()=>node.textContent="",3600);
}
function button(action,label,glyph,classes="btn",attrs="") {
  return `<button class="${classes}" data-action="${esc(action)}" title="${esc(label)}" aria-label="${esc(label)}" ${attrs}>`+
    (glyph?icon(glyph):"")+(classes.includes("round")?"":`<span>${esc(label)}</span>`)+"</button>";
}
function segment(key,choices,value) {
  return `<div class="seg">${choices.map(([id,caption,glyph]) =>
    `<button data-setting="${key}" data-value="${esc(id)}" aria-pressed="${id===value}" class="${id===value?"active":""}">${glyph?icon(glyph):""}${esc(caption)}</button>`).join("")}</div>`;
}
function toggle(key,label,on,attrs="") {
  return `<button data-toggle="${esc(key)}" role="switch" class="switch" aria-checked="${!!on}" aria-label="${esc(label)}" ${attrs}></button>`;
}
function switchRow(key,label) {
  return `<div class="control"><span>${esc(label)}</span>${toggle(key,label,state.prefs[key])}</div>`;
}
function slider(key,label,unit,step) {
  const [min,max]=limits[key],v=state.prefs[key];
  return `<label class="setting"><span class="control"><span>${esc(label)}</span><small id="value-${key}">${v}${unit}</small></span>
    <input type="range" aria-label="${esc(label)}" min="${min}" max="${max}" step="${step}" value="${v}" data-range="${key}" data-unit="${unit}" style="--fill:${100*(v-min)/(max-min)}%"></label>`;
}
function drop(key,label,choices,value) {
  return `<label class="control"><span>${esc(label)}</span><select data-select="${esc(key)}" aria-label="${esc(label)}">${
    choices.map(([v,s])=>`<option value="${esc(v)}" ${v===value?"selected":""}>${esc(s)}</option>`).join("")}</select></label>`;
}
function tabs(group,choices,active) {
  return choices.map(([id,label,glyph])=>{
    const name=esc(label);
    const attributes=group==="page"?` title="${name}" aria-label="${name}"`:"";
    return `<button data-${group}="${esc(id)}" aria-pressed="${active===id}" class="${active===id?"active":""}"${attributes}>${glyph?icon(glyph):""}${group==="page"?`<span>${name}</span>`:name}</button>`;
  }).join("");
}
// Desktop preview
const appIcons = [
  ["library","#a9b5ff","#303a79","Launcher"],
  ["folder","#8bc5fa","#234774","Files"],
  ["globe","#77deca","#184f51","Browser"],
  ["term","#424865","#f4f6ff","Terminal"],
  ["code","#c6b1fb","#503878","Editor"],
  ["image","#ffbfaa","#7a3f32","Gallery"],
  ["tuning","#e6eafa","#303b61","Settings"]
];
function appIcon(item) {
  const [glyph,tile,fg]=item;
  return `<span class="appico" style="--tile:${tile};--glyph:${fg}">${icon(glyph)}</span>`;
}
const localTime = () => {
  const now = new Date(), h=now.getHours(), m=String(now.getMinutes()).padStart(2,"0");
  const time = String(state.prefs.clock12 ? h%12||12 : h).padStart(2,"0")+":"+m;
  const period = state.prefs.clock12 ? h>=12?"PM":"AM" : "";
  const date = new Intl.DateTimeFormat(zh?"zh-CN":"en-US", {weekday:"long",month:"long",day:"numeric"}).format(now);
  return {time,date,period};
};
function clock() {
  if (document.hidden || page!=="home") return;
  const {time,date,period}=localTime();
  document.querySelectorAll(".now").forEach(node=>node.textContent=time);
  document.querySelectorAll(".period").forEach(node=>node.textContent=period);
  document.querySelectorAll(".today").forEach(node=>node.textContent=date);
}
function quickPanel(p) {
  const tile=(key,glyph,label)=>`<button data-quick="${key}" aria-pressed="${p[key]}">${icon(glyph)}${label}</button>`;
  const level=(label,key,glyph,value,unit,max)=>`<label>${icon(glyph)}
    <input type="range" data-quick-range="${key}" aria-label="${label}" min="${limits[key][0]}" max="${max}"
      step="${key==="corners"?5:1}" value="${value}" style="--fill:${100*(value-limits[key][0])/(max-limits[key][0])}%">
    <span>${value}${unit}</span></label>`;
  return `<div class="mini quick">
    <div class="row"><b>${tr("快捷设置","Quick settings")}</b>${button("dismiss",tr("关闭","Close"),"close","round")}</div>
    <div class="quicktiles">
      ${tile("dark","moon",tr("深色","Dark mode"))}
      ${tile("blur","layers",tr("模糊","Blur"))}
      ${tile("clock12","clock",tr("12 小时制","12-hour"))}
      ${tile("grid","library",tr("应用网格","Grid"))}
    </div>
    ${level(tr("面板不透明度","Panel opacity"),"opacity","sun",p.opacity,"%",100)}
    ${level(tr("圆角比例","Corner scale"),"corners","crop",p.corners,"%",200)}
  </div>`;
}
function drawPreview(p=state.prefs) {
  const d=$("desktop"), landscape=$("landscape");
  if (landscape.dataset.key!==p.scene) {
    landscape.src=scenes[p.scene];landscape.dataset.key=p.scene;
  }
  landscape.alt=tr(...wallNames[p.scene]);
  d.className=(p.dark?"":"light")+(p.blur?" glass":"");
  d.style.setProperty("--opacity",p.opacity/100);
  d.style.setProperty("--corners",p.corners/100);
  d.style.setProperty("--icon",p.iconSize/10+"cqw");
  const color=tones[p.scene][p.scheme][p.dark?"dark":"light"];
  d.style.setProperty("--pc",color.primary);
  d.style.setProperty("--pt",color.on_primary);
  d.style.setProperty("--glass",color.surface_container+Math.round(p.opacity*255/100).toString(16).padStart(2,"0"));
  d.style.color=color.on_surface;
  previewStyle(d,p);
  const hotspot=(mode,label,content,style)=>`<button class="${style}" title="${label}" aria-label="${label}" aria-pressed="${view===mode}" data-preview="${mode}">${content}</button>`;
  const bar = `<div class="bar"><div class="pill desks"><i></i><i></i><i></i><i></i></div>
    ${hotspot("notification",tr("预览通知","Preview notifications"),'<b class="now"></b>'+(p.clock12?'<span class="period"></span>':""),"pill")}
    ${hotspot("quick",tr("快捷设置","Quick settings"),icon("wifi")+icon("volume")+icon("battery"),"pill")}</div>`;
  const dock = `<div class="dock ${p.dock}">${appIcons.map((app,i)=>i===0
    ?hotspot("launcher",tr("预览启动器","Preview launcher"),appIcon(app),"dock-launch")
    :appIcon(app)).join("")}</div>`;
  const date = `<div class="bigtime"><b class="now"></b>${p.clock12?'<span class="period"></span>':""}<p class="today"></p></div>`;
  const list = appIcons.slice(1,5).map((app,i)=>`<div class="row result">${appIcon(app)}${tr(["文件","浏览器","终端","编辑器"][i],app[3])}</div>`).join("");
  const grid = `<div class="grid">${[...appIcons,["bell","#f5d597","#504324"]].map(appIcon).join("")}</div>`;
  const launcher = `<div class="mini ${p.launcher==="edge"?"edge":"find"}"><div class="lookup row">${icon("search")}${tr("搜索应用","Search apps")}</div><div>${p.grid?grid:list}</div></div>`;
  const [y,x]=p.notice.split("-");
  const notice=`<div class="mini notice" style="${y}:12%;${x}:2%">${icon("bell")}<div><b>Nyxuri</b><p>${tr("通知预览","Notification preview")} · ${p.seconds}s</p></div></div>`;
  d.innerHTML= (selected("shell.bar")?bar:"") + (selected("shell.dock")?dock:"") +
    (view==="desktop"?date:view==="launcher"?launcher:view==="quick"?quickPanel(p):notice);
  clock();
}
function refreshScenes() {
  const full=document.fullscreenElement || $("preview").classList.contains("expanded");
  const zoom=$("zoom"), label=full?tr("退出全屏","Exit fullscreen"):tr("全屏预览","Fullscreen preview");
  zoom.title=label;zoom.setAttribute("aria-label",label);zoom.innerHTML=icon(full?"shrink":"expand");
  // Preserve the decoded thumbnails while dragging sliders or editing the profile.
  const sceneKey=state.prefs.scene+"-"+zh;
  if ($("scenes").dataset.key===sceneKey) return;
  $("scenes").dataset.key=sceneKey;
  $("scenes").innerHTML=`<div class="surface-title"><h2>${tr("壁纸","Wallpapers")}</h2><div class="row">
    ${button("wall",tr("下载原图","Save wallpaper"),"download","link")}</div></div>
    <div class="filmstrip">${Object.keys(scenes).map(key=>`
      <button class="scene" data-setting="scene" data-value="${key}" aria-pressed="${key===state.prefs.scene}">
      <img alt="" src="${scenes[key]}">${tr(...wallNames[key])}${key===state.prefs.scene?`<span class="tick">${icon("check")}</span>`:""}</button>`).join("")}</div>`;
}
function renderInspector() {
  const p=state.prefs;
  const sep='<div class="divider"></div>';
  const heading=`<div class="surface-title"><h2>${tr("桌面设置","Desktop settings")}</h2>
    ${button("reset",tr("还原外观默认值","Reset appearance"),"reset","round sm")}</div>`;
  const panel=segment("tab",[["appearance",tr("外观","Look")],["layout",tr("布局","Layout")],["modules",tr("组件","Widgets")],["tune",tr("细节","Fine tune")]],tab);
  let form="";
  if (tab==="appearance") {
    form=`<div class="setting"><div class="control"><span>${tr("明暗模式","Color mode")}</span></div>
      ${segment("dark",[[false,tr("浅色","Light"),"sun"],[true,tr("深色","Dark"),"moon"]],p.dark)}</div>
      <div class="setting"><div class="control"><span>${tr("取色风格","Color scheme")}</span><small>${tr(...palettes[p.scheme].slice(0,2))}</small></div>
      <div class="row swatches">${Object.entries(palettes).map(([key,[cn,en]])=>{
        const {primary:a,secondary:b,tertiary:c}=tones[p.scene][key][p.dark?"dark":"light"];
        const title=tr(cn,en);
        return `<button class="swatch ${p.scheme===key?"active":""}" data-setting="scheme" data-value="${key}" title="${title}" aria-label="${title}" aria-pressed="${p.scheme===key}" style="--c1:${a};--c2:${b};--c3:${c}">${p.scheme===key?icon("check"):""}</button>`;
      }).join("")}</div></div>${sep}
      ${slider("opacity",tr("面板不透明度","Panel opacity"),"%",1)}
      ${slider("corners",tr("圆角比例","Corner scale"),"%",5)}
      ${switchRow("blur",tr("背景模糊","Background blur"))}`;
  } else if(tab==="tune") {
    form=fineControls(p,sep);
  } else if (tab==="layout") {
    form=`<div class="setting"><div class="control">${tr("程序坞位置","Dock position")}</div>
      ${segment("dock",[["left",tr("左侧","Left")],["bottom",tr("底部","Bottom")],["right",tr("右侧","Right")]],p.dock)}</div>
      ${slider("iconSize",tr("程序坞图标","Dock icons")," px",2)}
      ${switchRow("clock12",tr("12 小时制","12-hour clock"))}${sep}
      ${drop("launcher",tr("启动器","Launcher"),[["spotlight","Spotlight"],["edge","Edge"]],p.launcher)}
      ${switchRow("grid",tr("网格显示应用","App grid"))}
      ${drop("notice",tr("通知位置","Notifications"),[["top-left",tr("左上","Top left")],["top-right",tr("右上","Top right")],["bottom-left",tr("左下","Bottom left")],["bottom-right",tr("右下","Bottom right")]],p.notice)}
      ${slider("seconds",tr("通知时长","Notification duration")," s",1)}`;
  } else {
    form=["shell.bar","shell.dock","shell.launcher","shell.sidebars","shell.clipboard","shell.notifications","shell.wallpaper","shell.desktopcards"]
      .filter(id=>byId.has(id)).map(id=>`<div class="control"><span class="row">${icon(glyphOf(id))}${esc(labelOf(byId.get(id)))}</span>${toggle(id,labelOf(byId.get(id)),selected(id))}</div>`).join("")
      +button("catalog",tr("管理全部插件","All plugins"),"next","btn tonal wide");
  }
  const views=[["desktop",tr("桌面","Home")],["launcher",tr("启动器","Apps")],["notification",tr("通知","Alerts")],["quick",tr("快捷设置","Panel")]];
  $("inspector").innerHTML=heading+panel+`<div class="form">${form}${sep}
    <div class="setting"><div class="control"><span>${tr("预览场景","Preview")}</span>${icon("home")}</div>${segment("view",views,view)}</div></div>`;
}
const metadata={
  "shell.bar":["状态栏","layers"],"shell.dock":["程序坞","library"],"shell.clipboard":["剪贴板","copy"],
  "shell.notifications":["通知","bell"],"shell.wallpaper":["壁纸","image"],"shell.settings":["设置","tuning"],
  "shell.launcher":["启动器","search"],"shell.desktopcards":["桌面卡片","home"],"shell.sidebars":["侧栏","layers"],
  "shell.lock":["锁屏","shield"],"shell.power":["电源","power"],"shell.regionselector":["区域选择","crop"],
  "shell.niri":["Niri 驱动","home"],"shell.umbriel":["Umbriel 驱动","home"],"fcitx5-rime":["小企鹅输入法 · Rime","keys"],
  "theme":["主题模板","palette"],"wallpapers":["壁纸包","image"],"fish":["Fish","term"],"kitty":["Kitty","term"],
  "starship":["Starship","spark"],"zed":["Zed","code"],"fastfetch":["Fastfetch","term"],"niri":["Niri","home"]
};
const glyphOf=id=>metadata[id]?.[1]||"layers";
const labelOf=m=>zh && metadata[m.id]?metadata[m.id][0]:m.label || m.id;
const describe=m=>m.description[zh?"zh":"en"] || m.description.en || `${m.id} · ${m.kinds.join(", ")}`;
const tile=(id,index=0)=>`<span class="tile ${["","alt","warm","pink"][index%4]}">${icon(glyphOf(id))}</span>`;
const tokens=s=>s.normalize("NFKC").toLocaleLowerCase().split(/\s+/).filter(Boolean);
const matches=(terms,...values)=> {
  const haystack=values.join(" ").normalize("NFKC").toLocaleLowerCase();
  return terms.every(term=>haystack.includes(term));
};
const search=(id,label,value)=>`<label class="search">${icon("search")}<input type="search" data-search="${id}" value="${esc(value)}" autocomplete="off" aria-label="${label}" placeholder="${label}"><kbd>/</kbd></label>`;
function pluginDetail(id) {
  const m=byId.get(id);
  if (!m) return "";
  const chosen=selected(id);
  const packages=Object.values(m.packages).flat();
  const info=(caption,content)=>`<div class="detailblock"><h3>${esc(caption)}</h3>${content}</div>`;
  const badges=items=>`<div class="row wrap">${items.map(v=>`<span class="tag">${esc(v)}</span>`).join("")}</div>`;
  const variant=(key,title,values,current)=>{
    const motion=id==="niri" && key==="slot/motion";
    const labels=motion?{
      default:tr("原动画","Original animations"),
      spatial:tr("空间抬升","Spatial lift"),
      off:tr("关闭合成器动画","Disable compositor animations")
    }:null;
    const choices=values.map(v=>[v,labels && Object.hasOwn(labels,v)?labels[v]:v]);
    return drop(key,motion?tr("窗口动效","Window motion"):title,
      [["",tr("沿用本机","Keep local")],...choices],current||"");
  };
  const variants=chosen?(m.forms.length?variant("form",tr("形态","Form"),m.forms,chosen.form):"")+
    Object.entries(m.slots).map(([key,config])=>variant("slot/"+key,key,config.variants,chosen.slots?.[key])).join(""):"";
  return `<div class="stack">
    <div class="line"><div class="row">${tile(id)}<div><h2>${esc(labelOf(m))}</h2><small>${esc(id)}</small></div></div>${toggle(id,labelOf(m),chosen)}</div>
    <p class="muted">${esc(describe(m))}</p>
    ${m.privileged?`<p class="warn">${tr("此插件需要管理员权限。","This plugin requires administrative privileges.")}</p>`:""}
    <div class="divider"></div>${variants?variants+'<div class="divider"></div>':""}
    ${info(tr("部署目标","Target"),`<span class="muted">${esc(m.target || (m.hook?tr("启用脚本","Install hook"):tr("仅写入启用状态","Activation record only")))}</span>`)}
    ${m.dependencies.length?info(tr("依赖插件","Dependencies"),badges(m.dependencies)):""}
    ${packages.length?info(tr("声明的软件包","Declared packages"),badges(packages)):""}
    ${m.hook?info(tr("启用脚本","Install hook"),badges([m.hook])):""}
    <p class="muted">${tr("取消勾选只会从方案中移除，不会停用目标主机上的插件。","Removing an item from the plan leaves it untouched on the target machine.")}</p>
  </div>`;
}
function pluginResults() {
  const terms=tokens(query);
  const list=catalog.filter(m=>{
    if (filter==="selected" && !selected(m.id)) return false;
    if (filter==="shell" && !m.id.startsWith("shell.")) return false;
    if (filter==="config" && m.id.startsWith("shell.")) return false;
    return matches(terms,m.id,m.label,metadata[m.id]?.[0]||"",m.category,...Object.values(m.description),...Object.values(m.packages).flat());
  });
  if (!list.some(m=>m.id===current)) current=list[0]?.id || "";
  $("plugins").innerHTML=list.map((m,index)=>`
    <div class="plugin ${current===m.id?"active":""}">
      <button data-detail="${esc(m.id)}" class="info" aria-pressed="${m.id===current}">
      ${tile(m.id,index)}<span class="labels"><b>${esc(labelOf(m))}</b><small>${esc(describe(m))}</small></span></button>
      ${toggle(m.id,labelOf(m),selected(m.id))}
    </div>`).join("") || blank();
  $("detail").hidden=!current;
  $("detail").innerHTML=pluginDetail(current);
}
function blank() {
  return `<div class="blank">${icon("search")}<h3>${tr("没有匹配项","No matches")}</h3>
    ${button("clear",tr("清除筛选","Clear filters"),"","btn link")}</div>`;
}
function renderLibrary() {
  $("filters").innerHTML=search("plugins",tr("查找插件、功能或软件包","Find a plugin, feature or package"),query)+
    `<div class="filters row">${tabs("filter",[
      ["all",tr("全部","All")+" "+catalog.length],["config",tr("应用配置","Configs")],["shell","Shell"],
      ["selected",tr("已选","Selected")+" "+state.profile.plugins.length]],filter)}</div>`;
  pluginResults();
}
function keyResults() {
  const terms=tokens(keyQuery);
  const rows=shortcuts.filter(row=>matches(terms,row.zh,row.en,row.keys,row.keys.replaceAll("+"," ")));
  $("keylist").innerHTML=rows.map(({zh:cn,en,keys})=>`<div class="key line surface">
    <span>${esc(tr(cn,en))}</span><div class="keycap">${keys.split("+").map(k=>`<kbd>${esc(k)}</kbd>`).join("")}</div>
  </div>`).join("") || blank();
}
function renderKeys() {
  $("keyfilters").innerHTML=search("keys",tr("查找按键或操作","Find a shortcut or action"),keyQuery)+
    `<span class="muted">${tr("随项目提供的 Niri 键位，Mod 通常为 Windows 键","Bundled Niri bindings. Mod is usually the Super key.")}</span>`;
  keyResults();
}
// Files and dialogs
// ZIP store mode keeps the already-compressed WebP intact. Archive entries
// are fixed local names, never names supplied by a profile or plugin.
function zip(files) {
  const encode=new TextEncoder(), local=[], central=[];
  const table=Uint32Array.from({length:256},(_,i)=>{
    for (let n=0;n<8;n++) i=(i>>>1)^((i&1)?0xedb88320:0);
    return i;
  });
  const record=(size,fields)=>{
    const buffer=new ArrayBuffer(size),v=new DataView(buffer);
    for (const [at,value,wide] of fields) {
      if (wide) v.setUint32(at,value,true);
      else v.setUint16(at,value,true);
    }
    return buffer;
  };
  let offset=0,dirSize=0;
  for (const [key,content] of files) {
    const name=encode.encode(key), bytes=typeof content==="string"?encode.encode(content):content;
    let crc=0xffffffff;
    for (const b of bytes) crc=table[(crc^b)&255]^(crc>>>8);
    crc=(crc^0xffffffff)>>>0;
    // Use a stable DOS timestamp (1980-01-01) and UTF-8 file names.
    const n=bytes.length,m=name.length;
    local.push(record(30,[[0,0x04034b50,1],[4,20],[6,2048],[12,33],
      [14,crc,1],[18,n,1],[22,n,1],[26,m]]),name,bytes);
    central.push(record(46,[[0,0x02014b50,1],[4,20],[6,20],[8,2048],[14,33],
      [16,crc,1],[20,n,1],[24,n,1],[28,m],[42,offset,1]]),name);
    offset+=30+m+n;
    dirSize+=46+m;
  }
  const count=files.length;
  return new Blob([...local,...central,record(22,[[0,0x06054b50,1],[8,count],[10,count],
    [12,dirSize,1],[16,offset,1]])],{type:"application/zip"});
}
function studioProject() {
  const prefs=checkedPrefs(state.prefs);
  return {studioVersion:hasSpatial(prefs)?3:2,profile:state.profile,prefs};
}
function portableBundle() {
  const scene=state.prefs.scene;
  const image=Uint8Array.from(atob(scenes[scene].split(",")[1]),ch=>ch.charCodeAt(0));
  const pretty=data=>JSON.stringify(data,null,2)+"\n";
  const readme=tr(
`Nyxuri Studio · ${state.profile.name}

解压后先检查文件。所有部署操作均由你在目标 Linux 电脑上发起。

1. 在已安装 Nyxuri 的桌面上，进入解压目录查看插件方案。
   nyxuri profile plan nyxuri-profile.json
   确认插件、软件包和启用脚本后，可执行
   nyxuri profile apply nyxuri-profile.json

2. 将 80-studio.toml 放在 ~/.config/nyxuri/conf.d/ 下。
   如有同名文件请先备份。overrides.toml 中的同名选项优先。
   移除此片段即可撤回外观配置。

3. 在 Nyxuri 壁纸设置中选择「${tr(...wallNames[scene])}」或随包图片。

将整份原始 ZIP 或 studio-project.json 拖入 Studio 可继续编辑。
`,
`Nyxuri Studio · ${state.profile.name}

Extract and inspect the files first. Only you can apply changes on the target Linux machine.

1. From this directory on a machine with Nyxuri installed, run
   nyxuri profile plan nyxuri-profile.json
   Review the plugins, packages and hooks before running
   nyxuri profile apply nyxuri-profile.json

2. Place 80-studio.toml in ~/.config/nyxuri/conf.d/.
   Back up an existing file with the same name. Matching values in
   overrides.toml take priority. Remove this fragment to revert it.

3. Select “${tr(...wallNames[scene])}” or the included image in wallpaper settings.

Drop the original ZIP or studio-project.json into Studio to continue editing.
`);
  return zip([["README.txt",readme],["nyxuri-profile.json",pretty(state.profile)],
    ["80-studio.toml",preferences(state.prefs)],[`nyxuri-${scene}.webp`,image],
    ["studio-project.json",pretty(studioProject())]]);
}
const dialog=$("dialog");
let exportPart="profile", pending=null, focusOwner=null;
function preferences(p,legacy=false) {
  // All values here are typed and allowlisted by checkedPrefs / the controls.
  // No paths enter a portable drop-in. Select a wallpaper on the target host.
  return `# Nyxuri Studio · ~/.config/nyxuri/conf.d/80-studio.toml
[theme]
mode = "${p.dark?"dark":"light"}"
matugenScheme = "${p.scheme}"

[effects]
shellBackgroundOpacity = ${(p.opacity/100).toFixed(2)}
shellCornerRadiusScale = ${(p.corners/100).toFixed(2)}
shellBlurEnabled = ${p.blur}${legacy?"":effectSettings(p)+spatialSettings(p)}

[preferences]
useTwelveHourClock = ${p.clock12}
launcherStyle = "${p.launcher}"
spotlightAppStyle = "${p.grid?"grid":"list"}"

[notifications]
position = "${p.notice}"
timeoutMs = ${p.seconds*1000}

[dock.options]
position = "${p.dock}"
iconSize = ${p.iconSize}
`;
}
function saveFile(part) {
  const link=document.createElement("a"), scene=state.prefs.scene;
  if (part==="wall") {
    link.download=`nyxuri-${scene}.webp`;
    link.href=scenes[scene];
  } else {
    const isProfile=part==="profile";
    link.download=part==="bundle"?"Nyxuri-Desktop.zip":isProfile?"nyxuri-profile.json":"80-studio.toml";
    const data=isProfile?JSON.stringify(state.profile,null,2)+"\n":preferences(state.prefs);
    const url=URL.createObjectURL(part==="bundle"?portableBundle():
      new Blob([data],{type:isProfile?"application/json":"text/plain;charset=utf-8"}));
    link.href=url;
    setTimeout(()=>URL.revokeObjectURL(url),30000);
  }
  document.body.append(link); link.click(); link.remove();
}
function show(name,title,content,buttons="") {
  surfaceMotion.stop();
  if (!dialog.open) focusOwner=remember();
  modal=name;
  dialog.dataset.modal=name;
  dialog.innerHTML=`<div class="line"><h2 id="dialogtitle">${esc(title)}</h2>${button("close",tr("关闭","Close"),"close","round sm")}</div>`+
    `<div class="stack">${content}</div>`+(buttons?`<div class="buttons">${buttons}</div>`:"")+
    '<div id="dialog-feedback" role="status"></div>';
  if (!dialog.open) dialog.showModal();
}
function closeDialog() {
  surfaceMotion.stop();
  if (modal==="appearance") restoreUI();
  modal="";
  pending=null;
  dialog.close();
  if(page==="apps") watchIcons();
  else unwatchIcons();
  returnFocus(focusOwner);
  focusOwner=null;
}
function presetDialog() {
  show("preset",tr("选用插件预设","Choose a preset"),
    `<p class="muted">${tr("替换当前插件清单，保留外观设置。可随时撤销。","Replace the plugin list and keep appearance settings. You can undo this.")}</p>`+
    Object.entries(presets).map(([key,[title,items]],i)=>{
      const n=ids(items).length;
      const hint=[tr("常用应用与完整桌面","Apps and the desktop shell"), tr("窗口、终端与基础组件","Windows, terminal and essentials"),tr("日常桌面加编辑器与输入法","Everyday with an editor and input method"),tr("自行挑选插件","Choose plugins individually")][i];
      return `<button data-preset="${key}" class="option">${tile(["shell.bar","shell.wallpaper","zed","shell.dock"][i],i)}
        <span>${tr(...title)}<small>${n} · ${hint}</small></span>${icon("next")}</button>`;
    }).join(""));
}
function renameDialog() {
  show("rename",tr("方案名称","Profile name"),`<input class="field" type="text" autocomplete="off" required id="name" aria-labelledby="dialogtitle" value="${esc(state.profile.name)}">`,
    button("close",tr("取消","Cancel"))+button("submit",tr("完成","Done"),"check","btn primary"));
  $("name").focus();$("name").select();
}
function rename() {
  const field=$("name"), name=field.value.trim();
  if (!validName(name)) {
    field.setCustomValidity(tr("请输入有效名称，最多 255 字节，不能含斜杠或控制字符。","Use a name up to 255 bytes long, without slashes or control characters."));
    field.reportValidity();return;
  }
  closeDialog();
  update(s=>s.profile.name=name);
}
function exportDialog() {
  const options=[["bundle",tr("整套","All")],["profile",tr("插件","Plugins")],["prefs",tr("外观","Style")],["wall",tr("壁纸","Wallpaper")]];
  const tabs=segment("export",options,exportPart);
  const scene=state.prefs.scene;
  let content="",name="";
  if (exportPart==="bundle") {
    name="Nyxuri-Desktop.zip";
    const count=state.profile.plugins.length;
    content=`<img class="wall" src="${scenes[scene]}" alt="${tr(...wallNames[scene])}">
      <div class="line"><h3>${esc(state.profile.name)}</h3><span class="tag">${tr(count+" 个插件",count+" plugins")}</span></div>
      <p>${tr("包含插件方案、外观配置、当前壁纸、使用说明和工程文件。把下载的 ZIP 拖入另一台电脑的 Studio 即可继续编辑。",
        "Includes plugins, appearance, wallpaper, a guide and the editable project. Drop the ZIP into Studio on another device to keep editing.")}</p>
      <p class="muted">${tr("不会自动安装或修改系统。请先在目标主机核对方案。","Nothing is installed automatically. Review the plan on the target host first.")}</p>`;
  } else if (exportPart==="profile") {
    const items=state.profile.plugins.map(p=>byId.get(p.id));
    const packages=new Set(items.flatMap(m=>Object.values(m.packages).flat()));
    const root=items.filter(m=>m.privileged).map(m=>m.id).join(", ");
    name="nyxuri-profile.json";
    content=`<h3>${esc(state.profile.name)}</h3>
      <p>${tr(`已选 ${items.length} 个插件，声明了 ${packages.size} 个不同的软件包。`,`Selected ${items.length} plugins declaring ${packages.size} distinct packages.`)}</p>
      ${root?`<p class="warn">${tr("涉及管理员权限","Needs administrator access")} · ${esc(root)}</p>`:""}
      <details><summary>${tr("查看方案内容","Review JSON")}</summary><pre>${esc(JSON.stringify(state.profile,null,2))}</pre></details>
      <p>${tr("在目标 Linux 电脑上先预览，再决定是否应用。方案只会启用所选插件及其依赖，保留其他插件。","Preview the plan on the target Linux machine before applying. This enables selected plugins and their dependencies and keeps other plugins.")}</p>
      <pre>nyxuri profile plan ${name}\nnyxuri profile apply ${name}</pre>`;
  } else if (exportPart==="prefs") {
    name="80-studio.toml";
    content=`<p>${tr("将文件放到下面的目录。若有相同设置，overrides.toml 优先。移除本文件即可撤回。","Place this file in the directory below. Matching values in overrides.toml take priority. Remove this file to revert.")}</p>
      <pre>~/.config/nyxuri/conf.d/</pre><pre>${esc(preferences(state.prefs))}</pre>
      <p class="muted">${tr("预览仅展示布局与配色示意。实际色彩由主机取色生成，壁纸请单独选择。","The preview illustrates layout and colors. The host generates the actual palette. Choose the wallpaper separately.")}</p>`;
  } else {
    name=`nyxuri-${scene}.webp`;
    content=`<img class="wall" src="${scenes[scene]}" alt="${tr(...wallNames[scene])}">
      <p>${tr("在 Nyxuri 的壁纸设置中可直接选择这张内置壁纸。也可以将原图单独保存。","Choose this bundled scene in Nyxuri wallpaper settings or save the image separately.")}</p>`;
  }
  show("export",tr("导出桌面","Export desktop"),tabs+content,button("download",name,"download","btn primary"));
}
function uniqueJSON(source) {
  // Scan the original tokens once. Reject repeated names (including escaped
  // spellings) and numbers that would silently turn an effect off on import.
  const parsed=JSON.parse(source);
  const objects=[];
  const tokens=/[{}]|"(?:[^"\\]|\\.)*"\s*:?|(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)/g;
  for (const [token,number] of source.matchAll(tokens)) {
    if (number) {
      const value=Number(number);
      if (!Number.isFinite(value) || (value===0 && /[1-9]/.test(number.split(/[eE]/,1)[0])))
        throw Error(tr("数值超出可表示的范围。","A number is outside the supported range."));
    } else if (token==="{") objects.push(new Set());
    else if (token==="}") objects.pop();
    else if (token.endsWith(":")) {
      const key=JSON.parse(token.slice(0,-1)), fields=objects[objects.length-1];
      if (fields.has(key)) throw Error(tr("方案中有重复的字段。","Duplicate field in profile."));
      fields.add(key);
    }
  }
  return parsed;
}
function parseProfile(source) {
  const parsed=uniqueJSON(source);
  if (parsed && [1,2,3].includes(parsed.studioVersion)) {
    const prefs=checkedPrefs(parsed.prefs);
    const required=Object.keys(parsed.studioVersion===1?legacyPrefs:defaults);
    // A v3 extension must be complete and non-default. A malformed draft can
    // fall back to inheritance, whereas an imported project must round-trip.
    const spatial=parsed.studioVersion===3;
    if (Object.keys(parsed).some(k=>!["studioVersion","profile","prefs"].includes(k)) ||
        !parsed.prefs || Object.keys(parsed.prefs).length!==required.length+Number(spatial) ||
        spatial!==hasSpatial(prefs) ||
        required.some(k=>prefs[k]!==parsed.prefs[k])) {
      throw Error(tr("工程文件中的外观设置无效。","Invalid appearance settings in this project."));
    }
    return {profile:checkedProfile(parsed.profile),prefs};
  }
  return {profile:checkedProfile(parsed)};
}
// Accept only the exact five-entry, uncompressed format produced by zip().
// Never extract a path, decompress data or load an image from an import.
async function readStudioZip(bytes) {
  const invalid=()=>{throw Error(tr("请选择 Studio 导出的原始桌面 ZIP，或单独导入 studio-project.json。",
                                    "Choose an original Studio desktop ZIP, or import studio-project.json separately."));};
  const decoder=new TextDecoder("utf-8",{fatal:true}), view=new DataView(bytes.buffer);
  const files=[];
  let pos=0;
  for (let i=0;i<5;i++) {
    if (pos+30>bytes.length || view.getUint32(pos,true)!==0x04034b50 || view.getUint16(pos+8,true)!==0) invalid();
    const length=view.getUint32(pos+18,true), nameLength=view.getUint16(pos+26,true);
    const start=pos+30+nameLength, end=start+length;
    if (nameLength>64 || length>512*1024 || end>bytes.length) invalid();
    files.push([decoder.decode(bytes.subarray(pos+30,start)),bytes.subarray(start,end)]);
    pos=end;
  }
  // Rebuilding our bounded format also checks the CRCs, central directory,
  // entry sizes and flags. Reject extra data, duplicate files and repacking.
  const canonical=new Uint8Array(await zip(files).arrayBuffer());
  if (canonical.length!==bytes.length || bytes.some((val,i)=>val!==canonical[i])) invalid();
  const projectText=decoder.decode(files[4][1]);
  const candidate=parseProfile(projectText);
  if (!candidate.prefs) invalid();
  const names=["README.txt","nyxuri-profile.json","80-studio.toml","nyxuri-"+candidate.prefs.scene+".webp","studio-project.json"];
  if (files.some(([name],i)=>name!==names[i])) invalid();
  const profileOnly=parseProfile(decoder.decode(files[1][1]));
  // Compare against the exact axes supplied by this version of the writer.
  // Only after that check may an older bundle inherit the pointer tilt default.
  const source=JSON.parse(projectText);
  if (profileOnly.prefs || JSON.stringify(profileOnly.profile)!==JSON.stringify(candidate.profile) ||
      decoder.decode(files[2][1])!==preferences(source.prefs,source.studioVersion===1)) invalid();
  return candidate;
}
function compareImport(candidate) {
  const next=new Map(candidate.profile.plugins.map(item=>[item.id,item]));
  const added=[...next.keys()].filter(id=>!selected(id));
  const removed=state.profile.plugins.map(p=>p.id).filter(id=>!next.has(id));
  const changed=[...next.keys()].filter(id=>selected(id) && JSON.stringify(selected(id))!==JSON.stringify(next.get(id)));
  const row=(title,items)=>items.length?`<p><strong>${title} · ${items.length}</strong>${items.map(id=>esc(labelOf(byId.get(id)))).join(tr("、",", "))}</p>`:"";
  const rows=row(tr("加入方案","Added to profile"),added)+row(tr("移出方案","Removed from profile"),removed)+row(tr("形态变化","Changed variants"),changed);
  const prefs=candidate.prefs;
  const appearance=prefs && JSON.stringify(prefs)!==JSON.stringify(state.prefs)
    ?`<p><strong>${tr("新外观","New appearance")}</strong>${tr(...wallNames[prefs.scene])} · ${tr(...palettes[prefs.scheme])} · ${prefs.dark?tr("深色","Dark"):tr("浅色","Light")}</p>`:"";
  return rows || appearance ? `<div class="compare">${rows+appearance}</div>`:"";
}
let lastImport=0;
async function readProfile(file) {
  if (!file) return;
  const attempt=++lastImport;
  try {
    if (file.size>2*1024*1024) throw Error(tr("桌面包超过 2 MiB 上限。","Desktop bundle exceeds 2 MiB."));
    const bytes=new Uint8Array(await file.arrayBuffer());
    const packed=bytes[0]===80 && bytes[1]===75;
    if (!packed && bytes.length>512*1024) throw Error(tr("方案超过 512 KiB 上限。","Profile exceeds 512 KiB."));
    const candidate=packed?await readStudioZip(bytes):parseProfile(new TextDecoder("utf-8",{fatal:true}).decode(bytes));
    if (dialog.open || attempt!==lastImport) return;
    const count=candidate.profile.plugins.length;
    const hint=candidate.prefs
      ?tr(`从工程恢复 ${count} 个插件和外观设置。可以撤销。`,`Restore ${count} plugins and appearance from this project. You can undo this.`)
      :tr(`用文件中的 ${count} 个插件替换方案，保留外观设置。可以撤销。`,`Replace your list with ${count} plugins and keep the appearance. You can undo this.`);
    show("import",tr("导入方案","Import profile"),`<h3>${esc(candidate.profile.name)}</h3><p>${hint}</p>`+compareImport(candidate),
      button("close",tr("取消","Cancel"))+button("accept",tr("导入","Import"),"upload","btn primary"));
    pending=candidate;
  } catch (e) {
    if (attempt===lastImport) toast(e instanceof SyntaxError || e instanceof TypeError?tr("请选择 UTF-8 JSON 方案或桌面 ZIP。","Select a UTF-8 JSON profile or a Studio ZIP."):e.message);
  }
}
const dropzone=$("dropzone");
document.addEventListener("dragover",event=>{
  if (!event.dataTransfer?.types.includes("Files")) return;
  event.preventDefault();
  const blocked=dialog.open || !!document.fullscreenElement || $("preview").classList.contains("expanded");
  event.dataTransfer.dropEffect=blocked?"none":"copy";
  if (blocked || !dropzone.hidden) return;
  dropzone.innerHTML=icon("upload")+tr("松开以预览 JSON 或桌面 ZIP","Drop to review a JSON or desktop ZIP");
  dropzone.hidden=false;
});
document.addEventListener("dragleave",event=>{if (!event.relatedTarget) dropzone.hidden=true;});
document.addEventListener("dragend",()=>dropzone.hidden=true);
document.addEventListener("drop",event=>{
  if (!event.dataTransfer?.types.includes("Files")) return;
  event.preventDefault();
  dropzone.hidden=true;
  if (dialog.open || document.fullscreenElement || $("preview").classList.contains("expanded")) return;
  const files=event.dataTransfer.files;
  if (files.length===1) readProfile(files[0]);
  else toast(tr("请一次选择一个 JSON 或桌面 ZIP。","Choose one JSON file or Studio ZIP at a time."));
});
function helpDialog() {
  const keys=[
    ["Ctrl + K",tr("全局查找","Find anything")],
    ["/",tr("搜索当前页面","Search this page")],
    ["Ctrl + Z",tr("撤销","Undo")],["Ctrl + Shift + Z",tr("重做","Redo")],
    ["Ctrl + S",tr("导出方案或查看程序清单","Export profile or view app list")],["Esc",tr("退出预览或关闭对话框","Exit preview or dialog")]
  ];
  show("help",tr("使用 Studio","Using Studio"),
    `<p>${tr("Studio 离线运行。拖入 JSON 方案或桌面 ZIP 可先预览变更。配置需在目标电脑确认后应用。","Studio works offline. Drop a JSON profile or desktop ZIP to review changes. Apply your choices on the target computer.")}</p>`+
    keys.map(([key,label])=>`<div class="line"><span>${label}</span><kbd>${key}</kbd></div>`).join("")+
    `<p class="muted">${tr("草稿只保存在本地浏览器。清理浏览器数据或移动此文件前，请先导出。","Drafts stay in this browser. Export before clearing browser data or moving this file.")}</p>`);
}
// Navigation and input
function remember() {
  const node=document.activeElement;
  if (!node?.matches("input,button,select")) return;
  const area=node.closest("[id]")?.id;
  if (node.id) return {id:node.id};
  return {area, data:JSON.stringify(node.dataset)};
}
function returnFocus(mark) {
  if (!mark) return;
  const parent=$(mark.area)||document;
  let target=mark.id?$(mark.id):Array.from(parent.querySelectorAll("input,button,select"))
    .find(el=>JSON.stringify(el.dataset)===mark.data);
  // Hidden fields may keep focus until layout, swallowing an immediate "/".
  if (target?.closest("[hidden]")) target=$("nav").querySelector('[aria-pressed="true"]');
  if (target && !target.disabled) target.focus({preventScroll:true});
}
function render() {
  surfaceMotion.stop();
  const mark=remember();
  const root=document.documentElement;
  root.lang=tr("zh-CN","en");
  applyUI();
  const nav=[["home",tr("桌面设计","Desktop"),"home"],["spatial",tr("空间","Spatial"),"cube"],
    ["store",tr("程序商店","Store"),"store"],
    ["library",tr("插件库","Plugins"),"library"],["keys",tr("快捷键","Shortcuts"),"keys"]];
  if (host.active) nav.splice(1,0,["apps",tr("程序库","Apps"),"apps"]);
  const programs=page==="store"||page==="apps";
  root.dataset.page=page;
  document.title=(programs?nav.find(t=>t[0]===page)[1]:state.profile.name)+" · Nyxuri Studio";
  $("nav").innerHTML=tabs("page",nav,page);
  $("tools").innerHTML=
    button("find",tr("快速查找 · Ctrl+K","Find anything · Ctrl+K"),"search","round")+
    button("locale",tr("EN","中文"),"","btn locale")+
    button("appearance",tr("定制界面","Customize interface"),"tuning","round")+
    button("theme",dark?tr("切到浅色界面","Light editor"):tr("切到深色界面","Dark editor"),dark?"sun":"moon","round")+
    `<span class="vert"></span>`+button("import",tr("导入","Import"),"upload","btn border",programs?"disabled":"")+
    button("export",tr("导出","Export"),"download","btn primary",programs?"disabled":"");
  $("heading").hidden=programs;
  const label=esc(state.profile.name);
  $("heading").innerHTML=`<div class="row titlerow"><h1 title="${label}">${label}</h1>
    ${button("rename",tr("重命名方案","Rename profile"),"edit","round sm")}
    <span class="row autosave">${icon(saved?"check":"info")}${saved?tr("已保存到本地","Saved locally"):tr("仅本次会话","Session only")}</span></div>
    <div class="row actions">${button("undo",tr("撤销","Undo"),"undo","round",before.length?"":"disabled")}
    ${button("redo",tr("重做","Redo"),"redo","round",after.length?"":"disabled")}${button("preset",tr("预设","Presets"),"layers","btn tonal")}</div>`;
  for (const [id] of nav) $(id).hidden=id!==page;
  if (page!=="spatial") spatialUI.leave();
  if (page==="spatial") spatialUI.render();
  else if (page==="store") renderStore();
  else if (page==="apps") renderApps();
  else if (page==="library") renderLibrary();
  else if (page==="keys") renderKeys();
  else {
    drawPreview();renderInspector();refreshScenes();drawStyles();
  }
  const count=state.profile.plugins.length;
  $("foot").innerHTML=programs?programFooter():`<div class="row">${icon("shield")}${tr("离线模式","Offline")}
    <span>·</span>${button("selected",tr(`已选 ${count} 个插件`,`${count} plugins selected`),"","link")}</div>`+
    button("help",tr("使用说明","Guide"),"info","link");
  if (modal==="plugin") show("plugin",tr("插件详情","Plugin details"),pluginDetail(current));
  returnFocus(mark);
}
function navigate(destination,animate=false) {
  const next=destination==="motion"?"spatial":destination;
  // Search, native startup and quick commands use the destination immediately.
  pageTurn.go(page,next,animate,()=>{
    if (page==="apps" && next!==page) unwatchIcons();
    page=next;
    render();
    window.scrollTo(0,0);
    if (destination==="motion") spatialUI.previewMotion();
  });
}
async function zoom() {
  const area=$("preview");
  if (document.fullscreenElement) return document.exitFullscreen();
  if (area.classList.contains("expanded")) area.classList.remove("expanded");
  else {
    try { await area.requestFullscreen(); }
    catch { area.classList.add("expanded"); }
  }
  refreshScenes();
}
const actions={
  dismiss(){view="desktop";render();},
  theme(){toggleMode();},
  appearance(){skinDialog();},
  locale(){zh=!zh;save();render();},
  undo(){step(true);},redo(){step(false);},
  help:helpDialog, preset:presetDialog, zoom, rename:renameDialog, submit:rename,
  close:closeDialog, import(){$("openfile").click();},
  accept(){
    const candidate=pending;
    closeDialog();
    if (candidate) update(s=>Object.assign(s,candidate));
  },
  export(){exportPart=page==="home"||page==="spatial"?"bundle":"profile"; exportDialog();},
  download(){saveFile(exportPart);},
  wall(){saveFile("wall");},
  reset(){update(s=>s.prefs={...defaults});},
  selected(){filter="selected"; query=""; navigate("library",true);},
  catalog(){filter="all";query="";navigate("library",true);},
  clear(){query="";keyQuery="";filter="all";render();focusSearch();}
};
function changePreference(key,value) {
  if (key==="tab") {tab=value;if(tab==="tune"&&view==="desktop")view="quick";render();}
  else if (key==="view") {view=value;render();}
  else if (key==="export") {
    const mark=remember(); exportPart=value;exportDialog();returnFocus(mark);
  } else {
    if (key==="launcher"||key==="grid") view="launcher";
    if (key==="notice"||key==="seconds") view="notification";
    update(s=>s.prefs[key]=value);
  }
}
document.addEventListener("click",event=>{
  const node=event.target.closest("button");
  if (!node || node.disabled) return;
  const {action,setting,value,page:dest,toggle:key,filter:group,detail,preset}=node.dataset;
  if (node.dataset.preview) {view=view===node.dataset.preview?"desktop":node.dataset.preview;render();}
  else if (node.dataset.quick) update(s=>s.prefs[node.dataset.quick]=!s.prefs[node.dataset.quick]);
  else if (dest) navigate(dest,true);
  else if (action && Object.hasOwn(actions,action)) actions[action]();
  else if (setting) changePreference(setting,setting==="dark"?value==="true":value);
  else if (key && byId.has(key)) {
    if (modal==="plugin" && filter==="selected" && selected(key)) closeDialog();
    choosePlugin(key,!selected(key));
  }
  else if (key) changePreference(key,!state.prefs[key]);
  else if (group) {filter=group;render();}
  else if (detail) {
    current=detail;
    if (mobile.matches) show("plugin",tr("插件详情","Plugin details"),pluginDetail(current));
    else {render();$("detail").scrollTop=0;}
  } else if (preset) {
    const [title,items]=presets[preset];
    closeDialog();
    update(s=>s.profile=profile(tr(...title),ids(items)));
  }
});
document.addEventListener("input",event=>{
  const node=event.target;
  const {range,unit,search}=node.dataset;
  if (node.id==="name") node.setCustomValidity("");
  if (node.dataset.quickRange) {
    // Do not replace the native slider during a drag. Mirror the preview
    // without committing each input event as a separate undo step.
    const key=node.dataset.quickRange, value=node.valueAsNumber;
    node.style.setProperty("--fill",100*(value-node.min)/(node.max-node.min)+"%");
    node.nextElementSibling.textContent=value+"%";
    const p=state.prefs;
    if (key==="corners") $("desktop").style.setProperty("--corners",value/100);
    else {
      const surface=tones[p.scene][p.scheme][p.dark?"dark":"light"].surface_container;
      $("desktop").style.setProperty("--glass",surface+Math.round(value*255/100).toString(16).padStart(2,"0"));
    }
  }
  else if (search==="plugins") {query=node.value;pluginResults();}
  else if (search==="keys") {keyQuery=node.value;keyResults();}
  else if (range) {
    const value=node.valueAsNumber, [min,max]=limits[range];
    node.style.setProperty("--fill",100*(value-min)/(max-min)+"%");
    $("value-"+range).textContent=value+unit;
    if (range==="seconds") view="notification";
    cancelAnimationFrame(frame);
    frame=requestAnimationFrame(()=>drawPreview({...state.prefs,[range]:value}));
  }
});
document.addEventListener("change",event=>{
  const node=event.target;
  const {select,range}=node.dataset;
  if (node.id==="openfile") {
    const file=node.files[0];node.value="";readProfile(file);
  } else if (node.dataset.quickRange) {
    changePreference(node.dataset.quickRange,node.valueAsNumber);
  } else if (range) {
    cancelAnimationFrame(frame); changePreference(range,node.valueAsNumber);
  } else if (select==="app-section") {
    appData.section=node.value;showPrograms();
  } else if (select==="form" || select?.startsWith("slot/")) {
    update(()=>{
      const item=selected(current);
      if (!item) return;
      if (select==="form") {
        if (node.value) item.form=node.value;
        else delete item.form;
      } else {
        const key=select.slice(5);
        item.slots ||= {};
        if (node.value) item.slots[key]=node.value;
        else delete item.slots[key];
        if (!Object.keys(item.slots).length) delete item.slots;
      }
    });
  } else if (select && Object.hasOwn(defaults,select)) changePreference(select,node.value);
});
function focusSearch() {
  if (page==="home" || page==="spatial") navigate("library");
  const field=document.querySelector(`#${page} input[type=search]`);
  field?.focus();field?.select();
}
document.addEventListener("keydown",event=>{
  if (event.isComposing || event.altKey) return;
  const key=event.key.toLowerCase();
  if (dialog.open) {
    if (modal==="rename" && key==="enter" && event.target.id==="name") {event.preventDefault();rename();}
    return;
  }
  if ($("preview").classList.contains("expanded") || document.fullscreenElement) {
    if (key==="escape" && !document.fullscreenElement) zoom();
    return;
  }
  const typing=event.target.matches("input:not([type=range]),select,textarea");
  if((event.ctrlKey||event.metaKey)&&key==="k") {
    event.preventDefault();openQuick();return;
  }
  if (page==="store" || page==="apps") {
    if ((event.ctrlKey || event.metaKey) && key==="f" || key==="/"&&!typing) {
      event.preventDefault();focusSearch();
    } else if (event.ctrlKey && key==="s" && page==="store") {
      event.preventDefault();showCollection();
    }
    return;
  }
  if ((event.metaKey||event.ctrlKey) && key==="s") {event.preventDefault();actions.export();}
  else if (typing) return;
  else if ((event.metaKey||event.ctrlKey) && ["y","z"].includes(key)) {
    event.preventDefault();step(key==="z" && !event.shiftKey);
  } else if (key==="/") {event.preventDefault();focusSearch();}
  else if (key==="escape" && page==="home" && view!=="desktop") actions.dismiss();
  else if (key==="?") helpDialog();
});
dialog.addEventListener("cancel",event=>{event.preventDefault();closeDialog();});
document.addEventListener("visibilitychange",clock);
document.addEventListener("fullscreenchange",refreshScenes);
setInterval(clock,30000);
/* MODULES */
function startStudio() {
  restore();save();
  surfaceMotion.start();
  // The companion owns its initial page and keeps a fixed document URL.
  if (host.active) return render();
  function openPreview(initial) {
    const hash=globalThis.location?.hash;
    if (hash!=="#motion" && hash!=="#spatial") return false;
    if (!initial && (document.fullscreenElement || document.querySelector("dialog[open], #preview.expanded"))) return false;
    navigate(hash.slice(1));
    if (!initial && hash==="#spatial") spatialUI.overview();
    return true;
  }
  if (!openPreview(true)) render();
  window.addEventListener("hashchange",()=>openPreview(false));
}
startStudio();

// A single set of preset values is consumed by Shell and by the offline editor.
// Only typed controls are embedded in the TOML overlay.
function effectSettings(p) {
  return `
shellDensityScale = ${(p.density/100).toFixed(2)}
shellFontScale = ${(p.fontScale/100).toFixed(2)}
shellStrongText = ${p.strong}
shellGlobalBorderEnabled = ${p.edge}
shellGlobalBorderOpacity = ${(p.edgeOpacity/100).toFixed(2)}
shellContentTransparency = ${(p.contentFade/100).toFixed(2)}
shellMotionScheme = "${p.motion}"
shellMotionSpeedScale = ${(p.speed/100).toFixed(2)}
shellReducedMotion = ${p.reduce}`;
}
// This is the exact clipboard format emitted by ThemeStyleValues.serialize.
// Only accept its two tables and literal values, never arbitrary overrides.
const styleFields={
  theme:{matugenScheme:"scheme"},
  effects:{
    shellDensityScale:"density",shellFontScale:"fontScale",shellStrongText:"strong",
    shellCornerRadiusScale:"corners",shellBackgroundOpacity:"opacity",shellContentTransparency:"contentFade",
    shellGlobalBorderEnabled:"edge",shellGlobalBorderOpacity:"edgeOpacity",shellBlurEnabled:"blur",
    shellMotionScheme:"motion",shellMotionSpeedScale:"speed"
  }
};
function shellStyle(style) {
  const mapped={};
  for(const [section,fields] of Object.entries(styleFields)) {
    for(const [key,name] of Object.entries(fields)) {
      const value=style[section]?.[key];
      if(typeof value!==typeof defaults[name])throw Error("Type");
      if(limits[name]) {
        const n=Math.round(value*100);
        if(!Number.isFinite(n)||Math.abs(n/100-value)>1e-12)throw Error("Precision");
        mapped[name]=n;
      } else mapped[name]=value;
    }
  }
  const checked=checkedPrefs(mapped);
  if(Object.keys(mapped).some(k=>checked[k]!==mapped[k]))throw Error("Range");
  return mapped;
}
function styleText(p) {
  return Object.entries(styleFields).map(([section,fields])=>{
    const content=Object.entries(fields).map(([key,name])=>{
      const value=limits[name]?p[name]/100:p[name];
      return key+" = "+JSON.stringify(value);
    });
    return ["["+section+"]",...content].join("\n");
  }).join("\n\n")+"\n";
}
function readStyle(text) {
  if(typeof text!=="string" || text.length>2048) throw Error("Size");
  const record={};
  let section="";
  for(const line of text.split(/\r?\n/)) {
    if(!line.trim())continue;
    if(line==="[theme]"&&section==="") {section="theme";record.theme={};continue;}
    if(line==="[effects]"&&section==="theme") {section="effects";record.effects={};continue;}
    const match=/^([a-zA-Z]+) *= *(true|false|(?:0|[1-9]\d?)(?:\.\d{1,2})?|"[a-z-]+")$/.exec(line);
    if(!match||!section||!Object.hasOwn(styleFields[section],match[1])||Object.hasOwn(record[section],match[1]))
      throw Error("Syntax");
    record[section][match[1]]=JSON.parse(match[2]);
  }
  return shellStyle(record);
}
function checkStyleInput() {
  const preview=$("exchange-preview");
  try {
    const p=readStyle($("exchange-code").value);
    const count=Object.keys(p).filter(key=>p[key]!==state.prefs[key]).length;
    const color=tones[state.prefs.scene][p.scheme][state.prefs.dark?"dark":"light"];
    const title=tr(...palettes[p.scheme]);
    preview.innerHTML=`<i style="--tone:${color.primary};--panel:${color.surface_container};--shape:${p.corners}"></i>
      <div><b>${title} · ${tr(`${count} 处变化`,`${count} changes`)}</b><small>
      ${tr("间距","Spacing")} ${p.density}% · ${tr("字号","Text")} ${p.fontScale}% · ${tr("圆角","Corners")} ${p.corners}%</small></div>`;
    $("exchange-apply").disabled=count===0;
    return p;
  } catch {
    preview.textContent=tr("请粘贴完整的「复制样式」片段。仅支持两位小数以内的数值。","Paste a complete Copy style snippet. Numbers can have up to two decimal places.");
    $("exchange-apply").disabled=true;
    return null;
  }
}
function exchangeStyle() {
  show("exchange",tr("交换桌面样式","Share desktop style"),
    `<p class="muted">${tr("复制当前样式，或粘贴从 Linux 桌面「外观」复制的样式。应用后仍可撤销，壁纸和明暗模式会保留。","Copy this style or paste one from Appearance on Linux. You can undo changes. Wallpaper and light mode are preserved.")}</p>
    <textarea id="exchange-code" autocomplete="off" autocapitalize="off" spellcheck="false" class="field" rows="9" aria-label="TOML">${esc(styleText(state.prefs))}</textarea>
    <div id="exchange-preview" role="status"></div>`,
    button("copyStyle",tr("复制当前样式","Copy current"),"copy","btn tonal")+
    button("applyStyle",tr("应用样式","Apply style"),"check","btn primary",'id="exchange-apply" disabled'));
  checkStyleInput();
  $("exchange-code").focus();$("exchange-code").select();
}
document.addEventListener("input",event=>{
  if(event.target.id==="exchange-code")checkStyleInput();
});
Object.assign(actions,{
  exchange:exchangeStyle,
  copyStyle(){copyText(styleText(state.prefs));},
  applyStyle(){
    const p=checkStyleInput();
    if(!p)return;
    closeDialog();
    update(s=>Object.assign(s.prefs,p));
    toast(tr("样式已应用 · 可用 Ctrl+Z 撤销","Style applied. Ctrl+Z to undo."));
  }
});
function fineControls(p,sep) {
  return slider("density",tr("界面间距","UI spacing"),"%",1)+
    slider("fontScale",tr("字号","Text size"),"%",1)+
    switchRow("strong",tr("加重正文","Stronger text"))+sep+
    switchRow("edge",tr("面板描边","Surface borders"))+
    (p.edge?slider("edgeOpacity",tr("描边不透明度","Border opacity"),"%",1):"")+
    slider("contentFade",tr("内容透明度","Content transparency"),"%",1)+sep+
    drop("motion",tr("动效曲线","Motion"),[["standard",tr("标准","Standard")],["expressive",tr("灵动","Expressive")]],p.motion)+
    slider("speed",tr("动画速度","Speed"),"%",5)+
    switchRow("reduce",tr("减少动态效果","Reduce motion"))+
    `<small>${tr("预览只展示外观示意。动效和内容透明度以 Linux 桌面实际渲染为准。","This is a layout preview. Motion and content transparency are rendered by the Linux desktop.")}</small>`;
}
function previewStyle(node,p) {
  node.style.setProperty("--space-d",p.density/100);
  node.style.setProperty("--type-d",p.fontScale/100);
  node.style.setProperty("--weight-d",p.strong?680:500);
  const edge=`color-mix(in srgb, currentColor ${p.edgeOpacity}%, transparent)`;
  node.style.setProperty("--edge-d",p.edge?edge:"transparent");
}
function drawStyles() {
  const p=state.prefs;
  const choices=styles.map(style=>{
    const values=shellStyle(style);
    const checked=Object.keys(values).every(k=>values[k]===p[k]);
    const color=tones[p.scene][values.scheme][p.dark?"dark":"light"];
    const label=esc(zh?style.zh:style.name);
    return `<button class="style-option" data-style="${style.id}" aria-pressed="${checked}" title="${label}">
      <span style="--shape:${values.corners/100};--tone:${color.primary};--shade:${color.on_surface};--panel:${color.surface_container}">
        <i></i><i></i><i></i>${checked?icon("check"):""}</span>${label}</button>`;
  }).join("");
  $("styleboard").innerHTML=`<div class="surface-title"><h2>${tr("桌面风格","Desktop styles")}</h2>
    <div class="row">${button("exchange",tr("交换样式","Share style"),"copy","link")}
    ${button("fine",tr("微调细节","Fine tune"),"tuning","link")}</div></div><div class="style-options">${choices}</div>`;
}

// Studio's own appearance has a separate, non-executable import/export format.
// A fixed set of layout and readability fields drives every page.
const editorLooks={
  atelier:["#545bc0",21,100,"sans","top",false],
  bloom:["#b13f72",31,108,"sans","top",false],
  mist:["#187576",24,103,"sans","side",false],
  grid:["#2158b1",7,84,"mono","side",false],
  paper:["#9b552a",12,110,"book","top",false],
  ink:["#535353",5,99,"sans","side",true]
};
const editorModes=["light","dark","system"];
const systemTheme=matchMedia("(prefers-color-scheme: dark)");
function makeSkin(look,mode="light") {
  const [accent,radius,space,font,navigation,contrast]=editorLooks[look];
  return {look,mode,accent,radius,space,font,navigation,contrast,size:100,reduced:false};
}
function validSkin(v) {
  return !!v && typeof v==="object" && Object.keys(v).length===10 &&
    typeof v.look==="string" && Object.hasOwn(editorLooks,v.look) && editorModes.includes(v.mode) &&
    typeof v.accent==="string" && /^#[0-9a-f]{6}$/i.test(v.accent) &&
    Number.isInteger(v.radius)&&v.radius>=0&&v.radius<=36 &&
    Number.isInteger(v.space)&&v.space>=80&&v.space<=120 &&
    Number.isInteger(v.size)&&v.size>=85&&v.size<=125 &&
    ["sans","book","mono"].includes(v.font) && ["top","side"].includes(v.navigation) &&
    typeof v.contrast==="boolean" && typeof v.reduced==="boolean";
}
function parseSkin(text) {
  const data=uniqueJSON(text);
  if(data?.nyxuriStyle!==1||Object.keys(data).length!==2||!validSkin(data.interface))throw Error("Invalid style");
  return data.interface;
}
let ui, editing, skinShelf=[];
function initUI() {
  const raw=stored("ui.v1",null);
  ui=validSkin(raw)?raw:makeSkin("atelier",dark?"dark":"light");
  const data=stored("skins.v1",[]);
  if(Array.isArray(data)) skinShelf=data.filter(x=>x&&cleanLabel(x.name)&&validSkin(x.value)).slice(0,8);
}

// Follow the pointer on decorative layers only. Keep the controls and the
// rectangle used to normalise the pointer fixed, including while changing rows.
const surfaceMotion=(()=>{
  const fine=matchMedia("(hover:hover) and (pointer:fine)");
  const quiet=matchMedia("(prefers-reduced-motion:reduce), (forced-colors:active), (prefers-contrast:more)");
  const targets=[
    "#nav button","#tools button",".brand","#preview",".scene",".style-option",".look-sample",
    ".feature",".category",".shop-card",".program-entry",".plugin",".key",".option",
    "#inspector","#detail","#sp-inspector","#quick-entry>button",".wish-item","dialog[open]"
  ].join(",");
  const properties=["--follow-x","--follow-y","--follow-lift","--follow-light"];
  let live,retiring,point,frame=0,last=0;
  function clear(item) {
    if (!item) return;
    delete item.node.dataset.follow;
    for (const key of properties) item.node.style.removeProperty(key);
  }
  function stop() {
    if (frame) cancelAnimationFrame(frame);
    clear(live);clear(retiring);
    frame=last=0;
    live=retiring=point=null;
  }
  function schedule() {
    if (!frame) frame=requestAnimationFrame(paint);
  }
  function change(node) {
    if (live?.node===node) return;
    if (retiring?.node===node) {
      [live,retiring]=[retiring,live];
      return;
    }
    if (live) {
      clear(retiring);
      retiring=live;
      live=null;
    }
    if (node) {
      const p=state.prefs,fx=spatialValues(p);
      if (fx.shellSpatialView==="flat" || fx.shellDetailMotion==="off" ||
          !fx.shellSpatialDepth || !fx.shellTravelScale || !fx.shellPointerTilt) return stop();
      const depth=Math.min(1.5,fx.shellSpatialDepth*fx.shellTravelScale*fx.shellPointerTilt);
      const amount=fx.shellDetailMotion==="expressive"?1:.62;
      live={node,weight:0,depth:depth*amount,light:fx.shellStateLayerScale*amount*Math.min(1,depth)};
      node.dataset.follow="";
    }
  }
  // Lit tiles inherit these variables through their subtree. Avoid
  // invalidating it for a stationary axis or a settled light envelope.
  function write(item,key,value) {
    const next=value.toFixed(3);
    if (item[key]===next) return;
    item[key]=next;
    item.node.style.setProperty(key,next);
  }
  function draw(item) {
    write(item,"--follow-x",item.x);
    write(item,"--follow-y",item.y);
    write(item,"--follow-lift",item.weight*item.depth);
    write(item,"--follow-light",item.weight*item.light);
  }
  function paint(time) {
    frame=0;
    const dt=last?Math.min(50,Math.max(1,time-last)):16;
    const gain=1-Math.exp(-dt*state.prefs.speed/4000);
    if (point) {
      const {node,x,y}=point;
      point=null;
      const r=node?.isConnected && node.getBoundingClientRect();
      change(r && r.width && r.height && x>=r.left && x<=r.right && y>=r.top && y<=r.bottom?node:null);
      if (live) {
        const axis=v=>Math.max(-1,Math.min(1,v*2-1));
        live.tx=axis((x-r.left)/r.width);live.ty=axis((y-r.top)/r.height);
        live.x??=live.tx;live.y??=live.ty;
      }
    }
    if (retiring) {
      retiring.weight*=1-gain;
      if (retiring.weight<.008 || !retiring.node.isConnected) {
        clear(retiring);retiring=null;
      } else draw(retiring);
    }
    let moving=false;
    if (live) {
      if (!live.node.isConnected) return stop();
      const approach=(from,to)=>{
        if (Math.abs(to-from)<.003) return to;
        moving=true;
        return from+(to-from)*gain;
      };
      live.weight=approach(live.weight,1);
      live.x=approach(live.x,live.tx);
      live.y=approach(live.y,live.ty);
      draw(live);
    }
    last=time;
    if (moving || retiring) schedule();
    else last=0;
  }
  function move(e) {
    const skin=editing||ui;
    if (e.pointerType!=="mouse" || e.buttons || !fine.matches || quiet.matches ||
        skin?.reduced || skin?.contrast || state.prefs.reduce || document.hidden ||
        document.documentElement.dataset.turn || document.fullscreenElement) return stop();
    const node=e.target.closest?.(targets);
    if (!node && !live && !point) return;
    point={node,x:e.clientX,y:e.clientY};
    schedule();
  }
  function start() {
    if (!document.documentElement || typeof requestAnimationFrame!=="function") return;
    document.addEventListener("pointermove",move,{passive:true});
    for (const name of ["pointerdown","pointercancel","keydown","scroll","visibilitychange","fullscreenchange"])
      document.addEventListener(name,stop,{capture:true,passive:true});
    document.documentElement.addEventListener("pointerleave",stop);
    for (const query of [fine,quiet]) query.addEventListener?.("change",stop);
    window.addEventListener("blur",stop);
    window.addEventListener("resize",stop);
  }
  return {start,stop};
})();

// Only an explicit page change can take a viewport snapshot. No DOM copies,
// extra canvas, persisted image or animation when editing within a page.
const pageTurn=(()=>{
  const reduced=matchMedia("(prefers-reduced-motion:reduce)");
  const contrast=matchMedia("(forced-colors:active), (prefers-contrast:more)");
  let current=null;
  // Batch a feathered edge and a deterministic spray into a single strip.
  // Only the leading edge of the existing page texture draws it. No extra
  // screen capture, particle elements, painting callback or animation loop.
  let strip;
  function dissolve(v) {
    const side=v.x>0?3:v.x<0?1:v.y>0?0:2;
    const color=document.documentElement.style.getPropertyValue?.("--brand");
    if (!/^#[\da-f]{6}$/i.test(color)) return;
    const edge=["0","0","0","0"];
    edge[side]="100%";
    v.slice=edge.join(" ");
    edge[side]=Math.round(92*v.depth)+"px";
    v.edge=edge.join(" ");
    if (strip?.color===color && strip.side===side) {
      v.dust=strip.url;
      return;
    }
    const transform=["matrix(0 1 1 0 0 0)","translate(60) scale(-1 1)",
      "matrix(0 -1 1 0 0 60)",""][side];
    const size=v.x?"60 960":"960 60";
    const flecks=["","",""];
    let stars="";
    for (let i=1;i<=112;i++) {
      const t=(i*47%113)/113;
      const x=Math.round(52-47*t*t),y=30+i*8+Math.round(6*Math.sin(i*13));
      if (i%13===0) {
        stars+="M"+x+" "+y+"q1 6 4 7q-3 1-4 7q-1-6-4-7q3-1 4-7Z";
      } else {
        flecks[Math.floor(t*3)]+="M"+x+" "+y+(i%3?"l1 2-1 2-1-2Z":"l2 3-2 3-2-3Z");
      }
    }
    const svg='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 '+size+'" preserveAspectRatio="none">'+
      '<linearGradient id="g"><stop stop-color="'+color+'" stop-opacity="0"/><stop offset="1" stop-color="'+color+'" stop-opacity=".52"/></linearGradient>'+
      '<g transform="'+transform+'" fill="'+color+'"><path d="M24 38h36v884H24z" fill="url(#g)"/>'+
      flecks.map((path,i)=>'<path d="'+path+'" opacity="'+[.92,.63,.34][i]+'"/>').join("")+
      '<path d="'+stars+'"/><path d="M58 38h2v884h-2z" fill="white" opacity=".86"/></g></svg>';
    v.dust='url("data:image/svg+xml,'+encodeURIComponent(svg)+'")';
    strip={side,color,url:v.dust};
  }
  function values(from,to,vertical) {
    const p=state.prefs, fx=spatialValues(p);
    if (from===to || reduced.matches || ui.reduced || p.reduce || fx.shellDetailMotion==="off" ||
        fx.shellSpatialView==="flat" || !fx.shellTravelScale || !fx.shellSpatialDepth) return null;
    const order=["home","apps","spatial","store","library","keys"];
    const direction=Math.sign(order.indexOf(to)-order.indexOf(from));
    const expressive=fx.shellDetailMotion==="expressive";
    const travel=Math.min(1.16,fx.shellTravelScale*(expressive?1:.63));
    const depth=Math.min(1.2,fx.shellSpatialDepth*travel);
    const time=Math.round(Math.min(690,Math.max(210,(expressive?535:392)*100/p.speed)));
    return {
      x:vertical?0:direction,y:vertical?direction:0,travel,depth,
      blur:(p.blur?fx.shellDefocusScale*depth:0)+"px",
      shake:fx.shellShakeScale*travel*(p.motion==="standard"?.38:1),
      time:time+"ms",delay:Math.round(time*.035*fx.shellStaggerScale)+"ms"
    };
  }
  function clear(job) {
    if (current!==job) return;
    current=null;
    clearTimeout(job.deadline);
    job.events.abort();
    const root=document.documentElement;
    delete root.dataset.turn;
    for (const key of Object.keys(job.values)) root.style.removeProperty("--turn-"+key);
  }
  function interrupt(event) {
    const job=current;
    if (!job) return;
    job.transition?.skipTransition();
    job.animation?.cancel();
    // Only the next navigation click supersedes the route. A shortcut on
    // that same button needs the destination even before the first frame.
    if (event && !(event.type==="pointerdown" && event.target?.closest?.("button[data-page]"))) job.apply();
    clear(job);
  }
  function go(from,to,animate,commit) {
    interrupt();
    if (!animate || from===to || document.hidden || document.fullscreenElement ||
        document.querySelector("dialog[open], #preview.expanded")) return commit();
    const header=document.querySelector("header");
    const vertical=getComputedStyle(header).position==="fixed";
    const v=values(from,to,vertical);
    if (!v || typeof AbortController==="undefined") return commit();
    const root=document.documentElement;
    const job=current={events:new AbortController(),values:v,apply(){
      if (current!==job || job.applied) return;
      job.applied=true;
      commit();
    }};
    const opts={capture:true,passive:true,signal:job.events.signal};
    for (const name of ["pointerdown","keydown","wheel","input","visibilitychange"])
      document.addEventListener(name,interrupt,opts);
    window.addEventListener("resize",interrupt,opts);
    reduced.addEventListener?.("change",interrupt,opts);
    const stage=$("stage"), scroll=window.scrollY;
    v.top=(vertical?0:header.offsetHeight)+"px";
    v.left=(vertical?header.offsetWidth:0)+"px";
    v.overflow=root.scrollHeight>root.clientHeight?"scroll":"hidden";
    // Avoid two full-resolution textures on large HiDPI outputs. Use the
    // same transform-only entrance as WebViews without View Transitions.
    const pixels=(window.innerWidth||0)*(window.innerHeight||0)*(window.devicePixelRatio||1)**2;
    const capture=document.startViewTransition && pixels<=4200000;
    if (capture && state.prefs.spatial?.shellDetailMotion==="expressive" && !ui.contrast && !contrast.matches)
      dissolve(v);
    for (const [key,value] of Object.entries(v)) root.style.setProperty("--turn-"+key,value);
    if (capture) {
      root.dataset.turn="pages";
      // Keep the old scroll position inside the bounded snapshot. Naming
      // the document root would also freeze hit testing on the live header.
      stage.scrollTop=scroll;
      try {
        const transition=job.transition=document.startViewTransition(()=>{
          job.apply();
          if (current===job) stage.scrollTop=0;
        });
        // A stalled capture can postpone the browser's update callback for
        // seconds. Never hold the requested page behind a missing frame.
        job.deadline=setTimeout(()=>{
          if (current===job && !job.applied) {
            transition.skipTransition();
            job.apply();
            clear(job);
          }
        },200);
        transition.ready.catch(()=>{}); // skipTransition rejects ready.
        transition.finished.finally(()=>clear(job));
        return;
      } catch { /* The page can still open without a compositor snapshot. */ }
    }
    // Older WebViews only move the incoming document. Limit the transform
    // to the visible area even for very long store and application lists.
    job.apply();
    if (!stage.animate) return clear(job);
    root.dataset.turn="enter";
    stage.scrollTop=0;
    const start="perspective(1100px) translate("+v.x*v.travel*44+"px,"+v.y*v.travel*36+
      "px) rotateY("+v.x*v.depth*-5+"deg) rotateX("+v.y*v.depth*4+"deg)";
    try {
      job.animation=stage.animate([{opacity:.65,transform:start},{opacity:1,transform:"none"}],
        {duration:parseFloat(v.time)*.65,easing:"cubic-bezier(.2,.75,.2,1)"});
      job.animation.finished.then(()=>clear(job),()=>clear(job));
    } catch { clear(job); }
  }
  return {go};
})();

const appearanceTokens=(()=>{
  const rgb=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16));
  const hex=c=>"#"+c.map(v=>Math.round(v).toString(16).padStart(2,"0")).join("");
  const blend=(a,b,n)=>hex(rgb(a).map((v,i)=>v+(rgb(b)[i]-v)*n));
  const lum=col=>rgb(col).reduce((s,x,i)=>{
    const a=x/255;
    return s+[.2126,.7152,.0722][i]*(a<=.04045?a/12.92:Math.pow((a+.055)/1.055,2.4));
  },.05);
  const ratio=(a,b)=>Math.max(lum(a),lum(b))/Math.min(lum(a),lum(b));
  function readable(ink,paper,target) {
    const end=lum(paper)>.23?"#000000":"#ffffff";
    for (let i=0;i<=25;i++) {
      const c=blend(ink,end,i/25);
      if (ratio(c,paper)>=target)return c;
    }
    return end;
  }
  return (v,night)=>{
    const bare=night?"#121318":"#ffffff";
    const primary=night?"#f1f3fa":"#191c29";
    const a=v.accent, flat=v.look==="ink"||v.contrast;
    const page=blend(night?"#0e1017":"#ffffff",a,v.look==="paper"?.095:flat?.025:.062);
    const card=night?blend("#1a1d24",a,.072):v.look==="paper"?"#fffdf7":bare;
    const text=flat?(night?"#ffffff":"#0a0a0a"):blend(primary,a,.055);
    const brand=readable(a,card,flat?7.4:5);
    const tint=blend(card,brand,night?.20:.135);
    return {
      paper:page,card,ink:text,brand,tint,on:readable(brand,tint,flat?7:5.2),
      muted:readable(blend(card,text,.62),page,flat?7:4.85),
      dim:readable(blend(card,text,.50),card,flat?5:3.5),
      stroke:blend(card,text,flat?.57:night?.155:.125),
      soft:blend(card,brand,.053),sub:blend(card,brand,night?.12:.086)
    };
  };
})();
function applyUI() {
  const v=editing||ui;
  const root=document.documentElement;
  dark=v.mode==="system"?systemTheme.matches:v.mode==="dark";
  root.classList.toggle("dark",dark);
  root.dataset.skin=v.look;root.dataset.font=v.font;root.dataset.nav=v.navigation;
  root.classList.toggle("reduce",v.reduced);
  root.classList.toggle("contrast",v.contrast);
  const tokens=appearanceTokens(v,dark);
  const radius=v.radius;
  for(const [key,value] of Object.entries({...tokens,r:radius+"px",ri:Math.round(radius*.62)+"px",
    "r-large":Math.round(radius*1.3)+"px","r-pill":radius>=16?"44px":radius+"px",
    space:v.space/100,scale:v.size/100,body:14*v.size/100+"px"})) root.style.setProperty("--"+key,value);
}
function toggleMode() {
  ui={...ui,mode:dark?"light":"dark"};
  keep("ui.v1",ui);applyUI();save();render();
}
function restoreUI(){editing=null;applyUI();}
if (systemTheme.addEventListener) systemTheme.addEventListener("change",()=>{
  if((editing||ui)?.mode==="system") {applyUI();if(!editing)render();}
});
function skinRange(key,label,min,max,unit) {
  const v=editing[key];
  return `<label class="setting"><span class="control">${label}<small id="ui-${key}">${v}${unit}</small></span>
    <input type="range" aria-label="${label}" min="${min}" max="${max}" value="${v}" data-editor="${key}" data-measure="${unit}"
    style="--fill:${100*(v-min)/(max-min)}%"></label>`;
}
function skinSelect(key,label,options) {
  return `<label class="control">${label}<select data-editor="${key}" aria-label="${label}">
    ${options.map(([id,title])=>`<option value="${id}" ${id===editing[key]?"selected":""}>${title}</option>`).join("")}</select></label>`;
}
function skinSwitch(key,label){
  return `<div class="control">${label}<button class="switch" role="switch" data-adjust="${key}" aria-label="${label}" aria-checked="${editing[key]}"></button></div>`;
}
function skinDialog() {
  if (!editing)editing={...ui};
  const e=editing;
  const cards=styles.map(s=>{
    const v=makeSkin(s.id,e.mode);
    const {brand,card,stroke,tint}=appearanceTokens(v,dark);
    return `<button data-look="${s.id}" class="look-sample" aria-pressed="${s.id===e.look}">
      <span style="--sample:${brand};--panel:${card};--accent:${tint};--divider:${stroke};--corner:${v.radius/2}px"
        class="${v.navigation}"><i></i><b></b><em></em></span>${esc(zh?s.zh:s.name)}</button>`;
  }).join("");
  const shelf=skinShelf.map((item,n)=>`<div class="line">
    <button class="link" data-savedskin="${n}"><i style="background:${item.value.accent}"></i>${esc(item.name)}</button>
    ${button("deleteSkin",tr("删除收藏的样式","Remove saved style"),"close","round sm",'data-num="'+n+'"')}</div>`).join("");
  const mode=[["light",tr("浅色","Light")],["dark",tr("深色","Dark")],["system",tr("跟随系统","System")]];
  const font=[["sans",tr("无衬线","Sans serif")],["book",tr("书刊","Book")],["mono",tr("等宽","Monospace")]];
  const nav=[["top",tr("顶部","Top")],["side",tr("侧边","Sidebar")]];
  const hold=dialog.open && modal==="appearance"?dialog.scrollTop:0;
  show("appearance",tr("定制界面","Customize interface"),
    `<p class="skin-subtitle">${tr("仅更改 Nyxuri 窗口。桌面方案单独保存在「桌面设计」。","Customize this app. Desktop profiles are managed separately in Desktop.")}</p>
    <div class="skin-grid">${cards}</div>
    <div class="skin-columns">
      <div class="skin-controls">
        ${skinSelect("mode",tr("显示模式","Mode"),mode)}
        <label class="control">${tr("强调色","Accent")}<span class="color-chip"><code id="color-label">${e.accent}</code>
          <input type="color" data-editor="accent" value="${e.accent}" aria-label="${tr("强调色","Accent")}"></span></label>
        ${skinSelect("navigation",tr("宽屏导航","Wide navigation"),nav)}
        ${skinSelect("font",tr("字体","Typeface"),font)}
        ${skinSwitch("contrast",tr("高对比度","High contrast"))}
      </div><div class="skin-controls">
        ${skinRange("radius",tr("圆角","Roundness"),0,36," px")}
        ${skinRange("space",tr("间距","Spacing"),80,120,"%")}
        ${skinRange("size",tr("字号","Text size"),85,125,"%")}
        ${skinSwitch("reduced",tr("减少动态效果","Reduce motion"))}
      </div>
    </div>
    <div class="skin-toolbar row">${button("skinImport",tr("导入样式","Import style"),"upload","link")}
      ${button("skinExport",tr("导出样式","Export style"),"download","link")}
      ${button("defaultSkin",tr("重置","Reset"),"reset","link")}</div>
    <details class="shelf"><summary>${tr("我的样式","My styles")} · ${skinShelf.length}/8</summary>
      <div class="skin-save row"><input id="skinname" maxlength="36" class="field" placeholder="${tr("给样式取个名字","Name this style")}" aria-label="${tr("样式名称","Style name")}">
      ${button("pinSkin",tr("收藏","Save style"),"bookmark","btn tonal")}</div>${shelf}</details>
    <span id="style-message" role="status"></span>`,
    button("close",tr("取消","Cancel"),"","btn border")+button("useSkin",tr("应用样式","Apply style"),"check","btn primary"));
  dialog.scrollTop=hold;
}
function refreshSkin() {
  const mark=remember();applyUI();skinDialog();returnFocus(mark);
}
async function loadSkin(file) {
  if (!file)return;
  try {
    if(file.size>8192)throw Error();
    const skin=parseSkin(new TextDecoder("utf-8",{fatal:true}).decode(await file.arrayBuffer()));
    if(modal!=="appearance")return;
    editing=skin;refreshSkin();
    $("style-message").textContent=tr("已载入预览。确认应用后才会保存。","Preview ready. Apply to keep this style.");
  } catch {
    if(modal==="appearance") $("style-message").textContent=tr("格式无效，请使用 Nyxuri-Style.json。","Use an unmodified Nyxuri-Style.json file.");
  }
}
Object.assign(actions,{
  fine(){tab="tune";view="quick";render();if(mobile.matches)$("inspector").scrollIntoView({block:"start"});},
  useSkin(){ui={...editing};keep("ui.v1",ui);closeDialog();save();render();},
  skinImport(){$("skinfile").click();},
  skinExport(){localDownload("Nyxuri-Style.json",JSON.stringify({nyxuriStyle:1,interface:editing},null,2)+"\n");},
  defaultSkin(){editing=makeSkin("atelier");refreshSkin();},
  pinSkin(){
    const name=cleanLabel($("skinname").value);
    if(!name||skinShelf.some(s=>s.name===name)||skinShelf.length>=8) {
      $("style-message").textContent=tr("请使用未占用的名称，最多收藏八套样式。","Use a unique name. Save up to eight styles.");
      return;
    }
    skinShelf.push({name,value:{...editing}});keep("skins.v1",skinShelf);refreshSkin();
    dialog.querySelector(".shelf").open=true;
  }
});
document.addEventListener("input",event=>{
  const node=event.target, key=node.dataset.editor;
  if(!editing||!key)return;
  const numeric=node.type==="range";
  const v=numeric?node.valueAsNumber:node.value;
  if(!validSkin({...editing,[key]:v}))return;
  editing[key]=v;
  if(numeric) {
    node.style.setProperty("--fill",100*(v-node.min)/(node.max-node.min)+"%");
    $("ui-"+key).textContent=v+node.dataset.measure;
  }
  if(key==="accent")$("color-label").textContent=v;
  applyUI();
});
document.addEventListener("change",event=>{
  const node=event.target;
  if(node.id==="skinfile") {const file=node.files[0];node.value="";loadSkin(file);}
  if(node.dataset.editor==="mode")refreshSkin();
});
document.addEventListener("click",event=>{
  const node=event.target.closest("button");if(!node)return;
  const {style,look,adjust,savedskin,action,num}=node.dataset;
  if(style) {
    const selected=styles.find(s=>s.id===style);
    if(selected) update(s=>Object.assign(s.prefs,shellStyle(selected)));
    return;
  }
  if (!editing)return;
  if (look) {
    const {mode,reduced,size}=editing;
    editing={...makeSkin(look,mode),reduced,size};refreshSkin();
  }
  if(adjust) {editing[adjust]=!editing[adjust];node.setAttribute("aria-checked",String(editing[adjust]));applyUI();}
  if(savedskin!=null){editing={...skinShelf[Number(savedskin)].value};refreshSkin();}
  if(action==="deleteSkin") {
    if(node.getAttribute("data-confirm")!=="yes") {
      node.dataset.confirm="yes";node.innerHTML=icon("check");node.classList.add("warn");
      $("style-message").textContent=tr("再次点击对勾删除收藏。","Click the check mark again to remove the saved style.");return;
    }
    skinShelf.splice(Number(num),1);keep("skins.v1",skinShelf);refreshSkin();dialog.querySelector(".shelf").open=true;
  }
});

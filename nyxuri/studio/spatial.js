// The renderer and the serialized settings are shared with the Linux desktop.
// Camera, selected object, radios and meters live here only. No native actions.
const spatialUI=(()=>{
  const clamp=(v,lo,hi)=>Math.min(hi,Math.max(lo,v));
  const layerLabels=()=>[
    [0,tr("概览","Overview"),"home"],[1,tr("雕塑","Sculpture"),"cube"],
    [2,tr("快捷设置","Controls"),"tuning"],[3,"Dock","apps"],[4,tr("动效","Motion"),"play"]
  ];
  const axes=()=>[
    ["shellSpatialDepth",tr("图层间距","Layer depth")],
    ["shellPointerTilt",tr("指针倾斜","Pointer tilt")],
    ["shellTravelScale",tr("位移幅度","Travel")],
    ["shellStaggerScale",tr("错峰间隔","Stagger")],
    ["shellDefocusScale",tr("过渡模糊","Defocus")],
    ["shellPressScale",tr("按压幅度","Press")],
    ["shellShakeScale",tr("边界轻颤","Shake")],
    ["shellStateLayerScale",tr("状态层不透明度","State opacity"),50],
    ["shellFocusWidth",tr("焦点环宽度","Focus ring"),1,4,.1]
  ];
  const initialView=()=>({yaw:26,pitch:23,spin:0,zoom:1});
  const view={...initialView(),layer:0,kind:0,app:2,wifi:true,bluetooth:false,brightness:.76,volume:.47};
  let root, canvas, renderer, volume, context, observer, events, systemMotion, prefs, palette, locale;
  let frame=0, pointer=null, visible=true, transition=null, savedShapeColors=null;
  let pose={perspective:1,objectFocus:0,controlsFocus:0,dockFocus:0,turn:0};
  const colors=()=>tones[state.prefs.scene][state.prefs.scheme][state.prefs.dark?"dark":"light"];
  const reduced=()=>state.prefs.reduce || document.documentElement.classList.contains("reduce") || systemMotion.matches;
  const intensity=()=>reduced() || prefs.shellDetailMotion==="off"?0:prefs.shellDetailMotion==="subtle"?.6:1;
  const active=()=>root && visible && !document.hidden;
  const time=ms=>Math.round(ms*100/state.prefs.speed);
  const cameraTarget=()=>({perspective:prefs.shellSpatialView==="flat"?0:1,objectFocus:+(view.layer===1),
    controlsFocus:+(view.layer===2),dockFocus:+(view.layer===3),turn:0});
  const fieldValue=(key,value)=>key==="shellFocusWidth"?value:value*100;
  const format=(key,value)=>key==="shellFocusWidth"?Number(value.toFixed(2))+" dp":Number((100*value).toFixed(2))+"%";
  const cmd=(key,label,glyph,cls="round")=>
    `<button type="button" class="${cls}" data-sp="${key}" title="${esc(label)}" aria-label="${esc(label)}">${glyph?icon(glyph):""}${cls.includes("round")?"":esc(label)}</button>`;
  const group=(label,name,choices,value)=>
    `<div class="seg sp-${name}" role="group" aria-label="${esc(label)}">${tabs("sp-"+name,choices,value)}</div>`;
  const slider=([key,label,min=0,max=150,step=1])=>
    `<label class="setting" for="sp-${key}"><span class="control">${esc(label)}<output id="sp-out-${key}" for="sp-${key}"></output></span>
       <input id="sp-${key}" type="range" min="${min}" max="${max}" step="${step}" aria-label="${esc(label)}" data-sp-axis="${key}"></label>`;
  function stageHTML() {
    return `<article id="sp-stage" tabindex="-1" aria-label="${tr("交互预览","Interactive preview")}" aria-describedby="sp-hint">
      <div class="sp-top line">
        ${group(tr("投影","Projection"),"projection",[["flat","2D"],["perspective","3D"]],prefs.shellSpatialView)}
        <div class="row">
          ${cmd("play",tr("重播展开动效","Replay opening"),"play")}
          ${cmd("reset",tr("重置视角 · Home","Reset view · Home"),"reset")}
          ${cmd("snapshot",tr("保存预览图","Save image"),"image")}
          ${cmd("expand",tr("放大 · F","Enlarge · F"),"expand")}
        </div>
      </div>
      <div class="sp-frame">
        <canvas id="sp-view" tabindex="0" role="group" aria-describedby="sp-instructions"
          aria-label="${tr("可交互桌面预览","Interactive desktop preview")}"></canvas>
      </div>
      <div id="sp-instructions" class="sp-caption">
        <span id="sp-hint"></span>
        <span class="sp-sr">${tr("方向键旋转，加减键缩放，1 至 5 选择图层，空格切换 Wi-Fi，Shift 加空格切换蓝牙。B 调节亮度，V 调节音量，按住 Shift 减小。Home 复位。","Use arrows to rotate, plus and minus to zoom, 1–5 to select a layer, Space to toggle Wi-Fi, Shift+Space for Bluetooth, B or V for brightness or volume, Shift to decrease, and Home to reset.")}</span>
      </div>
      ${group(tr("图层","Layer"),"layer",layerLabels(),view.layer)}
      <span id="sp-status" class="sp-sr" role="status"></span>
    </article>`;
  }
  function selectionHTML() {
    return `<div class="sp-choices">
      <section class="sp-objects">
        <h3>${tr("雕塑造型","Sculpture")}</h3>
        <div class="sp-shapes">${[tr("三叶结","Trefoil"),tr("花环","Blossom"),tr("扭带","Ribbon")].map((name,i)=>
          `<button data-sp-shape="${i}" aria-pressed="${view.kind===i}"><canvas width="148" height="114" aria-hidden="true"></canvas>${name}</button>`).join("")}</div>
      </section>
      <section class="sp-colors">
        <div class="line"><h3>${tr("配色","Palette")}</h3><span id="sp-contrast"></span></div>
        <div id="sp-tones"></div>
        <button class="link" data-page="home">${tr("编辑桌面","Edit desktop")}${icon("next")}</button>
      </section>
    </div>`;
  }
  function inspectorHTML() {
    return `<aside id="sp-inspector" class="surface">
      <div class="line"><h2>${tr("交互动效","Interaction")}</h2><div class="row">
        ${cmd("clear",tr("重置空间与动效","Reset spatial settings"),"reset","round sm")}
        ${cmd("share",tr("交换参数","Share settings"),"copy","btn tonal")}
      </div></div>
      ${group(tr("细节动效","Detail motion"),"mode",[["off",tr("关闭","Off")],["subtle",tr("轻柔","Subtle")],["expressive",tr("灵动","Expressive")]],prefs.shellDetailMotion)}
      <p class="muted" id="sp-reduced" hidden></p>
      <div class="sp-axes">${axes().map(slider).join("")}</div>
      <div class="control"><span>${tr("减少动态效果","Reduce motion")}</span>
        ${toggle("reduce",tr("减少动态效果","Reduce motion"),state.prefs.reduce)}</div>
      <small>${tr("导出整包可带到 Linux。视角、造型与开关演示只在本页生效。","Export a bundle for Linux. Camera, shape and sample controls stay in this preview.")}</small>
    </aside>`;
  }
  function sampleHTML() {
    return `<section class="surface sp-sample" aria-label="${tr("动效试验台","Motion preview")}">
      <div class="line"><h3>${tr("动效试验台","Motion preview")}</h3><div class="row">
        ${cmd("target",tr("图标","Icon"),"cube","btn tonal")}
        ${cmd("shake",tr("轻颤","Shake"),"bell","btn")}
        ${cmd("reveal",tr("重播","Replay"),"play","btn tonal")}
        ${cmd("next",tr("下一造型","Next shape"),"reset","btn")}
        <button class="btn filled" type="button" data-sp="lift" aria-label="${tr("立起再落平","Lift and flatten")}"
          title="${tr("立起再落平","Lift and flatten")}">${icon("cube")}3D → 2D</button>
      </div></div>
      <div class="sp-pad">
        ${cmd("restore",tr("再次浮现","Show again"),"reset","btn tonal")}
        <button type="button" id="sp-emblem" hidden aria-describedby="sp-hint">
          <canvas width="512" height="512" aria-hidden="true"></canvas>
        </button>
        <div id="sp-grip"><div id="sp-plate">
          <button type="button" id="sp-card" aria-describedby="sp-card-hint" aria-keyshortcuts="Delete">
            <span class="sp-symbol"><canvas id="sp-mark" width="90" height="90" aria-hidden="true"></canvas></span>
            <span class="sp-copy"><b>Nyxuri</b>
              <span id="sp-card-hint">${tr("按住左右滑动，松开收起","Slide left or right to dismiss")}</span>
            </span>
            ${icon("next")}
          </button>
        </div></div>
      </div>
    </section>`;
  }
  function syncGroup(key,value) {
    for(const item of root.querySelectorAll("[data-sp-"+key+"]")) {
      const on=item.getAttribute("data-sp-"+key)===String(value);
      item.setAttribute("aria-pressed",String(on));
      item.classList.toggle("active",on);
    }
  }
  function syncView() {
    const flat=prefs.shellSpatialView==="flat";
    syncGroup("layer",view.layer);
    syncGroup("projection",prefs.shellSpatialView);
    syncGroup("shape",view.kind);
    $("sp-hint").textContent=[
      flat?tr("选择一个图层","Choose a layer"):tr("拖动旋转 · 点击查看图层","Drag to orbit · Select a layer"),
      flat?tr("点击切换造型","Click to switch shape"):tr("拖动旋转 · 点击切换造型","Drag to spin · Click to switch shape"),
      tr("试试开关和滑杆 · 仅预览","Try switches and sliders · Preview only"),
      tr("点选图标 · 仅预览","Choose an icon · Preview only"),
      emblem ? (liftScale()?tr("轻点立起 · 拖动旋转","Tap to lift · Drag to turn"):tr("点击切换造型","Click to change shape"))
        : liftScale()?tr("轻点卡片，立起再落平","Tap the card to lift and flatten it"):tr("试试左右滑动 · 仅预览","Try swiping · Preview only")
    ][view.layer];
    canvas.classList.toggle("flat",flat);
    const sampling=view.layer===4;
    const sample=root.querySelector(".sp-sample");
    const holder=sampling?root.querySelector(".sp-frame"):$("sp-sample-home");
    if (sample.parentNode!==holder) {
      stopSample();
      holder.append(sample);
      if (sampling) reveal();
    }
    canvas.hidden=sampling;
    $("sp-stage").classList.toggle("sampling",sampling);
    for (const action of ["play","snapshot","reset"]) root.querySelector("[data-sp="+action+"]").hidden=sampling;
    root.querySelector("[data-sp=play]").disabled=flat || !intensity() || !prefs.shellTravelScale;
    root.querySelector("[data-sp=lift]").disabled=!liftScale();
    root.querySelector("[data-sp=reveal]").disabled=!intensity();
    root.querySelector("[data-sp=shake]").disabled=!intensity() || !prefs.shellShakeScale;
    $("sp-emblem").setAttribute("aria-label",liftScale()?tr("立起再落平","Lift and flatten"):tr("下一造型","Next shape"));
    $("sp-emblem").classList.toggle("orbit",!!liftScale());
    drawMark();
  }
  function syncAxis(key) {
    const node=$("sp-"+key),value=prefs[key];
    const amount=fieldValue(key,value);
    if (node.valueAsNumber!==amount) node.value=String(amount);
    node.style.setProperty("--fill",(100*(amount-node.min)/(node.max-node.min))+"%");
    node.setAttribute("aria-valuetext",format(key,value));
    $("sp-out-"+key).textContent=format(key,value);
  }
  function syncMotion() {
    const reason=$("sp-reduced");
    reason.hidden=!reduced();
    reason.textContent=state.prefs.reduce ? tr("桌面已开启减少动态效果。","Desktop motion is reduced.")
      : tr("遵循系统或编辑器的减少动态效果设置。","Following reduced motion in your editor or system.");
    root.classList.toggle("sp-quiet",!intensity());
    root.style.setProperty("--sp-ring",prefs.shellFocusWidth+"px");
    root.style.setProperty("--sp-press",1-.045*prefs.shellPressScale*intensity());
    root.style.setProperty("--sp-state",String(.08*prefs.shellStateLayerScale));
    syncView();
    if (!intensity()) {
      settle();
      stopSample();
    } else if (!liftScale()) land();
  }
  function syncPalette() {
    const p=state.prefs;
    $("sp-contrast").innerHTML=cmd("contrast",p.dark?tr("试用浅色桌面","Try light desktop"):tr("试用深色桌面","Try dark desktop"),p.dark?"sun":"moon","round sm");
    $("sp-tones").innerHTML=`<div class="sp-swatches" aria-hidden="true">${["primary","secondary","tertiary","surface_container","on_surface"].map(k=>
      `<span style="background:${palette[k]}"></span>`).join("")}</div>
      <small>${tr(...wallNames[p.scene])} · ${tr(...palettes[p.scheme])}</small>`;
    const stage=$("sp-stage");
    const sample=root.querySelector(".sp-sample");
    sample.style.setProperty("--sp-rim",palette.primary);
    sample.style.setProperty("--sp-face",palette.surface_container_high || palette.surface_container);
    sample.style.setProperty("--sp-ink",palette.on_surface);
    sample.style.setProperty("--sp-inverse",palette.on_primary);
    stage.style.setProperty("--sp-bg",palette.surface_container);
    stage.style.setProperty("--sp-fg",palette.on_surface);
    stage.style.setProperty("--sp-accent",palette.primary);
    stage.style.setProperty("--sp-inverse",palette.on_primary);
    if (savedShapeColors===palette) return;
    savedShapeColors=palette;
    const thumb=createSpatialScene();
    root.querySelectorAll(".sp-shapes canvas").forEach((el,i)=>{
      const ctx=el.getContext("2d");
      ctx.clearRect(0,0,el.width,el.height);
      thumb.render(ctx,el.width,el.height,{...view,...initialView(),...cameraTarget(),kind:i,colors:palette,
        objectFocus:1,controlsFocus:0,dockFocus:0,perspective:1,depth:1,corner:1,transparent:true,zoom:1.14});
    });
  }

  // One redraw per frame, only while visible. A still frame gets the full mesh.
  function invalidate() {
    if (active() && !frame && view.layer!==4) frame=requestAnimationFrame(paint);
  }
  function settle() {
    transition=null;
    pose=cameraTarget();
    invalidate();
  }
  function animate(replay=false) {
    const to=cameraTarget(),scale=intensity()*prefs.shellTravelScale;
    if (!active() || !scale || view.layer===4) return settle();
    if (replay) pose={...to,perspective:Math.max(0,1-scale),turn:95*scale};
    if (Object.keys(to).every(k=>pose[k]===to[k])) return settle();
    transition={from:{...pose},to,start:performance.now(),duration:time(replay?
      (state.prefs.motion==="standard"?750:650):300)};
    invalidate();
  }
  function advancePose(now) {
    if (!transition) return;
    const {from,to,start,duration}=transition;
    const progress=clamp((now-start)/duration,0,1);
    const t=1-(1-progress)**3;
    for (const key in to) pose[key]=from[key]+(to[key]-from[key])*t;
    if (progress>=1 || !intensity()) {transition=null;pose=to;}
  }
  function options(moving) {
    return {...view,...pose,spin:view.spin+pose.turn,colors:palette,depth:prefs.shellSpatialDepth,
      corner:state.prefs.corners/100,border:state.prefs.edge,interactive:moving,
      lift:pointer?.id>=20&&pointer.id<=25?Math.max(0,1-.82*intensity()*prefs.shellPressScale):1};
  }
  function paint(now) {
    frame=0;
    if (!active() || view.layer===4) return;
    advancePose(now);
    const {width:w,height:h}=canvas.getBoundingClientRect();
    if (w<2 || h<2) return;
    const ratio=Math.min(window.devicePixelRatio||1,2,Math.sqrt(3600000/(w*h)));
    const width=Math.round(w*ratio),height=Math.round(h*ratio);
    if (canvas.width!==width || canvas.height!==height) {
      canvas.width=width;
      canvas.height=height;
    }
    context.setTransform(width/w,0,0,height/h,0,0);
    context.clearRect(0,0,w,h);
    renderer.render(context,w,h,options(!!transition||!!pointer?.moved),volume.draw);
    if (transition) invalidate();
  }
  function snapshot() {
    // Render a separate fine frame. Never disturb the live hit-test map.
    const target=document.createElement("canvas");
    const aspect=canvas.clientHeight/Math.max(1,canvas.clientWidth);
    target.width=Math.round(2160/Math.max(1,aspect));
    target.height=Math.round(2160*Math.min(1,aspect));
    const ctx=target.getContext("2d");
    ctx.fillStyle=palette.surface_container;
    ctx.fillRect(0,0,target.width,target.height);
    createSpatialScene().render(ctx,target.width,target.height,options(false),volume.draw);
    target.toBlob(blob=>{
      if (!blob) return toast(tr("无法生成图片","Image unavailable"));
      const link=document.createElement("a");
      const url=URL.createObjectURL(blob);
      link.href=url;
      link.download="Nyxuri-Spatial.png";
      document.body.append(link);link.click();link.remove();
      setTimeout(()=>URL.revokeObjectURL(url),30000);
    });
  }
  function layer(n) {
    const inPreview=$("sp-stage").contains(document.activeElement);
    const changingSample=(n===4)!==(view.layer===4);
    pointer=null;
    view.layer=n;
    view.zoom=1;
    syncView();animate();
    if (changingSample && inPreview) previewFocus();
  }
  function shape(n) {
    view.kind=n;
    if (view.layer===4) {
      if (!emblem) setEmblem(true);
      syncView();lift();
    } else if (view.layer>1) layer(1);
    else {syncView();invalidate();}
  }
  function reset() {
    Object.assign(view,initialView());settle();
  }
  function meter(id,x,y) {
    const amount=renderer.levelAt(id,x,y);
    if (amount<0) return;
    view[id===12?"brightness":"volume"]=amount;
    invalidate();
  }
  function activate(id,x,y) {
    if (id===10) view.wifi=!view.wifi;
    else if (id===11) view.bluetooth=!view.bluetooth;
    else if (id===12 || id===13) meter(id,x,y);
    else if (id>=20 && id<=25) view.app=id-20;
    else if (view.layer===1 && id===1) shape((view.kind+1)%3);
    else if (id!==view.layer) layer(id);
    announce();
    invalidate();
  }
  function announce() {
    const percent=v=>Math.round(v*100)+"%";
    const on=v=>v?tr("开","on"):tr("关","off");
    $("sp-status").textContent=[layerLabels()[view.layer][1],["",
      root.querySelector(`[data-sp-shape="${view.kind}"]`).textContent,
      `Wi-Fi ${on(view.wifi)}, ${tr("蓝牙","Bluetooth")} ${on(view.bluetooth)}, ${tr("亮度","Brightness")} ${percent(view.brightness)}, ${tr("音量","Volume")} ${percent(view.volume)}`,
      `${view.app+1}/6`,$("sp-hint").textContent][view.layer]].join(" ");
  }
  function turn(from,dx,dy) {
    if (prefs.shellSpatialView==="flat") return;
    if (view.layer===1) view.spin=(from.spin+dx)%360;
    else view.yaw=clamp(from.yaw+dx,-54,54);
    view.pitch=clamp(from.pitch-dy,-42,54);
    invalidate();
  }
  function position(event) {
    const rect=canvas.getBoundingClientRect();
    return [event.clientX-rect.left,event.clientY-rect.top];
  }
  function begin(event) {
    if (pointer || !event.isPrimary || event.button!==0) return;
    const [x,y]=position(event);
    const id=renderer.hitTest(x,y);
    canvas.focus({preventScroll:true});
    canvas.setPointerCapture(event.pointerId);
    pointer={pid:event.pointerId,id,x,y,from:{...view},moved:false};
    if (transition) settle();
    invalidate();
  }
  function move(event) {
    if (event.pointerId!==pointer?.pid) return;
    const [x,y]=position(event);
    const {id,from}=pointer,dx=x-pointer.x,dy=y-pointer.y;
    if (!pointer.moved && Math.abs(dx)+Math.abs(dy)<4) return;
    pointer.moved=true;
    if (id===12 || id===13) meter(id,x,y);
    else turn(from,dx*(view.layer===1?360:150)/canvas.clientWidth,100*dy/canvas.clientHeight);
  }
  function end(event) {
    if (event.pointerId!==pointer?.pid) return;
    const {id,moved}=pointer;
    pointer=null;
    if (event.type==="pointerup" && !moved) {
      const [x,y]=position(event);
      if (renderer.hitTest(x,y)===id) activate(id,x,y);
    }
    invalidate();
  }
  function previewFocus() {
    const sample=emblem ? $("sp-emblem") : $("sp-card").hidden ? root.querySelector("[data-sp=restore]") : $("sp-card");
    (view.layer===4?sample:canvas).focus({preventScroll:true});
  }
  function expand() {
    const box=$("sp-large");
    if (box.open) {box.close();return;}
    box.append($("sp-stage"));
    box.showModal();
    const button=box.querySelector("[data-sp=expand]");
    button.title=tr("退出放大 · Esc","Exit · Esc");
    button.setAttribute("aria-label",button.title);
    button.innerHTML=icon("shrink");
    previewFocus();
    invalidate();
  }
  function collapse() {
    if (!root || !root.querySelector("#sp-large #sp-stage")) return;
    $("sp-host").append($("sp-stage"));
    const button=root.querySelector("[data-sp=expand]");
    button.title=tr("放大 · F","Enlarge · F");
    button.setAttribute("aria-label",button.title);
    button.innerHTML=icon("expand");
    button.focus({preventScroll:true});
    invalidate();
  }
  function keyboard(event) {
    if (event.isComposing) return;
    const key=event.key.toLowerCase();
    if ($("sp-large").open) event.stopPropagation();
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    if (event.target.id==="sp-card" && key==="delete" && !event.repeat) {
      event.preventDefault();sampleEnd();return;
    }
    if (!event.target.closest("#sp-stage")) return;
    const step=event.shiftKey?15:5;
    if (/^[1-5]$/.test(key)) layer(Number(key)-1);
    else if (key==="f" && !event.repeat) expand();
    else if (event.target.id==="sp-stage" && view.layer===4 && emblem && (key===" " || key==="enter")) {
      if (!event.repeat) tapMark();
    }
    else if (event.target!==canvas) return;
    else if (key==="home") reset();
    else if (key===" " || key==="enter") activate([1,1,event.shiftKey?11:10,20+(view.app+1)%6][view.layer]);
    else if (view.layer===2 && ["b","v"].includes(key)) {
      const property=key==="b"?"brightness":"volume";
      view[property]=clamp(view[property]+(event.shiftKey?-.05:.05),0,1);
      invalidate();
    } else if (["-","+","="].includes(key)) {
      view.zoom=clamp(view.zoom+(key==="-"?-.1:.1),.65,1.6);invalidate();
    } else if (key.startsWith("arrow") && prefs.shellSpatialView!=="flat") {
      turn(view,key==="arrowleft"?-step:key==="arrowright"?step:0,key==="arrowup"?-step:key==="arrowdown"?step:0);
    } else return;
    event.preventDefault();
    announce();
  }

  // A disposable notification sample exposes the same axes as the Shell.
  // Horizontal movement is direct, including under reduced motion.
  // Live HTML face. The six narrow edge strips exist only while tipped;
  // the stationary drag frame never inherits the perspective of its child.
  let drag=null, flight=null, flightFrame=0, elevation=0, rim=null;
  let emblem=false, markRenderer=null, lastMark=null, gripPoint=null, symbolYaw=37, symbolPitch=19;
  const liftScale=()=>prefs.shellSpatialView==="flat"?0:
    Math.min(1.25,intensity()*prefs.shellTravelScale*prefs.shellSpatialDepth);
  const sampleEase=()=>state.prefs.motion==="standard"?"cubic-bezier(.27,1.06,.18,1)":"cubic-bezier(.38,1.21,.22,1)";
  function drawMark() {
    if (!active() || !markRenderer || (!emblem && $("sp-card").hidden)) return;
    const target=emblem?$("sp-emblem").firstElementChild:$("sp-mark");
    const d=Math.min(1,elevation*liftScale());
    // Preset edits, focus and repeated taps can invalidate the same still.
    // The planar path is independent of the camera and relief settings.
    const yaw=emblem?symbolYaw:26,pitch=emblem?symbolPitch:23,depth=prefs.shellSpatialDepth;
    if (lastMark?.target===target && lastMark.palette===palette && lastMark.kind===view.kind &&
        lastMark.d===d && (!d || (lastMark.depth===depth && lastMark.yaw===yaw && lastMark.pitch===pitch))) return;
    const ctx=target.getContext("2d");
    ctx.clearRect(0,0,target.width,target.height);
    markRenderer.render(ctx,target.width,target.height,{
      ...view,colors:palette,transparent:true,kind:view.kind,interactive:d>0,
      objectFocus:1,controlsFocus:0,dockFocus:0,perspective:d,depth,
      yaw,pitch,spin:0,corner:1,zoom:emblem?.96+.09*d:1.13
    },emblem?volume.draw:null);
    lastMark={target,palette,kind:view.kind,d,yaw,pitch,depth};
  }
  function previewMotion() {
    if (!root) return;
    // Deep links only change the local preview, never the saved desktop.
    setEmblem(true);
    if (view.layer===4) lift();
    else layer(4);
    $("sp-stage").focus({preventScroll:true});
  }
  function overview() {
    if (root && view.layer!==0) layer(0);
  }
  function setEmblem(show) {
    stopSample();
    emblem=show;
    const switcher=root.querySelector("[data-sp=target]");
    const label=emblem?tr("卡片","Card"):tr("图标","Icon");
    switcher.title=emblem?tr("试试卡片","Try a card"):tr("试试图标","Try an icon");
    switcher.setAttribute("aria-label",switcher.title);
    switcher.innerHTML=icon(emblem?"bell":"cube")+esc(label);
    $("sp-emblem").hidden=!emblem;
    $("sp-grip").hidden=$("sp-card").hidden=emblem;
    root.querySelector("[data-sp=next]").hidden=!emblem;
    root.querySelector("[data-sp=restore]").hidden=true;
    for (const key of ["reveal","shake"]) root.querySelector("[data-sp="+key+"]").hidden=emblem;
    syncView();
  }
  function markDown(event) {
    if (!event.isPrimary || event.button!==0 || gripPoint) return;
    stopSample(true);
    event.currentTarget.setPointerCapture(event.pointerId);
    gripPoint={id:event.pointerId,x:event.clientX,y:event.clientY,yaw:symbolYaw,pitch:symbolPitch,
      width:Math.max(1,event.currentTarget.offsetWidth),moved:false};
  }
  function markMove(event) {
    if (event.pointerId!==gripPoint?.id || !liftScale()) return;
    const p=gripPoint,dx=event.clientX-p.x,dy=event.clientY-p.y;
    const dist=Math.hypot(dx,dy);
    if (!p.moved && dist<4) return;
    if (!p.moved) {
      p.moved=true;
      cancelAnimationFrame(flightFrame);flightFrame=0;flight=null;
    }
    symbolYaw=clamp(p.yaw+dx*180/p.width,-120,120);
    symbolPitch=clamp(p.pitch+dy*120/p.width,-64,64);
    elevation=Math.max(elevation,Math.min(1,dist/(p.width*.26)));
    if (!flightFrame) flightFrame=requestAnimationFrame(()=>{
      flightFrame=0;
      drawMark();
    });
  }
  function markEnd(event) {
    if (event.pointerId!==gripPoint?.id) return;
    const tap=!gripPoint.moved && event.type==="pointerup";
    gripPoint=null;
    if (tap) tapMark(); else land();
  }
  function tapMark() {
    if (liftScale()) return lift();
    nextMark();
  }
  function nextMark() {
    view.kind=(view.kind+1)%3;
    syncView();lift();
  }
  function project(value) {
    const plate=$("sp-plate");
    elevation=clamp(value,0,1);
    drawMark();
    if (emblem) return;
    if (!elevation) {
      rim?.remove();rim=null;
      plate.classList.remove("sp-lifted");
      plate.style.removeProperty("transform");
      return;
    }
    if (!rim) {
      rim=document.createElement("div");
      rim.className="sp-rim";
      rim.setAttribute("aria-hidden","true");
      // Fixed slice spacing, scaled as one object along the local z axis.
      for (let i=6;i>0;i--) {
        const slice=document.createElement("i");
        slice.style.transform=`translateZ(${-i*3}px)`;
        slice.style.borderColor=`color-mix(in srgb,var(--sp-rim) ${100-i*11}%,black)`;
        rim.append(slice);
      }
      plate.prepend(rim);
      plate.classList.add("sp-lifted");
    }
    const d=Math.min(1,elevation*liftScale()),angle=d*38,lean=-d*4.5;
    plate.style.transform=`translateY(${-d*4}px) perspective(1060px) rotateX(${angle}deg) rotateY(${lean}deg) scale(${1-d*.085})`;
    rim.style.transform=`scaleZ(${d})`;
  }
  function ground() {
    cancelAnimationFrame(flightFrame);
    flightFrame=0;flight=null;
    project(0);
  }
  function fly(now) {
    flightFrame=0;
    if (!flight || !active() || !liftScale()) return ground();
    const {from,start,rise,fall}=flight,elapsed=Math.max(now-start,0);
    if (elapsed>=rise+fall) return ground();
    // Ease out quickly into the light. The landing starts and ends at
    // zero velocity, including on a second tap during the descent.
    if (elapsed<rise) {
      project(1-(1-from)*(1-elapsed/rise)**3);
    } else {
      const u=(elapsed-rise)/fall;
      project((rise?1:from)*(1-u*u*(3-2*u)));
    }
    flightFrame=requestAnimationFrame(fly);
  }
  function lift() {
    if (!liftScale() || !active() || (!emblem && $("sp-card").hidden)) return;
    cancelAnimationFrame(flightFrame);
    flight={from:elevation,start:performance.now(),rise:time(150),fall:time(350)};
    flightFrame=requestAnimationFrame(fly);
  }
  function land() {
    if (!elevation || !liftScale() || !active()) return ground();
    cancelAnimationFrame(flightFrame);
    flight={from:elevation,start:performance.now(),rise:0,fall:time(260)};
    flightFrame=requestAnimationFrame(fly);
  }
  function stopSample(keepDepth=false) {
    const grip=$("sp-grip");
    if (!grip) return;
    gripPoint=null;
    drag=null;
    if (!keepDepth) ground();
    for (const name of ["transform","opacity","filter"]) grip.style.removeProperty(name);
    grip.getAnimations?.({subtree:true}).forEach(anim=>anim.cancel());
  }
  function reveal(focus=false) {
    if (emblem) return lift();
    const card=$("sp-card"),grip=$("sp-grip");
    stopSample();
    root.querySelector("[data-sp=restore]").hidden=true;
    grip.hidden=card.hidden=false;
    drawMark();
    if (focus) card.focus({preventScroll:true});
    if (!intensity() || !active()) return;
    lift();
    if (!grip.animate) return;
    const y=24*intensity()*prefs.shellTravelScale;
    grip.animate([{transform:`translateY(${y}px)`},{transform:"none"}],{duration:time(500),easing:sampleEase()});
    grip.animate([{opacity:0,filter:`blur(${7*intensity()*prefs.shellDefocusScale*Number(state.prefs.blur)}px)`},{opacity:1,filter:"none"}],
      {duration:time(300),easing:"cubic-bezier(.34,.88,.34,1)"});
    Array.from(card.children).forEach((node,i)=>{
      const delay=Math.min(120,time(24*i*intensity()*prefs.shellStaggerScale));
      node.animate([{opacity:0,transform:`translateY(${.35*y}px)`},{opacity:1,transform:"none"}],
        {delay,duration:time(240),fill:"backwards",easing:"ease-out"});
    });
  }
  function shake(node) {
    const distance=5*intensity()*prefs.shellShakeScale;
    if (!distance || !node.animate || !active()) return;
    node.animate([0,-1,.8,-.5,0].map(n=>({transform:`translateX(${distance*n}px)`})),
      {duration:time(180),easing:"linear"});
  }
  function sampleDown(event) {
    if (!event.isPrimary || event.button!==0 || drag) return;
    const card=event.currentTarget;
    stopSample(true);
    card.setPointerCapture(event.pointerId);
    drag={id:event.pointerId,x:event.clientX,width:Math.max(1,card.offsetWidth),dx:0,moved:false};
  }
  function sampleMove(event) {
    if (event.pointerId!==drag?.id) return;
    const grip=$("sp-grip");
    drag.dx=clamp(event.clientX-drag.x,-drag.width,drag.width);
    const progress=Math.abs(drag.dx)/drag.width;
    if (!drag.moved && Math.abs(drag.dx)<4) return;
    if (!drag.moved) {
      cancelAnimationFrame(flightFrame);flightFrame=0;flight=null;
      drag.origin=elevation;
      drag.moved=true;
    }
    if (liftScale()) project(Math.min(1,Math.max(drag.origin*(1-progress*3),Math.min(.55,progress))));
    grip.style.transform=`translateX(${drag.dx}px)`;
    grip.style.opacity=String(1-.7*progress);
    if (intensity() && prefs.shellDefocusScale && state.prefs.blur) grip.style.filter=`blur(${progress*4*prefs.shellDefocusScale*intensity()}px)`;
  }
  function sampleEnd(event) {
    if (event && event.pointerId!==drag?.id) return;
    const card=$("sp-card"),grip=$("sp-grip");
    const {dx,width,moved}=drag || {dx:0,width:card.offsetWidth,moved:false};
    const dismiss=!event || (event.type==="pointerup" && Math.abs(dx)>=Math.min(112,width*.32));
    const start={transform:grip.style.transform||"none",filter:grip.style.filter||"none",opacity:grip.style.opacity||1};
    stopSample(true);
    if (event && !moved && !dismiss) {
      if (event.type==="pointerup") lift();
      else land();
      return;
    }
    land();
    const finish=()=>{
      if (!dismiss) return;
      const focus=document.activeElement===card;
      const restore=root.querySelector("[data-sp=restore]");
      ground();
      grip.hidden=card.hidden=true;
      restore.hidden=false;
      if (focus) restore.focus({preventScroll:true});
    };
    if (!intensity() || !active() || !grip.animate || (!dx && !dismiss)) return finish();
    if (dismiss) {
      const target=dx+(dx<0?-1:1)*Math.max(0,width-Math.abs(dx))*intensity()*prefs.shellTravelScale;
      const blur=6*intensity()*prefs.shellDefocusScale*Number(state.prefs.blur);
      const anim=grip.animate([start,{opacity:0,filter:`blur(${blur}px)`,transform:`translateX(${target}px)`}],
        {duration:time(200),easing:"ease-out"});
      anim.onfinish=finish;
    } else grip.animate([start,{opacity:1,filter:"none",transform:"none"}],{duration:time(350),easing:sampleEase()});
  }

  function share() {
    const text=serializeSpatial(prefs);
    show("spatial",tr("空间与动效参数","Spatial settings"),
      `<label for="sp-transfer">${tr("复制到 Linux，或粘贴另一份参数。只替换列出的设置。","Copy to Linux or paste a set here. Only listed changes will apply.")}</label>
       <textarea id="sp-transfer" rows="6" spellcheck="false" autocapitalize="off" autocomplete="off">${esc(text)}</textarea>
       <div id="sp-diff" role="status"></div>`,
      cmd("copy",tr("复制当前参数","Copy current settings"),"copy","btn border")+
      cmd("apply",tr("应用","Apply"),"check","btn primary"));
    previewTransfer();
  }
  function previewTransfer() {
    const next=parseSpatial($("sp-transfer").value,prefs);
    const changes=next?spatialKeys.filter(k=>next[k]!==prefs[k]):[];
    dialog.querySelector("[data-sp=apply]").disabled=!changes.length;
    $("sp-transfer").setAttribute("aria-invalid",String(!next));
    const names=Object.fromEntries(axes());
    names.shellSpatialView=tr("投影","Projection");
    names.shellDetailMotion=tr("细节动效","Detail motion");
    const word={flat:"2D",perspective:"3D",off:tr("关闭","Off"),subtle:tr("轻柔","Subtle"),expressive:tr("灵动","Expressive")};
    const value=(k,v)=>typeof v==="string"?word[v]:format(k,prefs[k])===format(k,next[k])?String(v):format(k,v);
    $("sp-diff").innerHTML=!next?`<p class="warn">${tr("参数格式或数值不正确，请检查后再应用。","Check the format and values before applying.")}</p>`
      :!changes.length?`<p>${tr("与当前设置相同","Matches current settings")}</p>`
      :changes.map(k=>`<div class="line"><span>${names[k]}</span><b>${value(k,prefs[k])} → ${value(k,next[k])}</b></div>`).join("");
  }
  async function copy() {
    const value=serializeSpatial(prefs);
    try {
      await navigator.clipboard.writeText(value);
      toast(tr("已复制空间与动效参数","Settings copied"));
    } catch {
      if (!dialog.open || modal!=="spatial") return;
      const field=$("sp-transfer");
      if (field.value!==value) {
        toast(tr("剪贴板不可用，已保留粘贴内容。","Clipboard unavailable. Pasted text kept."));
        return;
      }
      field.focus();field.select();
      toast(tr("已选中参数，请手动复制。","Text selected. Copy it manually."));
    }
  }
  function commit(values) {
    update(s=>writeSpatial(s.prefs,values));
  }
  function edit(event) {
    const node=event.target,key=node.dataset.spAxis;
    if (!key) return;
    const n=node.valueAsNumber/(key==="shellFocusWidth"?1:100);
    if (!validSpatialValue(key,n)) return;
    prefs[key]=n;
    syncAxis(key);syncMotion();invalidate();
    if (event.type==="change") {
      commit({[key]:n});
      if (key==="shellShakeScale" && !$("sp-card").hidden) shake($("sp-grip"));
      else if (key==="shellSpatialDepth") lift();
      else if (["shellDefocusScale","shellTravelScale","shellStaggerScale"].includes(key)) reveal();
    }
  }
  function click(event) {
    const node=event.target.closest("button");
    if (!node || node.disabled) return;
    const {sp,spLayer,spProjection,spMode,spShape}=node.dataset;
    if (spLayer!==undefined) {layer(Number(spLayer));return;}
    if (spProjection) {commit({shellSpatialView:spProjection});return;}
    if (spMode) {commit({shellDetailMotion:spMode});reveal();return;}
    if (spShape!==undefined) {shape(Number(spShape));return;}
    if (node.id==="sp-card" && !event.detail) return liftScale()?lift():sampleEnd();
    if (node.id==="sp-emblem" && !event.detail) return tapMark();
    switch (sp) {
      case "clear": update(s=>clearSpatial(s.prefs));break;
      case "expand":expand();break;
      case "play":animate(true);break;
      case "reset":reset();break;
      case "snapshot":snapshot();break;
      case "share":share();break;
      case "copy":copy();break;
      case "apply": {
        const next=parseSpatial($("sp-transfer").value,prefs);
        if (!next) return shake($("sp-transfer"));
        closeDialog();commit(next);break;
      }
      case "restore":reveal(true);break;
      case "target":setEmblem(!emblem);reveal();break;
      case "next":nextMark();break;
      case "reveal":reveal();break;
      case "lift":if (!emblem && $("sp-card").hidden) reveal();else {stopSample(true);lift();}break;
      case "shake":if ($("sp-card").hidden) reveal();stopSample();shake($("sp-grip"));break;
      case "contrast":update(s=>s.prefs.dark=!s.prefs.dark);break;
    }
  }
  function visibility() {
    if (!active()) {
      cancelAnimationFrame(frame);frame=0;
      pointer=null;
      stopSample();settle();
    } else {drawMark();invalidate();}
  }
  function mount() {
    root=$("spatial");
    root.innerHTML=`<div class="sp-grid">
      <div class="sp-left">
        <div id="sp-host">${stageHTML()}</div>
        ${selectionHTML()}<div id="sp-sample-home">${sampleHTML()}</div>
      </div>
      ${inspectorHTML()}
    </div><dialog id="sp-large" aria-label="${tr("放大预览","Expanded preview")}"></dialog>`;
    canvas=$("sp-view");context=canvas.getContext("2d");
    for (const [id,name] of layerLabels()) {
      const button=root.querySelector(`[data-sp-layer="${id}"]`);
      button.setAttribute("aria-label",name);
      button.title=name;
    }
    renderer=createSpatialScene();
    volume=createSpatialVolume();
    markRenderer=createSpatialScene();
    locale=zh;
    visible=true;
    pose=cameraTarget();
    systemMotion=matchMedia("(prefers-reduced-motion:reduce)");
    events=new AbortController();
    const on=(el,type,fn)=>el.addEventListener(type,fn,{signal:events.signal});
    on(root,"click",click);
    on(root,"input",edit);
    on(root,"change",edit);
    on(root,"keydown",keyboard);
    on(dialog,"click",click);
    on(dialog,"input",e=>{if (e.target.id==="sp-transfer") previewTransfer();});
    on(canvas,"pointerdown",begin);
    on(canvas,"pointermove",move);
    const card=$("sp-card");
    on(card,"pointerdown",sampleDown);
    on(card,"pointermove",sampleMove);
    on($("sp-emblem"),"pointerdown",markDown);
    on($("sp-emblem"),"pointermove",markMove);
    for (const evt of ["pointerup","lostpointercapture","pointercancel"]) {
      on(canvas,evt,end);on(card,evt,sampleEnd);
      on($("sp-emblem"),evt,markEnd);
    }
    on($("sp-large"),"close",collapse);
    on(document,"visibilitychange",visibility);
    on(systemMotion,"change",syncMotion);
    on(window,"resize",invalidate);
    if (typeof ResizeObserver!=="undefined") {
      observer=new ResizeObserver(invalidate);
      observer.observe(canvas);
    }
    root.querySelector("[data-sp=restore]").hidden=true;
    setEmblem(emblem);
  }
  function render() {
    if (root && locale!==zh) leave();
    const oldView=prefs?.shellSpatialView;
    prefs=spatialValues(state.prefs);
    palette=colors();
    if (!root) mount();
    syncGroup("mode",prefs.shellDetailMotion);
    $("sp-shellSpatialDepth").disabled=prefs.shellSpatialView==="flat";
    $("sp-shellPointerTilt").disabled=prefs.shellSpatialView==="flat";
    $("sp-shellDefocusScale").disabled=!state.prefs.blur;
    root.querySelector("[data-toggle=reduce]").setAttribute("aria-checked",String(state.prefs.reduce));
    root.querySelector("[data-sp=clear]").disabled=!hasSpatial(state.prefs);
    for (const [key] of axes()) syncAxis(key);
    syncPalette();syncMotion();
    if (oldView!==prefs.shellSpatialView) animate();
    else invalidate();
  }
  function leave() {
    if (!root) return;
    visible=false;visibility();
    observer?.disconnect();events.abort();
    volume.dispose();
    volume=null;
    if ($("sp-large").open) $("sp-large").close();
    root.replaceChildren();
    root=canvas=context=renderer=markRenderer=lastMark=events=observer=systemMotion=savedShapeColors=null;
    prefs=null;
  }
  return {render,leave,previewMotion,overview};
})();

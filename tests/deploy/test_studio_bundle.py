"""Round-trip the real offline serializer and importer without a browser."""

import json
import shutil
import subprocess
import tomllib
import unittest
import zipfile

from nyxuri.deploy import profiles
from tests.shell._config_js import _module
from tests.utils import TempEnv


# Stub only the document event registration. All parsing and ZIP operations
# use the exact JavaScript and assets emitted by the production CLI.
_PRELUDE = """
const assert = require("node:assert/strict");
const fs = require("node:fs");
const document = {
  getElementById(id) { return id==="bundle" ? {textContent:fs.readFileSync("bundle.json","utf8")} : this; },
  addEventListener() {}
};
const navigator = {language:"zh-CN"};
let matchMedia = () => ({matches:false});
const setInterval = () => {};
"""

_PROBE = r"""
(async () => {
  assert.equal(process.argv.length, 2);
  state.profile.name = "跨机项目";
  assert.equal(host.active, false);
  const legacy = {profile:state.profile,prefs:{...legacyPrefs},studioVersion:1};
  const oldZip = zip([["README.txt","legacy"],["nyxuri-profile.json",JSON.stringify(legacy.profile)],
    ["80-studio.toml",preferences(legacy.prefs,true)],
    ["nyxuri-vesper.webp",Uint8Array.from(atob(scenes.vesper.split(",")[1]),ch=>ch.charCodeAt(0))],
    ["studio-project.json",JSON.stringify(legacy)]]);
  const reopened = await readStudioZip(new Uint8Array(await oldZip.arrayBuffer()));
  assert.deepEqual(reopened,{profile:legacy.profile,prefs:defaults});
  assert.equal(styles.length,6);
  for (const style of styles) {
    const mapped=shellStyle(style);
    const snippet=styleText({...defaults,...mapped});
    assert.deepEqual(readStyle(snippet.replaceAll("\n","\r\n")),mapped);
    assert.equal(Object.keys(mapped).length,12);
    assert.equal(mapped.scheme,style.theme.matugenScheme);
    assert.equal(mapped.fontScale,Math.round(style.effects.shellFontScale*100));
    fs.writeFileSync(style.id+".toml",snippet);
    for (const mode of editorModes) {
      const skin=makeSkin(style.id,mode);
      assert.deepEqual(parseSkin(JSON.stringify({nyxuriStyle:1,interface:skin})),skin);
      for(const accent of ["#000000","#ffffff","#3df103","#808080"]) {
        for(const night of [true,false]) {
          const tokens=appearanceTokens({...skin,accent},night);
          const lum=c=>[1,3,5].reduce((sum,idx,n)=>{
            const v=parseInt(c.slice(idx,idx+2),16)/255;
            return sum+[.2126,.7152,.0722][n]*(v<=.04045?v/12.92:((v+.055)/1.055)**2.4);
          },.05);
          for(const [fg,bg] of [["ink","paper"],["brand","card"],["muted","paper"],["on","tint"]]) {
            const value=lum(tokens[fg])/lum(tokens[bg]);
            assert.ok(Math.max(value,1/value)>=4.5,style.id+"/"+fg);
          }
        }
      }
    }
  }
  for (const scene of Object.keys(scenes)) {
    assert.deepEqual(Object.keys(tones[scene]).sort(),Object.keys(palettes).sort());
    for (const scheme of Object.keys(palettes)) {
      assert.equal(readStyle(styleText({...defaults,scheme})).scheme,scheme);
      assert.ok(/^#[0-9a-f]{6}$/i.test(tones[scene][scheme].light.primary));
      assert.ok(/^#[0-9a-f]{6}$/i.test(tones[scene][scheme].dark.on_surface));
    }
  }
  const code=styleText(defaults);
  for (const bad of [code+"[theme]",code+"shellStrongText = true",code+"__proto__ = true",
      code.replace("0.88","0.888"),code.replace("0.88","1.01"),code.replace("0.88","true"),
      code.replace("scheme-content","scheme-other"),code.replace("shellDensityScale","shellTest"),
      code.replace("false","1"),code.replace("[effects]","[plugins]")," ".repeat(2049)+code])
    assert.throws(()=>readStyle(bad));
  for (const edit of [{accent:"url(x)"},{size:126},{space:42},{reduced:1},{font:"sans;"},{look:"toString"},
                     {extra:true},{navigation:"right"},{radius:-1},{contrast:"yes"}]) {
    assert.throws(()=>parseSkin(JSON.stringify({nyxuriStyle:1,interface:{...makeSkin("grid"),...edit}})));
  }
  const app=shopIndex.get("krita");
  for(const group of Object.keys(starterSets)) {
    const ids=kitItems(group);
    assert.ok(ids.length>=3);
    assert.ok(ids.every(id=>shopIndex.get(id)?.arch&&shopIndex.get(id)?.winget));
    assert.ok(starterSets[group].every(([cn,en,keys])=>cn&&en&&new Set(keys).size===keys.length));
  }
  assert.ok(app.arch && app.winget);
  assert.deepEqual(parseSelection('{"nyxuriApps":1,"apps":["krita"]}'),["krita"]);
  for(const bad of ['["a"]','{"nyxuriApps":1,"apps":["krita","krita"]}',
    '{"nyxuriApps":1,"apps":["id --force"]}','{"nyxuriApps":1,"apps":[],"args":"run"}',
    '{"nyxuriApps":1,"apps":[],"app\\u0073":[]}'])assert.throws(()=>parseSelection(bad));
  shop.saved.add(app.id);
  assert.match(selectionText(),/sudo pacman -S --needed krita/);
  assert.equal(cmdFor(app,"winget"),"winget install --id "+app.winget+" --exact --source winget --interactive --no-upgrade");
  shop.packages.set(app.winget,{state:"update"});
  assert.equal(cmdFor(app,"winget"),"winget upgrade --id "+app.winget+" --exact --source winget --interactive");
  shop.status="saved";
  assert.deepEqual(shopList(),[app]);
  shop.status="update";
  assert.deepEqual(shopList(),[app]);
  shop.status="all";shop.target="both";
  assert.ok(shopList().length>50 && shopList().every(a=>a.winget&&a.arch));
  shop.query=app.winget.toLowerCase();
  assert.ok(shopList().includes(app));
  assert.ok(quickResults("krita").some(r=>r.kind==="app"&&r.key==="krita"));
  assert.ok(!quickResults("krita").some(r=>r.kind==="launch"));
  assert.ok(quickResults("快捷键").some(r=>r.kind==="page"&&r.key==="keys"));
  assert.equal(quickResults("fieldthatdoesnotexist12345").length,0);
  state.prefs.opacity = 59;
  state.prefs.launcher = "edge";
  for (const scene of Object.keys(scenes)) {
    state.prefs.scene = scene;
    const bytes = new Uint8Array(await portableBundle().arrayBuffer());
    const project = await readStudioZip(bytes);
    assert.deepEqual(project,state);
    fs.writeFileSync(scene+".zip",bytes);
    const broken=bytes.slice();
    broken[73] ^= 1;
    await assert.rejects(readStudioZip(broken));
    await assert.rejects(readStudioZip(bytes.slice(0,-1)));
    await assert.rejects(readStudioZip(new Uint8Array([...bytes,0])));
  }
  const disguised = await zip(Array.from({length:5},()=>["../not-a-project","{}"])).arrayBuffer();
  await assert.rejects(readStudioZip(new Uint8Array(disguised)));
  assert.throws(()=>parseProfile('{"schemaVersion":1,"plugins":[],"plugi\\u006es":[]}'));
  assert.throws(()=>parseProfile('{"studioVersion":1,"profile":{"plugins":[],"schemaVersion":1},"prefs":{}}'));
})().catch(e=>{console.error(e);process.exitCode=1});
"""


@unittest.skipUnless(shutil.which("node"), "requires the optional Node test runner")
class StudioBundleTest(unittest.TestCase):
    def run_studio(self, env, probe, *, setup=""):
        target = env.home / "studio.html"
        profiles.write_studio(target)
        page = target.read_text(encoding="utf-8")
        data = page.split('type="application/json">', 1)[1].split("</script>", 1)[0]
        (env.home / "bundle.json").write_text(data, encoding="utf-8")
        script = page.split("<script>", 1)[1].split("</script>", 1)[0].strip()
        boot = "startStudio();"
        self.assertTrue(script.endswith(boot))
        source = _PRELUDE + setup + script.removesuffix(boot) + probe
        (env.home / "roundtrip.cjs").write_text(source, encoding="utf-8")
        result = subprocess.run(["node", "roundtrip.cjs"], cwd=env.home, capture_output=True, timeout=40)
        self.assertEqual(result.args, ["node", "roundtrip.cjs"])
        self.assertEqual(result.returncode, 0, result.stderr.decode(errors="replace"))
        return json.loads(data)

    def test_spatial_surface_is_lazy_shared_and_disposable(self):
        env = self.enterContext(TempEnv())
        self.run_studio(env, r"""
const requests=[], shaders=[], draws=[], blits=[];
let enabled=false, lost=false, disposed=0, uniform;
const gpu=new Proxy({
  getProgramParameter:()=>true,
  shaderSource:(_,src)=>shaders.push(src),
  bufferSubData:(_,offset,data)=>{ uniform=data.slice(); },
  drawElements:(_,count)=>draws.push(count),
  getExtension:key=>key==="WEBGL_lose_context"?{loseContext(){ disposed++; }}:null,
  getError:()=>0,NO_ERROR:0,isContextLost:()=>lost,
}, {get:(obj,key)=>obj[key]??(()=>({}))});
document.createElement=tag=>({
  getContext(type,options){ requests.push([tag,type,options]);return enabled?gpu:null; }
});
const ctx={canvas:{width:1024,height:1024},drawImage:(...args)=>blits.push(args)};
const scene=createSpatialScene();
const plan=scene.prepare(512,512,{
  kind:2,spin:10,yaw:35,pitch:15,zoom:1,perspective:.8,depth:1,
  objectFocus:1,controlsFocus:0,dockFocus:0,
  colors:tones[state.prefs.scene][state.prefs.scheme].dark
});
const fallback=createSpatialVolume();
assert.equal(requests.length,0);
assert.equal(fallback.draw(ctx,plan),false);
assert.equal(fallback.draw(ctx,plan),false);
assert.deepEqual(requests,[["canvas","webgl2",{
  alpha:true,antialias:true,depth:true,failIfMajorPerformanceCaveat:true
}]]);
fallback.dispose();
enabled=true;
const volume=createSpatialVolume();
assert.equal(volume.draw(ctx,plan),true);
assert.equal(volume.draw(ctx,plan),true);
assert.equal(requests.length,2);
assert.equal(shaders.length,2);
assert.ok(shaders.every(src=>src.startsWith("#version 300 es") && !src.includes("binding =")));
assert.ok(shaders[0].includes("sampleRing") && shaders[1].includes("fragColor"));
assert.deepEqual(draws,[144*32*6,144*32*6]);
assert.equal(blits[0][0],blits[1][0]);
assert.equal(uniform.length,48);
assert.equal(uniform[17],2);
assert.deepEqual(uniform.slice(24,32),new Float32Array([
  ...plan.mark.center,plan.mark.size,plan.mark.yaw,plan.mark.pitch,plan.mark.roll,.8
]));
volume.dispose();
assert.equal(volume.draw(ctx,plan),false);
assert.equal(disposed,1);
const restored=createSpatialVolume();
assert.equal(restored.draw(ctx,plan),true);
lost=true;
assert.equal(restored.draw(ctx,plan),false);
assert.equal(blits.length,3);
""")

    def test_mouse_follow_coalesces_moves_settles_and_respects_policy(self):
        env = self.enterContext(TempEnv())
        self.run_studio(env, setup=r"""
const pointer={matches:true}, quiet={matches:false};
matchMedia=query=>query.includes("(pointer:fine)")?pointer:
  query.includes("forced-colors")?quiet:{matches:false};
""", probe=r"""
const window={addEventListener(){}}, listeners={}, queue=new Map();
let seq=0,reads=0,writes=0,time=0;
const requestAnimationFrame=fn=>{queue.set(++seq,fn);return seq};
const cancelAnimationFrame=id=>queue.delete(id);
document.documentElement={dataset:{},addEventListener(){}};
document.addEventListener=(name,fn)=>{listeners[name]=fn};
const item=()=>({
  isConnected:true,dataset:{},style:{
    setProperty(k,v){writes++;this[k]=v},removeProperty(k){delete this[k]}
  },
  getBoundingClientRect(){reads++;return {left:0,top:0,right:100,bottom:60,width:100,height:60}}
});
const a=item(), b=item();
const move=(node,x=80,pointerType="mouse")=>listeners.pointermove({
  target:{closest:()=>node},clientX:x,clientY:30,pointerType
});
function tick() {
  assert.equal(queue.size,1);
  const [id,fn]=queue.entries().next().value;
  queue.delete(id);fn(time+=16);
}
function settle() {
  for (let i=0;i<50 && queue.size;i++) tick();
  assert.equal(queue.size,0);
}
ui=makeSkin("atelier","light");
surfaceMotion.start();
move(a,10);move(a,90);
assert.equal(reads,0);
settle();
assert.equal(reads,1);
assert.equal(+a.style["--follow-x"],.8);
assert.ok(+a.style["--follow-lift"]>0);
const stable=writes;
move(a,90);settle();
assert.equal(writes,stable);
move(a,25);tick();
assert.equal(writes,stable+1); // An X-only move leaves Y and both envelopes untouched.
settle();
move(b);tick();
assert.equal(a.dataset.follow,"");
assert.equal(b.dataset.follow,"");
move(a);settle();
assert.equal(b.dataset.follow,undefined);
listeners.pointerdown();
assert.equal(a.dataset.follow,undefined);
assert.equal(a.style["--follow-x"],undefined);
for(const key of ["shellPointerTilt","shellSpatialDepth","shellTravelScale"]) {
  state.prefs={...defaults};
  writeSpatial(state.prefs,{[key]:0}); move(a);settle();
  assert.equal(a.dataset.follow,undefined);
}
state.prefs={...defaults};
move(a,40,"touch");
quiet.matches=true;move(a);
quiet.matches=false;pointer.matches=false;move(a);
pointer.matches=true;ui.contrast=true;move(a);
ui.contrast=false;state.prefs.reduce=true;move(a);
assert.equal(queue.size,0);
""")

    def test_page_turn_keeps_only_the_latest_route_and_honours_early_input(self):
        env = self.enterContext(TempEnv())
        self.run_studio(env, r"""
const window={scrollTo(){},addEventListener(){},scrollY:0};
let position="static";
const getComputedStyle=()=>({position});
const variables=new Map(), turns=[], painted=[], listeners={};
let deadline;
const setTimeout=fn=>{deadline=fn;return 1};
const clearTimeout=()=>{deadline=null};
document.documentElement={dataset:{},style:{
  setProperty:(k,v)=>variables.set(k,v),removeProperty:k=>variables.delete(k),
  getPropertyValue:key=>key==="--brand"?"#3355bb":""
}};
document.querySelector=s=>s==="header"?{offsetHeight:80}:null;
document.addEventListener=(name,fn,opts)=>{listeners[name]={fn,signal:opts.signal}};
document.startViewTransition=apply=>{
  let done;
  const finished=new Promise(resolve=>{done=resolve});
  turns.push({apply,done});
  return {ready:Promise.resolve(),finished,skipTransition:done};
};
ui=makeSkin("atelier","light");
render=()=>painted.push(page);
navigate("store",true);
assert.deepEqual([variables.get("--turn-x"),variables.get("--turn-y")],[1,0]);
assert.equal(variables.has("--turn-dust"),false);
navigate("library",true);
turns[0].apply(); // A skipped transition still runs its update callback.
assert.deepEqual(painted,[]);
assert.equal(document.documentElement.dataset.turn,"pages");
const {fn,signal}=listeners.keydown;
fn({type:"keydown",key:"/",target:{closest:()=>true}});
assert.equal(page,"library"); // Ready for the search handler in the same task.
assert.equal(signal.aborted,true);
turns[1].apply();
assert.deepEqual(painted,["library"]);
assert.equal(variables.size,0);
assert.equal(document.documentElement.dataset.turn,undefined);
navigate("store",true);
assert.deepEqual([variables.get("--turn-x"),variables.get("--turn-y")],[-1,0]);
navigate("keys");
turns[2].apply();
assert.deepEqual(painted,["library","keys"]);
for (const values of [{shellSpatialView:"flat"},{shellDetailMotion:"off"},
                      {shellTravelScale:0},{shellSpatialDepth:0}]) {
  state.prefs={...defaults};
  writeSpatial(state.prefs,values);
  navigate("home",true);
  navigate("keys",true);
}
state.prefs={...defaults,reduce:true};
navigate("store",true);
state.prefs.reduce=false;
ui.reduced=true;
navigate("library",true);
assert.equal(turns.length,3);
assert.equal(page,"library");
assert.equal(variables.size,0);
ui.reduced=false;
position="fixed";
navigate("store",true);
assert.deepEqual([variables.get("--turn-x"),variables.get("--turn-y")],[0,-1]);
deadline(); // The compositor never supplies its first frame.
assert.equal(page,"store");
assert.equal(document.documentElement.dataset.turn,undefined);
assert.equal(variables.size,0);
const count=painted.length;
turns[3].apply();
assert.equal(painted.length,count);
writeSpatial(state.prefs,{shellDetailMotion:"expressive",shellSpatialDepth:1});
Object.assign(window,{innerWidth:1280,innerHeight:720,devicePixelRatio:1});
navigate("home",true);
assert.equal(variables.get("--turn-edge"),"0 0 92px 0");
assert.equal(variables.get("--turn-slice"),"0 0 100% 0");
const dust=decodeURIComponent(variables.get("--turn-dust"));
assert.ok(dust.includes('viewBox="0 0 960 60"') && dust.includes('#3355bb'));
assert.equal((dust.match(/<path /g)||[]).length,6);
position="static";
navigate("keys",true);
assert.equal(variables.get("--turn-edge"),"0 0 0 92px");
ui.contrast=true;
navigate("home",true);
assert.equal(variables.has("--turn-dust"),false);
ui.contrast=false;
window.devicePixelRatio=3;
const snapshotsBefore=turns.length;
navigate("home",true);
assert.equal(turns.length,snapshotsBefore); // No two full-size snapshots at 3840 x 2160.
assert.equal(page,"home");
assert.equal(variables.size,0);
window.devicePixelRatio=1;
delete document.startViewTransition;
navigate("keys",true);
assert.equal(page,"keys");
assert.equal(document.documentElement.dataset.turn,undefined);
assert.equal(variables.size,0);
""")

    def test_local_motion_deep_link_mounts_before_lift(self):
        env = self.enterContext(TempEnv())
        self.run_studio(env, r"""
let changeHash;
const window={scrollTo() {},addEventListener(name,callback) {
  assert.equal(name,"hashchange");changeHash=callback;
}};
const events=[];
assert.equal(host.active,false);
assert.equal(typeof spatialUI.previewMotion,"function");
assert.equal(typeof spatialUI.overview,"function");
render=()=>events.push(page);
spatialUI.previewMotion=()=>events.push("lift");
spatialUI.overview=()=>events.push("overview");
for (const [hash,expected] of [
    ["",["home"]],["#spatial",["spatial"]],["#motion",["spatial","lift"]],
    ["#motion/extra",["home"]],["#apps",["home"]]]) {
  page="home";
  globalThis.location={hash};
  const before=clone(state);
  startStudio();
  assert.deepEqual(events.splice(0),expected);
  assert.deepEqual(state,before);
}
const go=hash=>{ globalThis.location.hash=hash;changeHash(); };
document.querySelector=()=>null;
go("#motion");
assert.deepEqual(events.splice(0),["spatial","lift"]);
go("#spatial");
assert.deepEqual(events.splice(0),["spatial","overview"]);
go("#apps");
document.fullscreenElement={};
go("#motion");
document.fullscreenElement=null;
document.querySelector=()=>({open:true});
go("#spatial");
assert.deepEqual(events,[]);
""")

    def test_embedded_motion_uses_ready_message_without_changing_document(self):
        env = self.enterContext(TempEnv())
        self.run_studio(env, setup=r"""
let receive;
globalThis.location={origin:"https://nyxuri.invalid",hash:"#motion"};
globalThis.chrome={webview:{
  addEventListener(name,callback){ assert.equal(name,"message");receive=callback; },
  postMessage(){ assert.fail("Opening a preview must not request a native action"); }
}};
""", probe=r"""
const window={scrollTo() {}};
const events=[];
assert.equal(host.active,true);
render=()=>events.push(page);
spatialUI.previewMotion=()=>events.push("lift");
startStudio();
assert.deepEqual(events.splice(0),["store"]);
const ready=page=>receive({data:{type:"ready",page,portable:true}});
ready("motion");
assert.deepEqual(events.splice(0),["spatial","lift"]);
ready("spatial");
assert.deepEqual(events.splice(0),["spatial"]);
ready("motion?target=example");
assert.deepEqual(events,[]);
assert.equal(globalThis.location.hash,"#motion");
assert.equal(appData.portable,true);
""")

    def test_spatial_clipboard_matches_linux_schema(self):
        env = self.enterContext(TempEnv())
        self.run_studio(env, (
            _module("SidebarPolicy", "commons/SidebarPolicy.js", "configTargets, normalizeSide, roles")
            + _module("Languages", "commons/i18n/Languages.js", "SOURCE_LANGUAGE, normalizeLanguage")
            + _module("Defs", "services/config/SchemaDefs.js", "SCHEMA")
            + _module("ConfigSchema", "services/config/ConfigSchema.js", "normalizeLeaf, isPlainObject")
            + _module("Spatial", "plugins/settings/SpatialValues.js", "defaults, parse, serialize")
        ) + r"""
const schema=Defs.SCHEMA, factory=Spatial.defaults(schema);
assert.deepEqual(spatialValues(state.prefs),factory);
assert.equal(Object.keys(factory).length,11);
for (const key of Object.keys(factory)) {
  const spec=schema.effects[key];
  const good=spec.type==="enum"?spec.values:[spec.min, spec.max, (spec.min+spec.max)/2];
  for (const v of good) {
    const expected={...factory,[key]:v};
    assert.equal(serializeSpatial(expected),Spatial.serialize(expected,schema));
    assert.deepEqual(Spatial.parse(serializeSpatial(expected),schema),expected);
    assert.deepEqual(parseSpatial(Spatial.serialize(expected,schema)),expected);
  }
  const bad=spec.type==="enum"?["toString",1]:[spec.min-.01,spec.max+.01,"1",Infinity,NaN];
  for (const v of [...bad,false,null,{},[]]) {
    assert.equal(serializeSpatial({...factory,[key]:v}),"");
    assert.equal(parseSpatial(JSON.stringify({[key]:v})),null);
    assert.equal(writeSpatial(state.prefs,{[key]:v}),false);
  }
}
assert.deepEqual(state.prefs,defaults);
assert.equal(parseSpatial('{"shellTravelScale":-0}').shellTravelScale,0);
for (const number of ["1e-324","-1E-500",".5","1.","1.e-3"]) {
  assert.equal(parseSpatial('{"shellTravelScale":'+number+'}'),null);
}
assert.equal(parseSpatial('{"shellTravelScale":1e-3}').shellTravelScale,.001);
const base={...factory,shellShakeScale:.25,shellSpatialView:"flat"};
for (const text of ['{"shellDefocusScale":0}','{"effects":{"shellDefocusScale":0}}',
    '{"version":1,"format":"nyxuri.spatial","minor":1,"effects":{"shellDefocusScale":0,"shellSpatialNew":"1e-324"}}',
    '{"version":1,"format":"nyxuri.spatial","minor":2,"effects":{"shellDefocusScale":0,"shellSpatialFuture":1}}']) {
  assert.deepEqual(parseSpatial(text,base),{...base,shellDefocusScale:0});
  assert.deepEqual(parseSpatial(text,base),Spatial.parse(text,schema,base));
}
for (const text of ["",null,"[]","{}",'{"shellReducedMotion":true}',
    '{"shellShakeScale":1,"shellShakeSc\\u0061le":0}',
    '{"shellShakeScale":0,"__proto__":{"polluted":true}}',
    '{"shellPressScale":0,"constructor":123}'," ".repeat(4097)+serializeSpatial(base),
    '{"version":2,"format":"nyxuri.spatial","effects":{"shellPressScale":0}}',
    '{"version":1,"format":"nyxuri.spatial","minor":1,"effects":{"shellSpatialMore":{},"shellPressScale":0}}']) {
  assert.equal(parseSpatial(text,base),null);
}
assert.equal({}.polluted,undefined);
""")

    def test_spatial_project_undo_restore_and_zip_toml_integrity(self):
        env = self.enterContext(TempEnv())
        self.run_studio(env, _module("Toml", "commons/Toml.js", "parse") + r"""
(async () => {
  // Exercise the real update/history and draft code without a browser profile.
  const memory=new Map();
  Object.defineProperty(globalThis,"localStorage",{value:{
    getItem:key=>memory.get(key)??null, setItem:(key,value)=>memory.set(key,value)
  }});
  render=()=>{};
  state.prefs.reduce=true;
  const original=clone(state), baseline=preferences(original.prefs);
  const controls={
    shellDetailMotion:"expressive",shellTravelScale:1e-7,shellPressScale:1.5,shellStaggerScale:.875,
    shellShakeScale:1.1,shellDefocusScale:0,shellFocusWidth:4,shellStateLayerScale:.5,
    shellSpatialDepth:1.25,shellPointerTilt:.7,shellSpatialView:"flat"
  };
  assert.deepEqual(studioProject(),{studioVersion:2,...original});
  assert.deepEqual(parseProfile(JSON.stringify(studioProject())),original);
  update(s=>writeSpatial(s.prefs,controls));
  const project=studioProject();
  assert.equal(project.studioVersion,3);
  assert.deepEqual(project.prefs.spatial,controls);
  assert.equal(styleText(project.prefs),styleText(original.prefs));
  assert.deepEqual(readStyle(styleText(project.prefs)),readStyle(styleText(original.prefs)));
  assert.deepEqual(parseProfile(JSON.stringify(project)),state);
  const named=JSON.stringify({...project,profile:{...project.profile,name:"1e-324"}});
  assert.equal(parseProfile(named).profile.name,"1e-324");
  assert.equal(parseProfile(named).prefs.spatial.shellTravelScale,1e-7);
  assert.throws(()=>parseProfile(named.replace('"shellTravelScale":1e-7','"shellTravelScale":1e-324')));
  assert.equal(writeSpatial(state.prefs,{shellPressScale:.5,shellDefocusScale:42}),false);
  spatialValues(state.prefs).shellShakeScale=0;
  assert.deepEqual(state.prefs.spatial,controls);
  state=initial(); restore();
  assert.deepEqual(studioProject(),project);
  step(true); assert.deepEqual(state,original);
  step(false); assert.deepEqual(studioProject(),project);

  const bytes=new Uint8Array(await portableBundle().arrayBuffer());
  assert.deepEqual(await readStudioZip(bytes),state);
  fs.writeFileSync("spatial.zip",bytes);
  const toml=preferences(state.prefs), effects=Toml.parse(toml).effects;
  const prior=clone(project);
  delete prior.prefs.spatial.shellPointerTilt;
  const priorZip=async settings=>new Uint8Array(await zip([
    ["README.txt","ok"],["nyxuri-profile.json",JSON.stringify(prior.profile)],
    ["80-studio.toml",settings],["nyxuri-vesper.webp",new Uint8Array()],
    ["studio-project.json",JSON.stringify(prior)]]).arrayBuffer());
  const oldToml=toml.replace("\nshellPointerTilt = 0.7","");
  const upgraded=await readStudioZip(await priorZip(oldToml));
  assert.deepEqual(upgraded.prefs.spatial,{...controls,shellPointerTilt:1});
  await assert.rejects(readStudioZip(await priorZip(toml)));
  delete prior.prefs.spatial.shellSpatialDepth;
  assert.throws(()=>parseProfile(JSON.stringify(prior)));
  for (const [key,value] of Object.entries(controls)) assert.equal(effects[key],value);
  assert.equal(effects.shellReducedMotion,true);
  assert.throws(()=>readStyle(toml));
  // Valid CRCs and directory, but TOML stripped of the v3 extension.
  const repacked=zip([["README.txt","ok"],["nyxuri-profile.json",JSON.stringify(project.profile)],
    ["80-studio.toml",baseline],["nyxuri-vesper.webp",new Uint8Array()],
    ["studio-project.json",JSON.stringify(project)]]);
  await assert.rejects(readStudioZip(new Uint8Array(await repacked.arrayBuffer())));
  for (const spatial of [null,[],{},spatialValues(),{shellShakeScale:0},
      {...controls,shellShakeScale:2},{...controls,shellReducedMotion:false},
      {...controls,shellDetailMotion:'off"\n[unsafe]'}]) {
    const prefs={...original.prefs,spatial};
    assert.throws(()=>parseProfile(JSON.stringify({...project,prefs})));
    assert.deepEqual(checkedPrefs(prefs),original.prefs);
    assert.equal(preferences(prefs),baseline);
  }
  for (const bad of [{...project,prefs:original.prefs},{...project,extra:1},
       {...project,prefs:{...project.prefs,extra:1}},...[1,2,4].map(studioVersion=>({...project,studioVersion}))])
    assert.throws(()=>parseProfile(JSON.stringify(bad)));

  update(s=>writeSpatial(s.prefs,{shellDefocusScale:.3}));
  assert.deepEqual(state.prefs.spatial,{...controls,shellDefocusScale:.3});
  update(s=>clearSpatial(s.prefs));
  assert.deepEqual(state,original);
  assert.equal(preferences(state.prefs),baseline);
  step(true);
  update(s=>writeSpatial(s.prefs,spatialValues()));
  assert.deepEqual(studioProject(),{studioVersion:2,...original});
})().catch(e=>{console.error(e);process.exitCode=1});
""")
        with zipfile.ZipFile(env.home / "spatial.zip") as archive:
            self.assertIsNone(archive.testzip())
            project = json.loads(archive.read("studio-project.json"))
            effects = tomllib.loads(archive.read("80-studio.toml").decode())["effects"]
            self.assertEqual(project["studioVersion"], 3)
            self.assertEqual(len(project["prefs"]["spatial"]), 11)
            for key, value in project["prefs"]["spatial"].items():
                self.assertEqual(effects[key], value, key)
            profile = json.loads(archive.read("nyxuri-profile.json"))
            self.assertEqual(profile["schemaVersion"], 1)
            self.assertNotIn("prefs", profile)

    def test_desktop_zip_roundtrip_and_invalid_inputs(self):
        env = self.enterContext(TempEnv())
        data = self.run_studio(env, _PROBE)
        for style in data["styles"]:
            with self.subTest(style=style["id"]):
                snippet = (env.home / (style["id"] + ".toml")).read_text(encoding="utf-8")
                expected = {section: style[section] for section in ("theme", "effects")}
                self.assertEqual(tomllib.loads(snippet), expected)
        for scene in ("vesper", "dawn", "valley"):
            with self.subTest(scene=scene), zipfile.ZipFile(env.home / f"{scene}.zip") as archive:
                self.assertIsNone(archive.testzip())
                self.assertEqual(archive.namelist(), ["README.txt", "nyxuri-profile.json", "80-studio.toml",
                                                    f"nyxuri-{scene}.webp", "studio-project.json"])
                config = tomllib.loads(archive.read("80-studio.toml").decode())
                self.assertEqual(config["effects"]["shellBackgroundOpacity"], .59)
                self.assertEqual(config["preferences"]["launcherStyle"], "edge")
                project = json.loads(archive.read("studio-project.json"))
                self.assertEqual(project["studioVersion"], 2)
                self.assertNotIn("spatial", project["prefs"])
                self.assertEqual(project["prefs"]["scene"], scene)
                self.assertEqual(project["profile"], json.loads(archive.read("nyxuri-profile.json")))
                self.assertEqual(project["profile"]["name"], "跨机项目")
                plan = profiles.plan(project["profile"])
                self.assertGreater(plan["changes"], 0)
                self.assertEqual(project["profile"], plan["profile"])

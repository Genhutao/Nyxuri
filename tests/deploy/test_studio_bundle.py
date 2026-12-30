"""Round-trip the real offline serializer and importer without a browser."""

import json
import shutil
import subprocess
import tomllib
import unittest
import zipfile

from nyxuri.deploy import profiles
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
const matchMedia = () => ({matches:false});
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
    def test_desktop_zip_roundtrip_and_invalid_inputs(self):
        env = self.enterContext(TempEnv())
        target = env.home / "studio.html"
        profiles.write_studio(target)
        page = target.read_text(encoding="utf-8")
        data = page.split('type="application/json">', 1)[1].split("</script>", 1)[0]
        (env.home / "bundle.json").write_text(data, encoding="utf-8")
        script = page.split("<script>", 1)[1].split("</script>", 1)[0].strip()
        boot = "restore();save();render();"
        self.assertTrue(script.endswith(boot))
        source = _PRELUDE + script.removesuffix(boot) + _PROBE
        (env.home / "roundtrip.cjs").write_text(source, encoding="utf-8")
        result = subprocess.run(["node", "roundtrip.cjs"], cwd=env.home, capture_output=True, timeout=40)
        self.assertEqual(result.args, ["node", "roundtrip.cjs"])
        self.assertEqual(result.returncode, 0, result.stderr.decode(errors="replace"))
        for style in json.loads(data)["styles"]:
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
                self.assertEqual(project["prefs"]["scene"], scene)
                self.assertEqual(project["profile"], json.loads(archive.read("nyxuri-profile.json")))
                self.assertEqual(project["profile"]["name"], "跨机项目")
                plan = profiles.plan(project["profile"])
                self.assertGreater(plan["changes"], 0)
                self.assertEqual(project["profile"], plan["profile"])

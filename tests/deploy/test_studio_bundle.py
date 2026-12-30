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

"""Round-trip actual QML save methods with in-memory FileView boundaries."""

import tomllib
import unittest

from tests.shell._config_js import _module, run_config_js
from tests.shell.sidebars.test_sidebars_m3 import _fn_source
from tests.utils import SHELL_DIR


def _methods(filename, names):
    path = SHELL_DIR / "services" / filename
    source = "\n".join(_fn_source(path, name) for name in names.split())
    return source + "\nObject.assign(root,{" + ",".join(names.split()) + "});\n"


def _probe(case, body):
    # run_config_js supplies TempEnv, checks subprocess arguments and imports
    # the real TOML parser. Keep the writable boundary entirely in memory.
    return run_config_js(case, (
        _module("LayerEngine", "services/config/ConfigLayerEngine.js",
                "isPlainObject, cloneValue, deepMerge, diffAgainstBase, buildLayeredConfig, "
                "getAtPath, setAtPath, deleteAtPath, changedTopSections")
        + _module("Spatial", "plugins/settings/SpatialValues.js", "effectKeys, snapshot, declared, defaults")
        + """
        const SchemaDefs=Defs, ConfigSchema=Schema;
        function store(user={},overrides={},dropIns=[]) {
            const root={storeReady:true, schemaVersion:8, _userLoaded:true, _overridesLoaded:true,
                _userParsed:user, _overridesParsed:overrides, rawConfig:{},
                _orderedDropInFiles:()=>dropIns, schemaContext:()=>({}),
                configLoaded(){}, sectionChanged(){}, requestSave(){}, saveFailed(error){throw Error(error);}};
            const configFile={setText(text){root.text=text;}};
        """ + _methods("ConfigService.qml",
                       "_stripRuntimeKeys _countLeafOverrides _rebuildEffective _commitEffectiveCandidate "
                       "updateSection resetOverride resetAllOverrides getSection saveNow") + """
            root._rebuildEffective();
            return root;
        }
        function preferences(ConfigService) {
            const SpotlightSearch={normalizedEngine:v=>v}, AppOrder={normalizedOrder:v=>v};
            const root={storeReady:true,defaultRecordingVideoDirectory:"",defaultRecordingGifDirectory:"",
                defaultRecordingMicrophoneDirectory:"",defaultRecordingSystemAudioDirectory:""};
        """ + _methods("UiPreferences.qml",
                       "loadFromConfigStore loadFromObject exportPreferences save allowedValue normalizedTemperatureUnit "
                       "normalizedLanguage normalizedWeatherLocationMode normalizedSystemMonitorGpuId normalizedDiskDevice "
                       "normalizedSystemMonitorIntervalMs normalizedRecordingDirectory normalizedLocalPath "
                       "setSidebarClockStyle setSidebarSpatialShape setWeatherManualLocation clearWeatherManualLocation") + """
            root.loadFromConfigStore();
            ConfigService.sectionChanged=path=>{if(path==="preferences") root.loadFromConfigStore()};
            return root;
        }
        """ + body
    ), toml=True)


class PreferencePersistenceTest(unittest.TestCase):
    def test_reload_drops_abandoned_preview_before_next_noop_commit(self):
        result = _probe(self,
            _module("Lifecycle", "services/personalization/PersonalizationLifecycle.js", "bind, finishLoad, save")
            + """
            const config=store({effects:{shellPressScale:0.75}});
            const writes=[];
            config.updateSections=sections=>writes.push(sections);
            const root={storeReady:true, loading:false, settingsLoaded(){},
                loadFromObject(data){Object.assign(this,Spatial.snapshot(data.effects));},
                toJson(){return {effects:Spatial.snapshot(this)};}, save(){Lifecycle.save();}};
            """ + _methods("PersonalizationConfig.qml", "setValue") + """
            Lifecycle.bind(root,config);
            Lifecycle.finishLoad();
            root.setValue("shellPressScale",0.3,false);
            const dragging=root._hasUnpersistedPreview;
            Lifecycle.finishLoad();
            root.setValue("shellSpatialView","perspective",true);
            console.log(JSON.stringify({dragging,press:root.shellPressScale,writes,
                pending:root._hasUnpersistedPreview}));
        """)
        self.assertEqual(result, {"dragging": True, "press": 0.75, "pending": False, "writes": []})

    def test_clock_and_effects_do_not_write_or_clear_unrelated_location(self):
        results = _probe(self, r"""
            const manual={weatherLocationMode:"manual",weatherManualLatitude:52.5,
                weatherManualLongitude:13.25,weatherManualLocationName:"Berlin"};
            const auto={weatherLocationMode:"auto",weatherManualLatitude:0,weatherManualLongitude:0,
                weatherManualLocationName:""};
            const inactive={...manual,weatherLocationMode:"auto"};
            const cases=[
                [{},{},auto,{}], [{},auto,auto,{}], [manual,{},manual,{}], [{},manual,manual,manual],
                [inactive,{},inactive,{}], [manual,auto,auto,auto]
            ];
            console.log(JSON.stringify(cases.map(([base,over,expected,changed])=>{
                const user={preferences:base}, config=store(user,{preferences:over});
                const prefs=preferences(config);
                prefs.setSidebarClockStyle("spatial");
                prefs.setSidebarSpatialShape("ribbon");
                config.updateSection("effects.shellSpatialView","flat");
                config.updateSection("effects.shellDetailMotion","expressive");
                config.saveNow();
                const reopened=preferences(store(user,Toml.parse(config.text)));
                const location=Object.fromEntries(Object.keys(expected).map(k=>[k,reopened[k]]));
                return {expected,location,text:config.text,changed};
            })));
        """)
        for row in results:
            with self.subTest(location=row["expected"], changed=row["changed"]):
                self.assertEqual(row["location"], row["expected"])
                self.assertEqual(tomllib.loads(row["text"]), {
                    "effects": {"shellSpatialView": "flat", "shellDetailMotion": "expressive"},
                    "preferences": {"sidebarClockStyle": "spatial", "sidebarSpatialShape": "ribbon",
                                    **row["changed"]},
                })

    def test_manual_location_is_sparse_and_explicit_clear_survives_reload(self):
        result = _probe(self, """
            const config=store(), prefs=preferences(config);
            prefs.setWeatherManualLocation(0,-78.5,"Quito");
            config.saveNow();
            const manual=Toml.parse(config.text);
            const reload=store({},manual), restored=preferences(reload);
            const before=[restored.weatherLocationMode,restored.weatherManualLatitude,restored.weatherManualLongitude];
            restored.clearWeatherManualLocation();
            reload.saveNow();
            console.log(JSON.stringify({before,manual,text:reload.text}));
        """)
        self.assertEqual(result["before"], ["manual", 0, -78.5])
        self.assertEqual(result["manual"], {"preferences": {
            "weatherLocationMode": "manual", "weatherManualLongitude": -78.5, "weatherManualLocationName": "Quito",
        }})
        self.assertEqual(tomllib.loads(result["text"]), {})

    def test_invalid_spatial_toml_falls_back_without_creating_gui_overrides(self):
        result = _probe(self, r"""
            const user=Toml.parse('[effects]\nshellReducedMotion=true\nshellMotionSpeedScale="1.25"\n' +
                'shellDetailMotion=["off"]\nshellTravelScale="0.5"\nshellPressScale=[0.1]\n' +
                'shellStaggerScale=nan\nshellShakeScale=-inf\nshellDefocusScale=+inf\n' +
                'shellFocusWidth=true\nshellStateLayerScale={toString="oops"}\n' +
                'shellSpatialDepth=[]\nshellPointerTilt=true\nshellSpatialView={valueOf="flat",toString="flat"}\n');
            const config=store(user);
            const loaded=Spatial.snapshot(config.rawConfig.effects);
            const count=config.overrideCount;
            config.updateSection("effects.shellStaggerScale",0.25);
            config.resetOverride("effects.shellStaggerScale");
            preferences(config).setSidebarClockStyle("spatial");
            config.saveNow();
            const raw=config.rawConfig.effects;
            console.log(JSON.stringify({loaded,count,text:config.text,reset:Spatial.snapshot(raw),
                unchanged:Number.isNaN(user.effects.shellStaggerScale),speed:raw.shellMotionSpeedScale,
                reduced:raw.shellReducedMotion,paths:config.diagnostics.map(d=>d.path),
                expected:Spatial.defaults(Defs.SCHEMA),declared:Spatial.declared(user,Defs.SCHEMA)}));
        """)
        self.assertEqual(result["count"], 0)
        for values in ("loaded", "declared", "reset"):
            self.assertEqual(result[values], result["expected"])
        self.assertCountEqual(result["paths"], ["effects." + key for key in result["expected"]])
        self.assertTrue(result["unchanged"])
        self.assertTrue(result["reduced"])
        self.assertEqual(result["speed"], 1.25)
        self.assertEqual(tomllib.loads(result["text"]), {"preferences": {"sidebarClockStyle": "spatial"}})

    def test_reset_respects_valid_drop_in_and_clamped_declarations(self):
        result = _probe(self, r"""
            const user=Toml.parse('[effects]\nshellTravelScale=9\nshellFocusWidth=3\n[plugins.demo]\nenabled=true\n');
            const drop={label:"conf.d/80-studio.toml",data:Toml.parse('[effects]\nshellSpatialDepth=0.4\nshellPointerTilt=0.35\n')};
            const config=store(user,{effects:{shellTravelScale:1.5,shellFocusWidth:2,shellPointerTilt:0},plugins:{demo:{size:20}}},[drop]);
            config.saveNow();
            const first=config.text;
            config.resetAllOverrides();
            config.saveNow();
            const e=config.rawConfig.effects;
            console.log(JSON.stringify({first,second:config.text,values:[e.shellTravelScale,e.shellFocusWidth,
                e.shellSpatialDepth,e.shellPointerTilt],source:user.effects.shellTravelScale,plugins:config.rawConfig.plugins}));
        """)
        self.assertEqual(tomllib.loads(result["first"]), {
            "effects": {"shellFocusWidth": 2, "shellPointerTilt": 0}, "plugins": {"demo": {"size": 20}},
        })
        self.assertEqual(tomllib.loads(result["second"]), {})
        self.assertEqual(result["values"], [1.5, 3, .4, .35])
        self.assertEqual(result["source"], 9)
        self.assertEqual(result["plugins"], {"demo": {"enabled": True}})

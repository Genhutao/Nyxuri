// Mirrors the Shell's SpatialValues.js. Keep this separate from the twelve
// style fields and from editor appearance; only authored projects carry it.
const spatialDefaults=Object.freeze({
  shellDetailMotion:"subtle",shellTravelScale:1,shellPressScale:1,shellStaggerScale:1,
  shellShakeScale:1,shellDefocusScale:1,shellFocusWidth:2,shellStateLayerScale:1,
  shellSpatialDepth:1,shellPointerTilt:1,shellSpatialView:"perspective"
});
const spatialKeys=Object.freeze(Object.keys(spatialDefaults));
function spatialRecord(record) {
  return !!record && typeof record==="object" && !Array.isArray(record) &&
    (Object.getPrototypeOf(record)===Object.prototype || Object.getPrototypeOf(record)===null);
}
function validSpatialValue(key,value) {
  if (key==="shellDetailMotion") return ["off","subtle","expressive"].includes(value);
  if (key==="shellSpatialView") return ["perspective","flat"].includes(value);
  if (!Number.isFinite(value)) return false;
  if (key==="shellFocusWidth") return value>=1 && value<=4;
  return value>=(key==="shellStateLayerScale" ? 0.5 : 0) && value<=1.5;
}

// Projects and drafts require a complete record. Only the clipboard and the
// live controls can merge a partial set with an already validated base.
function checkedSpatial(input,base,minor=0) {
  if (!spatialRecord(input)) return null;
  const values={...(base || spatialDefaults)};
  let known=0;
  for (const key of Object.keys(input)) {
    const value=input[key];
    if (Object.hasOwn(spatialDefaults,key)) {
      if (!validSpatialValue(key,value)) return null;
      values[key]=value===0 ? 0 : value; // Canonicalize -0 before recording history.
      known++;
    } else if (!minor || !/^shellSpatial[A-Z][A-Za-z0-9]*$/.test(key) ||
               !(Number.isFinite(value) || typeof value==="string" || typeof value==="boolean")) return null;
  }
  // The first v3 bundles contain all axes except pointer tilt.
  const original=known===spatialKeys.length-1 && !Object.hasOwn(input,"shellPointerTilt");
  return known && (base || original || known===spatialKeys.length) ? values : null;
}
function spatialValues(prefs={}) {
  return checkedSpatial(prefs?.spatial) || {...spatialDefaults};
}
function spatialOverrides(prefs) {
  const values=checkedSpatial(prefs?.spatial);
  return values && spatialKeys.some(key=>values[key]!==spatialDefaults[key]) ? values : null;
}
function hasSpatial(prefs) {
  return spatialOverrides(prefs)!==null;
}
function clearSpatial(prefs) {
  if (!spatialRecord(prefs)) return false;
  return delete prefs.spatial;
}
function writeSpatial(prefs,values) {
  if (!spatialRecord(prefs)) return false;
  const next=checkedSpatial(values,spatialValues(prefs));
  if (!next) return false;
  if (spatialKeys.every(key=>next[key]===spatialDefaults[key])) return clearSpatial(prefs);
  prefs.spatial=next;
  return true;
}
function serializeSpatial(values) {
  const effects=checkedSpatial(values);
  return effects ? JSON.stringify({format:"nyxuri.spatial",version:1,effects}) : "";
}
function parseSpatial(text,base=spatialDefaults) {
  if (typeof text!=="string" || !text || text.length>4096) return null;
  let record;
  try { record=uniqueJSON(text); } catch { return null; }
  if (!spatialRecord(record)) return null;
  const keys=Object.keys(record), wrapped=keys.includes("effects");
  const versioned=wrapped && keys.length>1;
  if (versioned && (record.format!=="nyxuri.spatial" || record.version!==1 ||
      keys.some(key=>!["format","version","minor","effects"].includes(key)))) return null;
  const minor=versioned && keys.includes("minor") ? record.minor : 0;
  if (!Number.isSafeInteger(minor) || minor<0) return null;
  const current=base==null || (spatialRecord(base) && !Object.keys(base).length)
    ? spatialDefaults : checkedSpatial(base,spatialDefaults);
  return current && checkedSpatial(wrapped ? record.effects : record,current,minor);
}
function spatialSettings(prefs) {
  const values=spatialOverrides(prefs);
  if (!values) return "";
  return spatialKeys.filter(key=>Object.hasOwn(prefs.spatial,key))
    .map(key=>"\n"+key+" = "+JSON.stringify(values[key])).join("");
}

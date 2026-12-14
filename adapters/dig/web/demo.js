"use strict";
const el = id => document.getElementById(id);
const game = el("game").contentWindow;
const button = el("auto");
const session = crypto.randomUUID();
let source, running = false, busy = false, epoch = 0, attempt = 0, recent = [];
const capture = document.createElement("canvas");
capture.width = 640;
capture.height = 360;
const actions = {left:"move_left",right:"move_right",wait:"",fire:"fire",
  left_fire:"move_left,fire",right_fire:"move_right,fire"};
function command(op, value = "") {
  game.submissionCommand(op,value);
  return JSON.parse(game.submissionSnapshot);
}
function trace(event, data) {
  fetch("/api/trace", {method:"POST", headers:{"Content-Type":"application/json"},
    body:JSON.stringify({session, attempt, source, event, ...data})}).catch(()=>{});
}
function display(result) {
  el("probabilities").replaceChildren();
  for (const [key, probability] of Object.entries(result.probabilities)) {
    const row = document.createElement("div");
    row.className = "direction" + (key === result.choice ? " selected" : "");
    row.style.gridTemplateColumns = "minmax(105px, 1fr) 1fr 55px";
    const label = document.createElement("span"); label.textContent = result.labels[key];
    const meter = document.createElement("meter"); meter.max = 1; meter.value = probability;
    const pct = document.createElement("strong"); pct.textContent = (probability*100).toFixed(1)+"%";
    row.append(label,meter,pct); el("probabilities").append(row);
  }
}
function pause(message, label = "Resume") {
  running = false; epoch++; command("release");
  button.textContent = label;
  el("status").textContent = message;
}
button.onclick = () => {
  if (running) return pause("Paused");
  game.document.querySelector("canvas").focus();
  if (command("read").phase === "menu") {command("start"); attempt++; recent = [];}
  running = true; button.textContent = "Pause";
};
async function tick() {
  if (!source || typeof game.submissionCommand !== "function") return;
  button.disabled = false;
  if (!running || busy) return;
  const current = command("read");
  if (current.phase !== "descent") {
    trace("end",{phase:current.phase});
    return pause(current.phase === "shop" ? "Use the shop before resuming" : "Game over","Resume");
  }
  busy = true;
  const generation = epoch;
  const canvas = game.document.querySelector("canvas");
  capture.getContext("2d").drawImage(canvas,0,0,640,360);
  const input = {frame:capture.toDataURL("image/jpeg",0.8).split(",")[1],recent:[...recent]};
  try {
    el("status").textContent = "Choosing action…";
    const resp = await fetch("/api/decision",{method:"POST", headers:{"Content-Type":"application/json"},body:JSON.stringify(input)});
    const result = await resp.json();
    if (!running || generation !== epoch) return;
    if (!resp.ok) throw Error(result.error);
    const after = command("act",actions[result.choice]);
    if (after.phase !== "descent") return;
    el("progress").textContent = "Depth " + after.depth + " m";
    recent = [...recent,result.choice].slice(-5);
    display(result);
    el("model").textContent = result.model + " · " + result.latency_ms + " ms";
    const label = result.labels[result.choice];
    const item = document.createElement("li"); item.textContent = label;
    el("history").prepend(item); if(el("history").children.length>10) el("history").lastChild.remove();
    el("status").textContent = label;
    trace("step",{input,response:result,applied:result.choice,after});
  } catch(e) {
    if (generation === epoch) {trace("error",{input,error:e.message});pause(e.message);}
  } finally {busy = false;}
}
fetch("/api/status").then(r=>r.json()).then(info=>{
  source=info.source;
  el("mode").textContent=source==="jev"?"Jev API":"Preview";
  el("mode").className="pill "+(source==="jev"?"live":"preview");
  setInterval(tick,200);
  addEventListener("pagehide",()=>{if (typeof game.submissionCommand === "function") command("release");});
}).catch(()=>{el("status").textContent="Run serve.py locally";});

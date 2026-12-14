"use strict";
const el = id => document.getElementById(id);
const game = el("game").contentWindow;
const button = el("auto");
const session = crypto.randomUUID();
let source, running = false, busy = false, epoch = 0, attempt = 0, recent = [];
function command(...args) {
  game.digCommand(...args);
  return JSON.parse(game.digSnapshot);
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
  running = false; epoch++;
  button.textContent = label;
  el("status").textContent = message;
}
button.onclick = () => {
  if (running) return pause("Paused");
  if (["title","end"].includes(command("read").view.phase)) {
    command("start"); recent = []; attempt++;
    el("history").replaceChildren(); el("probabilities").replaceChildren();
  }
  running = true; button.textContent = "Pause";
};
async function tick() {
  if (!source || typeof game.digCommand !== "function") return;
  button.disabled = false;
  if (!running || busy) return;
  const current = command("read");
  const viewNow = current.view;
  el("progress").textContent = "Turn " + viewNow.turn + " · Attempt " + attempt;
  if (viewNow.phase === "end") {
    trace("end",{view:viewNow});
    return pause(viewNow.won ? "Victory" : "Defeat","Play again");
  }
  if (viewNow.phase !== "battle") {
    el("status").textContent = "Waiting for opponent…";
    return;
  }
  busy = true;
  const generation = epoch;
  const input = {view:current.view,actions:current.actions,recent:[...recent]};
  try {
    el("status").textContent = "Choosing action…";
    const resp = await fetch("/api/decision",{method:"POST", headers:{"Content-Type":"application/json"},body:JSON.stringify(input)});
    const result = await resp.json();
    if (!running || generation !== epoch) return;
    if (!resp.ok) throw Error(result.error);
    const after = command("act",current.revision,result.choice);
    if (after.revision !== current.revision + 1) throw Error("Action not confirmed");
    const view = after.view;
    recent = [...recent,{action:result.labels[result.choice],turn:view.turn, status:view.status}].slice(-5);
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
}).catch(()=>{el("status").textContent="Run serve.py locally";});

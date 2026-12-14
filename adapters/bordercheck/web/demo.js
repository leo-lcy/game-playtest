"use strict";
const el = id => document.getElementById(id);
const button = el("auto");
const labels = {approve: "Approve", deny: "Deny"};
const session = crypto.randomUUID();
let source, running = false, busy = false, generation = 0;
let history = [], processed = 0, correct = 0, nextDayAt = 0;

function command(...args) {
  const game = el("game").contentWindow;
  game.borderCommand(...args);
  return JSON.parse(game.borderSnapshot);
}
function trace(event, fields) {
  fetch("/api/trace", {method: "POST", headers: {"Content-Type": "application/json"},
    body: JSON.stringify({session, source, event, ...fields})}).catch(() => {});
}
function pause(message) {
  running = false;
  generation++;
  command("pause");
  button.textContent = "Resume";
  el("status").textContent = message;
}
button.onclick = () => {
  if (running) return pause("Paused");
  command("play");
  running = true;
  button.textContent = "Pause";
  el("status").textContent = "Ready to inspect";
};

async function tick() {
  if (!source || typeof el("game").contentWindow.borderCommand !== "function") return;
  button.disabled = false;
  if (!running || busy) return;
  const current = command("read");
  el("attempts").textContent = current.day;
  el("board-meta").textContent = "Day " + current.day;
  if (current.end) {
    if (!nextDayAt) {
      trace("end", {day: current.day});
      nextDayAt = Date.now() + 1800;
      el("status").textContent = "Day complete. Preparing next day";
    }
    if (Date.now() >= nextDayAt) { command("next"); nextDayAt = 0; }
    return;
  }
  if (!current.desk.rules) return;
  busy = true;
  const token = generation;
  const input = {desk: current.desk, recent: history.slice(-4)};
  try {
    el("status").textContent = source === "jev" ? "Jev is checking documents…" : "Simulating a decision…";
    const response = await fetch("/api/decision", {method: "POST", headers: {"Content-Type": "application/json"}, body: JSON.stringify(input)});
    const result = await response.json();
    if (!running || token !== generation) return;
    if (!response.ok) throw Error(result.error || "Request failed");
    const before = command("read");
    if (before.end || before.revision !== current.revision || !before.desk.rules) return;
    const after = command("stamp", current.revision, result.choice);
    if (!after.feedback || after.revision !== current.revision) throw Error("Stamp not confirmed");
    el("model").textContent = result.model;
    for (const row of document.querySelectorAll(".direction")) {
      const name = row.dataset.dir;
      row.classList.toggle("selected", name === result.choice);
      row.querySelector("meter").value = result.probabilities[name];
      row.querySelector("strong").textContent = (100 * result.probabilities[name]).toFixed(1) + "%";
    }
    const record = {desk: current.desk, choice: result.choice, feedback: after.feedback};
    history = [...history, record].slice(-4);
    try {localStorage.setItem("border-stamps-v1-" + source, JSON.stringify(history));} catch {}
    el("experience").textContent = ++processed;
    if (after.feedback.includes("Correct!")) correct++;
    el("presses-left").textContent = correct;
    el("status").textContent = after.feedback;
    const list = el("history");
    list.querySelector(".empty")?.remove();
    const item = document.createElement("li");
    item.textContent = current.desk.traveler.split("\n")[0] + " · " + labels[result.choice] + " · " + after.feedback;
    list.prepend(item);
    if (list.children.length > 10) list.lastChild.remove();
    trace("step", {day: current.day, revision: current.revision, input, response: result, feedback: after.feedback});
  } catch (error) {
    if (token === generation) {
      trace("request_error", {input, error: error.message});
      pause(error.message);
    }
  } finally { busy = false; }
}
fetch("/api/status").then(r => r.json()).then(data => {
  if (data.game !== "border-check") throw Error();
  source = data.source;
  try {
    const saved = JSON.parse(localStorage.getItem("border-stamps-v1-" + source));
    if (Array.isArray(saved)) history = saved.slice(-4);
  } catch {}
  el("mode").className = "pill " + (source === "jev" ? "live" : "preview");
  el("mode").textContent = source === "jev" ? "Jev API" : "Preview";
  el("status").textContent = "Click Start";
  setInterval(tick, 200);
}).catch(() => { el("status").textContent = "Run serve.py locally"; });

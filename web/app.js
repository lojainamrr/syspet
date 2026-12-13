/* SysPet face
 * Reads three files every few seconds (through the web/data link):
 *   data/history.csv     one line per measurement   (from the collector)
 *   data/alerts.log      lines like  ts|tag|reason  (from the alert and guard scripts)
 *   data/prediction.txt  one line from the brain
 * Then it picks a mood and updates the page.
 */

// ===================== 1. SETTINGS (our own design choices) =====================
// Change these to match your DESIGN.md. Thresholds come from the stress diary.
const CONFIG = {
  petName: "Besela",      // TODO: the name of your creature
  refreshMs: 3000,        // how often the page reads the files
  tiredCpu: 10,           // Tired when CPU % is at or above this (idle 0-1 %, one busy core ~14 %)
  tiredLoad: 0.8,         // ...or when the load average is at or above this (idle < 0.3, stress up to 1.07)
  hungryDisk: 85,         // TODO: Hungry when disk % is at or above this (set it after the disk test)
  feverTemp: 80,          // Feverish when temperature (C) is at or above this
  feverExtra: 3,          // ...or when the extra metric (zombies) is at or above this (VM has no sensor)
  sleepSamples: 60,       // Sleeping when the last N samples were all quiet
  sleepCpu: 3,            // "quiet" = average CPU % below this
  scaredSeconds: 300,     // Scared for this long after a security alert
  staleSeconds: 30        // warn if the newest measurement is older than this
};

// ===================== 2. THE 7 MOODS: face + sentence =====================
// TODO: replace the faces and sentences with your own creature's.
// The README must say who drew which face (each member draws at least one).
const MOODS = {
  happy: { face: String.raw` U\_____/U
  | ^ ^ |
  |  w  |
   \___/`, say: "Woof! I feel great! Nothing is burning." },
  tired: { face: String.raw` U\_____/U  z
  | - - |
  |  _  |
   \___/`, say: "Pant, pant... the CPU is running me ragged." },
  hungry: { face: String.raw` U\_____/U
  | o o |
  |  o  |
   \___/~`, say: "Woof... my bowl (the disk) is almost full." },
  feverish: { face: String.raw` U\_____/U
  | > < |'
  |  ~  |
   \___/`, say: "Hot, hot, hot! I have a fever!" },
  scared: { face: String.raw` U\_____/U
  | O O |
  |  O  |
   \___/ !`, say: "GRRR! Something suspicious is sniffing around!" },
  worried: { face: String.raw` U\_____/U
  | . . |
  |  n  |
   \___/ ?`, say: "My ears are twitching... trouble in the next 30 minutes." },
  sleeping: { face: String.raw` U\_____/U  zZz
  | u u |
  |  w  |
   \___/`, say: "Zzz... it is quiet, so I am napping." }
};

// ===================== 3. READING THE FILES =====================

// history.csv -> list of rows like {ts, cpu, mem, disk, load, temp, extra}
// It uses the header line, so adding a column later does not break anything.
function parseHistory(text) {
  const lines = text.trim().split("\n");
  if (lines.length < 2) return [];
  const header = lines[0].split(",").map(s => s.trim());
  return lines.slice(1).slice(-300).map(line => {        // only the newest 300 lines
    const parts = line.split(",");
    const row = {};
    header.forEach((name, i) => { row[name] = Number(parts[i]); });
    return row;
  }).filter(r => Number.isFinite(r.ts));
}

// alerts.log -> list of {ts, tag, reason}.   Line format:  ts|tag|reason
function parseAlerts(text) {
  return text.trim().split("\n")
    .filter(line => line.includes("|"))
    .map(line => {
      const [ts, tag, ...rest] = line.split("|");
      return { ts: Number(ts), tag: (tag || "").trim(), reason: rest.join("|").trim() };
    })
    .filter(a => Number.isFinite(a.ts));
}

// ===================== 4. THE MOOD RULES =====================
// Priority: Scared > Feverish > Hungry > Tired > Worried > Sleeping > Happy
function decideMood(rows, alerts, prediction, nowSec, cfg) {
  if (rows.length === 0) return { mood: "sleeping", reason: "no data yet" };
  const last = rows[rows.length - 1];

  // Scared: a security alert from the guard dog in the last few minutes
  const scary = alerts.find(a => a.tag.toLowerCase() === "security" && nowSec - a.ts < cfg.scaredSeconds);
  if (scary) return { mood: "scared", reason: "security alert: " + scary.reason };

  // Feverish: temperature high, or (in a VM) the extra metric is high
  if (last.temp >= cfg.feverTemp) return { mood: "feverish", reason: "temperature " + last.temp + " C" };
  if (last.extra >= cfg.feverExtra) return { mood: "feverish", reason: "extra metric " + last.extra };

  // Hungry: the disk is almost full
  if (last.disk >= cfg.hungryDisk) return { mood: "hungry", reason: "disk " + last.disk + " % full" };

  // Tired: CPU or load is high
  if (last.cpu >= cfg.tiredCpu) return { mood: "tired", reason: "CPU " + last.cpu + " %" };
  if (last.load >= cfg.tiredLoad) return { mood: "tired", reason: "load " + last.load };

  // Worried: the brain predicts trouble (its line starts with WORRIED)
  if (/^WORRIED/i.test(prediction.trim())) return { mood: "worried", reason: "the brain predicts trouble" };

  // Sleeping: the last N samples were all quiet
  if (rows.length >= cfg.sleepSamples) {
    const recent = rows.slice(-cfg.sleepSamples);
    const avg = recent.reduce((sum, r) => sum + r.cpu, 0) / recent.length;
    if (avg < cfg.sleepCpu) return { mood: "sleeping", reason: "quiet for a while" };
  }

  return { mood: "happy", reason: "everything is below the warning levels" };
}

// ===================== 5. SHOWING IT ON THE PAGE =====================
const forced = { mood: new URLSearchParams(typeof location !== "undefined" ? location.search : "").get("mood") };

async function getText(url) {
  try {
    const r = await fetch(url, { cache: "no-store" });
    return r.ok ? await r.text() : "";
  } catch (e) {
    return "";
  }
}

function show(id, text) { document.getElementById(id).textContent = text; }
function fmt(v, unit) { return Number.isFinite(v) ? v + (unit || "") : "-"; }
function setBar(id, pct) {
  document.getElementById(id).style.width = Math.max(0, Math.min(100, pct || 0)) + "%";
}

function renderAlerts(alerts) {
  const list = document.getElementById("alerts");
  list.textContent = "";
  if (alerts.length === 0) {
    const li = document.createElement("li");
    li.textContent = "No alerts yet.";
    list.appendChild(li);
    return;
  }
  alerts.slice(-5).reverse().forEach(a => {
    const li = document.createElement("li");
    const tag = document.createElement("span");
    tag.className = "tag";
    tag.textContent = a.tag;
    li.appendChild(document.createTextNode(new Date(a.ts * 1000).toLocaleTimeString() + "  "));
    li.appendChild(tag);
    li.appendChild(document.createTextNode(a.reason));   // text only, never HTML
    list.appendChild(li);
  });
}

function setMood(mood, reason) {
  const m = MOODS[mood] || MOODS.happy;
  document.body.dataset.mood = mood;
  show("face", m.face);
  show("say", m.say);
  show("why", "Mood: " + mood + (reason ? " (" + reason + ")" : ""));
}

async function refresh() {
  const [h, a, p] = await Promise.all([
    getText("data/history.csv"),
    getText("data/alerts.log"),
    getText("data/prediction.txt")
  ]);
  const rows = parseHistory(h);
  const alerts = parseAlerts(a);
  const nowSec = Math.floor(Date.now() / 1000);

  // live numbers
  const last = rows.length ? rows[rows.length - 1] : {};
  show("v-cpu", fmt(last.cpu, " %"));
  show("v-mem", fmt(last.mem, " %"));
  show("v-disk", fmt(last.disk, " %"));
  show("v-load", fmt(last.load));
  show("v-temp", last.temp > 0 ? fmt(last.temp, " C") : "n/a");
  show("v-extra", fmt(last.extra));
  setBar("bar-cpu", last.cpu);
  setBar("bar-mem", last.mem);
  setBar("bar-disk", last.disk);

  show("prediction", p.trim() || "No prediction yet.");
  renderAlerts(alerts);

  // status line: is the collector alive?
  if (rows.length === 0) {
    show("status", "No data yet. Is the collector running?");
  } else {
    const age = nowSec - last.ts;
    show("status", age > CONFIG.staleSeconds
      ? "Warning: the newest measurement is " + age + " s old. Is the collector running?"
      : "Live. Last measurement " + age + " s ago.");
  }

  // the mood (unless a preview is forced)
  if (forced.mood && MOODS[forced.mood]) {
    setMood(forced.mood, "preview");
  } else {
    const result = decideMood(rows, alerts, p, nowSec, CONFIG);
    setMood(result.mood, result.reason);
  }
}

function buildPreviewButtons() {
  const box = document.getElementById("preview-buttons");
  Object.keys(MOODS).forEach(name => {
    const b = document.createElement("button");
    b.textContent = name;
    b.addEventListener("click", () => { forced.mood = name; setMood(name, "preview"); });
    box.appendChild(b);
  });
  const live = document.createElement("button");
  live.textContent = "back to live";
  live.addEventListener("click", () => { forced.mood = null; refresh(); });
  box.appendChild(live);
}

if (typeof document !== "undefined") {
  document.title = CONFIG.petName;
  show("name", CONFIG.petName);
  buildPreviewButtons();
  refresh();
  setInterval(refresh, CONFIG.refreshMs);
}

// lets us test the rules from the terminal with Node (does nothing in the browser)
if (typeof module !== "undefined") {
  module.exports = { parseHistory, parseAlerts, decideMood, CONFIG };
}

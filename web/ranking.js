// Ranking online do Arena Hordas: login (e-mail e senha, Google, Facebook) e placar
// diário, semanal, mensal e anual, guardados no Firebase (Auth + Firestore).
//
// O jogo (Godot) conversa com este arquivo por window.arenaRanking:
//   open()                  abre a tela de ranking
//   submit(horda, tempo, p) manda o resultado de uma partida
//   statusText              frase curta para o jogo mostrar no fim de jogo
//
// Os períodos seguem o horário de Brasília (UTC-3, sem horário de verão). As regras do
// Firestore (firebase/firestore.rules) calculam os mesmos nomes de período com a hora do
// servidor, então ninguém consegue gravar ponto num dia ou mês que não seja o atual.

import { firebaseConfig, loginOptions } from "./firebase-config.js";
import { periodIds, isBetter, BRT_MS, DAY_MS } from "./periodos.js";

const SDK = "https://www.gstatic.com/firebasejs/13.5.0/";
const TOP = 50;
const PENDING_KEY = "arenaRanking.pendente";
const PENDING_MAX_AGE = 30 * 60 * 1000;

const TABS = [
  { id: "d", label: "Hoje" },
  { id: "w", label: "Semana" },
  { id: "m", label: "Mês" },
  { id: "a", label: "Ano" },
];
const MONTHS = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho",
  "agosto", "setembro", "outubro", "novembro", "dezembro"];

const params = new URLSearchParams(location.search);
const useEmulator = params.has("emulador");
const configured = useEmulator || Boolean(firebaseConfig.apiKey);

let fb = null;          // funções do SDK, carregadas sob demanda
let auth = null;
let db = null;
let user = null;
let clockOffset = 0;    // hora do servidor - hora do aparelho
let tab = "d";
let view = "list";      // list | login | signup | reset | name
let message = "";
let loading = null;

// ------------------------------------------------------------------ períodos

function periodLabel(id, ms) {
  const t = new Date(ms - BRT_MS);
  const y = t.getUTCFullYear();
  if (id === "d") return `${t.getUTCDate()} de ${MONTHS[t.getUTCMonth()]}`;
  if (id === "m") return `${MONTHS[t.getUTCMonth()]} de ${y}`;
  if (id === "a") return String(y);
  const days = Math.floor((ms - BRT_MS) / DAY_MS);
  const monday = (Math.floor((days + 3) / 7) * 7 - 3) * DAY_MS;
  const a = new Date(monday);
  const b = new Date(monday + 6 * DAY_MS);
  return `${a.getUTCDate()}/${a.getUTCMonth() + 1} a ${b.getUTCDate()}/${b.getUTCMonth() + 1}`;
}

function now() {
  return Date.now() + clockOffset;
}

function fmtTime(t) {
  const s = Math.floor(t);
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
}

// ------------------------------------------------------------------ Firebase

function init() {
  if (!configured) return Promise.reject(new Error("nao-configurado"));
  if (loading) return loading;
  loading = (async () => {
    const [app, a, f] = await Promise.all([
      import(SDK + "firebase-app.js"),
      import(SDK + "firebase-auth.js"),
      import(SDK + "firebase-firestore.js"),
    ]);
    fb = { ...app, ...a, ...f };
    const cfg = configured && firebaseConfig.apiKey
      ? firebaseConfig
      : { apiKey: "demo-key", authDomain: "localhost", projectId: "demo-arena", appId: "demo" };
    const appInst = fb.initializeApp(cfg);
    auth = fb.getAuth(appInst);
    db = fb.getFirestore(appInst);
    if (useEmulator) {
      fb.connectAuthEmulator(auth, "http://127.0.0.1:9099", { disableWarnings: true });
      fb.connectFirestoreEmulator(db, "127.0.0.1", 8080);
    }
    fb.onAuthStateChanged(auth, (u) => {
      user = u;
      if (u && !u.displayName) view = "name";
      else if (view !== "list" && u) view = "list";
      render();
      if (view === "list" && isOpen()) loadList();
      if (u && u.displayName) sendPending();
    });
    syncClock();
  })();
  return loading;
}

/** Acerta a diferença entre o relógio do aparelho e o do servidor do site. */
async function syncClock() {
  try {
    const t0 = Date.now();
    const r = await fetch(location.href, { method: "HEAD", cache: "no-store" });
    const date = r.headers.get("date");
    if (date) clockOffset = Date.parse(date) + (Date.now() - t0) / 2 - Date.now();
  } catch (_) { /* sem rede: usa o relógio do aparelho */ }
}

function scoresRef(period) {
  return fb.collection(db, "ranking", period, "pontos");
}

// ------------------------------------------------------------------ envio

function savePending(score) {
  try {
    localStorage.setItem(PENDING_KEY, JSON.stringify({ ...score, at: Date.now() }));
  } catch (_) { /* navegador sem armazenamento */ }
}

function takePending() {
  try {
    const raw = localStorage.getItem(PENDING_KEY);
    localStorage.removeItem(PENDING_KEY);
    const p = raw && JSON.parse(raw);
    if (p && Date.now() - p.at < PENDING_MAX_AGE) return p;
  } catch (_) { /* ignora */ }
  return null;
}

async function sendPending() {
  const p = takePending();
  if (p) await send(p);
}

async function send(score) {
  setStatus("Enviando ao ranking...");
  try {
    const ids = periodIds(now());
    let improved = 0;
    for (const period of Object.values(ids)) {
      const ref = fb.doc(db, "ranking", period, "pontos", user.uid);
      const snap = await fb.getDoc(ref);
      if (snap.exists() && !isBetter(score, snap.data())) continue;
      await fb.setDoc(ref, {
        name: user.displayName,
        horde: score.horde,
        time: score.time,
        hero: score.hero,
        at: fb.serverTimestamp(),
      });
      improved++;
    }
    setStatus(improved ? "Ranking atualizado!" : "No ranking: sem recorde novo");
    if (isOpen()) loadList();
  } catch (e) {
    console.warn("[ranking] envio falhou", e);
    setStatus("Não deu para enviar ao ranking");
  }
}

async function submit(horde, time, hero) {
  horde = Math.floor(Number(horde));
  time = Math.round(Number(time) * 100) / 100;
  if (!(horde >= 1) || !(time >= 0)) return;
  const score = { horde, time, hero: String(hero || "") };
  if (!configured) return;
  try {
    await init();
  } catch (e) {
    setStatus("");
    return;
  }
  if (!user || !user.displayName) {
    savePending(score);
    setStatus("Entre no ranking para guardar");
    return;
  }
  await send(score);
}

function setStatus(s) {
  api.statusText = s;
}

// ------------------------------------------------------------------ tela

const root = document.createElement("div");
root.id = "rk";
root.hidden = true;
root.innerHTML = `
  <div class="rk-panel" role="dialog" aria-modal="true" aria-labelledby="rk-title">
    <header>
      <h2 id="rk-title">Ranking</h2>
      <button class="rk-x" data-act="close" aria-label="Fechar">✕</button>
    </header>
    <div class="rk-body"></div>
  </div>`;
const body = root.querySelector(".rk-body");

function isOpen() {
  return !root.hidden;
}

function esc(s) {
  return String(s).replace(/[&<>"']/g, (ch) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[ch]));
}

function open() {
  if (!root.isConnected) document.body.appendChild(root);
  root.hidden = false;
  view = user && !user.displayName ? "name" : "list";
  message = "";
  render();
  if (!configured) return;
  init().then(() => loadList()).catch((e) => {
    console.warn("[ranking] não carregou", e);
    body.querySelector(".rk-list").innerHTML = `<p class="rk-empty">Sem conexão com o ranking agora.</p>`;
  });
}

function close() {
  root.hidden = true;
  const canvas = document.getElementById("canvas");
  if (canvas) canvas.focus();
}

function accountHtml() {
  if (!configured) return "";
  if (user && user.displayName) {
    return `<div class="rk-acc"><span>Você: <b>${esc(user.displayName)}</b></span>
      <span><button class="rk-link" data-act="rename">Trocar nome</button>
      <button class="rk-link" data-act="logout">Sair</button></span></div>`;
  }
  const b = [];
  if (loginOptions.google) b.push(`<button class="rk-btn rk-google" data-act="google">Entrar com Google</button>`);
  if (loginOptions.facebook) b.push(`<button class="rk-btn rk-facebook" data-act="facebook">Entrar com Facebook</button>`);
  if (loginOptions.email) b.push(`<button class="rk-btn rk-email" data-act="login">Entrar com e-mail</button>`);
  return `<div class="rk-login"><p>Entre para aparecer no ranking:</p><div class="rk-row">${b.join("")}</div></div>`;
}

function render() {
  if (!isOpen()) return;
  const msg = message ? `<p class="rk-msg">${esc(message)}</p>` : "";
  if (!configured) {
    body.innerHTML = `<p class="rk-empty">O ranking online ainda não foi configurado.</p>`;
    return;
  }
  if (view === "list") {
    body.innerHTML = `
      <nav class="rk-tabs">${TABS.map((t) =>
        `<button data-tab="${t.id}" class="${t.id === tab ? "on" : ""}">${t.label}</button>`).join("")}</nav>
      <p class="rk-period">${esc(periodLabel(tab, now()))}</p>
      <div class="rk-list"><p class="rk-empty">Carregando...</p></div>
      ${msg}${accountHtml()}`;
    return;
  }
  const forms = {
    login: `<form data-form="login">
        <h3>Entrar com e-mail</h3>
        <input name="email" type="email" placeholder="E-mail" autocomplete="email" required>
        <input name="pass" type="password" placeholder="Senha" autocomplete="current-password" required minlength="6">
        ${msg}
        <button class="rk-btn rk-ok" type="submit">Entrar</button>
        <p class="rk-alt"><button type="button" class="rk-link" data-act="signup">Criar conta</button>
          <button type="button" class="rk-link" data-act="reset">Esqueci a senha</button>
          <button type="button" class="rk-link" data-act="back">Voltar</button></p>
      </form>`,
    signup: `<form data-form="signup">
        <h3>Criar conta</h3>
        <input name="name" placeholder="Nome no ranking" maxlength="24" required minlength="2" autocomplete="nickname">
        <input name="email" type="email" placeholder="E-mail" autocomplete="email" required>
        <input name="pass" type="password" placeholder="Senha (6 ou mais letras)" autocomplete="new-password" required minlength="6">
        ${msg}
        <button class="rk-btn rk-ok" type="submit">Criar conta</button>
        <p class="rk-alt"><button type="button" class="rk-link" data-act="login">Já tenho conta</button>
          <button type="button" class="rk-link" data-act="back">Voltar</button></p>
      </form>`,
    reset: `<form data-form="reset">
        <h3>Esqueci a senha</h3>
        <input name="email" type="email" placeholder="E-mail" autocomplete="email" required>
        ${msg}
        <button class="rk-btn rk-ok" type="submit">Mandar e-mail para trocar a senha</button>
        <p class="rk-alt"><button type="button" class="rk-link" data-act="login">Voltar</button></p>
      </form>`,
    name: `<form data-form="name">
        <h3>Seu nome no ranking</h3>
        <input name="name" placeholder="Nome" maxlength="24" required minlength="2"
          value="${esc((user && user.displayName) || "")}" autocomplete="nickname">
        ${msg}
        <button class="rk-btn rk-ok" type="submit">Salvar</button>
        <p class="rk-alt"><button type="button" class="rk-link" data-act="${user && user.displayName ? "back" : "logout"}">${user && user.displayName ? "Voltar" : "Sair"}</button></p>
      </form>`,
  };
  body.innerHTML = forms[view] || "";
  const first = body.querySelector("input");
  if (first) first.focus();
}

async function loadList() {
  const shown = tab;
  const list = body.querySelector(".rk-list");
  if (!list) return;
  const period = periodIds(now())[tab];
  try {
    const q = fb.query(scoresRef(period), fb.orderBy("horde", "desc"), fb.orderBy("time", "asc"), fb.limit(TOP));
    const snap = await fb.getDocs(q);
    if (shown !== tab || view !== "list") return;
    const rows = [];
    let mine = false;
    snap.docs.forEach((d, i) => {
      const s = d.data();
      const me = user && d.id === user.uid;
      mine = mine || me;
      rows.push(`<li class="${me ? "me" : ""}"><span class="pos">${i + 1}</span>
        <span class="nm">${esc(s.name)}</span><span class="sc">H${s.horde} · ${fmtTime(s.time)}</span></li>`);
    });
    let extra = "";
    if (user && !mine) {
      const own = await fb.getDoc(fb.doc(db, "ranking", period, "pontos", user.uid));
      if (own.exists()) {
        const s = own.data();
        const ahead = await fb.getCountFromServer(fb.query(scoresRef(period), fb.where("horde", ">", s.horde)));
        const tie = await fb.getCountFromServer(fb.query(scoresRef(period), fb.where("horde", "==", s.horde), fb.where("time", "<", s.time)));
        const pos = 1 + ahead.data().count + tie.data().count;
        extra = `<li class="me gap"><span class="pos">${pos}</span><span class="nm">${esc(s.name)}</span>
          <span class="sc">H${s.horde} · ${fmtTime(s.time)}</span></li>`;
      }
    }
    if (shown !== tab || view !== "list") return;
    list.innerHTML = rows.length
      ? `<ol>${rows.join("")}${extra}</ol>`
      : `<p class="rk-empty">Ninguém jogou neste período ainda. Seja o primeiro!</p>`;
  } catch (e) {
    console.warn("[ranking] lista falhou", e);
    list.innerHTML = `<p class="rk-empty">Não deu para carregar o ranking.</p>`;
  }
}

function errorText(e) {
  const code = (e && e.code) || "";
  const map = {
    "auth/invalid-credential": "E-mail ou senha errados.",
    "auth/wrong-password": "E-mail ou senha errados.",
    "auth/user-not-found": "E-mail ou senha errados.",
    "auth/invalid-email": "Esse e-mail não parece certo.",
    "auth/email-already-in-use": "Esse e-mail já tem conta. Tente entrar.",
    "auth/weak-password": "A senha precisa de pelo menos 6 letras ou números.",
    "auth/too-many-requests": "Muitas tentativas. Espere um pouco.",
    "auth/network-request-failed": "Sem internet agora.",
    "auth/popup-closed-by-user": "",
    "auth/cancelled-popup-request": "",
    "auth/account-exists-with-different-credential": "Esse e-mail já entrou de outro jeito (Google, Facebook ou senha). Use o mesmo de antes.",
    "auth/operation-not-allowed": "Essa forma de entrar ainda não foi ligada.",
    "auth/unauthorized-domain": "Este site ainda não foi liberado no Firebase.",
  };
  return code in map ? map[code] : "Algo deu errado. Tente de novo.";
}

async function social(kind) {
  await init();
  const provider = kind === "google" ? new fb.GoogleAuthProvider() : new fb.FacebookAuthProvider();
  try {
    await fb.signInWithPopup(auth, provider);
  } catch (e) {
    if (e.code === "auth/popup-blocked" || e.code === "auth/operation-not-supported-in-this-environment") {
      await fb.signInWithRedirect(auth, provider);
      return;
    }
    throw e;
  }
}

/** Grava o nome no perfil e renova o token, porque as regras conferem o nome que está nele. */
async function setName(name) {
  await fb.updateProfile(auth.currentUser, { displayName: name });
  await auth.currentUser.getIdToken(true);
  user = auth.currentUser;
}

function cleanName(s) {
  return String(s || "").replace(/\s+/g, " ").trim().slice(0, 24);
}

async function onForm(form) {
  const f = Object.fromEntries(new FormData(form));
  message = "";
  await init();
  if (form.dataset.form === "login") {
    await fb.signInWithEmailAndPassword(auth, f.email.trim(), f.pass);
  } else if (form.dataset.form === "signup") {
    const name = cleanName(f.name);
    if (name.length < 2) throw { code: "nome" };
    const cred = await fb.createUserWithEmailAndPassword(auth, f.email.trim(), f.pass);
    user = cred.user;
    await setName(name);
    sendPending();
  } else if (form.dataset.form === "reset") {
    await fb.sendPasswordResetEmail(auth, f.email.trim());
    message = "Pronto! Veja seu e-mail para criar uma senha nova.";
    view = "login";
    render();
    return;
  } else if (form.dataset.form === "name") {
    const name = cleanName(f.name);
    if (name.length < 2) throw { code: "nome" };
    await setName(name);
    sendPending();
  }
  view = "list";
  render();
  loadList();
}

root.addEventListener("submit", (ev) => {
  ev.preventDefault();
  const form = ev.target;
  const btn = form.querySelector("[type=submit]");
  if (btn) btn.disabled = true;
  onForm(form).catch((e) => {
    message = e.code === "nome" ? "O nome precisa de pelo menos 2 letras." : errorText(e);
    const keep = Object.fromEntries(new FormData(form));
    render();
    for (const [k, v] of Object.entries(keep)) {
      const input = body.querySelector(`[name="${k}"]`);
      if (input && k !== "pass") input.value = v;
    }
  });
});

root.addEventListener("click", (ev) => {
  if (ev.target === root) { close(); return; }
  const t = ev.target.closest("button");
  if (!t) return;
  if (t.dataset.tab) {
    tab = t.dataset.tab;
    render();
    loadList();
    return;
  }
  const act = t.dataset.act;
  if (!act) return;
  message = "";
  switch (act) {
    case "close": close(); break;
    case "back": view = "list"; render(); loadList(); break;
    case "login": case "signup": case "reset": view = act; render(); break;
    case "rename": view = "name"; render(); break;
    case "logout":
      fb.signOut(auth).then(() => { view = "list"; render(); loadList(); });
      break;
    case "google": case "facebook":
      social(act).catch((e) => { message = errorText(e); render(); loadList(); });
      break;
  }
});

// As teclas digitadas aqui não podem chegar ao jogo (M desliga o som, setas andam...).
for (const type of ["keydown", "keyup", "keypress"]) {
  root.addEventListener(type, (ev) => {
    if (type === "keydown" && ev.key === "Escape") close();
    ev.stopPropagation();
  });
}

const api = {
  statusText: "",
  configured,
  open,
  close,
  submit: (h, t, hero) => { submit(h, t, hero); },
  isOpen,
};
window.arenaRanking = api;

// Volta de um login por redirecionamento (quando o navegador bloqueia a janelinha).
// Carregar já no começo também recupera a conta de quem entrou antes.
if (configured) {
  init().then(() => fb.getRedirectResult(auth)).catch(() => {});
}

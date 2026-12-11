// Testes das regras do Firestore no emulador: `npm test` dentro de firebase/.
import { test, before, after, beforeEach } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { initializeTestEnvironment, assertFails, assertSucceeds } from "@firebase/rules-unit-testing";
import { doc, getDoc, setDoc, deleteDoc, serverTimestamp, Timestamp } from "firebase/firestore";
import { periodIds } from "../../web/periodos.js";

let env;
const now = () => periodIds(Date.now());

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-arena",
    firestore: { rules: readFileSync(new URL("../firestore.rules", import.meta.url), "utf8") },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const ana = () => env.authenticatedContext("ana", { name: "Ana" }).firestore();
const score = (o = {}) => ({ name: "Ana", horde: 5, time: 120.5, hero: "zeca", at: serverTimestamp(), ...o });
const ref = (db, period, uid = "ana") => doc(db, "ranking", period, "pontos", uid);

test("grava nos 4 períodos atuais", async () => {
  const db = ana();
  for (const p of Object.values(now())) await assertSucceeds(setDoc(ref(db, p), score()));
});

test("qualquer um lê o ranking", async () => {
  const db = ana();
  await setDoc(ref(db, now().d), score());
  await assertSucceeds(getDoc(ref(env.unauthenticatedContext().firestore(), now().d)));
});

test("sem login não grava", async () => {
  await assertFails(setDoc(ref(env.unauthenticatedContext().firestore(), now().d), score()));
});

test("não grava no documento de outra pessoa", async () => {
  await assertFails(setDoc(ref(ana(), now().d, "bia"), score()));
});

test("não grava em período passado ou futuro", async () => {
  const old = periodIds(Date.now() - 2 * 86400000);
  const fut = periodIds(Date.now() + 40 * 86400000);
  await assertFails(setDoc(ref(ana(), old.d), score()));
  await assertFails(setDoc(ref(ana(), fut.m), score()));
  await assertFails(setDoc(ref(ana(), "d-qualquer"), score()));
});

test("o nome tem que ser o da conta", async () => {
  await assertFails(setDoc(ref(ana(), now().d), score({ name: "Outro" })));
  const semNome = env.authenticatedContext("zz").firestore();
  await assertFails(setDoc(ref(semNome, now().d, "zz"), score()));
});

test("recusa horda ou tempo impossível", async () => {
  const db = ana();
  await assertFails(setDoc(ref(db, now().d), score({ horde: 20, time: 30 })));
  await assertFails(setDoc(ref(db, now().d), score({ horde: 0, time: 10 })));
  await assertFails(setDoc(ref(db, now().d), score({ horde: 501, time: 9000 })));
  await assertFails(setDoc(ref(db, now().d), score({ horde: 5.5 })));
  await assertFails(setDoc(ref(db, now().d), score({ time: "10" })));
  await assertSucceeds(setDoc(ref(db, now().d), score({ horde: 20, time: 76 })));
});

test("recusa data escolhida pelo aparelho e campos a mais", async () => {
  const db = ana();
  await assertFails(setDoc(ref(db, now().d), score({ at: Timestamp.now() })));
  await assertFails(setDoc(ref(db, now().d), score({ admin: true })));
});

test("só troca por resultado melhor", async () => {
  const db = ana();
  const r = ref(db, now().w);
  await assertSucceeds(setDoc(r, score({ horde: 5, time: 120 })));
  await assertFails(setDoc(r, score({ horde: 4, time: 60 })));
  await assertFails(setDoc(r, score({ horde: 5, time: 130 })));
  await assertSucceeds(setDoc(r, score({ horde: 5, time: 110 })));
  await assertSucceeds(setDoc(r, score({ horde: 6, time: 400 })));
});

test("ninguém apaga", async () => {
  const db = ana();
  await setDoc(ref(db, now().a), score());
  await assertFails(deleteDoc(ref(db, now().a)));
});

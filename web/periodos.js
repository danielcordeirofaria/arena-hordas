// Nomes dos períodos do ranking e comparação de resultados.
// Precisa bater com currentPeriod() em firebase/firestore.rules.

export const BRT_MS = 3 * 3600 * 1000; // Brasília: UTC-3, sem horário de verão
export const DAY_MS = 86400000;

/** Nomes dos 4 períodos que contêm o instante `ms` (horário de Brasília). */
export function periodIds(ms) {
  const t = new Date(ms - BRT_MS);
  const y = t.getUTCFullYear();
  const m = t.getUTCMonth() + 1;
  const d = t.getUTCDate();
  const days = Math.floor((ms - BRT_MS) / DAY_MS);
  // 1/1/1970 foi quinta: somar 3 faz a semana virar na segunda-feira.
  return { d: `d-${y}-${m}-${d}`, w: `w-${Math.floor((days + 3) / 7)}`, m: `m-${y}-${m}`, a: `a-${y}` };
}

/** Melhor = horda mais alta; no empate, menor tempo (igual ao recorde do jogo). */
export function isBetter(a, b) {
  return a.horde > b.horde || (a.horde === b.horde && a.time < b.time);
}

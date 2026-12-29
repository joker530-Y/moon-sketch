import * as a from "./study-0.1.0.mjs";
import * as b from "./study-0.2.0.mjs";

// Same permutation and 100 remote observations as experiments/robust.mjs.
export function compare(progress = () => {}) {
  return [a, b].map((m, version) => {
    const d = m.digest_new();
    for (let i = 0; i < 1e6; ++i) {
      const j = (i * 7919) % 1e6;
      m.digest_add(
        d,
        j >= 999900 ? 1e6 + j : (j < 901000 ? 10 : 1000) + j / 1e6,
      );
      if ((i + 1) % 100000 === 0) progress(version * 1000000 + i + 1);
    }
    return m.digest_query(d, 0.9).toFixed(5);
  });
}

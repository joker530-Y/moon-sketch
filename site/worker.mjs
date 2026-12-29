import { compare } from "./compare.mjs";
const values = compare((count) => self.postMessage({ count }));
self.postMessage({ values });

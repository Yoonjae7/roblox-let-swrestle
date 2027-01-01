// A JavaScript value as Luau source. Lists start at 1 there; null and undefined are left out.
const WORDS = new Set('and break do else elseif end false for function if in local nil not or repeat return then true until while continue'.split(' '));
const key = (k) => (/^[A-Za-z_]\w*$/.test(k) && !WORDS.has(k) ? k : `[${JSON.stringify(k)}]`);
export function luau(v, pad = '') {
  if (v === null || v === undefined) return 'nil';
  if (typeof v === 'number') return Number.isNaN(v) ? '0/0' : v === Infinity ? 'math.huge' : v === -Infinity ? '-math.huge' : String(v);
  if (typeof v !== 'object') return JSON.stringify(v);
  const deep = pad + '\t', list = Array.isArray(v), rows = list ? v.map((x) => luau(x, deep)) : Object.entries(v).filter(([, x]) => x !== null && x !== undefined && typeof x !== 'function').map(([k, x]) => `${key(k)} = ${luau(x, deep)}`);
  const line = `{ ${rows.join(', ')} }`;
  if (!rows.length) return '{}';
  return line.length < 150 && !line.includes('\n') ? line : `{\n${rows.map((r) => `${deep}${r},\n`).join('')}${pad}}`;
}

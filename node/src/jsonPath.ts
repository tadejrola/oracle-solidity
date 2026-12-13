/**
 * Reads a value from a parsed JSON document with a small, predictable path syntax:
 *
 *   ""                    the whole document
 *   "data.amount"         object keys separated by dots
 *   "[0].price_usd"       array indices in brackets
 *   "items[2].name"       both mixed
 *   'rates["USD.cash"]'   quoted keys for keys that contain dots or brackets
 *   "$.data.amount"       an optional leading "$" (JSONPath style) is ignored
 */
export type PathSegment = string | number;

export class PathSyntaxError extends Error {}

export function parsePath(path: string): PathSegment[] {
  let rest = path.trim();
  if (rest.startsWith("$")) rest = rest.slice(1);
  const segments: PathSegment[] = [];
  let i = 0;

  while (i < rest.length) {
    const ch = rest[i];
    if (ch === ".") {
      i++;
      if (i >= rest.length || rest[i] === "." ) throw new PathSyntaxError(`empty key at position ${i} in "${path}"`);
      continue;
    }
    if (ch === "[") {
      const close = findClosingBracket(rest, i, path);
      const inner = rest.slice(i + 1, close).trim();
      if (/^\d+$/.test(inner)) {
        segments.push(Number(inner));
      } else if (/^(["']).*\1$/s.test(inner)) {
        segments.push(inner.slice(1, -1));
      } else {
        throw new PathSyntaxError(`invalid index "[${inner}]" in "${path}"`);
      }
      i = close + 1;
      continue;
    }
    let end = i;
    while (end < rest.length && rest[end] !== "." && rest[end] !== "[") end++;
    segments.push(rest.slice(i, end));
    i = end;
  }
  return segments;
}

function findClosingBracket(s: string, open: number, path: string): number {
  const quote = s[open + 1] === '"' || s[open + 1] === "'" ? s[open + 1] : null;
  if (quote) {
    const endQuote = s.indexOf(quote, open + 2);
    if (endQuote === -1 || s[endQuote + 1] !== "]") throw new PathSyntaxError(`unclosed quoted key in "${path}"`);
    return endQuote + 1;
  }
  const close = s.indexOf("]", open);
  if (close === -1) throw new PathSyntaxError(`unclosed "[" in "${path}"`);
  return close;
}

/** Returns the value at `path`, or `undefined` when any segment is missing. */
export function getAtPath(document: unknown, path: string): unknown {
  let current: unknown = document;
  for (const segment of parsePath(path)) {
    if (current === null || typeof current !== "object") return undefined;
    if (typeof segment === "number") {
      if (!Array.isArray(current) || segment >= current.length) return undefined;
      current = current[segment];
    } else {
      if (!Object.hasOwn(current, segment)) return undefined;
      current = (current as Record<string, unknown>)[segment];
    }
  }
  return current;
}

/** Turns a JSON value into the string delivered on-chain: strings as-is, everything else as JSON text. */
export function stringifyValue(value: unknown): string {
  return typeof value === "string" ? value : JSON.stringify(value);
}

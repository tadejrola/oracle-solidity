import { isIP } from "node:net";
import { getAtPath, PathSyntaxError, stringifyValue } from "./jsonPath.ts";

export interface FetchOptions {
  timeoutMs: number;
  /** Largest response body read, in bytes. */
  maxResponseBytes: number;
  /** Largest value delivered on-chain, in UTF-8 bytes. */
  maxResultBytes: number;
  /** When set, only these hostnames may be fetched. */
  allowedHosts?: string[];
  /** Allow localhost and private/link-local IP literals. Off by default (SSRF protection). */
  allowPrivateNetworks: boolean;
}

/** What the reporter writes on-chain: the value, or an error message with success = false. */
export interface Answer {
  success: boolean;
  result: string;
}

export const defaultFetchOptions: FetchOptions = {
  timeoutMs: 10_000,
  maxResponseBytes: 1_000_000,
  maxResultBytes: 1024,
  allowPrivateNetworks: false,
};

const fail = (result: string): Answer => ({ success: false, result });

/** Fetches `url`, parses the JSON and returns the value at `path`. Never throws: errors become answers. */
export async function fetchValue(url: string, path: string, options: FetchOptions = defaultFetchOptions): Promise<Answer> {
  let target: URL;
  try {
    target = new URL(url);
  } catch {
    return fail("invalid URL");
  }
  if (target.protocol !== "https:" && target.protocol !== "http:") return fail(`unsupported protocol ${target.protocol}`);

  const host = target.hostname.toLowerCase().replace(/^\[|\]$/g, "");
  if (options.allowedHosts && !options.allowedHosts.includes(host)) return fail(`host ${host} is not allowed`);
  if (!options.allowPrivateNetworks && isPrivateHost(host)) return fail(`host ${host} is on a private network`);

  let body: string;
  try {
    const response = await fetch(target, {
      headers: { accept: "application/json" },
      redirect: "error", // a redirect could point at a private host
      signal: AbortSignal.timeout(options.timeoutMs),
    });
    if (!response.ok) return fail(`HTTP ${response.status}`);
    body = await readLimited(response, options.maxResponseBytes);
  } catch (err) {
    if (err instanceof ResponseTooLargeError) return fail(err.message);
    if (err instanceof Error && (err.name === "TimeoutError" || err.name === "AbortError")) return fail("request timed out");
    return fail("request failed");
  }

  let document: unknown;
  try {
    document = JSON.parse(body);
  } catch {
    return fail("response is not JSON");
  }

  let value: unknown;
  try {
    value = getAtPath(document, path);
  } catch (err) {
    if (err instanceof PathSyntaxError) return fail(`invalid path: ${err.message}`);
    throw err;
  }
  if (value === undefined) return fail(`path "${path}" not found`);

  const result = stringifyValue(value);
  const size = Buffer.byteLength(result, "utf8");
  if (size > options.maxResultBytes) return fail(`result is ${size} bytes, limit is ${options.maxResultBytes}`);
  return { success: true, result };
}

class ResponseTooLargeError extends Error {}

async function readLimited(response: Response, maxBytes: number): Promise<string> {
  const declared = Number(response.headers.get("content-length"));
  if (declared > maxBytes) throw new ResponseTooLargeError(`response is larger than ${maxBytes} bytes`);
  if (!response.body) return "";

  const chunks: Uint8Array[] = [];
  let total = 0;
  for await (const chunk of response.body) {
    total += chunk.byteLength;
    if (total > maxBytes) throw new ResponseTooLargeError(`response is larger than ${maxBytes} bytes`);
    chunks.push(chunk);
  }
  return Buffer.concat(chunks).toString("utf8");
}

/**
 * Rejects obvious internal targets by name or IP literal. Hostnames that *resolve* to private
 * addresses are not caught here; run the node with ALLOWED_HOSTS or behind an egress firewall
 * when that matters (see SECURITY.md).
 */
export function isPrivateHost(host: string): boolean {
  if (host === "localhost" || host.endsWith(".localhost") || host.endsWith(".internal") || host.endsWith(".local")) {
    return true;
  }
  const version = isIP(host);
  if (version === 4) return isPrivateIPv4(host);
  if (version === 6) {
    const mapped = host.match(/^::ffff:(\d+\.\d+\.\d+\.\d+)$/i);
    if (mapped) return isPrivateIPv4(mapped[1]);
    return host === "::" || host === "::1" || /^f[cd]/i.test(host) || /^fe[89ab]/i.test(host);
  }
  return false;
}

function isPrivateIPv4(ip: string): boolean {
  const [a, b] = ip.split(".").map(Number);
  return (
    a === 0 ||
    a === 10 ||
    a === 127 ||
    (a === 100 && b >= 64 && b <= 127) ||
    (a === 169 && b === 254) ||
    (a === 172 && b >= 16 && b <= 31) ||
    (a === 192 && b === 168)
  );
}

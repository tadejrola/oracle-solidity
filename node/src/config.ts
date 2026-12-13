import { isAddress, isHex, type Address, type Hex } from "viem";
import type { FetchOptions } from "./fetchValue.ts";

export interface Config {
  rpcUrl: string;
  coordinator: Address;
  privateKey: Hex;
  startBlock?: bigint;
  pollIntervalMs: number;
  fetch: FetchOptions;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const rpcUrl = required(env, "RPC_URL");
  const coordinator = required(env, "COORDINATOR_ADDRESS");
  if (!isAddress(coordinator)) throw new Error("COORDINATOR_ADDRESS is not an address");
  const privateKey = required(env, "REPORTER_PRIVATE_KEY");
  if (!isHex(privateKey) || privateKey.length !== 66) throw new Error("REPORTER_PRIVATE_KEY must be a 0x-prefixed 32-byte hex key");

  const allowedHosts = env.ALLOWED_HOSTS?.split(",").map((h) => h.trim().toLowerCase()).filter(Boolean);

  return {
    rpcUrl,
    coordinator,
    privateKey,
    startBlock: env.START_BLOCK ? BigInt(env.START_BLOCK) : undefined,
    pollIntervalMs: int(env, "POLL_INTERVAL_MS", 4_000),
    fetch: {
      timeoutMs: int(env, "HTTP_TIMEOUT_MS", 10_000),
      maxResponseBytes: int(env, "MAX_RESPONSE_BYTES", 1_000_000),
      maxResultBytes: int(env, "MAX_RESULT_BYTES", 1024),
      allowedHosts: allowedHosts?.length ? allowedHosts : undefined,
      allowPrivateNetworks: env.ALLOW_PRIVATE_NETWORKS === "true",
    },
  };
}

function required(env: NodeJS.ProcessEnv, name: string): string {
  const value = env[name]?.trim();
  if (!value) throw new Error(`${name} is required (see .env.example)`);
  return value;
}

function int(env: NodeJS.ProcessEnv, name: string, fallback: number): number {
  const raw = env[name];
  if (raw === undefined || raw === "") return fallback;
  const value = Number(raw);
  if (!Number.isInteger(value) || value <= 0) throw new Error(`${name} must be a positive integer`);
  return value;
}

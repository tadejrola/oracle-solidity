import {
  createPublicClient,
  createWalletClient,
  defineChain,
  http,
  type Hex,
  type WatchContractEventOnLogsParameter,
} from "viem";
import { privateKeyToAccount } from "viem/accounts";
import { coordinatorAbi } from "./abi.ts";
import type { Config } from "./config.ts";
import { fetchValue, type Answer } from "./fetchValue.ts";

type RequestedLog = WatchContractEventOnLogsParameter<typeof coordinatorAbi, "Requested", true>[number];

export interface Reporter {
  stop(): void;
}

const log = (level: "info" | "warn" | "error", msg: string, extra: Record<string, unknown> = {}) =>
  console[level](JSON.stringify({ time: new Date().toISOString(), level, msg, ...extra }));

/**
 * Watches `Requested` events, fetches each value and answers with `fulfill`.
 * Answers are sent one at a time, so a single key never races its own nonce.
 */
export async function startReporter(config: Config): Promise<Reporter> {
  const transport = http(config.rpcUrl);
  const probe = createPublicClient({ transport });
  const chainId = await probe.getChainId();
  const chain = defineChain({
    id: chainId,
    name: `chain-${chainId}`,
    nativeCurrency: { name: "Ether", symbol: "ETH", decimals: 18 },
    rpcUrls: { default: { http: [config.rpcUrl] } },
  });

  const publicClient = createPublicClient({ chain, transport, pollingInterval: config.pollIntervalMs });
  const account = privateKeyToAccount(config.privateKey);
  const wallet = createWalletClient({ chain, transport, account });

  const allowed = await publicClient.readContract({
    address: config.coordinator,
    abi: coordinatorAbi,
    functionName: "isReporter",
    args: [account.address],
  });
  if (!allowed) {
    throw new Error(`${account.address} is not an allowed reporter on ${config.coordinator}; the owner must call setReporter`);
  }
  log("info", "reporter started", { chainId, coordinator: config.coordinator, reporter: account.address });

  const seen = new Set<Hex>();
  let queue: Promise<void> = Promise.resolve();

  const handle = (event: RequestedLog) => {
    const { requestId, consumer, url, path } = event.args;
    if (seen.has(requestId)) return;
    seen.add(requestId);

    queue = queue.then(async () => {
      try {
        const pending = await publicClient.readContract({
          address: config.coordinator,
          abi: coordinatorAbi,
          functionName: "isPending",
          args: [requestId],
        });
        if (!pending) return;

        const answer: Answer = await fetchValue(url, path, config.fetch);
        log("info", "answering", { requestId, consumer, url, path, ...answer });

        const hash = await wallet.writeContract({
          address: config.coordinator,
          abi: coordinatorAbi,
          functionName: "fulfill",
          args: [requestId, answer.success, answer.result],
        });
        const receipt = await publicClient.waitForTransactionReceipt({ hash });
        log(receipt.status === "success" ? "info" : "warn", "fulfilled", { requestId, hash, status: receipt.status });
      } catch (err) {
        seen.delete(requestId); // retry on the next sighting (backfill or restart)
        log("error", "could not answer", { requestId, error: err instanceof Error ? err.message : String(err) });
      }
    });
  };

  if (config.startBlock !== undefined) {
    const past = await publicClient.getContractEvents({
      address: config.coordinator,
      abi: coordinatorAbi,
      eventName: "Requested",
      fromBlock: config.startBlock,
      strict: true,
    });
    log("info", "backfilling", { fromBlock: config.startBlock.toString(), requests: past.length });
    past.forEach(handle);
  }

  const unwatch = publicClient.watchContractEvent({
    address: config.coordinator,
    abi: coordinatorAbi,
    eventName: "Requested",
    strict: true,
    onLogs: (logs) => logs.forEach(handle),
    onError: (err) => log("error", "watch error", { error: err.message }),
  });

  return { stop: unwatch };
}

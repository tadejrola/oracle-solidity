import { loadConfig } from "./config.ts";
import { startReporter } from "./reporter.ts";

const reporter = await startReporter(loadConfig());

for (const signal of ["SIGINT", "SIGTERM"] as const) {
  process.on(signal, () => {
    reporter.stop();
    process.exit(0);
  });
}

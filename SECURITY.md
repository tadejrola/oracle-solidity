# Security policy

## Reporting a vulnerability

Please **do not open a public issue** for security problems. Use GitHub's
[private vulnerability reporting](https://github.com/tadejrola/oracle-solidity/security/advisories/new)
instead. You can expect a first reply within a week. Once a fix is released, you will be credited
in the advisory unless you ask not to be.

## Trust model: read this before using the oracle

oracle-solidity is a **single-operator oracle**. Consumers trust the coordinator's owner and the
reporters the owner allows. That makes it a good fit for prototypes, hackathons, internal tools
and low-value data, and a poor fit for anything that secures significant value. In particular:

- **Reporters can lie.** Answers are not signed by the data source and no quorum of independent
  reporters is involved. If an answer protects money, use a decentralised oracle network or
  verify the data on-chain (for example with signed data from the source).
- **Reporters can stay silent.** A request has no deadline or refund. Design consumers so a
  missing answer cannot lock funds or block progress.
- **The owner can change reporters at any time.** Use a multisig as owner for any shared
  deployment.
- **Requests are public.** URLs and paths are emitted in events, so never put API keys or other
  secrets in them.
- **Gas is paid by the reporter.** Consumers choose their callback gas limit (up to 2M), which the
  reporter pays for. Public deployments should restrict who may request, or charge for requests.

## Running a reporter node safely

The node fetches URLs chosen by whoever files a request. It therefore:

- only fetches `http` and `https` URLs, refuses redirects and caps response size and time;
- refuses `localhost`, `.internal`/`.local` names and private, loopback and link-local IP
  literals unless `ALLOW_PRIVATE_NETWORKS=true`.

It does **not** resolve hostnames before checking them. A public hostname that resolves to a
private address (DNS rebinding) is not blocked. On any machine that can reach internal services
or cloud metadata endpoints, set `ALLOWED_HOSTS` or run the node behind an egress firewall.

Keep the reporter key in a secret store, fund it with only what it needs for gas, and never commit
it. `.env` files are git-ignored for this reason.

## Supported versions

Only the latest release receives security fixes. The 2018 prototype (`0.x`) is unsupported.

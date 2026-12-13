import { strict as assert } from "node:assert";
import { createServer, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { after, before, describe, it } from "node:test";
import { defaultFetchOptions, fetchValue, isPrivateHost, type FetchOptions } from "../src/fetchValue.ts";

let server: Server;
let base: string;

before(async () => {
  server = createServer((req, res) => {
    const send = (status: number, body: string, headers: Record<string, string> = {}) => {
      res.writeHead(status, { "content-type": "application/json", ...headers });
      res.end(body);
    };
    switch (req.url) {
      case "/price":
        return send(200, JSON.stringify({ data: { amount: "3141.59", list: [1, 2] } }));
      case "/array":
        return send(200, JSON.stringify([{ price_usd: "2.5" }]));
      case "/not-json":
        return send(200, "<html>");
      case "/big":
        return send(200, JSON.stringify({ blob: "x".repeat(5000) }));
      case "/redirect":
        return send(302, "", { location: "/price" });
      case "/slow":
        setTimeout(() => send(200, "{}"), 500);
        return;
      default:
        return send(404, "{}");
    }
  });
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
});

after(() => server.close());

const local: FetchOptions = { ...defaultFetchOptions, allowPrivateNetworks: true };

describe("fetchValue", () => {
  it("returns the value at the path", async () => {
    assert.deepEqual(await fetchValue(`${base}/price`, "data.amount", local), { success: true, result: "3141.59" });
    assert.deepEqual(await fetchValue(`${base}/price`, "data.list", local), { success: true, result: "[1,2]" });
    assert.deepEqual(await fetchValue(`${base}/array`, "[0].price_usd", local), { success: true, result: "2.5" });
  });

  it("reports failures as answers instead of throwing", async () => {
    assert.deepEqual(await fetchValue(`${base}/missing`, "", local), { success: false, result: "HTTP 404" });
    assert.deepEqual(await fetchValue(`${base}/not-json`, "", local), { success: false, result: "response is not JSON" });
    assert.deepEqual(await fetchValue(`${base}/price`, "data.nope", local), {
      success: false,
      result: 'path "data.nope" not found',
    });
    assert.equal((await fetchValue(`${base}/price`, "data..x", local)).success, false);
    assert.equal((await fetchValue(`${base}/redirect`, "", local)).success, false);
    assert.deepEqual(await fetchValue("not a url", "", local), { success: false, result: "invalid URL" });
    assert.deepEqual(await fetchValue("file:///etc/passwd", "", local), {
      success: false,
      result: "unsupported protocol file:",
    });
  });

  it("enforces size and time limits", async () => {
    const tooBigResponse = await fetchValue(`${base}/big`, "", { ...local, maxResponseBytes: 1000 });
    assert.equal(tooBigResponse.success, false);
    assert.match(tooBigResponse.result, /larger than 1000 bytes/);

    const tooBigResult = await fetchValue(`${base}/big`, "blob", { ...local, maxResultBytes: 100 });
    assert.deepEqual(tooBigResult, { success: false, result: "result is 5000 bytes, limit is 100" });

    assert.deepEqual(await fetchValue(`${base}/slow`, "", { ...local, timeoutMs: 50 }), {
      success: false,
      result: "request timed out",
    });
  });

  it("blocks private networks and unlisted hosts by default", async () => {
    assert.deepEqual(await fetchValue(`${base}/price`, "data.amount"), {
      success: false,
      result: "host 127.0.0.1 is on a private network",
    });
    assert.deepEqual(await fetchValue(`${base}/price`, "", { ...local, allowedHosts: ["api.example.com"] }), {
      success: false,
      result: "host 127.0.0.1 is not allowed",
    });
  });
});

describe("isPrivateHost", () => {
  it("flags internal names and addresses", () => {
    for (const host of ["localhost", "db.internal", "10.0.0.1", "172.16.5.5", "192.168.1.1", "169.254.169.254", "127.0.0.1", "0.0.0.0", "100.64.0.1", "::1", "fd00::1", "fe80::1", "::ffff:10.0.0.1"]) {
      assert.equal(isPrivateHost(host), true, host);
    }
    for (const host of ["api.coinbase.com", "8.8.8.8", "172.32.0.1", "2606:4700::1111"]) {
      assert.equal(isPrivateHost(host), false, host);
    }
  });
});

import { strict as assert } from "node:assert";
import { describe, it } from "node:test";
import { getAtPath, parsePath, PathSyntaxError, stringifyValue } from "../src/jsonPath.ts";

describe("parsePath", () => {
  it("parses keys, indices and quoted keys", () => {
    assert.deepEqual(parsePath(""), []);
    assert.deepEqual(parsePath("data.amount"), ["data", "amount"]);
    assert.deepEqual(parsePath("[0].price_usd"), [0, "price_usd"]);
    assert.deepEqual(parsePath("items[2].name"), ["items", 2, "name"]);
    assert.deepEqual(parsePath('rates["USD.cash"]'), ["rates", "USD.cash"]);
    assert.deepEqual(parsePath("rates['a]b']"), ["rates", "a]b"]);
    assert.deepEqual(parsePath("$.data[0]"), ["data", 0]);
    assert.deepEqual(parsePath("matrix[1][0]"), ["matrix", 1, 0]);
  });

  it("rejects malformed paths", () => {
    for (const bad of ["a..b", "a.", "a[", "a[x]", 'a["x]', "a[-1]"]) {
      assert.throws(() => parsePath(bad), PathSyntaxError, bad);
    }
  });
});

describe("getAtPath", () => {
  const doc = {
    data: { amount: "3141.59", nested: { ok: true } },
    items: [{ name: "a" }, { name: "b" }],
    "USD.cash": 1,
    zero: 0,
    nothing: null,
  };

  it("reads values", () => {
    assert.equal(getAtPath(doc, "data.amount"), "3141.59");
    assert.equal(getAtPath(doc, "items[1].name"), "b");
    assert.equal(getAtPath(doc, '["USD.cash"]'), 1);
    assert.equal(getAtPath(doc, "zero"), 0);
    assert.equal(getAtPath(doc, "nothing"), null);
    assert.equal(getAtPath(doc, ""), doc);
    assert.equal(getAtPath([{ price_usd: "1.0" }], "[0].price_usd"), "1.0");
  });

  it("returns undefined for missing values", () => {
    assert.equal(getAtPath(doc, "data.missing"), undefined);
    assert.equal(getAtPath(doc, "items[5]"), undefined);
    assert.equal(getAtPath(doc, "data.amount.deeper"), undefined);
    assert.equal(getAtPath(doc, "items.name"), undefined);
    assert.equal(getAtPath(doc, "data[0]"), undefined);
    assert.equal(getAtPath(doc, "constructor"), undefined, "no prototype keys");
  });
});

describe("stringifyValue", () => {
  it("keeps strings and serialises the rest", () => {
    assert.equal(stringifyValue("x"), "x");
    assert.equal(stringifyValue(42), "42");
    assert.equal(stringifyValue(true), "true");
    assert.equal(stringifyValue(null), "null");
    assert.equal(stringifyValue({ a: [1, 2] }), '{"a":[1,2]}');
  });
});

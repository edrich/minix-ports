// jsc-gate.js - JavaScriptCore (C_LOOP interpreter) checks for the
// WPE WebKit gate: each line is compared with the expected output by
// tests/wpewebkit/wpewebkit.sh.
function fib(n) { return n < 2 ? n : fib(n - 1) + fib(n - 2); }
print("fib=" + fib(22));
print("json=" + JSON.stringify(JSON.parse('{"a":[1,2,{"b":"c"}],"n":null}')));
print("regex=" + "MINIX 3.4 kernel".replace(/(\d)\.(\d)/, "$2.$1"));
print("sort=" + [5, 3, 9, 1, 7].sort((a, b) => a - b).join(","));
print("bigint=" + (2n ** 64n).toString());
print("intl=" + new Intl.NumberFormat("de-DE").format(1234567.891));
print("collator=" + ["b", "a", "C"].sort(new Intl.Collator("en").compare).join(""));
print("upper=" + "straße".toUpperCase());
print("date=" + new Date(Date.UTC(2026, 11, 12, 13, 14, 15)).toISOString());
print("typed=" + new Float64Array([1.5, 2.25, 3.25]).reduce((a, b) => a + b));
class Point { #x; constructor(x) { this.#x = x; } get x() { return this.#x; } }
print("class=" + new Point(7).x);
// Garbage collection with live objects across collections.
let keep = [];
for (let i = 0; i < 200000; i++) {
	let o = { i: i, s: "s" + i };
	if (i % 1000 === 0) keep.push(o);
}
gc();
print("gc=" + keep.length + "," + keep[199].s);
// Microtasks run after the script.
Promise.resolve(41).then(v => print("promise=" + (v + 1)));
(async () => { await null; print("async=ok"); })();

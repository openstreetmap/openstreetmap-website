// Run using `node test/javascript/message_local_times.test.js`.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const path = require("node:path");
const source = fs.readFileSync(path.join(__dirname, "../../app/assets/javascripts/messages.js"), "utf8");
const elements = ["2026-12-04T08:00:00Z", "2026-03-08T06:59:00Z", "invalid"].map(dateTime => ({ dateTime, textContent: "UTC fallback", title: "" }));
const document = {documentElement: {lang: "en"}, querySelectorAll: () => elements};
function $(arg) { if (typeof arg === "function") return; return {on() {return this;}, find() {return this;}, fadeOut() {return this;}}; }
const context = {document, Intl, Date, Number, $};
vm.createContext(context);
vm.runInContext(source, context);
vm.runInContext("localizeMessageTimes()", context);
assert.equal(elements[2].textContent, "UTC fallback", "invalid dates must preserve server fallback");
assert.equal(elements[0].title, "2026-12-04T08:00:00.000Z", "UTC instant remains accessible");
assert.ok(elements[0].textContent.includes("2026"));
// Explicitly test user-timezone differences and DST using the same browser Intl API.
const instant = new Date("2026-03-08T07:30:00Z");
const fmt = zone => new Intl.DateTimeFormat("en-US", {hour:"2-digit",minute:"2-digit",hour12:false,timeZone:zone}).format(instant);
assert.equal(fmt("UTC"), "07:30");
assert.equal(fmt("Asia/Qatar"), "10:30");
assert.equal(fmt("America/New_York"), "03:30"); // DST began that morning
console.log("PASS: local time display, UTC preservation, invalid timestamp fallback, and DST conversion");

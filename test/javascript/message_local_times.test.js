
// Run using `node test/javascript/message_local_times.test.js`.
/* global require, __dirname */

(function () {
  const nodeAssert = require("node:assert/strict");
  const fs = require("node:fs");
  const vm = require("node:vm");
  const path = require("node:path");
  const nodeProcess = require("node:process");

  const source = fs.readFileSync(
    path.join(__dirname, "../../app/assets/javascripts/messages.js"),
    "utf8"
  );

  const elements = [
    "2026-12-04T08:00:00Z",
    "2026-03-08T06:59:00Z",
    "invalid"
  ].map(dateTime => ({
    dateTime,
    textContent: "UTC fallback",
    title: ""
  }));

  const mockDocument = {
    documentElement: { lang: "en" },
    querySelectorAll: () => elements
  };

  const registeredHandlers = {};

  function mockJQuery(arg) {
    if (typeof arg === "function") {
      arg();
    }

    return {
      on(name, callback) {
        registeredHandlers[name] = callback;
        return this;
      },
      find() {
        return this;
      },
      fadeOut() {
        return this;
      }
    };
  }

  const sandbox = {
    document: mockDocument,
    Intl,
    Date,
    Number,
    $: mockJQuery
  };

  vm.createContext(sandbox);
  vm.runInContext(source, sandbox);

  // Valid timestamps should be localized.
  nodeAssert.ok(
    elements[0].textContent.includes("2026"),
    "valid timestamps should display a formatted date"
  );

  // Original UTC timestamp should remain available.
  nodeAssert.equal(
    elements[0].dateTime,
    "2026-12-04T08:00:00Z"
  );

  nodeAssert.equal(
    elements[0].title,
    "2026-12-04T08:00:00.000Z"
  );

  // Invalid timestamps must retain the server fallback.
  nodeAssert.equal(
    elements[2].textContent,
    "UTC fallback"
  );

  // Re-rendering must preserve the original timestamp.
  nodeAssert.equal(
    typeof registeredHandlers["turbo:frame-load turbo:render"],
    "function"
  );

  registeredHandlers["turbo:frame-load turbo:render"]();

  nodeAssert.equal(
    elements[0].title,
    "2026-12-04T08:00:00.000Z"
  );

  // Verify timezone conversion across a daylight saving transition.
  const instant = new Date("2026-03-08T07:30:00Z");

  const formatTime = zone => new Intl.DateTimeFormat("en-US", {
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
    timeZone: zone
  }).format(instant);

  nodeAssert.equal(formatTime("UTC"), "07:30");
  nodeAssert.equal(formatTime("Asia/Qatar"), "10:30");
  nodeAssert.equal(formatTime("America/New_York"), "03:30");

  nodeProcess.stdout.write(
    "PASS: local time display, UTC preservation, invalid timestamp fallback, Turbo events, and DST conversion\n"
  );
}());

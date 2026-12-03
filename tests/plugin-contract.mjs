#!/usr/bin/env node
// Contract gate for the launcher plugin surface: the pieces of the Dux Shell
// v2 launcher-plugin API that a syntax-only check cannot see, plus the house
// rules this plugin must never lose (no wtype/ydotool, trash-not-rm,
// chmod 600 on saved content). Both v2 contract breaks found on 2026-12-03
// (QtObject root, missing capabilities) and a bare-name icon would have been
// caught here without a compositor.
//
// Usage: plugin-contract.mjs <plugin directory>
import { readFileSync, statSync } from "node:fs";
import { join } from "node:path";

const dir = process.argv[2];
if (!dir) {
  console.error("usage: plugin-contract.mjs <plugin directory>");
  process.exit(2);
}

const read = (name) => readFileSync(join(dir, name), "utf8");
const exists = (path) => {
  try {
    statSync(path);
    return true;
  } catch {
    return false;
  }
};

let failures = 0;
let asserts = 0;
function check(name, ok, detail) {
  asserts++;
  if (!ok) {
    failures++;
    console.error("FAIL: " + name + (detail === undefined ? "" : " — " + detail));
  }
}

const manifest = JSON.parse(read("plugin.json"));
const componentName = (manifest.component || "").replace(/^\.\//, "");
const source = read(componentName);
// Comments describe the rules ("no wtype", "trash not rm"); only real code
// may be judged by the safety checks below.
const code = source
  .replace(/\/\*[\s\S]*?\*\//g, "")
  .split("\n")
  .map((line) => line.replace(/(^|[^:"'\\])\/\/.*$/, "$1"))
  .join("\n");
const logicName = (source.match(/import\s+"([^"]+\.js)"\s+as\s+Logic/) || [])[1];
const logic = logicName ? read(logicName) : "";

check("manifest declares type launcher", manifest.type === "launcher", manifest.type);
check(
  "manifest component resolves inside the plugin",
  componentName.length > 0 && exists(join(dir, componentName)),
  manifest.component,
);
check(
  "manifest settings component resolves inside the plugin",
  !manifest.settings || exists(join(dir, manifest.settings.replace(/^\.\//, ""))),
  manifest.settings,
);
check(
  "manifest trigger is a non-empty string",
  typeof manifest.trigger === "string" && manifest.trigger.length > 0,
  JSON.stringify(manifest.trigger),
);
check(
  "manifest capabilities is a non-empty array",
  Array.isArray(manifest.capabilities) && manifest.capabilities.length > 0,
  JSON.stringify(manifest.capabilities),
);

const rootType = (code.match(/^([A-Z][A-Za-z0-9_]*)\s*\{/m) || [])[1];
check(
  "component root is Item (QtObject has no children, so Processes and toasts break)",
  rootType === "Item",
  rootType,
);
check("component takes an injected pluginService", /property\s+var\s+pluginService\b/.test(code));
check("component declares property string trigger", /property\s+string\s+trigger\b/.test(code));

const declaredTrigger = (code.match(/property\s+string\s+trigger:\s*"([^"]*)"/) || [])[1];
check(
  "manifest trigger matches the component default",
  declaredTrigger === manifest.trigger,
  `manifest ${JSON.stringify(manifest.trigger)} vs component ${JSON.stringify(declaredTrigger)}`,
);

check("component declares signal itemsChanged()", /signal\s+itemsChanged\s*\(\s*\)/.test(code));
const emitSites = (code.match(/(?<!signal\s)itemsChanged\(\)/g) || []).length;
check(
  "component emits itemsChanged() at least twice (async scan + recency change)",
  emitSites >= 2,
  emitSites + " occurrence(s) including the declaration",
);

for (const fn of ["getItems", "executeItem", "getPasteArgs"]) {
  check(`component implements ${fn}(item)`, new RegExp(`function\\s+${fn}\\s*\\(`).test(code));
}

const scanBody = code.slice(
  code.indexOf("property Process scanProcess"),
  code.indexOf("function refresh("),
);
check(
  "the async scan emits itemsChanged() when it lands",
  scanBody.includes("itemsChanged()"),
);

const iconLiterals = [...code.matchAll(/\bicon:\s*"([^"]*)"/g)].map((match) => match[1]);
check("component has at least one item icon", iconLiterals.length > 0);
const schemeLess = iconLiterals.filter((value) => !/^(material|unicode):/.test(value));
check(
  'every item icon carries a scheme ("material:..." / "unicode:...")',
  schemeLess.length === 0,
  schemeLess.join(", ") + " (the launcher renders item.icon verbatim; a bare name draws nothing)",
);

check(
  "no wtype/ydotool/uinput (paste synthesis goes through the compositor)",
  !/\b(wtype|ydotool|uinput)\b/.test(code),
);
check("delete goes through trash", /trash\s+\\?"\$DIR\/\$NAME\\?"/.test(code));
check("delete refuses an empty name", /\[\s*-n\s+\\?"\$NAME\\?"\s*\]/.test(code));
check("saved snippets are chmod 600", /chmod\s+600/.test(code));

check("logic import is aliased Logic", logicName !== undefined, "import \"...js\" as Logic");
if (logicName) {
  check(
    "logic file is a QML library (.pragma library)",
    /^\.pragma library$/m.test(logic.split("\n").slice(0, 12).join("\n")),
  );
  const declared = new Set(
    [...logic.matchAll(/^function\s+([A-Za-z_$][\w$]*)\s*\(/gm)].map((match) => match[1]),
  );
  const used = new Set(
    [...code.matchAll(/\bLogic\.([A-Za-z_$][\w$]*)/g)].map((match) => match[1]),
  );
  const missing = [...used].filter((name) => !declared.has(name));
  check("every Logic.<name> call is declared in the logic file", missing.length === 0, missing.join(", "));
}

if (failures) {
  console.error(failures + "/" + asserts + " plugin-contract assertion(s) failed");
  process.exit(1);
}
console.log("plugin-contract: all " + asserts + " assertions passed");

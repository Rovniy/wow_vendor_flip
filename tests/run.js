// Сценарные тесты: аддон работает в Lua 5.4 (wasmoon) поверх эмулятора API WoW.
// Каждый набор сценариев идёт в отдельной Lua-машине: основной на русском клиенте, второй на английском.
// node tests/run.js [--verbose] [папка аддона]
const fs = require('fs');
const path = require('path');
const { LuaFactory } = require('wasmoon');
const { readToc, ADDON_DIR } = require('../scripts/toc');

const args = process.argv.slice(2);
const verbose = args.includes('--verbose');
const ROOT = path.resolve(args.find((a) => !a.startsWith('--')) || ADDON_DIR);

const SUITES = [
  { file: 'scenarios.lua', label: '' },
  { file: 'scenarios_en.lua', label: '[enUS] ' },
];

async function runSuite(suite, toc, luaFiles) {
  const factory = new LuaFactory();
  for (const f of luaFiles) await factory.mountFile('/addon/' + f, fs.readFileSync(path.join(ROOT, f)));
  for (const f of ['wow_mock.lua', suite.file]) {
    await factory.mountFile('/tests/' + f, fs.readFileSync(path.join(__dirname, f)));
  }
  const lua = await factory.createEngine();
  const list = luaFiles.map((f) => JSON.stringify(f)).join(', ');
  let output = '';
  let crash = null;
  try {
    await lua.doString(`ADDON_DIR = "/addon/"; ADDON_NAME = ${JSON.stringify(toc.name)}; ADDON_FILES = { ${list} }`);
    await lua.doString('dofile("/tests/wow_mock.lua")');
    output = String(await lua.doString(`return dofile("/tests/${suite.file}")`));
  } catch (e) {
    crash = (e && e.message) || String(e);
  } finally {
    lua.global.close();
  }
  const [results, rest = ''] = output.split('\n\nEVENTS: ');
  const lines = results ? results.split('\n').filter(Boolean) : [];
  return { lines, rest, crash };
}

(async () => {
  const toc = readToc(ROOT);
  const luaFiles = toc.files.filter((f) => f.endsWith('.lua'));
  let passed = 0;
  let failed = 0;
  let broken = false;
  for (const suite of SUITES) {
    const { lines, rest, crash } = await runSuite(suite, toc, luaFiles);
    const fails = lines.filter((l) => l.startsWith('FAIL'));
    for (const l of verbose ? lines : fails) console.log(suite.label + l);
    if (verbose && rest) console.log('\n' + suite.label + 'EVENTS: ' + rest);
    if (crash) console.log(`LUA ERROR ${suite.label}${suite.file}: ${crash}`);
    if (crash || lines.length === fails.length) broken = true;
    passed += lines.length - fails.length;
    failed += fails.length;
  }
  console.log(`scenarios: пройдено ${passed}, провалено ${failed}`);
  if (broken || failed) process.exitCode = 1;
})();

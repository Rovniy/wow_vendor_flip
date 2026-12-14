// Сценарные тесты: аддон работает в Lua 5.4 (wasmoon) поверх эмулятора API WoW.
// node tests/run.js [--verbose] [папка аддона]
const fs = require('fs');
const path = require('path');
const { LuaFactory } = require('wasmoon');
const { readToc } = require('../scripts/toc');

const args = process.argv.slice(2);
const verbose = args.includes('--verbose');
const ROOT = path.resolve(args.find((a) => !a.startsWith('--')) || path.join(__dirname, '..'));

(async () => {
  const toc = readToc(ROOT);
  const luaFiles = toc.files.filter((f) => f.endsWith('.lua'));
  const factory = new LuaFactory();
  for (const f of luaFiles) await factory.mountFile('/addon/' + f, fs.readFileSync(path.join(ROOT, f)));
  for (const f of ['wow_mock.lua', 'scenarios.lua']) {
    await factory.mountFile('/tests/' + f, fs.readFileSync(path.join(__dirname, f)));
  }
  const lua = await factory.createEngine();
  const list = luaFiles.map((f) => JSON.stringify(f)).join(', ');
  let output = '';
  let crash = null;
  try {
    await lua.doString(`ADDON_DIR = "/addon/"; ADDON_NAME = ${JSON.stringify(toc.name)}; ADDON_FILES = { ${list} }`);
    await lua.doString('dofile("/tests/wow_mock.lua")');
    output = String(await lua.doString('return dofile("/tests/scenarios.lua")'));
  } catch (e) {
    crash = (e && e.message) || String(e);
  } finally {
    lua.global.close();
  }

  const [results, rest = ''] = output.split('\n\nEVENTS: ');
  const lines = results ? results.split('\n').filter(Boolean) : [];
  const failed = lines.filter((l) => l.startsWith('FAIL'));
  const passed = lines.length - failed.length;
  for (const l of verbose ? lines : failed) console.log(l);
  if (verbose && rest) console.log('\nEVENTS: ' + rest);
  if (crash) console.log('LUA ERROR: ' + crash);
  console.log(`scenarios: пройдено ${passed}, провалено ${failed.length}`);
  if (crash || failed.length || passed === 0) process.exitCode = 1;
})();

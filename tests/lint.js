// Статическая проверка: файлы из .toc, синтаксис Lua 5.1, глобальные переменные и переводы.
// node tests/lint.js [папка аддона]
const fs = require('fs');
const path = require('path');
const luaparse = require('luaparse');
const { readToc, ADDON_DIR } = require('../scripts/toc');

const ROOT = path.resolve(process.argv[2] || ADDON_DIR);

// Глобальные переменные, которые аддон создаёт сам.
const OWN = new Set([
  'VendorFlip', 'VendorFlipDB', 'VendorFlipCharDB', 'VendorFlip_BuyNext',
  'SLASH_VENDORFLIP1', 'SLASH_VENDORFLIP2',
  'BINDING_HEADER_VENDORFLIP', 'BINDING_NAME_VENDORFLIP_BUYNEXT',
]);

// Стандартная библиотека Lua в WoW.
const LUA = new Set([
  'assert', 'error', 'getmetatable', 'ipairs', 'next', 'pairs', 'pcall', 'print', 'rawget', 'rawset',
  'select', 'setmetatable', 'tonumber', 'tostring', 'type', 'unpack', 'xpcall',
  'math', 'string', 'table', 'bit',
]);

// API и фреймы WoW, которые аддон читает. Новую функцию API добавляйте сюда.
const WOW = new Set([
  'AuctionHouseFrame', 'AuctionHouseUtil', 'C_AuctionHouse', 'C_Container', 'C_CurrencyInfo', 'C_Item',
  'C_MerchantFrame', 'C_TradeSkillUI', 'GetMerchantItemID', 'GetMerchantItemInfo', 'GetMerchantNumItems',
  'C_Timer', 'CreateDataProvider', 'CreateFrame', 'CreateScrollBoxListLinearView', 'DEFAULT_CHAT_FRAME',
  'Enum', 'EventUtil', 'FormatLargeNumber', 'GameTooltip', 'GetItemInfo', 'GetMoney', 'GetMoneyString',
  'GetLocale', 'GetTime', 'HandleModifiedItemClick', 'ITEM_QUALITY_COLORS', 'IsModifiedClick', 'IsShiftKeyDown',
  'MerchantFrame', 'NUM_BAG_SLOTS', 'NUM_TOTAL_EQUIPPED_BAG_SLOTS', 'PlaySound', 'SOUNDKIT',
  'ScrollBoxConstants', 'ScrollUtil', 'SlashCmdList', 'UIParent', 'UISpecialFrames', 'wipe',
]);

const errors = [];
const report = (file, line, msg) => errors.push(`${file}${line ? ':' + line : ''}: ${msg}`);

function walk(node, visit) {
  if (Array.isArray(node)) {
    for (const n of node) walk(n, visit);
    return;
  }
  if (!node || typeof node !== 'object') return;
  if (node.type) visit(node);
  for (const [key, value] of Object.entries(node)) {
    // globals — служебный список luaparse со ссылками на те же узлы
    if (key !== 'loc' && key !== 'range' && key !== 'globals' && value && typeof value === 'object') walk(value, visit);
  }
}

const toc = readToc(ROOT);
for (const key of ['Interface', 'Title', 'Version', 'SavedVariables']) {
  if (!toc.meta[key]) report(toc.tocFile, 0, `нет строки ## ${key}`);
}
if (toc.version && !/^\d+\.\d+\.\d+$/.test(toc.version)) {
  report(toc.tocFile, 0, `версия должна быть вида 1.2.3, сейчас «${toc.version}»`);
}
const listed = new Set(toc.files);
for (const f of fs.readdirSync(ROOT).filter((f) => f.endsWith('.lua'))) {
  if (!listed.has(f)) report(f, 0, `файл не указан в ${toc.tocFile}`);
}

for (const f of toc.files) {
  const full = path.join(ROOT, f);
  if (!fs.existsSync(full)) {
    report(toc.tocFile, 0, `файл ${f} указан, но его нет`);
    continue;
  }
  if (!f.endsWith('.lua')) continue;
  let ast;
  try {
    // Кириллица в строках: luaparse понимает UTF-8 только побайтово.
    ast = luaparse.parse(fs.readFileSync(full, 'latin1'), {
      luaVersion: '5.1', scope: true, locations: true, encodingMode: 'pseudo-latin1',
    });
  } catch (e) {
    report(f, e.line, `синтаксическая ошибка: ${e.message}`);
    continue;
  }
  const writes = new Set();
  walk(ast, (node) => {
    const targets = node.type === 'AssignmentStatement' ? node.variables
      : node.type === 'FunctionDeclaration' && node.identifier ? [node.identifier] : [];
    for (const t of targets) {
      if (t.type === 'Identifier' && t.isLocal === false) {
        writes.add(t);
        if (!OWN.has(t.name)) report(f, t.loc.start.line, `запись в глобальную переменную ${t.name}`);
      }
    }
  });
  walk(ast, (node) => {
    if (node.type !== 'Identifier' || node.isLocal !== false || writes.has(node)) return;
    if (!OWN.has(node.name) && !LUA.has(node.name) && !WOW.has(node.name)) {
      report(f, node.loc.start.line, `незнакомая глобальная переменная ${node.name} (если это API WoW, добавьте её в tests/lint.js)`);
    }
  });
}

// Локализация. Английский — основной язык и загружается первым. В каждом другом языке должны быть
// те же строки с теми же подстановками (%s, %d) в том же порядке, иначе string.format упадёт в игре.
const LOCALE_RE = /^Locale_(\w+)\.lua$/;
const STR = '"((?:[^"\\\\]|\\\\.)*)"';
function readLocale(file) {
  const strings = new Map();
  let table = null;
  fs.readFileSync(path.join(ROOT, file), 'utf8').split(/\r?\n/).forEach((line, i) => {
    if (table) {
      if (/^\s*}/.test(line)) table = null;
      const m = line.match(new RegExp('^\\s*(\\w+)\\s*=\\s*' + STR));
      if (m) strings.set(`${table}.${m[1]}`, { value: m[2], line: i + 1 });
      return;
    }
    const t = line.match(/^L\.(\w+)\s*=\s*{\s*$/);
    if (t) {
      table = t[1];
      strings.set(t[1], { value: '', line: i + 1 });
      return;
    }
    const m = line.match(new RegExp('^L\\.(\\w+)\\s*=\\s*' + STR + '\\s*$'));
    if (m) strings.set(m[1], { value: m[2], line: i + 1 });
  });
  return strings;
}
const formatSpecs = (s) => (s.match(/%(?:%|[-+ #0]*\d*(?:\.\d+)?[sdifxXcq])/g) || []).join(' ');
const locales = toc.files.filter((f) => LOCALE_RE.test(f));
if (toc.files[0] !== 'Locale_enUS.lua') {
  report(toc.tocFile, 0, 'первым должен загружаться Locale_enUS.lua: английский — основной язык');
} else {
  const base = readLocale('Locale_enUS.lua');
  for (const f of locales.filter((f) => f !== 'Locale_enUS.lua')) {
    const loc = readLocale(f);
    for (const [key, en] of base) {
      const tr = loc.get(key);
      if (!tr) report(f, 0, `нет перевода строки ${key}`);
      else if (formatSpecs(tr.value) !== formatSpecs(en.value)) {
        report(f, tr.line, `в ${key} подстановки «${formatSpecs(tr.value)}», а в английской строке «${formatSpecs(en.value)}»`);
      }
    }
    for (const [key, tr] of loc) {
      if (!base.has(key)) report(f, tr.line, `строки ${key} нет в Locale_enUS.lua`);
    }
  }
  // Каждая строка, которую читает код, должна быть в английском файле.
  for (const f of toc.files.filter((f) => f.endsWith('.lua') && !LOCALE_RE.test(f))) {
    const full = path.join(ROOT, f);
    if (!fs.existsSync(full)) continue;
    fs.readFileSync(full, 'utf8').split(/\r?\n/).forEach((line, i) => {
      for (const m of line.matchAll(/\bL\.([A-Z][A-Z0-9_]*)/g)) {
        if (!base.has(m[1])) report(f, i + 1, `строки L.${m[1]} нет в Locale_enUS.lua`);
      }
    });
  }
}

if (errors.length) {
  console.error(errors.join('\n'));
  console.error(`lint: ошибок ${errors.length}`);
  process.exit(1);
}
console.log(`lint: ${toc.files.length} файлов из ${toc.tocFile}, ошибок нет`);

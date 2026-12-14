// Статическая проверка: файлы из .toc, синтаксис Lua 5.1 и глобальные переменные.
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
  'GetTime', 'HandleModifiedItemClick', 'ITEM_QUALITY_COLORS', 'IsModifiedClick', 'IsShiftKeyDown',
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

if (errors.length) {
  console.error(errors.join('\n'));
  console.error(`lint: ошибок ${errors.length}`);
  process.exit(1);
}
console.log(`lint: ${toc.files.length} файлов из ${toc.tocFile}, ошибок нет`);

// Чтение .toc: имя аддона, метаданные и файлы в порядке загрузки.
const fs = require('fs');
const path = require('path');

function readToc(root) {
  const tocs = fs.readdirSync(root).filter((f) => f.endsWith('.toc'));
  if (tocs.length !== 1) {
    throw new Error(`В ${root} должен быть ровно один .toc, найдено: ${tocs.length}`);
  }
  const tocFile = tocs[0];
  const meta = {};
  const files = [];
  for (const raw of fs.readFileSync(path.join(root, tocFile), 'utf8').split(/\r?\n/)) {
    const line = raw.trim();
    if (!line) continue;
    const m = line.match(/^##\s*([^:]+):\s*(.*)$/);
    if (m) meta[m[1].trim()] = m[2].trim();
    else if (!line.startsWith('#')) files.push(line.replace(/\\/g, '/'));
  }
  return { name: tocFile.slice(0, -4), tocFile, meta, version: meta.Version, files };
}

// Папка аддона в репозитории: её содержимое и копируется в Interface/AddOns/VendorFlip.
const ADDON_DIR = path.resolve(__dirname, '..', 'VendorFlip');

module.exports = { readToc, ADDON_DIR };

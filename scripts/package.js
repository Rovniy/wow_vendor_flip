// Собирает dist/<Аддон>-v<версия>.zip с папкой аддона внутри
// и dist/release-notes.md из раздела CHANGELOG.md для этой версии.
// node scripts/package.js [тег]  — если тег указан, он должен совпадать с версией в .toc.
const fs = require('fs');
const path = require('path');
const { zipSync } = require('fflate');
const { readToc } = require('./toc');

const ROOT = path.resolve(__dirname, '..');
const fail = (msg) => {
  console.error(msg);
  process.exit(1);
};

const toc = readToc(ROOT);
if (!toc.version) fail(`В ${toc.tocFile} нет строки ## Version`);
const tag = 'v' + toc.version;
const wantedTag = process.argv[2];
if (wantedTag && wantedTag !== tag) {
  fail(`Тег ${wantedTag} не совпадает с версией в ${toc.tocFile} (${toc.version})`);
}

const files = [toc.tocFile, 'Bindings.xml', 'LICENSE', ...toc.files];
const entries = {};
for (const f of files) {
  const full = path.join(ROOT, f);
  if (!fs.existsSync(full)) fail(`Нет файла ${f}`);
  entries[`${toc.name}/${f}`] = fs.readFileSync(full);
}

// Раздел «## [x.y.z] ...» до следующего «## [».
const notes = [];
let inSection = false;
for (const line of fs.readFileSync(path.join(ROOT, 'CHANGELOG.md'), 'utf8').split(/\r?\n/)) {
  if (line.startsWith('## [')) {
    if (inSection) break;
    inSection = line.startsWith(`## [${toc.version}]`);
    continue;
  }
  if (inSection) notes.push(line);
}
const notesText = notes.join('\n').trim();
if (!notesText) {
  const msg = `В CHANGELOG.md нет раздела для версии ${toc.version}`;
  if (wantedTag) fail(msg);
  console.warn(msg);
}

const dist = path.join(ROOT, 'dist');
fs.rmSync(dist, { recursive: true, force: true });
fs.mkdirSync(dist);
const zipName = `${toc.name}-${tag}.zip`;
fs.writeFileSync(path.join(dist, zipName), zipSync(entries, { level: 9 }));
fs.writeFileSync(path.join(dist, 'release-notes.md'), notesText + '\n');
console.log(`dist/${zipName}: ${files.length} файлов`);

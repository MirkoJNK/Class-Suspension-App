const fs = require('node:fs');
const path = require('node:path');
function readSource(root) {
  const config = JSON.parse(fs.readFileSync(path.join(root, 'tsconfig.json'), 'utf8'));
  return config.files.filter(file => !file.endsWith('.d.ts'))
    .map(file => fs.readFileSync(path.join(root, file), 'utf8')).join('\n');
}
module.exports = { readSource };

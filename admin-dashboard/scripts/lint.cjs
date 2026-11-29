const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const src = require('./read-source.cjs').readSource(root);
const adminApi = fs.readFileSync(path.join(root, 'src/data/firebase-admin.ts'), 'utf8');
const css = fs.readFileSync(path.join(root, 'styles.css'), 'utf8');
const checks = [
    ['No decorative middle-dot punctuation', !src.includes('·')],
    ['No user-entered HTML injection', !/dangerouslySetInnerHTML\s*=\s*\{\s*\{\s*__html\s*:\s*ui\./.test(src)],
    ['No direct student application storage access', !src.includes('ready_to_go_flutter')],
    ['Network calls use the same-origin admin API adapter', !src.replace(adminApi, '').includes('fetch(') && adminApi.includes("fetch('/api/admin/'")],
    ['No gradients in app background', !/linear-gradient\(|radial-gradient\(/.test(css)]
];
for (const [name, pass] of checks)
    console.log(`${pass ? 'PASS' : 'FAIL'} ${name}`);
if (checks.some(x => !x[1]))
    process.exitCode = 1;

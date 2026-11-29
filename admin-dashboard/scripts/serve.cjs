// Local dashboard server. Firebase mode uses the Auth and Firestore emulators.
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const mime = { '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.svg': 'image/svg+xml', '.json': 'application/json; charset=utf-8', '.png': 'image/png' };
const firebaseMode = process.argv.includes('--firebase-emulator');
const port = Number(process.env.PORT || (firebaseMode ? 5173 : 5175));
let adminApi;
if (firebaseMode) {
    process.env.FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099';
    process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080';
    const { createAdminApi } = require('../../functions/admin-api.cjs');
    adminApi = createAdminApi({
        projectId: 'demo-ready-to-go',
        authEmulatorHost: process.env.FIREBASE_AUTH_EMULATOR_HOST
    });
}
http.createServer((req, res) => {
    const pathname = decodeURIComponent(new URL(req.url || '/', 'http://127.0.0.1').pathname);
    if (pathname.startsWith('/api/')) {
        if (adminApi) {
            void adminApi(req, res);
        } else {
            res.writeHead(404).end('Not found');
        }
        return;
    }
    const filename = path.resolve(root, '.' + pathname.replace(/\/$/, '/index.html'));
    if (!(filename === root || filename.startsWith(root + path.sep))) {
        res.writeHead(403).end('Forbidden');
        return;
    }
    const actual = fs.existsSync(filename) && fs.statSync(filename).isFile() ? filename : path.join(root, 'index.html');
    fs.readFile(actual, (err, data) => {
        if (err) {
            res.writeHead(404).end('Not found');
            return;
        }
        res.setHeader('Content-Type', mime[path.extname(actual)] || 'application/octet-stream');
        res.setHeader('Cache-Control', 'no-store');
        if (path.extname(actual) === '.html' && (firebaseMode || process.env.RTG_DISABLE_DEV_FIXTURES !== '1')) {
            const flag = firebaseMode ? '__RTG_FIREBASE_ADMIN__' : '__RTG_DEV_MODE__';
            const html = data.toString('utf8').replace('<!--RTG_DEV_FLAG-->', '<script>window.' + flag + ' = true;</script>');
            res.writeHead(200).end(html);
        }
        else
            res.writeHead(200).end(data);
    });
}).listen(port, '127.0.0.1', () => console.log('Ready to Go Admin ' + (firebaseMode ? 'Firebase emulator' : 'preview') + ': http://localhost:' + port));

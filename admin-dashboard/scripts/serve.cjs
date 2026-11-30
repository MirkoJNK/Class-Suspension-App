// Local dashboard server with separate Firebase emulator and cloud modes.
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const mime = { '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.svg': 'image/svg+xml', '.json': 'application/json; charset=utf-8', '.png': 'image/png' };
const emulatorMode = process.argv.includes('--firebase-emulator');
const cloudMode = process.argv.includes('--firebase-cloud');
const firebaseMode = emulatorMode || cloudMode;
const port = Number(process.env.PORT || (cloudMode ? 5176 : emulatorMode ? 5173 : 5175));
const serverLabel = cloudMode ? 'Cloud Firebase' : emulatorMode ? 'Firebase emulator' : 'preview';
let adminApi;
function runPeriodically(run, label, interval) {
    let running = false;
    const tick = async () => {
        if (running) return;
        running = true;
        try {
            await run();
        } catch (error) {
            console.error(label + ' failed:', error.code || error.name);
        } finally {
            running = false;
        }
    };
    setInterval(tick, interval).unref();
    void tick();
}

const server = http.createServer((req, res) => {
    const pathname = decodeURIComponent(new URL(req.url || '/', 'http://127.0.0.1').pathname);
    if (pathname.startsWith('/api/') || pathname.startsWith('/v1/')) {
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
    const relativePath = path.relative(root, filename).split(path.sep).join('/');
    if (cloudMode && !/^(index\.html|styles\.css|dist\/app\.js|(?:assets|web)\/(?:[A-Za-z0-9_-][A-Za-z0-9_.-]*\/)*[A-Za-z0-9_-][A-Za-z0-9_.-]*)$/.test(relativePath)) {
        res.writeHead(404).end('Not found');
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
});

async function start() {
    if (emulatorMode && cloudMode) throw new Error('Choose one Firebase mode.');
    if (emulatorMode) {
        process.env.FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099';
        process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080';
    }
    if (firebaseMode) {
        const { createAdminApi } = require('../../functions/admin-api.cjs');
        if (cloudMode) {
            const { checkCloudAccess, loadCloudOptions } = require('../../functions/cloud-local.cjs');
            const options = loadCloudOptions();
            adminApi = createAdminApi(options);
            console.log('Checking Firebase Authentication and Firestore for ' + options.projectId + '...');
            const adminReady = await checkCloudAccess();
            if (!adminReady) console.log('No enabled Cloud Auth user has an active System Administrator membership yet.');
        } else {
            adminApi = createAdminApi({
                projectId: 'demo-ready-to-go',
                authEmulatorHost: process.env.FIREBASE_AUTH_EMULATOR_HOST
            });
        }
    }
    server.listen(port, '127.0.0.1', () => {
        console.log('Ready to Go Admin ' + serverLabel + ': http://localhost:' + port);
        if (!adminApi) return;
        runPeriodically(adminApi.processDuePublications, 'Scheduled publication check', 20000);
        if (adminApi.processAndroidPush) {
            console.log('Android push worker enabled for new announcements.');
            runPeriodically(adminApi.processAndroidPush, 'Android push', 10000);
        }
    });
}

start().catch(error => {
    console.error('Dashboard could not start: ' + (error.code || error.message));
    if (cloudMode && error.code) {
        console.error('Check the configured Google Application Default Credentials and their Firebase Auth and Firestore permissions.');
    }
    process.exitCode = 1;
});

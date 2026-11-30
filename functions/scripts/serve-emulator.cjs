const { createServer } = require('node:http');
const { projectId } = require('./seed-emulators.cjs');
const { createAdminApi } = require('../admin-api.cjs');

process.env.FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099';
process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080';
const handler = createAdminApi({ projectId, authEmulatorHost: process.env.FIREBASE_AUTH_EMULATOR_HOST });
const port = Number(process.env.RTG_ADMIN_PORT || 8787);
createServer(handler).listen(port, '127.0.0.1', () => {
    console.log('Ready to Go web API at http://127.0.0.1:' + port + '/api/admin');
});

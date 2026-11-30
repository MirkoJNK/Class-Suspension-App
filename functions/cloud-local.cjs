const { existsSync } = require('node:fs');
const { join } = require('node:path');
const { getApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');

function loadCloudOptions() {
    const envFile = join(__dirname, '.env.local-cloud');
    if (existsSync(envFile)) process.loadEnvFile(envFile);
    if (process.env.FIREBASE_AUTH_EMULATOR_HOST || process.env.FIRESTORE_EMULATOR_HOST) {
        throw new Error('Unset FIREBASE_AUTH_EMULATOR_HOST and FIRESTORE_EMULATOR_HOST before starting cloud mode.');
    }
    const projectId = process.env.RTG_FIREBASE_PROJECT_ID?.trim();
    if (!projectId || projectId.startsWith('demo-')) {
        throw new Error('Set RTG_FIREBASE_PROJECT_ID to your Cloud Firebase project ID in functions/.env.local-cloud.');
    }
    const webApiKey = process.env.RTG_FIREBASE_WEB_API_KEY?.trim();
    if (!webApiKey) {
        throw new Error('Set RTG_FIREBASE_WEB_API_KEY to that project’s Firebase web API key in functions/.env.local-cloud.');
    }
    const cutoff = process.env.RTG_PUSH_START_AT?.trim();
    const pushStartAt = cutoff ? Date.parse(cutoff) : undefined;
    if (cutoff && (!Number.isFinite(pushStartAt) || new Date(pushStartAt).toISOString() !== cutoff)) {
        throw new Error('Set RTG_PUSH_START_AT to a UTC ISO timestamp with milliseconds, or leave it unset.');
    }
    return { projectId, webApiKey, pushStartAt, sessionSecret: process.env.RTG_ADMIN_SESSION_SECRET };
}

async function checkCloudAccess() {
    const app = getApp('ready-to-go-admin');
    const [memberships] = await Promise.all([
        getFirestore(app).collection('adminMemberships').where('role', '==', 'system_admin').get(),
        getAuth(app).listUsers(1)
    ]);
    const activeIds = memberships.docs.filter(doc => doc.data().status === 'Active').map(doc => doc.id);
    for (const uid of activeIds) {
        try {
            const account = await getAuth(app).getUser(uid);
            if (!account.disabled) return true;
        } catch (error) {
            if (error.code !== 'auth/user-not-found') throw error;
        }
    }
    return false;
}

module.exports = { checkCloudAccess, loadCloudOptions };

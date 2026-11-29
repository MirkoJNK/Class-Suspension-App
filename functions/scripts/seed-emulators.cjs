const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');
const { initializeApp } = require('firebase-admin/app');

const projectId = 'demo-ready-to-go';
const email = 'admin@ready-to-go.example.test';
const password = 'ReadyToGo-demo-only-2026';
const orgId = 'demo-school';
const campusId = 'demo-campus';
const systemEmail = 'system-admin@ready-to-go.example.test';
const systemUid = 'demo-system-admin';

async function seed() {
    process.env.FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099';
    process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080';
    const app = initializeApp({ projectId });
    const auth = getAuth(app);
    const db = getFirestore(app);
    const uid = 'demo-school-admin';
    for (const [id, address, name] of [
        [uid, email, 'Demo School Admin'], [systemUid, systemEmail, 'Demo System Administrator']
    ]) {
        try {
            await auth.getUser(id);
        } catch (error) {
            if (error.code !== 'auth/user-not-found') throw error;
            await auth.createUser({ uid: id, email: address, password, displayName: name });
        }
    }
    const org = db.collection('organizations').doc(orgId);
    const batch = db.batch();
    batch.set(org, {
        name: 'Ready to Go Demo School', type: 'school',
        accountStatus: 'active', verificationStatus: 'verified'
    }, { merge: true });
    batch.set(org.collection('campuses').doc(campusId), {
        name: 'Main Campus', city: 'Cebu City', levels: ['College', 'Senior High'], active: true
    });
    batch.set(db.collection('adminMemberships').doc(uid), {
        orgId, email, name: 'Demo School Admin', role: 'organization_admin', status: 'Active'
    }, { merge: true });
    batch.set(db.collection('adminMemberships').doc(systemUid), {
        email: systemEmail, name: 'Demo System Administrator', role: 'system_admin', status: 'Active'
    }, { merge: true });
    await batch.commit();
    return { auth, db, uid };
}

if (require.main === module) {
    seed().then(() => {
        console.log('Demo school administrator: ' + email + ' / ' + password);
        console.log('Demo system administrator: ' + systemEmail + ' / ' + password);
    }).catch(error => {
        console.error('Demo setup failed:', error.message);
        process.exitCode = 1;
    });
}

module.exports = { seed, email, password, projectId, orgId, campusId, systemEmail };

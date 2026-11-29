const { onRequest } = require('firebase-functions/v2/https');
const { defineSecret, defineString } = require('firebase-functions/params');
const { createAdminApi } = require('./admin-api.cjs');

const webApiKey = defineString('RTG_FIREBASE_WEB_API_KEY');
const sessionSecret = defineSecret('RTG_ADMIN_SESSION_SECRET');
let handler;

exports.adminApi = onRequest({ region: 'asia-southeast1', maxInstances: 5, secrets: [sessionSecret] }, (req, res) => {
    handler ??= createAdminApi({
        projectId: process.env.GCLOUD_PROJECT, webApiKey: webApiKey.value(), sessionSecret: sessionSecret.value()
    });
    return handler(req, res);
});

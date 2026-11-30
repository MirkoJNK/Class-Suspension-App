// Keep the SDK version aligned with firebase_core_web.
importScripts(
  'https://www.gstatic.com/firebasejs/11.9.1/firebase-app-compat.js',
  'https://www.gstatic.com/firebasejs/11.9.1/firebase-messaging-compat.js',
  './firebase-push-config.js',
);

firebase.initializeApp(self.readyToGoFirebaseOptions);
firebase.messaging();

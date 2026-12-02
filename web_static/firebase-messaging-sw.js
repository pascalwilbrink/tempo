// Shows Tempo's push notifications (the end-of-day reminder) while the web
// app is closed or in the background, and opens the app when one is
// clicked. The deploy workflow copies this file into the generated web/
// folder; for local runs, copy it there yourself.
//
// The version matches the Firebase JS SDK that firebase_core_web loads.
// The config is the public web config from lib/firebase_options.dart.
importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyAC-a0v29NBSUbvM0ECi_A9qYCzEi1UyWQ',
  appId: '1:332515237286:web:4c68c2721b39418f1b0367',
  messagingSenderId: '332515237286',
  projectId: 'tempo-76169',
  authDomain: 'tempo-76169.firebaseapp.com',
  storageBucket: 'tempo-76169.firebasestorage.app',
});

// Messages with a notification payload are shown automatically; their
// webpush.fcmOptions.link is opened on click.
firebase.messaging();

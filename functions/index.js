const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { createOrder, transitionOrder, CommerceError } = require('./orders');

initializeApp();
const db = getFirestore();

function callable(handler) {
  return onCall({ region: 'us-central1', maxInstances: 5 }, async (request) => {
    if (!request.auth) throw new HttpsError('unauthenticated', '로그인이 필요합니다.');
    try {
      return await handler(db, request.auth.uid, request.data);
    } catch (error) {
      if (error instanceof CommerceError) throw new HttpsError(error.code, error.message);
      throw error;
    }
  });
}

exports.createCommerceOrder = callable(createOrder);
exports.transitionCommerceOrder = callable(transitionOrder);

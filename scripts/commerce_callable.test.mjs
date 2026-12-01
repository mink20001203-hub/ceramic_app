import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import test from 'node:test';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

const projectId = 'demo-ceramic-app';
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
if (!authHost || !process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Local emulators are required');
const app = initializeApp({ projectId });
const db = getFirestore(app);
test.after(() => deleteApp(app));

async function account(role) {
  const email = `${randomBytes(6).toString('hex')}@example.test`;
  const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password: randomBytes(16).toString('hex'), returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  const { localId, idToken } = await response.json();
  const ref = db.collection('users').doc(localId);
  await ref.set({ role, mileage: 1500 });
  return { ref, uid: localId, token: idToken };
}

async function call(name, token, data) {
  const response = await fetch(`http://127.0.0.1:5001/${projectId}/us-central1/${name}`, {
    method: 'POST', headers: {
      'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: JSON.stringify({ data }),
  });
  return { status: response.status, body: await response.json() };
}

test('authenticated callable checkout, buyer request and seller confirmation', async () => {
  const [buyer, seller, otherSeller] = await Promise.all([account('user'), account('seller'), account('seller')]);
  const product = db.collection('products').doc();
  await Promise.all([
    product.set({ sellerId: seller.uid, title: 'Test cup', price: 12000, stock: 2, options: [] }),
    buyer.ref.collection('addresses').doc('demo').set({
      recipient: 'Test', phone: '010-0000-0000', addressLine: 'Demo only',
    }),
    buyer.ref.collection('paymentMethods').doc('demo').set({ label: 'Demo' }),
  ]);
  const data = {
    requestId: product.id, addressId: 'demo', paymentId: 'demo', mileage: 0,
    expectedTotal: 15000, agreementAccepted: true,
    items: [{ productId: product.id, quantity: 1, option: null, unitPrice: 12000 }],
  };
  assert.equal((await call('createCommerceOrder', null, data)).status, 401);
  const [created, duplicate] = await Promise.all([
    call('createCommerceOrder', buyer.token, data),
    call('createCommerceOrder', buyer.token, data),
  ]);
  assert.equal(created.status, 200, JSON.stringify(created.body));
  assert.equal(duplicate.status, 200, JSON.stringify(duplicate.body));
  assert.deepEqual(duplicate.body.result, created.body.result);
  const { orderId, totalAmount } = created.body.result;
  assert.equal(totalAmount, 15000);
  const orders = await db.collection('orders').where('buyerId', '==', buyer.uid).get();
  assert.deepEqual(orders.docs.map((doc) => doc.id), [orderId]);
  assert.equal((await product.get()).get('stock'), 1);
  const request = { orderId, action: 'requestCancel', expectedStatus: '결제완료' };
  assert.equal((await call('transitionCommerceOrder', buyer.token, request)).body.result.status, '취소요청');
  const cancel = { orderId, action: 'cancel', expectedStatus: '취소요청' };
  assert.equal((await call('transitionCommerceOrder', otherSeller.token, cancel)).status, 403);
  assert.equal((await call('transitionCommerceOrder', seller.token, cancel)).body.result.status, '취소완료');
  assert.equal((await product.get()).get('stock'), 2);
});

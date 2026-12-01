import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import test from 'node:test';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import commerce from '../functions/orders.js';

if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Firestore emulator required');
const app = initializeApp({ projectId: 'demo-ceramic-app' });
const db = getFirestore(app);
test.after(() => deleteApp(app));
const { createOrder, transitionOrder } = commerce;
const key = () => randomBytes(10).toString('hex');
const errorCode = (code) => (error) => error.code === code;

async function fixture(stock = 2) {
  const buyer = key(), buyer2 = key(), seller = key(), seller2 = key();
  const product = key(), otherProduct = key();
  const users = db.collection('users');
  const products = db.collection('products');
  const batch = db.batch();
  for (const uid of [buyer, buyer2]) {
    const user = users.doc(uid);
    batch.set(user, { role: 'user', mileage: 1500 });
    batch.set(user.collection('addresses').doc('demo'), {
      recipient: 'Test', phone: '010-0000-0000', addressLine: 'Test only',
    });
    batch.set(user.collection('paymentMethods').doc('demo'), { label: 'Demo' });
  }
  for (const uid of [seller, seller2]) batch.set(users.doc(uid), { role: 'seller' });
  const item = { title: 'Test cup', category: '컵', price: 40000,
    stock, isSale: true, salePrice: 35000, options: ['white', 'black'] };
  batch.set(products.doc(product), { ...item, sellerId: seller });
  batch.set(products.doc(otherProduct), { ...item, sellerId: seller2 });
  await batch.commit();
  const line = { productId: product, option: 'white', quantity: 1, unitPrice: 35000 };
  const input = { requestId: key(), addressId: 'demo', paymentId: 'demo',
    expectedTotal: 38000, mileage: 0, agreementAccepted: true, items: [line] };
  return { buyer, buyer2, seller, seller2, product: products.doc(product),
    otherProduct, buyerDoc: users.doc(buyer), input, line };
}

test('parallel orders cannot both reserve the last unit', async () => {
  const { buyer, buyer2, product, input } = await fixture(1);
  const results = await Promise.allSettled([createOrder(db, buyer, input), createOrder(db, buyer2, input)]);
  assert.equal(results.filter((result) => result.status === 'fulfilled').length, 1);
  assert.equal(results.find((result) => result.status === 'rejected').reason.code, 'failed-precondition');
  assert.equal((await product.get()).get('stock'), 0);
});

test('stale price, wrong total, unknown option and mixed sellers do not change stock', async () => {
  const { buyer, product, otherProduct, input, line } = await fixture();
  for (const patch of [
    { items: [{ ...line, unitPrice: 1 }] },
    { expectedTotal: 1 },
    { items: [{ ...line, option: 'missing' }] },
    { items: [line, { ...line, productId: otherProduct }] },
    { items: [line, { ...line, quantity: 2, option: 'black' }] },
  ]) {
    await assert.rejects(createOrder(db, buyer, { ...input, ...patch }), errorCode('failed-precondition'));
  }
  assert.equal((await product.get()).get('stock'), 2);
});

test('retry charges once; buyer cancellation and seller confirmation restore once', async () => {
  const { buyer, seller, seller2, buyerDoc, product, input } = await fixture();
  const payload = { ...input, expectedTotal: 32000, mileage: 1000, couponId: 'c1' };
  const receipt = await createOrder(db, buyer, payload);
  assert.deepEqual(await createOrder(db, buyer, payload), receipt);
  await assert.rejects(createOrder(db, buyer, { ...payload, expectedTotal: 1 }), errorCode('already-exists'));
  assert.equal((await product.get()).get('stock'), 1);
  assert.equal((await buyerDoc.get()).get('mileage'), 500);
  const coupon = buyerDoc.collection('coupons').doc('c1');
  assert.equal((await coupon.get()).get('isUsed'), true);
  const request = { orderId: receipt.orderId, action: 'requestCancel', expectedStatus: '결제완료' };
  await assert.rejects(transitionOrder(db, seller, request), errorCode('permission-denied'));
  await transitionOrder(db, buyer, request);
  const cancel = { orderId: receipt.orderId, action: 'cancel', expectedStatus: '취소요청' };
  await assert.rejects(transitionOrder(db, seller2, cancel), errorCode('permission-denied'));
  await transitionOrder(db, seller, cancel);
  await transitionOrder(db, seller, cancel);
  assert.equal((await db.collection('orders').doc(receipt.orderId).get()).get('status'), '취소완료');
  assert.equal((await product.get()).get('stock'), 2);
  assert.equal((await buyerDoc.get()).get('mileage'), 1500);
  assert.equal((await coupon.get()).get('isUsed'), false);
});

test('shipping requires tracking; delivery reward is granted once', async () => {
  const { buyer, seller, buyerDoc, product, input } = await fixture();
  const { orderId } = await createOrder(db, buyer, input);
  await transitionOrder(db, seller, { orderId, action: 'prepare', expectedStatus: '결제완료' });
  const ship = { orderId, action: 'ship', expectedStatus: '배송준비' };
  await assert.rejects(transitionOrder(db, seller, ship), errorCode('invalid-argument'));
  await transitionOrder(db, seller, { ...ship, trackingNumber: 'TEST-001' });
  await assert.rejects(transitionOrder(db, buyer, { ...ship, action: 'requestCancel' }), errorCode('failed-precondition'));
  const deliver = { orderId, action: 'deliver', expectedStatus: '배송중' };
  await Promise.all([transitionOrder(db, seller, deliver), transitionOrder(db, seller, deliver)]);
  assert.equal((await buyerDoc.get()).get('mileage'), 2000);
  assert.equal((await product.get()).get('stock'), 1);
  assert.equal((await db.collection('orders').doc(orderId).get()).get('trackingNumber'), 'TEST-001');
});

test('legacy order cancellation does not manufacture stock or mileage', async () => {
  const { buyer, seller, buyerDoc, product } = await fixture();
  const id = key();
  await db.collection('orders').doc(id).set({
    id, buyerId: buyer, sellerId: seller, status: '취소요청', mileageUsed: 500,
    items: [{ product: { id: product.id }, quantity: 2 }],
  });
  await transitionOrder(db, seller, { orderId: id, action: 'cancel', expectedStatus: '취소요청' });
  assert.equal((await product.get()).get('stock'), 2);
  assert.equal((await buyerDoc.get()).get('mileage'), 1500);
});

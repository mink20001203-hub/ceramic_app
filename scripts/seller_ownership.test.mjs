import assert from 'node:assert/strict';
import test from 'node:test';
import { ownershipChange } from './migrate_order_seller_ids.mjs';

const mapping = new Map([['seller_demo', 'uid1'], ['seller_uid_2', 'uid2']]);
const valid = new Set(['uid1', 'uid2']);
const productOwners = new Map([['p1', 'uid1'], ['p2', 'uid2']]);
const plan = (kind, data) => ownershipChange(data, kind, mapping, valid, productOwners);

test('product owners only change for documented aliases pointing to a valid seller', () => {
  assert.deepEqual(plan('products', { sellerId: 'seller_demo' }), { result: 'planned', target: 'uid1' });
  assert.equal(plan('products', { sellerId: 'uid2' }).result, 'unchanged');
  assert.equal(plan('products', {}).result, 'unresolved');
});

test('historical orders require agreement on every item; no first-item fallback', () => {
  const order = { sellerId: 'seller_demo', items: [{ product: { id: 'p1' } }] };
  assert.equal(plan('orders', order).result, 'planned');
  assert.equal(plan('orders', { ...order, commerceVersion: 1 }).result, 'unresolved');
  assert.equal(plan('orders', { ...order, items: [...order.items, { product: { id: 'p2' } }] }).result, 'unresolved');
  assert.equal(plan('orders', { ...order, items: [{ product: { id: 'p1', sellerId: 'uid2' } }] }).result, 'unresolved');
});

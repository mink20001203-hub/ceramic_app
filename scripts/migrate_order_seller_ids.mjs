import { pathToFileURL } from 'node:url';
import admin from 'firebase-admin';

const aliases = new Map([
  ['seller_demo', 'seller@ceramic.com'],
  ['seller_uid', 'seller@ceramic.com'],
  ['seller_uid_2', 'seller2@ceramic.com'],
]);

export function ownershipChange(data, kind, mapping, valid, productOwners) {
  const owner = data.sellerId;
  if (valid.has(owner)) return { result: 'unchanged' };
  const target = mapping.get(owner);
  if (!target || !valid.has(target)) return { result: 'unresolved' };
  if (kind === 'orders') {
    if (data.commerceVersion || !Array.isArray(data.items) || !data.items.length ||
        !data.items.every((item) => {
          const product = item?.product;
          const itemOwner = product?.sellerId;
          return productOwners.get(product?.id) === target &&
            (!itemOwner || (valid.has(itemOwner) ? itemOwner : mapping.get(itemOwner)) === target);
        })) return { result: 'unresolved' };
  }
  return { result: 'planned', target };
}

async function main() {
  const [flag, projectId, mode, ...extra] = process.argv.slice(2);
  if (flag !== '--project' || !/^[a-z][a-z0-9-]{5,29}$/.test(projectId ?? '') ||
      (mode && mode !== '--apply-products') || extra.length) {
    throw new Error('Usage: node migrate_order_seller_ids.mjs --project PROJECT_ID [--apply-products]');
  }
  const app = admin.initializeApp({ credential: admin.credential.applicationDefault(), projectId });
  const db = app.firestore();
  const valid = new Set((await db.collection('users').where('role', 'in', ['seller', 'admin']).get())
    .docs.map((doc) => doc.id));
  const mapping = new Map();
  for (const [alias, email] of aliases) {
    try {
      const account = await app.auth().getUserByEmail(email);
      if (!account.disabled && valid.has(account.uid)) mapping.set(alias, account.uid);
    } catch (error) {
      if (error.code !== 'auth/user-not-found') throw error;
    }
  }

  const productOwners = new Map();
  const plans = [];
  const counts = {};
  for (const kind of ['products', 'orders']) {
    counts[kind] = { unchanged: 0, unresolved: 0, planned: 0 };
    const snapshot = await db.collection(kind).get();
    for (const doc of snapshot.docs) {
      const data = doc.data();
      const { result, target } = ownershipChange(data, kind, mapping, valid, productOwners);
      counts[kind][result]++;
      if (kind === 'products' && result !== 'unresolved') productOwners.set(doc.id, target ?? data.sellerId);
      if (target && kind === 'products') plans.push({ doc, target });
    }
  }
  console.log(JSON.stringify({ projectId, mode: mode ?? 'dry-run', counts }, null, 2));
  if (!mode || !plans.length) return;
  if (plans.length > 400) throw new Error('More than 400 changes; review and split the migration first.');
  const batch = db.batch();
  for (const { doc, target } of plans) {
    batch.update(doc.ref, { sellerId: target }, { lastUpdateTime: doc.updateTime });
  }
  await batch.commit();
  console.log('Applied %d ownership changes.', plans.length);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error) => {
    console.error('[migrate] failed:', error.message);
    process.exitCode = 1;
  });
}

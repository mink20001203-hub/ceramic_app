const { createHash } = require('node:crypto');

class CommerceError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}

const fail = (code, message) => { throw new CommerceError(code, message); };
const digest = (value) => createHash('sha256').update(value).digest('hex');
const money = (value) => Number.isSafeInteger(value) && value >= 0;
const documentId = (value) => typeof value === 'string' &&
  value.length > 0 && value.length <= 150 && !value.includes('/') &&
  value !== '.' && value !== '..';
const sellerRole = (role) => role === 'seller' || role === 'admin';
const coupons = new Map([
  ['c1', { title: '웰컴 5,000원', discount: 5000, minimum: 30000, categories: ['컵', '접시'] }],
  ['c2', { title: '세일 10,000원', discount: 10000, minimum: 70000, products: ['p9', 'p10'] }],
  ['WELCOME10', { title: '웰컴 10,000원', discount: 10000, minimum: 50000 }],
  ['SHIPFREE', { title: '무료배송 쿠폰', discount: 3000, minimum: 30000 }],
]);

function readCheckout(data) {
  if (!data || !documentId(data.addressId) || !documentId(data.paymentId) ||
      typeof data.requestId !== 'string' || !/^[A-Za-z0-9]{20}$/.test(data.requestId) ||
      !Array.isArray(data.items) || data.items.length < 1 || data.items.length > 25 ||
      !money(data.mileage) || !money(data.expectedTotal) ||
      data.agreementAccepted !== true || (data.couponId != null && !coupons.has(data.couponId))) {
    fail('invalid-argument', '주문 정보를 다시 확인해 주세요.');
  }
  const items = data.items.map((line) => {
    if (!line || !documentId(line.productId) || !Number.isInteger(line.quantity) ||
        line.quantity < 1 || line.quantity > 99 || !money(line.unitPrice) ||
        (line.option != null && (typeof line.option !== 'string' || line.option.length > 160))) {
      fail('invalid-argument', '상품 수량과 옵션을 확인해 주세요.');
    }
    return { productId: line.productId, quantity: line.quantity, unitPrice: line.unitPrice, option: line.option ?? null };
  });
  return { addressId: data.addressId, paymentId: data.paymentId, requestId: data.requestId,
    items, mileage: data.mileage, expectedTotal: data.expectedTotal, couponId: data.couponId ?? null };
}

function couponDiscount(coupon, items, subtotal) {
  if (!coupon) return 0;
  if (subtotal < coupon.minimum ||
      (coupon.categories && !items.some(({product}) => coupon.categories.includes(product.category))) ||
      (coupon.products && !items.some(({product}) => coupon.products.includes(product.id)))) {
    fail('failed-precondition', '이 주문에는 선택한 쿠폰을 사용할 수 없습니다.');
  }
  return Math.min(coupon.discount, subtotal);
}

function snapshotItem(line, snapshot) {
  const p = snapshot?.data();
  if (!p) fail('failed-precondition', '판매가 종료된 상품이 있습니다.');
  const price = p.isSale === true && p.salePrice != null ? p.salePrice : p.price;
  if (!money(p.price) || !money(price) || price !== line.unitPrice) {
    fail('failed-precondition', '상품 가격이 변경되었습니다. 상품을 다시 확인해 주세요.');
  }
  const options = Array.isArray(p.options) ? p.options : [];
  if ((options.length > 0 && !options.includes(line.option)) ||
      (options.length === 0 && line.option !== null)) {
    fail('failed-precondition', '상품 옵션이 변경되었습니다. 상품을 다시 확인해 주세요.');
  }
  if (!documentId(p.sellerId)) fail('failed-precondition', '판매자가 연결되지 않은 상품입니다.');
  return { option: line.option, quantity: line.quantity, unitPrice: price, product: {
    id: line.productId, sellerId: p.sellerId, title: p.title ?? '', subTitle: p.subTitle ?? '',
    price: p.price, salePrice: p.salePrice ?? null, image: p.image ?? null, category: p.category ?? '',
  } };
}

function receipt(order) {
  return { orderId: order.id, totalAmount: order.totalAmount,
    itemCount: order.items.reduce((sum, line) => sum + line.quantity, 0) };
}

async function createOrder(db, uid, data) {
  const input = readCheckout(data);
  const fingerprint = digest(JSON.stringify(input));
  const id = digest(JSON.stringify([uid, input.requestId]));
  const orderRef = db.collection('orders').doc(id);
  const userRef = db.collection('users').doc(uid);
  const productIds = [...new Set(input.items.map((line) => line.productId))];
  const productRefs = productIds.map((productId) => db.collection('products').doc(productId));
  const couponRef = input.couponId && userRef.collection('coupons').doc(input.couponId);
  const date = new Date().toISOString();

  return db.runTransaction(async (tx) => {
    const existing = (await tx.get(orderRef)).data();
    if (existing) {
      if (existing.buyerId !== uid || existing.checkoutFingerprint !== fingerprint) {
        fail('already-exists', '이 요청으로 주문이 이미 처리되었습니다. 주문 내역을 확인해 주세요.');
      }
      return receipt(existing);
    }
    const [user, address, payment, ...products] = await tx.getAll(userRef,
      userRef.collection('addresses').doc(input.addressId),
      userRef.collection('paymentMethods').doc(input.paymentId), ...productRefs);
    if (!user.exists || !address.exists || !payment.exists) {
      fail('failed-precondition', '배송지와 데모 결제 수단을 다시 선택해 주세요.');
    }
    if ((user.get('role') ?? 'user') !== 'user') {
      fail('permission-denied', '구매자 계정으로 데모 주문을 진행해 주세요.');
    }
    const byId = new Map(products.map((doc) => [doc.id, doc]));
    const items = input.items.map((line) => snapshotItem(line, byId.get(line.productId)));
    const sellerId = items[0].product.sellerId;
    if (items.some(({product}) => product.sellerId !== sellerId)) {
      fail('failed-precondition', '판매자별로 상품을 나누어 주문해 주세요.');
    }
    if (sellerId === uid) fail('failed-precondition', '본인 상품은 주문할 수 없습니다.');
    const seller = await tx.get(db.collection('users').doc(sellerId));
    if (!sellerRole(seller.get('role'))) fail('failed-precondition', '판매자 정보가 확인되지 않은 상품입니다.');
    const couponDoc = couponRef && await tx.get(couponRef);
    if (couponDoc?.get('isUsed') === true ||
        (Array.isArray(user.get('usedCoupons')) && user.get('usedCoupons').includes(input.couponId))) {
      fail('failed-precondition', '이미 사용한 쿠폰입니다.');
    }
    if (input.couponId && !['c1', 'c2'].includes(input.couponId) && !couponDoc.exists) {
      fail('failed-precondition', '먼저 쿠폰 코드를 등록해 주세요.');
    }
    const quantityById = new Map();
    for (const line of items) {
      quantityById.set(line.product.id, (quantityById.get(line.product.id) ?? 0) + line.quantity);
    }
    for (const [productId, quantity] of quantityById) {
      const stock = byId.get(productId).get('stock');
      if (!money(stock) || stock < quantity) fail('failed-precondition', '재고가 부족한 상품이 있습니다.');
    }
    const subtotal = items.reduce((sum, line) => sum + line.unitPrice * line.quantity, 0);
    if (!money(subtotal)) fail('failed-precondition', '상품 가격을 확인할 수 없습니다.');
    const shippingFee = subtotal >= 50000 ? 0 : 3000;
    const coupon = coupons.get(input.couponId);
    const discountAmount = couponDiscount(coupon, items, subtotal);
    const balance = user.get('mileage') ?? 1500;
    if (!money(balance) || input.mileage > Math.min(balance, subtotal + shippingFee - discountAmount)) {
      fail('failed-precondition', '사용할 수 있는 마일리지가 변경되었습니다.');
    }
    const totalAmount = subtotal + shippingFee - discountAmount - input.mileage;
    if (!money(totalAmount) || totalAmount !== input.expectedTotal) {
      fail('failed-precondition', '주문 합계가 변경되었습니다. 금액을 다시 확인해 주세요.');
    }
    const { recipient, phone, addressLine } = address.data();
    if (![recipient, phone, addressLine].every((v) => typeof v === 'string' && v.trim() && v.length <= 300) ||
        typeof payment.get('label') !== 'string' || !payment.get('label').trim() || payment.get('label').length > 100) {
      fail('failed-precondition', '배송지와 데모 결제 수단 정보를 확인해 주세요.');
    }

    const order = {
      id, commerceVersion: 1, checkoutFingerprint: fingerprint,
      buyerId: uid, sellerId, items, subtotal, shippingFee, totalAmount, discountAmount,
      couponId: input.couponId, couponTitle: coupon?.title ?? null, mileageUsed: input.mileage,
      addressSummary: `${recipient} | ${phone}\n${addressLine}`, paymentMethodLabel: payment.get('label'),
      paymentMode: 'demo', paymentStatus: '결제완료', agreementAccepted: true,
      status: '결제완료', date, updatedAt: date,
      statusLogs: [{ status: '결제완료', date, actor: '시스템' }],
    };
    for (const [productId, quantity] of quantityById) {
      const product = byId.get(productId);
      tx.update(product.ref, { stock: product.get('stock') - quantity });
    }
    if (couponRef) tx.set(couponRef, { id: input.couponId, title: coupon.title,
      discountAmount: coupon.discount, minOrderAmount: coupon.minimum,
      allowedCategories: coupon.categories ?? [], allowedProductIds: coupon.products ?? [],
      isUsed: true, consumedBy: id }, { merge: true });
    tx.update(userRef, { mileage: balance - input.mileage });
    if (input.mileage > 0) writeMileage(tx, userRef, id, 'spend', '주문 사용', -input.mileage, date);
    tx.create(orderRef, order);
    return receipt(order);
  });
}

function writeMileage(tx, user, orderId, type, title, delta, date) {
  const id = `${orderId}_${type}`;
  tx.set(user.collection('mileageLogs').doc(id), { id, title, delta, date, description: orderId });
}

async function transitionOrder(db, uid, data) {
  const action = data?.action;
  const text = (v, max) => typeof v === 'string' && v.length <= max ? v.trim() : '';
  if (!documentId(data?.orderId) || !['requestCancel','cancel','prepare','ship','deliver'].includes(action)) {
    fail('invalid-argument', '주문 처리 정보를 확인해 주세요.');
  }
  const orderRef = db.collection('orders').doc(data.orderId);
  const date = new Date().toISOString();
  return db.runTransaction(async (tx) => {
    const [orderDoc, actorDoc] = await tx.getAll(orderRef, db.collection('users').doc(uid));
    const order = orderDoc.data();
    if (!order) fail('not-found', '주문을 찾을 수 없습니다.');
    const role = actorDoc.get('role');
    const buyer = order.buyerId === uid;
    const seller = role === 'admin' || (role === 'seller' && order.sellerId === uid);
    if (action === 'requestCancel' ? !buyer : !seller) fail('permission-denied', '이 주문을 처리할 권한이 없습니다.');
    const transitions = {
      requestCancel: { from: ['결제완료','배송준비'], to: '취소요청' },
      cancel: { from: ['결제완료','배송준비','취소요청'], to: '취소완료' },
      prepare: { from: ['결제완료'], to: '배송준비' },
      ship: { from: ['결제완료','배송준비'], to: '배송중' },
      deliver: { from: ['배송중'], to: '배송완료' },
    };
    const { from, to } = transitions[action];
    if (order.status === to) return { status: to };
    if (!from.includes(order.status) || order.status !== data.expectedStatus) {
      fail('failed-precondition', '주문 상태가 변경되었습니다. 목록을 새로고침해 주세요.');
    }
    const fields = {};
    if (action === 'ship') {
      const trackingNumber = text(data.trackingNumber, 100);
      if (!trackingNumber) fail('invalid-argument', '송장번호를 입력해 주세요.');
      Object.assign(fields, { trackingNumber, shippingMemo: text(data.shippingMemo, 500) || null, shippedAt: date });
    }
    if (action === 'requestCancel') fields.cancelReason = text(data.reason, 500) || null;
    if (action === 'cancel') {
      Object.assign(fields, { canceledAt: date, cancelReason: text(data.reason, 500) || order.cancelReason || '판매자 취소 처리' });
    }
    if (order.commerceVersion === 1 && ['cancel','deliver'].includes(action)) {
      await settleOrder(db, tx, order, action, date);
    }
    const actor = action === 'requestCancel' ? '구매자' : role === 'admin' ? '관리자' : '판매자';
    tx.update(orderRef, { ...fields, status: to, updatedAt: date,
      statusLogs: [...(Array.isArray(order.statusLogs) ? order.statusLogs : []), { status: to, date, actor }] });
    return { status: to };
  });
}

async function settleOrder(db, tx, order, action, date) {
  const userRef = db.collection('users').doc(order.buyerId);
  const quantities = new Map();
  if (action === 'cancel') {
    for (const line of order.items) quantities.set(line.product.id,
      (quantities.get(line.product.id) ?? 0) + line.quantity);
  }
  const couponRef = action === 'cancel' && order.couponId
    ? userRef.collection('coupons').doc(order.couponId) : null;
  const [user, ...products] = await tx.getAll(userRef, ...[...quantities.keys()].map((id) => db.collection('products').doc(id)));
  const coupon = couponRef && await tx.get(couponRef);
  const amount = action === 'deliver' ? 500 : order.mileageUsed;
  const balance = user.get('mileage') ?? 1500;
  if (user.exists && amount > 0) {
    if (!money(balance + amount)) fail('failed-precondition', '마일리지 정산 정보를 확인해 주세요.');
    tx.update(userRef, { mileage: balance + amount });
    writeMileage(tx, userRef, order.id, action, action === 'deliver' ? '배송완료 적립' : '취소 복원', amount, date);
  }
  for (const product of products) {
    if (product.exists && product.get('sellerId') === order.sellerId && money(product.get('stock'))) {
      const stock = product.get('stock') + quantities.get(product.id);
      if (!money(stock)) fail('failed-precondition', '재고 정보를 확인해 주세요.');
      tx.update(product.ref, { stock });
    }
  }
  if (coupon?.get('consumedBy') === order.id) tx.update(couponRef, { isUsed: false, consumedBy: null });
}

module.exports = { createOrder, transitionOrder, CommerceError };

// اختبارات قواعد الحماية على محاكي Firebase.
// التشغيل: cd rules_test && npm install && npm test
import { readFileSync } from 'node:fs';
import { test, before, after, beforeEach } from 'node:test';
import {
  initializeTestEnvironment, assertSucceeds, assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, setDoc, getDoc, getDocs, updateDoc, deleteDoc, deleteField, increment, writeBatch, serverTimestamp,
  collection, query, where, Timestamp,
} from 'firebase/firestore';

let env;
const PH = {
  rider: '+201000000001', driver: '+201000000002', driver2: '+201000000003', other: '+201000000004',
  motoDriver: '+201000000005', staff: '+201000000006', banned: '+201000000007',
};
const db = (uid) => env.authenticatedContext(uid, { phone_number: PH[uid] ?? '+201099999999' }).firestore();
const ago = (min) => Timestamp.fromMillis(Date.now() - min * 60000);
const later = (min) => Timestamp.fromMillis(Date.now() + min * 60000);

const spot = (name, lat, lng) => ({ name, lat, lng });
const FARES = {
  economy: { base: 10, perKm: 4, perMin: 0.5, min: 20 }, comfort: { base: 15, perKm: 5.5, perMin: 0.75, min: 30 },
  family: { base: 20, perKm: 7, perMin: 1, min: 40 }, moto: { base: 5, perKm: 2, perMin: 0.25, min: 10 },
};
// اقتصادي: 10 + 4×2.7 + 0.5×6.67 = 24.13 ← 24، والعمولة 2
const ride = (over = {}) => ({
  riderId: 'rider', riderName: 'راكب', riderPhone: PH.rider, riderScore: { sum: 0, count: 0 },
  pickup: spot('حي رجال الأعمال', 29.83325, 31.36169), dropoff: spot('العثيم مايو', 29.82767, 31.36997),
  vehicle: 'economy', distanceM: 2700, durationS: 400, price: 24, commission: 2,
  fare: FARES[over.vehicle] ?? FARES.economy, commissionPercent: 10, feeCarried: 0,
  status: 'searching', createdAt: serverTimestamp(), ...over,
});
const takeAs = (uid, status = 'accepted', over = {}) => ({
  status, driverId: uid, driverName: uid === 'driver' ? 'سواق' : 'سواق ٢', driverPhone: PH[uid],
  driverCar: 'فيرنا', driverColor: 'أبيض', driverPlate: '123', driverScore: { sum: 0, count: 0 },
  [status + 'At']: serverTimestamp(), ...over,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-mishwar',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});
after(() => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const d = ctx.firestore();
    await setDoc(doc(d, 'settings/pricing'), {
      ...FARES, commissionPercent: 10, debtLimit: 300, cancelFee: 10, referralDiscount: 15,
      area: { lat: 29.8319, lng: 31.36, radiusM: 6000 } });
    await setDoc(doc(d, 'users/admin'), { name: 'إدارة', phone: '', role: 'admin' });
    await setDoc(doc(d, 'users/staff'), { name: 'موظف', phone: PH.staff, role: 'staff' });
    await setDoc(doc(d, 'users/rider'), { name: 'راكب', phone: PH.rider, role: 'rider', inviteCode: 'ABC234' });
    await setDoc(doc(d, 'invites/ABC234'), { uid: 'rider' });
    const drv = (status) => ({ status, vehicle: 'car', carModel: 'فيرنا', plate: '123', online: false, ratingSum: 0, ratingCount: 0 });
    await setDoc(doc(d, 'users/driver'), { name: 'سواق', phone: PH.driver, role: 'driver', driver: drv('approved') });
    await setDoc(doc(d, 'users/driver2'), { name: 'سواق ٢', phone: PH.driver2, role: 'driver',
      driver: { ...drv('approved'), licenseExpiry: ago(60 * 24) } });
    await setDoc(doc(d, 'users/pending'), { name: 'جديد', phone: '', role: 'driver', driver: drv('pending') });
    await setDoc(doc(d, 'users/motoDriver'), { name: 'موتو', phone: PH.motoDriver, role: 'driver', driver: { ...drv('approved'), vehicle: 'moto' } });
    await setDoc(doc(d, 'coupons/MAYO10'), { type: 'percent', value: 10, maxDiscount: 15, maxUses: 100, used: 0, active: true, expiresAt: later(60 * 24) });
    await setDoc(doc(d, 'coupons/OLD20'), { type: 'fixed', value: 20, maxDiscount: 0, maxUses: 100, used: 0, active: true, expiresAt: ago(60) });
    await setDoc(doc(d, 'bans/' + PH.banned), { uid: 'x' });
  });
});

const seed = (path, data) => env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), path), data));
const seedRide = (data) => seed('rides/r1', data);

// ---------- التسجيل ----------
test('مستخدم جديد يسجل راكب ومعاه كود دعوته', async () => {
  const f = db('other');
  const b = writeBatch(f);
  b.set(doc(f, 'users/other'), { name: 'جديد', phone: PH.other, role: 'rider', inviteCode: 'XYZ789', createdAt: serverTimestamp() });
  b.set(doc(f, 'invites/XYZ789'), { uid: 'other' });
  await assertSucceeds(b.commit());
});
test('محدش يسجل نفسه أدمن أو موظف أو يحط لنفسه حقول من عنده', async () => {
  await assertFails(setDoc(doc(db('other'), 'users/other'), { name: 'x', phone: PH.other, role: 'admin' }));
  await assertFails(setDoc(doc(db('other'), 'users/other'), { name: 'x', phone: PH.other, role: 'staff' }));
  await assertFails(setDoc(doc(db('other'), 'users/other'), { name: 'x', phone: PH.other, role: 'rider', owedFee: -100 }));
  await assertFails(setDoc(doc(db('other'), 'users/other'), { name: 'x', phone: PH.other, role: 'rider', inviteCode: 'ABC234' }));
});
test('رقم موقوف مايقدرش يسجل تاني', async () => {
  await assertFails(setDoc(doc(db('banned'), 'users/banned'), { name: 'x', phone: PH.banned, role: 'rider' }));
});
test('سواق جديد لازم يبدأ "مستني الموافقة"', async () => {
  const d = (status) => ({ name: 'x', phone: PH.other, role: 'driver',
    driver: { status, vehicle: 'economy', carModel: 'x', color: 'أحمر', plate: '1', licenseExpiry: later(60 * 24 * 300),
      online: false, ratingSum: 0, ratingCount: 0 } });
  await assertFails(setDoc(doc(db('other'), 'users/other'), d('approved')));
  await assertSucceeds(setDoc(doc(db('other'), 'users/other'), d('pending')));
});
test('السواق ميقدرش يوافق على نفسه', async () => {
  await assertFails(updateDoc(doc(db('pending'), 'users/pending'), { 'driver.status': 'approved' }));
});
test('سواق مستني الموافقة ميقدرش يبقى متاح', async () => {
  await assertFails(updateDoc(doc(db('pending'), 'users/pending'), { 'driver.online': true }));
  await assertSucceeds(updateDoc(doc(db('driver'), 'users/driver'), { 'driver.online': true }));
});
test('السواق يجدد تاريخ رخصته لتاريخ جاي بس', async () => {
  await assertSucceeds(updateDoc(doc(db('driver2'), 'users/driver2'), { 'driver.licenseExpiry': later(60 * 24 * 365) }));
  await assertFails(updateDoc(doc(db('driver'), 'users/driver'), { 'driver.licenseExpiry': ago(10) }));
});
test('الأدمن يوافق على سواق', async () => {
  await assertSucceeds(updateDoc(doc(db('admin'), 'users/pending'), { 'driver.status': 'approved' }));
});
test('محدش يقرا بيانات حد تاني', async () => {
  await assertFails(getDoc(doc(db('rider'), 'users/driver')));
  await assertSucceeds(getDoc(doc(db('admin'), 'users/driver')));
  await assertSucceeds(getDoc(doc(db('staff'), 'users/driver')));
});

// ---------- الموظفين وسجل الإجراءات ----------
test('الموظف يقبل سواق ويوقف راكب، ومايلمسش الأسعار ولا التحصيل ولا الصلاحيات', async () => {
  await assertSucceeds(updateDoc(doc(db('staff'), 'users/pending'), { 'driver.status': 'approved' }));
  await assertSucceeds(updateDoc(doc(db('staff'), 'users/rider'), { suspended: true }));
  await assertFails(updateDoc(doc(db('staff'), 'users/rider'), { role: 'admin' }));
  await assertFails(updateDoc(doc(db('staff'), 'users/admin'), { suspended: true }));
  await assertFails(setDoc(doc(db('staff'), 'settings/pricing'), { cancelFee: 0 }));
  await assertFails(setDoc(doc(db('staff'), 'settlements/s1'), { driverId: 'driver', amount: 50 }));
});
test('سجل الإجراءات: بيتكتب باسم صاحبه ومايتعدلش، والمدير بس يقراه', async () => {
  const a = (by) => ({ by, byName: 'موظف', action: 'قبول سواق', target: 'x', at: serverTimestamp() });
  await assertSucceeds(setDoc(doc(db('staff'), 'audit/a1'), a('staff')));
  await assertFails(setDoc(doc(db('staff'), 'audit/a2'), a('admin')));
  await assertFails(setDoc(doc(db('rider'), 'audit/a3'), a('rider')));
  await assertFails(updateDoc(doc(db('admin'), 'audit/a1'), { action: 'x' }));
  await assertFails(getDoc(doc(db('staff'), 'audit/a1')));
  await assertSucceeds(getDoc(doc(db('admin'), 'audit/a1')));
});

// ---------- طلب رحلة ----------
test('الراكب يطلب رحلة بالسعر الصح', async () => {
  await assertSucceeds(setDoc(doc(db('rider'), 'rides/r1'), ride()));
});
test('الراكب ميقدرش يطلب بسعر من عنده أو تسعيرة من عنده', async () => {
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({ price: 5 })));
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({ fare: { base: 0, perKm: 0, perMin: 0, min: 1 }, price: 1, commission: 0 })));
});
test('سعر الموتو والعائلي وأقل سعر', async () => {
  await assertSucceeds(setDoc(doc(db('rider'), 'rides/r1'), ride({ vehicle: 'moto', price: 12, commission: 1 })));
  // عائلي: 20 + 7×2.7 + 1×6.67 = 45.57 ← 46
  await assertSucceeds(setDoc(doc(db('rider'), 'rides/r3'), ride({ vehicle: 'family', price: 46, commission: 5 })));
  await assertSucceeds(setDoc(doc(db('rider'), 'rides/r2'), ride({ dropoff: spot('قريب', 29.8335, 31.3618), distanceM: 200, durationS: 60, price: 20, commission: 2 })));
});
test('الراكب ميقدرش يكتب مسافة أقصر من الحقيقة علشان يدفع أقل', async () => {
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({ distanceM: 100, price: 20 })));
});
test('الراكب ميقدرش يكتب وقت قصير مش منطقي', async () => {
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({ durationS: 10, price: 21, commission: 2 })));
});
test('العمولة لازم تطابق النسبة', async () => {
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({ commission: 0 })));
});
test('فئة مش موجودة مرفوضة', async () => {
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({ vehicle: 'limo' })));
});
test('الراكب ميقدرش يطلب باسم حد تاني', async () => {
  await assertFails(setDoc(doc(db('other'), 'rides/r1'), ride()));
});
test('الطلب لازم يكون جوه نطاق الخدمة', async () => {
  // من التجمع الخامس: بعيد عن 15 مايو
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({
    pickup: spot('بعيد', 30.0, 31.47), distanceM: 22000, durationS: 1500, price: 111, commission: 11 })));
});
test('الراكب الموقوف مايطلبش', async () => {
  await seed('users/rider', { name: 'راكب', phone: PH.rider, role: 'rider', suspended: true });
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride()));
});
test('الراكب لازم ينقل تقييمه ورسومه القديمة للرحلة زي ماهي', async () => {
  await seed('users/rider', { name: 'راكب', phone: PH.rider, role: 'rider', owedFee: 10, riderStats: { sum: 9, count: 2 } });
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({ riderScore: { sum: 9, count: 2 } })));
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({ feeCarried: 10 })));
  await assertSucceeds(setDoc(doc(db('rider'), 'rides/r1'), ride({ feeCarried: 10, riderScore: { sum: 9, count: 2 } })));
});

// ---------- الحجز لميعاد ----------
test('الحجز لازم يكون بعد ربع ساعة على الأقل وقبل أسبوع', async () => {
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({ status: 'scheduled', scheduledAt: later(5) })));
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({ status: 'scheduled', scheduledAt: later(60 * 24 * 10) })));
  await assertSucceeds(setDoc(doc(db('rider'), 'rides/r1'), ride({ status: 'scheduled', scheduledAt: later(120) })));
});
test('السواق يأكد الحجز ويعتذر عنه، ويبدأ قبل الميعاد بساعة بس', async () => {
  await seedRide(ride({ status: 'scheduled', scheduledAt: later(120) }));
  await assertSucceeds(getDocs(query(collection(db('driver'), 'rides'), where('status', '==', 'scheduled'))));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), takeAs('driver', 'booked')));
  await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'accepted', acceptedAt: serverTimestamp() }));
  const drop = { status: 'scheduled', bookedAt: deleteField() };
  for (const k of ['driverId', 'driverName', 'driverPhone', 'driverCar', 'driverColor', 'driverPlate', 'driverScore']) drop[k] = deleteField();
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), drop));
  await seedRide(ride({ ...takeAs('driver', 'booked', { bookedAt: ago(60) }), scheduledAt: later(30) }));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'accepted', acceptedAt: serverTimestamp() }));
});
test('الحجز يتحول لطلب عادي لما ميعاده يقرّب بس', async () => {
  await seedRide(ride({ status: 'scheduled', scheduledAt: later(120) }));
  await assertFails(updateDoc(doc(db('rider'), 'rides/r1'), { status: 'searching' }));
  await seedRide(ride({ status: 'scheduled', scheduledAt: later(10) }));
  await assertSucceeds(updateDoc(doc(db('rider'), 'rides/r1'), { status: 'searching' }));
});

// ---------- الكوبونات ----------
async function rideWithCoupon(code, discount, uid = 'rider', id = 'r1') {
  const f = db(uid);
  const b = writeBatch(f);
  b.set(doc(f, 'rides/' + id), ride({ riderId: uid, promo: { kind: 'coupon', code }, discount }));
  b.set(doc(f, `couponUses/${code}_${uid}`), { uid, code, rideId: id });
  b.update(doc(f, 'coupons/' + code), { used: increment(1) });
  return b.commit();
}
test('الكوبون: الخصم الصح، ومرة واحدة لكل راكب', async () => {
  await assertFails(rideWithCoupon('MAYO10', 10)); // 10% من 24 = 2 مش 10
  await assertSucceeds(rideWithCoupon('MAYO10', 2));
  await assertFails(rideWithCoupon('MAYO10', 2, 'rider', 'r2'));
});
test('كوبون منتهي أو موقوف مرفوض', async () => {
  await assertFails(rideWithCoupon('OLD20', 20));
});
test('محدش يزوّد عداد كوبون من غير استخدام حقيقي، والأدمن بس يعمل كوبون', async () => {
  await assertFails(updateDoc(doc(db('rider'), 'coupons/MAYO10'), { used: increment(1) }));
  await assertFails(updateDoc(doc(db('rider'), 'coupons/MAYO10'), { used: 0 }));
  await assertFails(setDoc(doc(db('staff'), 'coupons/FREE'), { type: 'fixed', value: 500, used: 0 }));
  await assertSucceeds(setDoc(doc(db('admin'), 'coupons/EID50'), { type: 'fixed', value: 15, maxDiscount: 0, maxUses: 50, used: 0, active: true, expiresAt: later(600) }));
});

// ---------- دعوة الأصحاب ----------
async function signUpWithCode(code, inviter = 'rider') {
  const f = db('other');
  const b = writeBatch(f);
  b.set(doc(f, 'users/other'), { name: 'جديد', phone: PH.other, role: 'rider', createdAt: serverTimestamp() });
  b.set(doc(f, 'referrals/other'), { inviter, code, inviteeUsed: false, inviterUsed: false, createdAt: serverTimestamp() });
  return b.commit();
}
async function rideWithReferral(uid, side) {
  const f = db(uid);
  const b = writeBatch(f);
  const id = 'ref-' + uid;
  b.set(doc(f, 'rides/' + id), ride({ riderId: uid, promo: { kind: 'ref', id: 'other', side }, discount: 15 }));
  b.update(doc(f, 'referrals/other'), { [side + 'Used']: true, [side + 'Ride']: id });
  return b.commit();
}
test('الدعوة: بكود حقيقي ومع حساب جديد بس', async () => {
  await assertFails(signUpWithCode('ABC234', 'driver')); // الكود مش بتاع السواق
  await assertSucceeds(signUpWithCode('ABC234'));
  await assertFails(setDoc(doc(db('driver'), 'referrals/driver'), { inviter: 'rider', code: 'ABC234', inviteeUsed: false, inviterUsed: false, createdAt: serverTimestamp() }));
});
test('الدعوة: الجديد ياخد خصمه مرة، وبعده اللي دعاه', async () => {
  await assertSucceeds(signUpWithCode('ABC234'));
  await assertFails(rideWithReferral('rider', 'inviter')); // لسه صاحبه ماستخدمش خصمه
  await assertSucceeds(rideWithReferral('other', 'invitee'));
  await assertSucceeds(rideWithReferral('rider', 'inviter'));
  await assertFails(rideWithReferral('rider', 'inviter'));
});

// ---------- السواق ----------
test('سواق مقبول يشوف الطلب ويقبله', async () => {
  await seedRide(ride());
  await assertSucceeds(getDoc(doc(db('driver'), 'rides/r1')));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), takeAs('driver')));
});
test('السواق ميقدرش يكتب تقييم أعلى من تقييمه أو اسم حد تاني', async () => {
  await seedRide(ride());
  await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), takeAs('driver', 'accepted', { driverScore: { sum: 50, count: 10 } })));
  await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), takeAs('driver', 'accepted', { driverName: 'حد تاني' })));
});
test('سواق رخصته منتهية مايقبلش طلبات', async () => {
  await seedRide(ride());
  await assertFails(updateDoc(doc(db('driver2'), 'rides/r1'), takeAs('driver2')));
});
test('سواق الموتو ميقدرش ياخد طلب عربية', async () => {
  await seedRide(ride());
  await assertFails(updateDoc(doc(db('motoDriver'), 'rides/r1'), {
    ...takeAs('driver'), driverId: 'motoDriver', driverName: 'موتو', driverPhone: PH.motoDriver }));
});
test('سواق مستني الموافقة ميشوفش الطلبات', async () => {
  await seedRide(ride());
  await assertFails(getDoc(doc(db('pending'), 'rides/r1')));
});
test('سواق تاني ميقدرش ياخد رحلة اتقبلت', async () => {
  await seedRide(ride({ status: 'accepted', driverId: 'driver' }));
  await assertFails(updateDoc(doc(db('motoDriver'), 'rides/r1'), { status: 'accepted', driverId: 'motoDriver' }));
  await assertFails(getDoc(doc(db('motoDriver'), 'rides/r1')));
});
test('السواق يمشي الخطوات بالترتيب، وينهي بالسعر النهائي الصح', async () => {
  await seedRide(ride({ status: 'accepted', driverId: 'driver', acceptedAt: ago(5) }));
  await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'completed', completedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'arrived', arrivedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'ongoing', ongoingAt: serverTimestamp() }));
  await seedRide(ride({ status: 'ongoing', driverId: 'driver', ongoingAt: ago(10) }));
  const done = (over) => ({ status: 'completed', completedAt: serverTimestamp(), finalDistanceM: 2700,
    finalDurationS: 600, finalPrice: 26, finalCommission: 3, ...over });
  // من غير السعر النهائي مرفوض
  await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'completed', completedAt: serverTimestamp() }));
  // سعر أعلى من الحساب، أو وقت أطول من اللي فات
  await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), done({ finalPrice: 30 })));
  await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), done({ finalDurationS: 3600, finalPrice: 36, finalCommission: 4 })));
  // 10 + 4×2.7 + 0.5×10 = 25.8 ← 26
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), done()));
});
test('السعر النهائي مايزيدش عن مرة ونص المتوقع', async () => {
  await seedRide(ride({ status: 'ongoing', driverId: 'driver', ongoingAt: ago(30) }));
  // 10 + 4×7 + 0.5×30 = 53، والحد 36
  await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'completed', completedAt: serverTimestamp(),
    finalDistanceM: 7000, finalDurationS: 1800, finalPrice: 53, finalCommission: 5 }));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'completed', completedAt: serverTimestamp(),
    finalDistanceM: 7000, finalDurationS: 1800, finalPrice: 36, finalCommission: 4 }));
});
test('رحلة قديمة من غير تسعيرة محفوظة تخلص عادي', async () => {
  const old = ride({ status: 'ongoing', driverId: 'driver', ongoingAt: ago(10) });
  delete old.fare;
  await seedRide(old);
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'completed', completedAt: serverTimestamp() }));
});
test('السواق ميقدرش يغيّر السعر', async () => {
  await seedRide(ride({ status: 'ongoing', driverId: 'driver' }));
  await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), { price: 100 }));
});
test('السواق يبعت مكانه', async () => {
  await seedRide(ride({ status: 'accepted', driverId: 'driver' }));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), { driverLat: 29.86, driverLng: 31.38 }));
});

// ---------- الإلغاء ورسومه ----------
const cancel = (by, fee) => ({ status: 'cancelled', cancelledAt: serverTimestamp(), cancelledBy: by, ...(fee ? { cancelFee: fee } : {}) });
async function cancelWithFee(uid, by) {
  const f = db(uid);
  const b = writeBatch(f);
  b.update(doc(f, 'rides/r1'), cancel(by, 10));
  b.update(doc(f, 'users/rider'), { owedFee: increment(10), feeRide: 'r1' });
  return b.commit();
}
test('الراكب يلغي ببلاش في أول دقيقتين بعد القبول', async () => {
  await seedRide(ride({ status: 'accepted', driverId: 'driver', acceptedAt: ago(1) }));
  await assertSucceeds(updateDoc(doc(db('rider'), 'rides/r1'), cancel('rider')));
});
test('بعد الدقيقتين الإلغاء برسوم، ولازم تتسجل عليه', async () => {
  await seedRide(ride({ status: 'accepted', driverId: 'driver', acceptedAt: ago(5) }));
  await assertFails(updateDoc(doc(db('rider'), 'rides/r1'), cancel('rider')));
  await assertFails(updateDoc(doc(db('rider'), 'rides/r1'), cancel('rider', 10)));
  await assertSucceeds(cancelWithFee('rider', 'rider'));
});
test('الراكب مايلغيش بعد الركوب', async () => {
  await seedRide(ride({ status: 'ongoing', driverId: 'driver' }));
  await assertFails(updateDoc(doc(db('rider'), 'rides/r1'), cancel('rider')));
});
test('السواق يلغي لعدم الحضور بعد 5 دقايق انتظار بس، والرسوم على الراكب', async () => {
  await seedRide(ride({ status: 'arrived', driverId: 'driver', arrivedAt: ago(2) }));
  await assertFails(cancelWithFee('driver', 'driver'));
  await seedRide(ride({ status: 'arrived', driverId: 'driver', arrivedAt: ago(6) }));
  await assertSucceeds(cancelWithFee('driver', 'driver'));
});
test('محدش يمسح رسومه بنفسه، والسواق بيمسحها وهو بيحصّلها', async () => {
  await seed('users/rider', { name: 'راكب', phone: PH.rider, role: 'rider', owedFee: 10 });
  await assertFails(updateDoc(doc(db('rider'), 'users/rider'), { owedFee: 0 }));
  await seedRide(ride({ status: 'ongoing', driverId: 'driver', ongoingAt: ago(10), feeCarried: 10 }));
  const done = { status: 'completed', completedAt: serverTimestamp(), finalDistanceM: 2700, finalDurationS: 600, finalPrice: 26, finalCommission: 3 };
  await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), done));
  const f = db('driver');
  const b = writeBatch(f);
  b.update(doc(f, 'rides/r1'), done);
  b.update(doc(f, 'users/rider'), { owedFee: increment(-10), feeRide: 'r1' });
  await assertSucceeds(b.commit());
});

// ---------- التقييم في الاتجاهين ----------
test('الراكب يقيّم مرة واحدة بس', async () => {
  await seedRide(ride({ status: 'completed', driverId: 'driver' }));
  await assertFails(updateDoc(doc(db('rider'), 'rides/r1'), { riderRating: 9 }));
  await assertSucceeds(updateDoc(doc(db('rider'), 'rides/r1'), { riderRating: 5 }));
  await assertFails(updateDoc(doc(db('rider'), 'rides/r1'), { riderRating: 4 }));
});
test('تقييم السواق بيتسجل مع رحلة حقيقية بس، وبنفس النجوم', async () => {
  await assertFails(updateDoc(doc(db('rider'), 'users/driver'), { 'driver.ratingSum': increment(5), 'driver.ratingCount': increment(1) }));
  await seedRide(ride({ status: 'completed', driverId: 'driver' }));
  const rate = (stars, sum) => {
    const f = db('rider');
    const b = writeBatch(f);
    b.update(doc(f, 'rides/r1'), { riderRating: stars });
    b.update(doc(f, 'users/driver'), { 'driver.ratingSum': increment(sum), 'driver.ratingCount': increment(1), 'driver.lastRatedRide': 'r1' });
    return b.commit();
  };
  await assertFails(rate(1, 5));
  await assertSucceeds(rate(4, 4));
  await assertFails(rate(4, 4));
});
test('السواق يقيّم الراكب مرة واحدة', async () => {
  await seedRide(ride({ status: 'completed', driverId: 'driver' }));
  const rate = (uid) => {
    const f = db(uid);
    const b = writeBatch(f);
    b.update(doc(f, 'rides/r1'), { ratedRider: 3 });
    b.update(doc(f, 'users/rider'), { 'riderStats.sum': increment(3), 'riderStats.count': increment(1), 'riderStats.lastRide': 'r1' });
    return b.commit();
  };
  await assertFails(rate('driver2'));
  await assertSucceeds(rate('driver'));
  await assertFails(rate('driver'));
});

// ---------- الأسعار ----------
test('الأدمن بس يغيّر الأسعار', async () => {
  await assertFails(setDoc(doc(db('driver'), 'settings/pricing'), { car: { base: 99, perKm: 99, min: 99 } }));
  await assertSucceeds(setDoc(doc(db('admin'), 'settings/pricing'), { economy: { base: 12, perKm: 6, perMin: 1, min: 25 }, commissionPercent: 10 }));
});

// ---------- الأماكن المحفوظة وحذف الحساب ----------
test('الراكب يحفظ البيت والشغل بس', async () => {
  await assertSucceeds(updateDoc(doc(db('rider'), 'users/rider'), { 'saved.home': spot('البيت', 29.83, 31.36) }));
  await assertFails(updateDoc(doc(db('rider'), 'users/rider'), { 'saved.x': spot('x', 29.83, 31.36) }));
  await assertFails(updateDoc(doc(db('rider'), 'users/rider'), { role: 'admin' }));
  await assertFails(updateDoc(doc(db('rider'), 'users/rider'), { suspended: false }));
});
test('المستخدم يحذف حسابه، ومش حساب حد تاني', async () => {
  await assertFails(deleteDoc(doc(db('rider'), 'users/driver')));
  await assertSucceeds(deleteDoc(doc(db('rider'), 'users/rider')));
});

// ---------- البلاغات ----------
const report = (over = {}) => ({ type: 'sos', byUid: 'rider', byName: 'راكب', byPhone: PH.rider, rideId: 'r1', text: 'استغاثة', lat: 29.83, lng: 31.36, open: true, ...over });
test('الراكب يبعت استغاثة باسمه بس', async () => {
  await assertSucceeds(setDoc(doc(db('rider'), 'reports/a'), report()));
  await assertFails(setDoc(doc(db('rider'), 'reports/b'), report({ byUid: 'driver' })));
  await assertFails(setDoc(doc(db('rider'), 'reports/c'), report({ type: 'hack' })));
});
test('الإدارة بس تقفل البلاغ، ومحدش يشوف بلاغ غيره', async () => {
  await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'reports/a'), report()));
  await assertFails(getDoc(doc(db('driver'), 'reports/a')));
  await assertSucceeds(getDoc(doc(db('rider'), 'reports/a')));
  await assertFails(updateDoc(doc(db('rider'), 'reports/a'), { open: false }));
  await assertSucceeds(updateDoc(doc(db('staff'), 'reports/a'), { open: false }));
});

// ---------- تحصيل العمولة ----------
test('الإدارة بس تسجل تحصيل، والسواق يشوف تحصيلاته بس', async () => {
  await assertFails(setDoc(doc(db('driver'), 'settlements/s1'), { driverId: 'driver', amount: 500 }));
  await assertSucceeds(setDoc(doc(db('admin'), 'settlements/s1'), { driverId: 'driver', amount: 50 }));
  await assertSucceeds(getDoc(doc(db('driver'), 'settlements/s1')));
  await assertFails(getDoc(doc(db('driver2'), 'settlements/s1')));
  await assertFails(updateDoc(doc(db('admin'), 'settlements/s1'), { amount: 5 }));
});

// ---------- الشات ----------
const msg = (from, text = 'أنا مستني تحت') => ({ from, text, at: serverTimestamp() });
test('الراكب والسواق بس يتكلموا أثناء الرحلة', async () => {
  await seedRide(ride({ status: 'accepted', driverId: 'driver' }));
  await assertSucceeds(setDoc(doc(db('rider'), 'rides/r1/messages/m1'), msg('rider')));
  await assertSucceeds(setDoc(doc(db('driver'), 'rides/r1/messages/m2'), msg('driver', 'قدامي 5 دقايق')));
  await assertSucceeds(getDocs(collection(db('rider'), 'rides/r1/messages')));
  await assertFails(getDocs(collection(db('driver2'), 'rides/r1/messages')));
  await assertFails(setDoc(doc(db('driver2'), 'rides/r1/messages/m3'), msg('driver2')));
});
test('محدش يبعت باسم حد تاني ولا يعدّل رسالة', async () => {
  await seedRide(ride({ status: 'ongoing', driverId: 'driver' }));
  await assertFails(setDoc(doc(db('rider'), 'rides/r1/messages/m1'), msg('driver')));
  await assertSucceeds(setDoc(doc(db('rider'), 'rides/r1/messages/m1'), msg('rider')));
  await assertFails(updateDoc(doc(db('rider'), 'rides/r1/messages/m1'), { text: 'تعديل' }));
});
test('الشات بيقفل بعد ما الرحلة تخلص', async () => {
  await seedRide(ride({ status: 'completed', driverId: 'driver' }));
  await assertFails(setDoc(doc(db('rider'), 'rides/r1/messages/m1'), msg('rider')));
});

// ---------- لينك المتابعة ----------
const TOKEN = 'AbCdEfGhJkMnPqRsTuVwXyZ2';
const share = (over = {}) => ({ rideId: 'r1', riderName: 'راكب', driverName: 'سواق', car: 'فيرنا', plate: '123',
  status: 'accepted', pickup: spot('أ', 29.83, 31.36), dropoff: spot('ب', 29.82, 31.37), ...over });
async function riderShares(uid = 'rider', token = TOKEN) {
  const f = db(uid);
  const b = writeBatch(f);
  b.set(doc(f, 'shares/' + token), share());
  b.update(doc(f, 'rides/r1'), { shareToken: token });
  return b.commit();
}
test('الراكب يشارك رحلته، وأي حد معاه الرمز يقراها من غير تسجيل', async () => {
  await seedRide(ride({ status: 'accepted', driverId: 'driver' }));
  await assertSucceeds(riderShares());
  await assertSucceeds(getDoc(doc(env.unauthenticatedContext().firestore(), 'shares/' + TOKEN)));
  await assertFails(getDocs(collection(env.unauthenticatedContext().firestore(), 'shares')));
});
test('محدش يشارك رحلة مش بتاعته', async () => {
  await seedRide(ride({ status: 'accepted', driverId: 'driver' }));
  await assertFails(riderShares('driver2'));
});
test('السواق يحدّث مكانه في اللينك، وحد غريب لأ', async () => {
  await seedRide(ride({ status: 'ongoing', driverId: 'driver', shareToken: TOKEN }));
  await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'shares/' + TOKEN), share({ status: 'ongoing' })));
  const f = db('driver');
  const b = writeBatch(f);
  b.update(doc(f, 'rides/r1'), { driverLat: 29.831, driverLng: 31.365 });
  b.update(doc(f, 'shares/' + TOKEN), { driverLat: 29.831, driverLng: 31.365 });
  await assertSucceeds(b.commit());
  await assertFails(updateDoc(doc(db('driver2'), 'shares/' + TOKEN), { driverLat: 1, driverLng: 1 }));
  await assertFails(updateDoc(doc(db('driver'), 'shares/' + TOKEN), { status: 'completed' }));
});

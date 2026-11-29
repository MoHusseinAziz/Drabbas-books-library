// اختبارات قواعد الحماية على محاكي Firebase.
// التشغيل: cd rules_test && npm install && npm test
import { readFileSync } from 'node:fs';
import { test, before, after, beforeEach } from 'node:test';
import {
  initializeTestEnvironment, assertSucceeds, assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, setDoc, getDoc, updateDoc, increment,
} from 'firebase/firestore';

let env;
const PH = { rider: '+201000000001', driver: '+201000000002', driver2: '+201000000003', other: '+201000000004' };
const db = (uid) => env.authenticatedContext(uid, { phone_number: PH[uid] ?? '+201099999999' }).firestore();

const spot = (name, lat, lng) => ({ name, lat, lng });
const ride = (over = {}) => ({
  riderId: 'rider', riderName: 'راكب', riderPhone: PH.rider, vehicle: 'car',
  pickup: spot('حي رجال الأعمال', 29.83325, 31.36169), dropoff: spot('العثيم مايو', 29.82767, 31.36997),
  distanceM: 2700, durationS: 400, price: 24, status: 'searching', ...over,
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
    await setDoc(doc(d, 'settings/pricing'), { car: { base: 10, perKm: 5, min: 20 }, moto: { base: 5, perKm: 2.5, min: 10 }, commissionPercent: 10 });
    await setDoc(doc(d, 'users/admin'), { name: 'إدارة', phone: '', role: 'admin' });
    await setDoc(doc(d, 'users/rider'), { name: 'راكب', phone: PH.rider, role: 'rider' });
    const drv = (status) => ({ status, vehicle: 'car', carModel: 'فيرنا', plate: '123', online: false, ratingSum: 0, ratingCount: 0 });
    await setDoc(doc(d, 'users/driver'), { name: 'سواق', phone: PH.driver, role: 'driver', driver: drv('approved') });
    await setDoc(doc(d, 'users/driver2'), { name: 'سواق ٢', phone: PH.driver2, role: 'driver', driver: drv('approved') });
    await setDoc(doc(d, 'users/pending'), { name: 'جديد', phone: '', role: 'driver', driver: drv('pending') });
  });
});

const seedRide = (data) => env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'rides/r1'), data));

// ---------- التسجيل ----------
test('مستخدم جديد يسجل راكب', async () => {
  await assertSucceeds(setDoc(doc(db('other'), 'users/other'), { name: 'جديد', phone: PH.other, role: 'rider' }));
});
test('محدش يسجل نفسه أدمن', async () => {
  await assertFails(setDoc(doc(db('other'), 'users/other'), { name: 'x', phone: PH.other, role: 'admin' }));
});
test('سواق جديد لازم يبدأ "مستني الموافقة"', async () => {
  const d = (status) => ({ name: 'x', phone: PH.other, role: 'driver',
    driver: { status, vehicle: 'car', carModel: 'x', plate: '1', online: false, ratingSum: 0, ratingCount: 0 } });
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
test('الأدمن يوافق على سواق', async () => {
  await assertSucceeds(updateDoc(doc(db('admin'), 'users/pending'), { 'driver.status': 'approved' }));
});
test('محدش يقرا بيانات حد تاني', async () => {
  await assertFails(getDoc(doc(db('rider'), 'users/driver')));
  await assertSucceeds(getDoc(doc(db('admin'), 'users/driver')));
});

// ---------- طلب رحلة ----------
test('الراكب يطلب رحلة بالسعر الصح', async () => {
  await assertSucceeds(setDoc(doc(db('rider'), 'rides/r1'), ride()));
});
test('الراكب ميقدرش يطلب بسعر من عنده', async () => {
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({ price: 5 })));
});
test('سعر الموتو بالكيلو وأقل سعر', async () => {
  await assertSucceeds(setDoc(doc(db('rider'), 'rides/r1'), ride({ vehicle: 'moto', price: 12 })));
  await assertSucceeds(setDoc(doc(db('rider'), 'rides/r2'), ride({ dropoff: spot('قريب', 29.8335, 31.3618), distanceM: 200, price: 20 })));
});
test('الراكب ميقدرش يكتب مسافة أقصر من الحقيقة علشان يدفع أقل', async () => {
  await assertFails(setDoc(doc(db('rider'), 'rides/r1'), ride({ distanceM: 100, price: 20 })));
});
test('الراكب ميقدرش يطلب باسم حد تاني', async () => {
  await assertFails(setDoc(doc(db('other'), 'rides/r1'), ride()));
});

// ---------- السواق ----------
test('سواق مقبول يشوف الطلب ويقبله', async () => {
  await seedRide(ride());
  await assertSucceeds(getDoc(doc(db('driver'), 'rides/r1')));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), {
    status: 'accepted', driverId: 'driver', driverName: 'سواق', driverPhone: PH.driver, driverCar: 'فيرنا', driverPlate: '123',
  }));
});
test('سواق مستني الموافقة ميشوفش الطلبات', async () => {
  await seedRide(ride());
  await assertFails(getDoc(doc(db('pending'), 'rides/r1')));
});
test('سواق تاني ميقدرش ياخد رحلة اتقبلت', async () => {
  await seedRide(ride({ status: 'accepted', driverId: 'driver' }));
  await assertFails(updateDoc(doc(db('driver2'), 'rides/r1'), { status: 'accepted', driverId: 'driver2' }));
  await assertFails(getDoc(doc(db('driver2'), 'rides/r1')));
});
test('السواق يمشي الخطوات بالترتيب بس', async () => {
  await seedRide(ride({ status: 'accepted', driverId: 'driver' }));
  await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'completed' }));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'arrived' }));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'ongoing' }));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), { status: 'completed' }));
});
test('السواق ميقدرش يغيّر السعر', async () => {
  await seedRide(ride({ status: 'ongoing', driverId: 'driver' }));
  await assertFails(updateDoc(doc(db('driver'), 'rides/r1'), { price: 100 }));
});
test('السواق يبعت مكانه', async () => {
  await seedRide(ride({ status: 'accepted', driverId: 'driver' }));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), { driverLat: 29.86, driverLng: 31.38 }));
});

// ---------- الراكب أثناء وبعد الرحلة ----------
test('الراكب يلغي قبل الركوب ومش بعده', async () => {
  await seedRide(ride({ status: 'accepted', driverId: 'driver' }));
  await assertSucceeds(updateDoc(doc(db('rider'), 'rides/r1'), { status: 'cancelled' }));
  await seedRide(ride({ status: 'ongoing', driverId: 'driver' }));
  await assertFails(updateDoc(doc(db('rider'), 'rides/r1'), { status: 'cancelled' }));
});
test('الراكب يقيّم مرة واحدة بس', async () => {
  await seedRide(ride({ status: 'completed', driverId: 'driver' }));
  await assertFails(updateDoc(doc(db('rider'), 'rides/r1'), { riderRating: 9 }));
  await assertSucceeds(updateDoc(doc(db('rider'), 'rides/r1'), { riderRating: 5 }));
  await assertFails(updateDoc(doc(db('rider'), 'rides/r1'), { riderRating: 4 }));
});
test('تقييم السواق بيزيد من 1 لـ 5 بس', async () => {
  await assertSucceeds(updateDoc(doc(db('rider'), 'users/driver'), { 'driver.ratingSum': increment(5), 'driver.ratingCount': increment(1) }));
  await assertFails(updateDoc(doc(db('rider'), 'users/driver'), { 'driver.ratingSum': increment(50), 'driver.ratingCount': increment(1) }));
});

// ---------- الأسعار ----------
test('الأدمن بس يغيّر الأسعار', async () => {
  await assertFails(setDoc(doc(db('driver'), 'settings/pricing'), { car: { base: 99, perKm: 99, min: 99 } }));
  await assertSucceeds(setDoc(doc(db('admin'), 'settings/pricing'), { car: { base: 12, perKm: 6, min: 25 }, moto: { base: 5, perKm: 2.5, min: 10 }, commissionPercent: 10 }));
});

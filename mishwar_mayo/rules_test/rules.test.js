// اختبارات قواعد الحماية على محاكي Firebase.
// التشغيل: cd rules_test && npm install && npm test
import { readFileSync } from 'node:fs';
import { test, before, after, beforeEach } from 'node:test';
import {
  initializeTestEnvironment, assertSucceeds, assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, setDoc, getDoc, getDocs, updateDoc, deleteDoc, increment, writeBatch, serverTimestamp, collection,
} from 'firebase/firestore';

let env;
const PH = { rider: '+201000000001', driver: '+201000000002', driver2: '+201000000003', other: '+201000000004', motoDriver: '+201000000005' };
const db = (uid) => env.authenticatedContext(uid, { phone_number: PH[uid] ?? '+201099999999' }).firestore();

const spot = (name, lat, lng) => ({ name, lat, lng });
const ride = (over = {}) => ({
  riderId: 'rider', riderName: 'راكب', riderPhone: PH.rider,
  pickup: spot('حي رجال الأعمال', 29.83325, 31.36169), dropoff: spot('العثيم مايو', 29.82767, 31.36997),
  vehicle: 'economy', distanceM: 2700, durationS: 400, price: 24, commission: 2, status: 'searching', ...over,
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
      economy: { base: 10, perKm: 4, perMin: 0.5, min: 20 }, comfort: { base: 15, perKm: 5.5, perMin: 0.75, min: 30 },
      family: { base: 20, perKm: 7, perMin: 1, min: 40 }, moto: { base: 5, perKm: 2, perMin: 0.25, min: 10 },
      commissionPercent: 10, debtLimit: 300 });
    await setDoc(doc(d, 'users/admin'), { name: 'إدارة', phone: '', role: 'admin' });
    await setDoc(doc(d, 'users/rider'), { name: 'راكب', phone: PH.rider, role: 'rider' });
    const drv = (status) => ({ status, vehicle: 'car', carModel: 'فيرنا', plate: '123', online: false, ratingSum: 0, ratingCount: 0 });
    await setDoc(doc(d, 'users/driver'), { name: 'سواق', phone: PH.driver, role: 'driver', driver: drv('approved') });
    await setDoc(doc(d, 'users/driver2'), { name: 'سواق ٢', phone: PH.driver2, role: 'driver', driver: drv('approved') });
    await setDoc(doc(d, 'users/pending'), { name: 'جديد', phone: '', role: 'driver', driver: drv('pending') });
    await setDoc(doc(d, 'users/motoDriver'), { name: 'موتو', phone: PH.motoDriver, role: 'driver', driver: { ...drv('approved'), vehicle: 'moto' } });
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
    driver: { status, vehicle: 'economy', carModel: 'x', plate: '1', online: false, ratingSum: 0, ratingCount: 0 } });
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

// ---------- السواق ----------
test('سواق مقبول يشوف الطلب ويقبله', async () => {
  await seedRide(ride());
  await assertSucceeds(getDoc(doc(db('driver'), 'rides/r1')));
  await assertSucceeds(updateDoc(doc(db('driver'), 'rides/r1'), {
    status: 'accepted', driverId: 'driver', driverName: 'سواق', driverPhone: PH.driver, driverCar: 'فيرنا', driverPlate: '123',
  }));
});
test('سواق الموتو ميقدرش ياخد طلب عربية', async () => {
  await seedRide(ride());
  await assertFails(updateDoc(doc(db('motoDriver'), 'rides/r1'), {
    status: 'accepted', driverId: 'motoDriver', driverName: 'موتو', driverPhone: PH.motoDriver, driverCar: 'x', driverPlate: '1',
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
  await assertSucceeds(setDoc(doc(db('admin'), 'settings/pricing'), { economy: { base: 12, perKm: 6, perMin: 1, min: 25 }, commissionPercent: 10 }));
});

// ---------- الأماكن المحفوظة وحذف الحساب ----------
test('الراكب يحفظ البيت والشغل بس', async () => {
  await assertSucceeds(updateDoc(doc(db('rider'), 'users/rider'), { 'saved.home': spot('البيت', 29.83, 31.36) }));
  await assertFails(updateDoc(doc(db('rider'), 'users/rider'), { 'saved.x': spot('x', 29.83, 31.36) }));
  await assertFails(updateDoc(doc(db('rider'), 'users/rider'), { role: 'admin' }));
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
  await assertSucceeds(updateDoc(doc(db('admin'), 'reports/a'), { open: false }));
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

import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/pricing.dart';
import '../../data/repo.dart';
import '../common/brand.dart';
import '../common/theme.dart';

/// أول مرة يدخل: يكتب اسمه ويختار هو راكب ولا سواق.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});
  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _name = TextEditingController();
  final _car = TextEditingController();
  final _color = TextEditingController();
  final _plate = TextEditingController();
  final _friend = TextEditingController();
  bool _isDriver = false;
  Vehicle _vehicle = Vehicle.economy;
  DateTime? _license;
  bool _busy = false;

  Future<void> _pickLicense() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _license ?? now.add(const Duration(days: 365)),
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365 * 12)),
      helpText: t('الرخصة بتنتهي إمتى؟', 'License expiry date'),
    );
    if (d != null) setState(() => _license = d);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 3) {
      showMsg(context, t('اكتب اسمك', 'Enter your name'));
      return;
    }
    if (_isDriver &&
        (_car.text.trim().isEmpty || _color.text.trim().isEmpty || _plate.text.trim().isEmpty || _license == null)) {
      showMsg(context, t('كمّل بيانات المركبة وتاريخ انتهاء الرخصة', 'Complete the vehicle details and license date'));
      return;
    }
    setState(() => _busy = true);
    final friend = _friend.text.trim().isEmpty ? null : _friend.text.trim();
    try {
      if (_isDriver) {
        await Repo.instance.createDriver(
          name: name,
          vehicle: _vehicle,
          carModel: _car.text.trim(),
          color: _color.text.trim(),
          plate: _plate.text.trim(),
          licenseExpiry: _license!,
          friendCode: friend,
        );
      } else {
        await Repo.instance.createRider(name, friendCode: friend);
      }
    } on StateError catch (e) {
      if (mounted) showMsg(context, e.message);
    } catch (_) {
      if (mounted) showMsg(context, t('محصلش حفظ، اتأكد من النت وجرّب تاني', 'Could not save. Check your connection and try again'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _roleCard({required bool driver}) {
    final s = Theme.of(context).colorScheme;
    final sel = _isDriver == driver;
    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: sel ? qafMidnight : s.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: sel ? qafMidnight : s.surfaceContainerHighest, width: 2),
          boxShadow: sel ? [BoxShadow(color: qafMidnight.withValues(alpha: .25), blurRadius: 16, offset: const Offset(0, 6))] : const [],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => setState(() => _isDriver = driver),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
              child: Column(children: [
                Container(
                  height: 62,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: sel ? Colors.white.withValues(alpha: .1) : s.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: driver
                      ? vehicleArt('economy', width: 86)
                      : Icon(Icons.hail_rounded, size: 38, color: sel ? qafLime : qafMidnight),
                ),
                const SizedBox(height: 10),
                Text(driver ? t('سواق', 'Driver') : t('راكب', 'Rider'),
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: sel ? Colors.white : s.onSurface)),
                Text(driver ? t('هشتغل وأوصّل ناس', 'I want to drive') : t('عايز أطلب مشاوير', 'I want to ride'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: sel ? Colors.white.withValues(alpha: .75) : s.onSurfaceVariant)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final txt = Theme.of(context).textTheme;
    final lic = _license;
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          BrandHeader(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 26),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [BrandMark(size: 24), Spacer(), LangButton(color: Colors.white)]),
              const SizedBox(height: 36),
              Text(t('أهلاً بيك', 'Welcome'),
                  style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(t('خطوة أخيرة: عرّفنا بنفسك', 'One last step: tell us about you'),
                  style: TextStyle(color: Colors.white.withValues(alpha: .75), fontSize: 15)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                      labelText: t('اسمك', 'Your name'), prefixIcon: const Icon(Icons.person_outline))),
              const SizedBox(height: 22),
              SectionTitle(t('هتستخدم التطبيق إزاي؟', 'How will you use the app?')),
              Row(children: [_roleCard(driver: false), const SizedBox(width: 12), _roleCard(driver: true)]),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                alignment: Alignment.topCenter,
                child: !_isDriver
                    ? const SizedBox(width: double.infinity)
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const SizedBox(height: 24),
                        SectionTitle(t('بيانات المركبة', 'Your vehicle')),
                        Row(children: [
                          for (final v in Vehicle.values)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 3),
                                child: _VehicleChoice(
                                    vehicle: v, selected: _vehicle == v, onTap: () => setState(() => _vehicle = v)),
                              ),
                            ),
                        ]),
                        const SizedBox(height: 6),
                        Text(_vehicle.hint, textAlign: TextAlign.center, style: txt.bodySmall),
                        const SizedBox(height: 14),
                        TextField(
                            controller: _car,
                            decoration: InputDecoration(
                                labelText: t('نوع المركبة والموديل', 'Make and model'),
                                hintText: t('هيونداي فيرنا 2018', 'Hyundai Verna 2018'),
                                prefixIcon: const Icon(Icons.directions_car_outlined))),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(
                            child: TextField(
                                controller: _color,
                                decoration: InputDecoration(
                                    labelText: t('اللون', 'Color'),
                                    hintText: t('فضي', 'Silver'),
                                    prefixIcon: const Icon(Icons.palette_outlined))),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                                controller: _plate,
                                decoration: InputDecoration(
                                    labelText: t('رقم اللوحة', 'Plate number'),
                                    prefixIcon: const Icon(Icons.pin_outlined))),
                          ),
                        ]),
                        const SizedBox(height: 12),
                        Material(
                          color: s.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: _pickLicense,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                              child: Row(children: [
                                Icon(Icons.badge_outlined, color: s.onSurfaceVariant),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(t('رخصة القيادة بتنتهي', 'Driving license expires'),
                                        style: TextStyle(color: s.onSurfaceVariant, fontSize: 12.5)),
                                    Text(
                                        lic == null
                                            ? t('اختار التاريخ', 'Pick the date')
                                            : '${lic.day}/${lic.month}/${lic.year}',
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                                  ]),
                                ),
                                Icon(Icons.calendar_month_outlined, color: s.primary),
                              ]),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                              color: qafLime.withValues(alpha: .2), borderRadius: BorderRadius.circular(16)),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Icon(Icons.verified_user_outlined, size: 20, color: qafMidnight),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                t('بعد التسجيل، الإدارة هتراجع بياناتك وتطلب تشوف البطاقة والرخصة ورخصة المركبة '
                                    'والفيش الجنائي قبل ما تبدأ تشتغل. وهننبهك قبل ما الرخصة تخلص.',
                                    'After you sign up, the admin team will review your details and ask to see your ID, '
                                    'licenses and criminal record certificate before you start. We will remind you before your license expires.'),
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ]),
                        ),
                      ]),
              ),
              const SizedBox(height: 22),
              TextField(
                controller: _friend,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: t('كود دعوة من صاحبك (اختياري)', "Friend's invite code (optional)"),
                  prefixIcon: const Icon(Icons.card_giftcard),
                  helperText: t('إنت وصاحبك تاخدوا خصم على مشوار', 'You and your friend both get a ride discount'),
                ),
              ),
              const SizedBox(height: 26),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(t('يلا نبدأ', "Let's go")),
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward, size: 20),
                      ]),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

class _VehicleChoice extends StatelessWidget {
  final Vehicle vehicle;
  final bool selected;
  final VoidCallback onTap;
  const _VehicleChoice({required this.vehicle, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: selected ? qafLime.withValues(alpha: .35) : s.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: selected ? qafMidnight : s.surfaceContainerHighest, width: selected ? 2 : 1.5),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
            child: Column(children: [
              SizedBox(height: 32, child: vehicleArt(vehicle.key, width: 58)),
              const SizedBox(height: 6),
              Text(vehicle.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
            ]),
          ),
        ),
      ),
    );
  }
}

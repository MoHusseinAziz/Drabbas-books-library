import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/pricing.dart';
import '../../data/repo.dart';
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

  @override
  Widget build(BuildContext context) {
    final txt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('أهلاً بيك', 'Welcome')), actions: const [LangButton()]),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(controller: _name, decoration: InputDecoration(labelText: t('اسمك', 'Your name'))),
          const SizedBox(height: 20),
          Text(t('هتستخدم التطبيق إزاي؟', 'How will you use the app?')),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(t('راكب', 'Rider')), icon: const Icon(Icons.person)),
              ButtonSegment(value: true, label: Text(t('سواق', 'Driver')), icon: const Icon(Icons.drive_eta)),
            ],
            selected: {_isDriver},
            onSelectionChanged: (s) => setState(() => _isDriver = s.first),
          ),
          if (_isDriver) ...[
            const SizedBox(height: 20),
            Text(t('فئة المركبة', 'Vehicle category')),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final v in Vehicle.values)
                  ChoiceChip(
                    label: Text(v.label),
                    selected: _vehicle == v,
                    onSelected: (_) => setState(() => _vehicle = v),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(_vehicle.hint, style: txt.bodySmall),
            const SizedBox(height: 12),
            TextField(
                controller: _car,
                decoration: InputDecoration(
                    labelText: t('نوع المركبة والموديل', 'Make and model'),
                    hintText: t('هيونداي فيرنا 2018', 'Hyundai Verna 2018'))),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                    controller: _color,
                    decoration: InputDecoration(labelText: t('اللون', 'Color'), hintText: t('فضي', 'Silver'))),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                    controller: _plate, decoration: InputDecoration(labelText: t('رقم اللوحة', 'Plate number'))),
              ),
            ]),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickLicense,
              icon: const Icon(Icons.badge_outlined),
              label: Text(_license == null
                  ? t('تاريخ انتهاء رخصة القيادة', 'Driving license expiry date')
                  : t('الرخصة لحد ${_license!.day}/${_license!.month}/${_license!.year}',
                      'License valid until ${_license!.day}/${_license!.month}/${_license!.year}')),
            ),
            const SizedBox(height: 12),
            Text(
              t('بعد التسجيل، الإدارة هتراجع بياناتك وتطلب تشوف البطاقة والرخصة ورخصة المركبة '
                  'والفيش الجنائي قبل ما تبدأ تشتغل. وهننبهك قبل ما الرخصة تخلص.',
                  'After you sign up, the admin team will review your details and ask to see your ID, '
                  'licenses and criminal record certificate before you start. We will remind you before your license expires.'),
              style: txt.bodySmall,
            ),
          ],
          const SizedBox(height: 20),
          TextField(
            controller: _friend,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: t('كود دعوة من صاحبك (اختياري)', "Friend's invite code (optional)"),
              prefixIcon: const Icon(Icons.card_giftcard),
              helperText: t('إنت وصاحبك تاخدوا خصم على مشوار', 'You and your friend both get a ride discount'),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? t('جاري الحفظ...', 'Saving...') : t('يلا نبدأ', "Let's go"))),
        ],
      ),
    );
  }
}

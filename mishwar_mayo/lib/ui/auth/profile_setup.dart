import 'package:material_ui/material_ui.dart';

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
  final _plate = TextEditingController();
  bool _isDriver = false;
  Vehicle _vehicle = Vehicle.economy;
  bool _busy = false;

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 3) {
      showMsg(context, 'اكتب اسمك');
      return;
    }
    if (_isDriver && (_car.text.trim().isEmpty || _plate.text.trim().isEmpty)) {
      showMsg(context, 'اكتب نوع المركبة ورقم اللوحة');
      return;
    }
    setState(() => _busy = true);
    try {
      if (_isDriver) {
        await Repo.instance.createDriver(
            name: name,
            vehicle: _vehicle,
            carModel: _car.text.trim(),
            plate: _plate.text.trim());
      } else {
        await Repo.instance.createRider(name);
      }
    } catch (_) {
      if (mounted) showMsg(context, 'محصلش حفظ، اتأكد من النت وجرّب تاني');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('أهلاً بيك')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'اسمك')),
          const SizedBox(height: 20),
          const Text('هتستخدم التطبيق إزاي؟'),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('راكب'), icon: Icon(Icons.person)),
              ButtonSegment(value: true, label: Text('سواق'), icon: Icon(Icons.drive_eta)),
            ],
            selected: {_isDriver},
            onSelectionChanged: (s) => setState(() => _isDriver = s.first),
          ),
          if (_isDriver) ...[
            const SizedBox(height: 20),
            const Text('فئة المركبة'),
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
            Text(_vehicle.hint, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            TextField(
                controller: _car,
                decoration: const InputDecoration(
                    labelText: 'نوع المركبة واللون', hintText: 'هيونداي فيرنا فضي')),
            const SizedBox(height: 12),
            TextField(
                controller: _plate,
                decoration: const InputDecoration(labelText: 'رقم اللوحة')),
            const SizedBox(height: 12),
            const Text(
              'بعد التسجيل، الإدارة هتراجع بياناتك وتطلب تشوف البطاقة والرخصة '
              'ورخصة المركبة قبل ما تبدأ تشتغل.',
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'جاري الحفظ...' : 'يلا نبدأ')),
        ],
      ),
    );
  }
}

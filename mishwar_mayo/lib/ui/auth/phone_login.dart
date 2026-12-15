import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'package:url_launcher/url_launcher.dart';

import '../common/theme.dart';

/// يحوّل رقم مصري زي 01012345678 لـ +201012345678. يرجّع null لو الرقم غلط.
String? normalizeEgyptPhone(String input) {
  var s = input.replaceAll(RegExp(r'[\s\-]'), '');
  // أرقام عربية → إنجليزي
  const ar = '٠١٢٣٤٥٦٧٨٩';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(ar[i], '$i');
  }
  if (s.startsWith('+20')) s = s.substring(3);
  if (s.startsWith('0020')) s = s.substring(4);
  if (s.startsWith('20') && s.length == 12) s = s.substring(2);
  if (s.startsWith('0')) s = s.substring(1);
  if (!RegExp(r'^1[0125]\d{8}$').hasMatch(s)) return null;
  return '+20$s';
}

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});
  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _auth = FirebaseAuth.instance;
  String? _verificationId;
  ConfirmationResult? _webConfirm;
  bool _busy = false;

  Future<void> _sendCode() async {
    final phone = normalizeEgyptPhone(_phone.text);
    if (phone == null) {
      showMsg(context, 'اكتب رقم موبايل مصري صحيح، زي 01012345678');
      return;
    }
    setState(() => _busy = true);
    try {
      if (kIsWeb) {
        _webConfirm = await _auth.signInWithPhoneNumber(phone);
        setState(() => _busy = false);
        return;
      }
      await _auth.verifyPhoneNumber(
        phoneNumber: phone,
        verificationCompleted: (cred) => _auth.signInWithCredential(cred),
        verificationFailed: (e) {
          if (!mounted) return;
          setState(() => _busy = false);
          showMsg(context, authErrorText(e));
        },
        codeSent: (id, _) {
          if (!mounted) return;
          setState(() {
            _verificationId = id;
            _busy = false;
          });
        },
        codeAutoRetrievalTimeout: (_) {},
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showMsg(context, authErrorText(e));
    }
  }

  Future<void> _confirm() async {
    final code = _code.text.trim();
    if (code.length < 6) {
      showMsg(context, 'الكود 6 أرقام');
      return;
    }
    setState(() => _busy = true);
    try {
      if (_webConfirm != null) {
        await _webConfirm!.confirm(code);
      } else {
        await _auth.signInWithCredential(PhoneAuthProvider.credential(
            verificationId: _verificationId!, smsCode: code));
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      showMsg(context,
          e.code == 'invalid-verification-code' ? 'الكود غلط، راجعه وجرّب تاني' : authErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final codeSent = _verificationId != null || _webConfirm != null;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 40),
            Icon(Icons.local_taxi, size: 72, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text('مشوار مايو', textAlign: TextAlign.center, style: t.headlineMedium),
            Text('توصيل جوه 15 مايو بسعر معروف',
                textAlign: TextAlign.center, style: t.bodyLarge),
            const SizedBox(height: 40),
            if (!codeSent) ...[
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                    labelText: 'رقم الموبايل', hintText: '01012345678'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _sendCode,
                child: Text(_busy ? 'جاري الإرسال...' : 'ابعتلي كود'),
              ),
            ] else ...[
              Text('اكتب الكود اللي وصلك في رسالة', style: t.titleMedium),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                maxLength: 6,
                decoration: const InputDecoration(labelText: 'الكود'),
              ),
              FilledButton(
                onPressed: _busy ? null : _confirm,
                child: Text(_busy ? 'جاري التأكيد...' : 'تأكيد'),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _verificationId = null;
                          _webConfirm = null;
                        }),
                child: const Text('غيّر الرقم'),
              ),
            ],
            const SizedBox(height: 24),
            TextButton(
              onPressed: () => launchUrl(Uri.parse('${Uri.base.origin}${Uri.base.path}?demo=1'),
                  webOnlyWindowName: '_self'),
              child: const Text('جرّب نسخة العرض من غير تسجيل'),
            ),
          ],
        ),
      ),
    );
  }
}


/// رسالة واضحة لكل خطأ من Firebase، ومعاها كود الخطأ علشان نعرف السبب.
String authErrorText(Object e) {
  final code = e is FirebaseAuthException ? e.code : '$e';
  final msg = switch (code) {
    'invalid-phone-number' => 'الرقم مش صحيح',
    'too-many-requests' => 'محاولات كتير، استنى شوية وجرّب تاني',
    'quota-exceeded' => 'وصلنا للحد اليومي للرسايل في Firebase',
    'billing-not-enabled' => 'Firebase محتاج تفعيل الخطة المدفوعة (Blaze) علشان يبعت SMS',
    'operation-not-allowed' => 'تسجيل الدخول بالموبايل مش متفعّل في Firebase',
    'unauthorized-domain' => 'اللينك ده مش متضاف في Authorized domains في Firebase',
    'captcha-check-failed' || 'invalid-app-credential' || 'missing-app-credential' =>
      'التحقق "أنا مش روبوت" فشل. حدّث الصفحة وجرّب تاني',
    'network-request-failed' => 'مفيش نت، اتأكد من الاتصال',
    'web-context-cancelled' || 'popup-closed-by-user' => 'اتقفل التحقق قبل ما يخلص، جرّب تاني',
    _ => 'حصلت مشكلة',
  };
  final detail = e is FirebaseAuthException ? (e.message ?? '') : '';
  return '$msg\n(كود: $code${detail.isEmpty ? '' : ' - $detail'})';
}

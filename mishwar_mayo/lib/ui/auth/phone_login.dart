import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n.dart';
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
      showMsg(context, t('اكتب رقم موبايل مصري صحيح، زي 01012345678', 'Enter a valid Egyptian mobile number, like 01012345678'));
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
      showMsg(context, t('الكود 6 أرقام', 'The code is 6 digits'));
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
          e.code == 'invalid-verification-code' ? t('الكود غلط، راجعه وجرّب تاني', 'Wrong code, check it and try again') : authErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final codeSent = _verificationId != null || _webConfirm != null;
    final txt = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Align(alignment: AlignmentDirectional.centerEnd, child: LangButton()),
            const SizedBox(height: 16),
            Icon(Icons.local_taxi, size: 72, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(t('مشوار مايو', 'Mishwar Mayo'), textAlign: TextAlign.center, style: txt.headlineMedium),
            Text(t('توصيل جوه 15 مايو بسعر معروف', 'Rides around 15th of May City at a known price'),
                textAlign: TextAlign.center, style: txt.bodyLarge),
            const SizedBox(height: 40),
            if (!codeSent) ...[
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                    labelText: t('رقم الموبايل', 'Mobile number'), hintText: '01012345678'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _sendCode,
                child: Text(_busy ? t('جاري الإرسال...', 'Sending...') : t('ابعتلي كود', 'Send me a code')),
              ),
            ] else ...[
              Text(t('اكتب الكود اللي وصلك في رسالة', 'Enter the code we sent by SMS'), style: txt.titleMedium),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                maxLength: 6,
                decoration: InputDecoration(labelText: t('الكود', 'Code')),
              ),
              FilledButton(
                onPressed: _busy ? null : _confirm,
                child: Text(_busy ? t('جاري التأكيد...', 'Confirming...') : t('تأكيد', 'Confirm')),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _verificationId = null;
                          _webConfirm = null;
                        }),
                child: Text(t('غيّر الرقم', 'Change number')),
              ),
            ],
            const SizedBox(height: 24),
            TextButton(
              onPressed: () => launchUrl(Uri.parse('${Uri.base.origin}${Uri.base.path}?demo=1'),
                  webOnlyWindowName: '_self'),
              child: Text(t('جرّب نسخة العرض من غير تسجيل', 'Try the demo without signing in')),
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
    'invalid-phone-number' => t('الرقم مش صحيح', 'Invalid number'),
    'too-many-requests' => t('محاولات كتير، استنى شوية وجرّب تاني', 'Too many attempts, wait a bit and try again'),
    'quota-exceeded' => t('وصلنا للحد اليومي للرسايل في Firebase', 'Daily SMS limit reached in Firebase'),
    'billing-not-enabled' => t('Firebase محتاج تفعيل الخطة المدفوعة (Blaze) علشان يبعت SMS', 'Firebase needs the paid (Blaze) plan to send SMS'),
    'operation-not-allowed' => t('تسجيل الدخول بالموبايل مش متفعّل في Firebase', 'Phone sign-in is not enabled in Firebase'),
    'unauthorized-domain' => t('اللينك ده مش متضاف في Authorized domains في Firebase', 'This domain is not in Firebase authorized domains'),
    'captcha-check-failed' || 'invalid-app-credential' || 'missing-app-credential' =>
      t('التحقق "أنا مش روبوت" فشل. حدّث الصفحة وجرّب تاني', 'The "not a robot" check failed. Refresh and try again'),
    'network-request-failed' => t('مفيش نت، اتأكد من الاتصال', 'No internet, check your connection'),
    'web-context-cancelled' || 'popup-closed-by-user' => t('اتقفل التحقق قبل ما يخلص، جرّب تاني', 'Verification was closed before finishing, try again'),
    _ => t('حصلت مشكلة', 'Something went wrong'),
  };
  final detail = e is FirebaseAuthException ? (e.message ?? '') : '';
  return '$msg\n(${t('كود', 'code')}: $code${detail.isEmpty ? '' : ' - $detail'})';
}

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n.dart';
import '../common/theme.dart';
import 'auth_scaffold.dart';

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
  String _sentTo = '';
  int _resendIn = 0;
  Timer? _timer;
  final _phoneFocus = FocusNode();
  final _codeFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _phone.addListener(() => setState(() {}));
    _phoneFocus.addListener(() => setState(() {}));
    _codeFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    _phoneFocus.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _codeWasSent(String phone) {
    _sentTo = phone;
    _code.clear();
    _resendIn = 60;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _codeFocus.requestFocus());
  }

  /// +201012345678 ← "+20 10 1234 5678"
  String get _prettySentTo {
    final n = _sentTo.replaceFirst('+20', '');
    if (n.length != 10) return _sentTo;
    return '+20 ${n.substring(0, 2)} ${n.substring(2, 6)} ${n.substring(6)}';
  }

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
        if (!mounted) return;
        setState(() {
          _busy = false;
          _codeWasSent(phone);
        });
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
            _codeWasSent(phone);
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
    return AuthScaffold(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: codeSent ? _codeStep(context) : _phoneStep(context),
      ),
    );
  }

  Widget _title(BuildContext context, String title, String sub) {
    final s = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: displayStyle(context, size: 26)),
      const SizedBox(height: 4),
      Text(sub, style: TextStyle(color: s.onSurfaceVariant, fontSize: 15)),
    ]);
  }

  Widget _primary(String label, VoidCallback? onTap) => FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        onPressed: _busy ? null : onTap,
        child: _busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
            : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(label, style: const TextStyle(fontSize: 17)),
                const SizedBox(width: 8),
                Icon(isEnglish ? Icons.arrow_forward : Icons.arrow_back, size: 20),
              ]),
      );

  Widget _phoneStep(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final focused = _phoneFocus.hasFocus;
    final valid = normalizeEgyptPhone(_phone.text) != null;
    final muted = TextStyle(color: s.onSurfaceVariant, fontSize: 12.5, height: 1.5);
    final link = muted.copyWith(color: s.primary, fontWeight: FontWeight.w600, decoration: TextDecoration.underline);
    return Column(key: const ValueKey('phone'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _title(context, t('أهلاً بيك', 'Welcome'), t('سجّل برقم موبايلك، وهنبعتلك كود في رسالة.', 'Sign in with your mobile number. We will text you a code.')),
      const SizedBox(height: 22),
      // خانة الرقم: علم مصر و +20 ثابتين، والرقم دايماً من الشمال لليمين.
      AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 60,
        decoration: BoxDecoration(
          color: s.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: focused ? s.primary : Colors.transparent, width: 2),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(children: [
            const SizedBox(width: 14),
            const EgyptFlag(),
            const SizedBox(width: 8),
            const Text('+20', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            Container(width: 1, height: 26, margin: const EdgeInsets.symmetric(horizontal: 12), color: s.outlineVariant),
            Expanded(
              child: TextField(
                controller: _phone,
                focusNode: _phoneFocus,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => _sendCode(),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩+ ]')), LengthLimitingTextInputFormatter(14)],
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: 1),
                decoration: const InputDecoration(
                  hintText: '10 1234 5678',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            AnimatedOpacity(
              opacity: valid ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: const Padding(
                padding: EdgeInsets.only(right: 14),
                child: Icon(Icons.check_circle, color: qafGreen, size: 22),
              ),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      _primary(_busy ? '' : t('ابعتلي الكود', 'Send code'), _sendCode),
      const SizedBox(height: 14),
      Text.rich(
        TextSpan(style: muted, children: [
          TextSpan(text: t('بالمتابعة انت موافق على ', 'By continuing you agree to the ')),
          WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: InkWell(onTap: () => openSite('terms.html'), child: Text(t('الشروط', 'Terms'), style: link))),
          TextSpan(text: t('\u00A0و', ' and ')),
          WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: InkWell(
                  onTap: () => openSite('privacy.html'), child: Text(t('سياسة الخصوصية', 'Privacy policy'), style: link))),
        ]),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 22),
      Row(children: [
        Expanded(child: Divider(color: s.outlineVariant)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(t('أو', 'or'), style: TextStyle(color: s.onSurfaceVariant)),
        ),
        Expanded(child: Divider(color: s.outlineVariant)),
      ]),
      const SizedBox(height: 14),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: () =>
            launchUrl(Uri.parse('${Uri.base.origin}${Uri.base.path}?demo=1${isEnglish ? '&lang=en' : ''}'), webOnlyWindowName: '_self'),
        icon: const Icon(Icons.play_circle_outline),
        label: Text(t('جرّب نسخة العرض من غير تسجيل', 'Try the demo without signing in')),
      ),
    ]);
  }

  Widget _codeStep(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final code = _code.text;
    Widget box(int i) {
      final filled = i < code.length;
      final active = i == code.length && _codeFocus.hasFocus;
      return Expanded(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 58,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: filled ? s.surface : s.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? s.primary : (filled ? s.outline : Colors.transparent),
              width: active ? 2 : 1.2,
            ),
          ),
          child: Text(filled ? code[i] : '', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        ),
      );
    }

    return Column(key: const ValueKey('code'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
          onPressed: _busy
              ? null
              : () => setState(() {
                    _verificationId = null;
                    _webConfirm = null;
                    _timer?.cancel();
                  }),
          icon: Icon(isEnglish ? Icons.arrow_back : Icons.arrow_forward, size: 18),
          label: Text(t('غيّر الرقم', 'Change number')),
        ),
      ),
      const SizedBox(height: 6),
      Text(t('اكتب الكود', 'Enter the code'), style: displayStyle(context, size: 26)),
      const SizedBox(height: 4),
      Text.rich(
        TextSpan(children: [
          TextSpan(text: t('بعتنا كود من 6 أرقام على ', 'We sent a 6-digit code to ')),
          TextSpan(
            text: '\u2066$_prettySentTo\u2069',
            style: TextStyle(color: s.onSurface, fontWeight: FontWeight.w700),
          ),
        ]),
        style: TextStyle(color: s.onSurfaceVariant, fontSize: 15),
      ),
      const SizedBox(height: 22),
      // خانة كتابة شفافة فوق 6 مربعات.
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(children: [
          Row(children: [for (var i = 0; i < 6; i++) box(i)]),
          Positioned.fill(
            child: Opacity(
              opacity: 0.011,
              child: TextField(
                controller: _code,
                focusNode: _codeFocus,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                showCursor: false,
                enableInteractiveSelection: false,
                decoration: const InputDecoration(border: InputBorder.none, filled: false, counterText: ''),
                onChanged: (v) {
                  setState(() {});
                  if (v.length == 6 && !_busy) _confirm();
                },
              ),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 20),
      _primary(t('تأكيد', 'Confirm'), _confirm),
      const SizedBox(height: 10),
      Center(
        child: _resendIn > 0
            ? Text(t('تقدر تطلب كود جديد بعد $_resendIn ثانية', 'You can request a new code in $_resendIn s'),
                style: TextStyle(color: s.onSurfaceVariant))
            : TextButton.icon(
                onPressed: _busy ? null : _sendCode,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(t('ابعت الكود تاني', 'Resend code')),
              ),
      ),
    ]);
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

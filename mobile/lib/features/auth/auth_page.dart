import 'package:book_lending/core/demo.dart';
import 'package:book_lending/core/theme.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  bool reg = false, owner = false, busy = false, hide = true;
  final name = TextEditingController(),
      phone = TextEditingController(),
      pass = TextEditingController(),
      invite = TextEditingController();
  String? err;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    pass.dispose();
    invite.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      busy = true;
      err = null;
    });
    final r = await (reg
        ? store.register(
            name.text,
            phone.text,
            pass.text,
            owner,
            inviteCode: invite.text,
          )
        : store.login(phone.text, pass.text));
    if (mounted) {
      setState(() {
        err = r;
        busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => _body(context),
  );

  Widget _body(BuildContext context) {
    final t = store.t;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: store.toggleLang,
                    icon: const Icon(Icons.language, size: 18),
                    label: Text(store.ar ? 'English' : 'عربي'),
                  ),
                ),
                const SizedBox(height: 20),
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Image.asset(
                      'assets/img/logo.png',
                      width: 84,
                      height: 84,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  t('إعارة الكتب', 'Book Lending'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontSize: 26),
                ),
                const SizedBox(height: 6),
                Text(
                  t(
                    'استعر كتبك المفضلة بسهولة',
                    'Borrow your favorite books with ease',
                  ),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: AppColors.muted),
                ),
                const SizedBox(height: 28),
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                    side: const BorderSide(color: AppColors.line),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: [
                            ButtonSegment(
                              value: false,
                              label: Text(t('تسجيل الدخول', 'Login')),
                            ),
                            ButtonSegment(
                              value: true,
                              label: Text(t('حساب جديد', 'Sign up')),
                            ),
                          ],
                          selected: {reg},
                          onSelectionChanged: (s) => setState(() {
                            reg = s.first;
                            err = null;
                          }),
                        ),
                        const SizedBox(height: 18),
                        if (reg) ...[
                          TextField(
                            controller: name,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: t('الاسم', 'Name'),
                              prefixIcon: const Icon(Icons.person_outline),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextField(
                          controller: phone,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: t('رقم الموبايل', 'Mobile number'),
                            prefixIcon: const Icon(Icons.phone_iphone),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: pass,
                          obscureText: hide,
                          onSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: t('كلمة السر', 'Password'),
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: t('إظهار/إخفاء', 'Show/hide'),
                              icon: Icon(
                                hide
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () => setState(() => hide = !hide),
                            ),
                          ),
                        ),
                        if (reg)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: owner,
                              onChanged: (v) => setState(() => owner = v),
                              title: Text(
                                t('أنا صاحب مكتبة', 'I am a library owner'),
                                style: const TextStyle(fontSize: 14),
                              ),
                            ),
                          ),
                        if (reg && owner)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: TextField(
                              controller: invite,
                              decoration: InputDecoration(
                                labelText: t(
                                  'رمز الدعوة',
                                  'Invite code',
                                ),
                                prefixIcon: const Icon(Icons.vpn_key_outlined),
                              ),
                            ),
                          ),
                        if (err != null)
                          Container(
                            margin: const EdgeInsets.only(top: 12),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.red.withValues(alpha: .08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline,
                                  color: AppColors.red,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    err!,
                                    style: const TextStyle(
                                      color: AppColors.red,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: busy ? null : _submit,
                          child: busy
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  reg
                                      ? t('إنشاء الحساب', 'Create account')
                                      : t('دخول', 'Login'),
                                ),
                        ),
                        if (store.restoreFailed)
                          TextButton(
                            onPressed: store.load,
                            child: Text(
                              t(
                                'تعذر استرداد الجلسة، أعد المحاولة',
                                'Could not restore your session, try again',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (kDemo) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.brown.withValues(alpha: .07),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline,
                          size: 18,
                          color: AppColors.brown,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            t(
                              'حسابات تجريبية: 0999000000 (مالك) / 0988111222 (قارئ) - كلمة السر $kDemoPassword',
                              'Demo: 0999000000 (owner) / 0988111222 (reader) - password $kDemoPassword',
                            ),
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.brownDark,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

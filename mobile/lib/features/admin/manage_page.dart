import 'package:book_lending/core/helpers.dart';
import 'package:book_lending/core/theme.dart';
import 'package:book_lending/core/ui.dart';
import 'package:book_lending/models/models.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

/// Owner only: manage users (disable, role, password reset) and send custom notices.
class ManagePage extends StatefulWidget {
  const ManagePage({super.key});
  @override
  State<ManagePage> createState() => _ManagePageState();
}

class _ManagePageState extends State<ManagePage> {
  List<User> users = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      users = await store.adminRepo.users();
      error = null;
    } catch (e) {
      error = store.errText(e);
    }
    if (mounted) setState(() => loading = false);
  }

  void _say(String m) {
    if (!mounted) return; // _say is called after awaits
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<String?> _ask(String title, {bool secret = false}) async {
    final ctl = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: ctl,
            obscureText: secret,
            maxLines: secret ? 1 : 3,
            maxLength: secret ? 100 : 300,
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: Text(store.t('إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, ctl.text.trim()),
              child: Text(store.t('موافق', 'OK')),
            ),
          ],
        ),
      );
    } finally {
      ctl.dispose(); // the dialog is gone, so its controller can go too
    }
  }

  Future<void> _confirm(String question, Future<void> Function() f) async {
    if (await confirmDialog(context, question) && mounted) await f();
  }

  Future<void> _notice({User? to}) async {
    final t = store.t;
    final text = await _ask(
      to == null
          ? t('إشعار لجميع القرّاء', 'Notice to all readers')
          : t('إشعار إلى ${to.name}', 'Notice to ${to.name}'),
    );
    if (text == null || text.isEmpty) return;
    final err = await store.sendNotice(text, userId: to?.id);
    _say(err ?? t('تم إرسال الإشعار', 'Notice sent'));
  }

  Future<void> _update(User u, Map<String, dynamic> f, String ok) async {
    final err = await store.updateUser(u.id, f);
    _say(err ?? ok);
    await _load();
  }

  Future<void> _resetPassword(User u) async {
    final t = store.t;
    final p = await _ask(
      t('كلمة سر جديدة (8 أحرف+)', 'New password (8+ chars)'),
      secret: true,
    );
    if (p == null || p.isEmpty) return;
    if (p.length < 8) {
      _say(t('كلمة السر قصيرة', 'Password too short'));
      return;
    }
    await _update(u, {
      'password': p,
    }, t('تم تغيير كلمة السر', 'Password changed'));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => _body(context),
  );

  Widget _body(BuildContext context) {
    final t = store.t;
    final me = store.current;
    if (me == null) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(title: Text(t('إدارة المستخدمين', 'Manage users'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _notice,
        icon: const Icon(Icons.campaign_outlined),
        label: Text(t('إشعار للجميع', 'Notify all')),
      ),
      body: loading
          ? loadingState()
          : error != null
          ? errorState(error!, () {
              setState(() => loading = true);
              _load();
            })
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
              itemCount: users.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final u = users[i];
                final self = u.id == me.id;
                return Card(
                  child: ListTile(
                    leading: tintedIcon(
                      u.isOwner
                          ? Icons.admin_panel_settings_outlined
                          : Icons.person_outline,
                      u.active ? AppColors.brown : AppColors.muted,
                    ),
                    title: Text(
                      '${u.name}${self ? t(' (أنت)', ' (you)') : ''}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        decoration: u.active
                            ? null
                            : TextDecoration.lineThrough,
                      ),
                    ),
                    subtitle: Text(
                      '${u.phone}  ·  ${u.isOwner ? t('مالك', 'Owner') : t('قارئ', 'Reader')}  ·  ${t('طلبات', 'orders')} ${u.orderCount}, ${t('إعارات مفتوحة', 'open loans')} ${u.openLoans}'
                      '${u.active ? '' : '  ·  ${t('معطّل', 'Disabled')}'}',
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) {
                        switch (v) {
                          case 'notice':
                            _notice(to: u);
                          case 'toggle':
                            _confirm(
                              u.active
                                  ? t(
                                      'تعطيل حساب ${u.name}؟',
                                      'Disable ${u.name}?',
                                    )
                                  : t(
                                      'تفعيل حساب ${u.name}؟',
                                      'Enable ${u.name}?',
                                    ),
                              () => _update(
                                u,
                                {'active': !u.active},
                                u.active
                                    ? t('تم التعطيل', 'Disabled')
                                    : t('تم التفعيل', 'Enabled'),
                              ),
                            );
                          case 'role':
                            _confirm(
                              u.isOwner
                                  ? t(
                                      'تحويل ${u.name} إلى قارئ؟',
                                      'Make ${u.name} a reader?',
                                    )
                                  : t(
                                      'تحويل ${u.name} إلى مالك؟',
                                      'Make ${u.name} an owner?',
                                    ),
                              () => _update(u, {
                                'role': u.isOwner ? 'borrower' : 'owner',
                              }, t('تم تغيير الدور', 'Role changed')),
                            );
                          case 'password':
                            _resetPassword(u);
                        }
                      },
                      itemBuilder: (_) => [
                        if (!u.isOwner)
                          PopupMenuItem(
                            value: 'notice',
                            child: Text(t('إرسال إشعار', 'Send notice')),
                          ),
                        if (!self)
                          PopupMenuItem(
                            value: 'toggle',
                            child: Text(
                              u.active
                                  ? t('تعطيل الحساب', 'Disable account')
                                  : t('تفعيل الحساب', 'Enable account'),
                            ),
                          ),
                        if (!self)
                          PopupMenuItem(
                            value: 'role',
                            child: Text(
                              u.isOwner
                                  ? t('تحويل إلى قارئ', 'Make reader')
                                  : t('تحويل إلى مالك', 'Make owner'),
                            ),
                          ),
                        PopupMenuItem(
                          value: 'password',
                          child: Text(t('تغيير كلمة السر', 'Reset password')),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

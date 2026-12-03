import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';

/// Profile → Signed-in devices: every phone and computer on this account,
/// so a lost or old one can be signed out from here.
class SignedInDevicesScreen extends StatefulWidget {
  const SignedInDevicesScreen({super.key, this.api});

  final ApiClient? api;

  @override
  State<SignedInDevicesScreen> createState() => _SignedInDevicesScreenState();
}

class _SignedInDevicesScreenState extends State<SignedInDevicesScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();
  List<Map<String, dynamic>>? _devices;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  String? get _token => context.read<AuthService>().token;

  Future<void> _load() async {
    final ({int status, Map<String, dynamic>? body}) r =
        await _api.getResult('/auth/devices', token: _token);
    if (!mounted) return;
    setState(() {
      _error = r.status == 200 ? null : (r.status == 0 ? 'You are offline. Connect and try again.' : 'Could not load your devices.');
      _devices = r.status == 200
          ? <Map<String, dynamic>>[
              for (final Object? d in (r.body?['devices'] as List<Object?>? ?? const <Object?>[]))
                Map<String, dynamic>.from(d! as Map),
            ]
          : _devices;
    });
  }

  Future<void> _signOut(Map<String, dynamic> d) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('Sign out ${d['platform'] ?? 'this device'}?'),
        content: const Text('It must log in again to use your shop. Stock and bills stay safe on the server.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign it out')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final ({int status, Map<String, dynamic>? body}) r =
        await _api.deleteResult('/auth/devices/${d['id']}', token: _token);
    if (!mounted) return;
    if (r.status != 200) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(r.status == 0 ? 'You are offline.' : 'Could not sign it out.')));
      return;
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>>? devices = _devices;
    final TextStyle muted = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted);
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Signed-in devices')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: <Widget>[
          Text('Lost a phone? Sign it out here. Your plan and data stay with your account.', style: muted),
          const SizedBox(height: 12),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: <Widget>[
                Expanded(child: Text(_error!, style: TextStyle(color: AppColors.statusRedInk, fontWeight: FontWeight.w600))),
                TextButton(onPressed: _load, child: const Text('Try again')),
              ]),
            ),
          if (devices == null && _error == null) const Center(child: CircularProgressIndicator()),
          for (final Map<String, dynamic> d in devices ?? const <Map<String, dynamic>>[])
            Card(
              child: ListTile(
                leading: Icon(
                  (d['platform'] == 'Android' || d['platform'] == 'iOS') ? Icons.smartphone : Icons.computer,
                  color: AppColors.primary,
                ),
                title: Text((d['platform'] as String?) ?? 'Unknown device',
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
                subtitle: Text(
                  d['current'] == true
                      ? 'This device'
                      : switch (DateTime.tryParse((d['last_used_at'] as String?) ?? '')) {
                          final DateTime t => 'Last used ${Fmt.date(t.toLocal())}',
                          null => 'Not used yet',
                        },
                  style: muted,
                ),
                trailing: d['current'] == true
                    ? null
                    : TextButton(onPressed: () => _signOut(d), child: const Text('Sign out')),
              ),
            ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../services/settings_service.dart';
import '../../services/subscription_service.dart';
import '../../theme/app_theme.dart';
import '../widgets/ui_kit.dart';
import 'subscribe_view.dart';

/// Shown when the 7-day trial (or a paid plan) has ended. The whole app is
/// locked behind this paywall until the user pays, finds the plan with
/// "refresh", or signs in with the account that has it.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  bool _checking = false;

  Future<void> _refresh() async {
    setState(() => _checking = true);
    final String? email = context.read<AuthService>().email;
    final SettingsService s = context.read<SettingsService>();
    await context.read<SubscriptionService>().refresh();
    if (!mounted) return;
    setState(() => _checking = false);
    // With access the root gate swaps this screen for the app.
    if (!s.hasAccess) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('No plan found for ${email ?? 'this account'}. '
              'Paid with another login? Log out below and use that one.')));
    }
  }

  Future<void> _logout() async {
    final bool ok = await showDialog<bool>(
          context: context,
          builder: (BuildContext ctx) => AlertDialog(
            title: const Text('Log out?'),
            content: const Text('To use a plan you already have, log in with the email '
                'that has it. Your data stays safe.'),
            actions: <Widget>[
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
              TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Log out')),
            ],
          ),
        ) ??
        false;
    if (ok && mounted) await context.read<AuthService>().logout();
  }

  @override
  Widget build(BuildContext context) {
    final String? email = context.watch<AuthService>().email;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        body: SafeArea(
          child: Column(
            children: <Widget>[
              // Brand wordmark.
              Padding(
                padding: EdgeInsets.fromLTRB(18, 10, 18, 0),
                child: Row(
                  children: <Widget>[
                    BrandMark(size: 26),
                    SizedBox(width: 10),
                    Text('Medikabiz',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: AppColors.ink)),
                  ],
                ),
              ),
              // Dark "trial ended" card.
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: AppColors.navyDeep,
                    borderRadius: BorderRadius.circular(AppRadii.cardLg),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                          color: Color(0x66071D3B),
                          blurRadius: 44,
                          offset: Offset(0, 20)),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text('TRIAL OR PLAN ENDED',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.6,
                                        color: AppColors.onDarkFaint)),
                                SizedBox(height: 6),
                                Text('Choose a plan to continue',
                                    style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                        color: Colors.white)),
                                SizedBox(height: 6),
                                Text(
                                  'Subscribe to keep tracking your medicine '
                                  'stock and expiry. Your data is safe.',
                                  style: TextStyle(
                                      fontSize: 13,
                                      height: 1.45,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.onDarkMuted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: const Color(0x2E00B88D),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(Icons.lock_outline,
                                size: 22, color: AppColors.primary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton.icon(
                          onPressed: _checking ? null : _refresh,
                          icon: _checking
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryBright))
                              : const Icon(Icons.refresh, size: 16, color: AppColors.primaryBright),
                          label: Text(_checking ? 'Checking your plan…' : 'I already paid, refresh',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryBright)),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadii.input),
                              side: const BorderSide(color: Color(0x1FFFFFFF)),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Row(children: <Widget>[
                  Expanded(
                    child: Text('Logged in as ${email ?? '—'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted)),
                  ),
                  TextButton.icon(
                      onPressed: _logout, icon: const Icon(Icons.logout, size: 18), label: const Text('Log out')),
                ]),
              ),
              Expanded(
                child: SubscribeView(
                  onUnlocked: () {
                    // hasAccess flips true → _RootGate rebuilds to HomeScreen.
                    context.read<SubscriptionService>().refresh();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small helper used by other screens to show trial status text.
String trialStatusText(SettingsService s) {
  if (s.isPremium) return 'Premium active';
  if (s.isTrialActive) {
    final int d = s.trialDaysLeft;
    return d <= 1 ? 'Trial: last day' : 'Trial: $d days left';
  }
  return 'Trial ended';
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/formatters.dart';
import '../../core/platform.dart';
import '../../data/models/subscription_plan.dart';
import '../../services/settings_service.dart';
import '../../services/subscription_service.dart';
import '../../theme/app_theme.dart';
import 'subscribe_view.dart';

/// The shop's paid plan: which plan, when it ends, what it includes, and how
/// to renew, change or cancel it. Windows/Mac plans are paid through Razorpay
/// and changed here; an Android (Google Play) plan is managed in Google Play.
class MyPlanScreen extends StatefulWidget {
  /// Whether this is the Windows/Mac app; defaults to the running platform.
  final bool? desktop;

  const MyPlanScreen({super.key, this.desktop});

  /// The Play Store listing the Android app is sold under.
  static const String playPackage = 'com.medikabiz.app';

  /// Google Play's own page for this subscription (cancel, change plan).
  static Uri playSubscriptionUrl(String? productId) => Uri.https(
        'play.google.com',
        '/store/account/subscriptions',
        <String, String>{
          if (productId != null && productId.isNotEmpty) 'sku': productId,
          'package': playPackage,
        },
      );

  @override
  State<MyPlanScreen> createState() => _MyPlanScreenState();
}

class _MyPlanScreenState extends State<MyPlanScreen> {
  List<String> _features = SubscriptionPlan.defaultFeatures;

  bool get _desktop => widget.desktop ?? AppPlatform.isDesktop;

  @override
  void initState() {
    super.initState();
    _loadFeatures();
  }

  /// The feature list of the plan the shop is on, as the server describes it.
  Future<void> _loadFeatures() async {
    final String? productId = context.read<SettingsService>().planProductId;
    final List<SubscriptionPlan> plans =
        await context.read<SubscriptionService>().fetchPlans();
    if (!mounted) return;
    for (final SubscriptionPlan p in plans) {
      if (p.productId == productId && p.features.isNotEmpty) {
        setState(() => _features = p.features);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final SettingsService s = context.watch<SettingsService>();
    final String? source = s.planSource;
    final DateTime? ends = s.planEndsAt;
    final bool lifetime = ends == null;
    final bool viaPlay = source == 'google_play';

    final String endsLine = lifetime
        ? 'Never ends'
        : 'Ends on ${Fmt.date(ends)} · ${s.planDaysLeft} '
            '${s.planDaysLeft == 1 ? 'day' : 'days'} left';
    final String boughtOn = switch (source) {
      'google_play' => 'Google Play',
      'razorpay' => 'Windows / Mac app',
      _ => 'Given by Medikabiz',
    };
    final String renewal = viaPlay
        ? 'Renews by itself through Google Play until you cancel it there.'
        : lifetime
            ? 'Paid once. Nothing more to pay.'
            : 'Does not renew by itself, so there is nothing to cancel and '
                'nothing more is charged. Renew before ${Fmt.date(ends)} '
                'to keep alerts on.';

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('My plan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: <Widget>[
          _card(<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    SubscriptionPlan.nameFor(s.planProductId),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Text(
                    'Active',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(endsLine, style: _bodyStrong),
            const SizedBox(height: 14),
            _detail('Bought on', boughtOn),
            _detail('Renewal', renewal),
          ]),
          const SizedBox(height: 14),
          _card(<Widget>[
            Text('What your plan includes', style: _heading),
            const SizedBox(height: 10),
            ..._features.map(_featureRow),
          ]),
          const SizedBox(height: 18),
          ..._actions(context, s, viaPlay: viaPlay, lifetime: lifetime),
          const SizedBox(height: 18),
          _card(<Widget>[
            Text('Lost your phone?', style: _heading),
            const SizedBox(height: 6),
            Text(
              'Your plan belongs to your account, not the phone. Sign in on '
              'any phone or computer and it is still yours. Sign the lost '
              'phone out from Profile → Signed-in devices.'
              '${viaPlay ? ' To stop the plan renewing without the phone, open '
                  'play.google.com → Payments & subscriptions with the same Google account.' : ''}',
              style: _note.copyWith(color: AppColors.ink),
            ),
          ]),
        ],
      ),
    );
  }

  List<Widget> _actions(BuildContext context, SettingsService s,
      {required bool viaPlay, required bool lifetime}) {
    if (viaPlay) {
      final bool canChange = !lifetime && context.read<SubscriptionService>().canBuy;
      return <Widget>[
        if (canChange) ...<Widget>[
          ElevatedButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (BuildContext ctx) => Scaffold(
                backgroundColor: AppColors.canvas,
                appBar: AppBar(title: const Text('Change plan')),
                body: SubscribeView(
                  changeFrom: s.planProductId,
                  onUnlocked: () => Navigator.of(ctx).maybePop(),
                ),
              ),
            )),
            style: _buttonStyle,
            child: const Text('Change plan'),
          ),
          const SizedBox(height: 10),
        ],
        OutlinedButton.icon(
          onPressed: () => launchUrl(
            MyPlanScreen.playSubscriptionUrl(s.planProductId),
            mode: LaunchMode.externalApplication,
          ),
          icon: const Icon(Icons.open_in_new, size: 18),
          // A subscription is cancelled on Google's page from any device
          // (Windows opens it in the browser); only a lifetime plan has
          // nothing to cancel.
          label: Text(lifetime ? 'Manage in Google Play' : 'Cancel in Google Play'),
          style: _outlineStyle,
        ),
        const SizedBox(height: 8),
        Text(
          lifetime
              ? 'Your plan is paid for. Nothing renews.'
              : canChange
                  ? 'Cancelling stops the renewal; the days you paid for stay.'
                  : 'Cancelling stops the renewal; the days you paid for stay. '
                      'To change the plan, open Medikabiz on your Android phone.',
          textAlign: TextAlign.center,
          style: _note,
        ),
      ];
    }
    if (lifetime) return const <Widget>[];
    if (!_desktop) {
      if (s.planSource != 'razorpay') return <Widget>[];
      return <Widget>[
        Text(
          'This plan was bought in the Windows or Mac app. '
          'Renew or change it there.',
          textAlign: TextAlign.center,
          style: _note,
        ),
      ];
    }
    return <Widget>[
      ElevatedButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const ChangePlanScreen(),
        )),
        style: _buttonStyle,
        child: const Text('Renew or change plan'),
      ),
      const SizedBox(height: 8),
      Text(
        'A new plan starts on ${Fmt.date(s.planEndsAt!)}, when this one '
        'ends, so no paid days are lost.',
        textAlign: TextAlign.center,
        style: _note,
      ),
    ];
  }

  static final ButtonStyle _buttonStyle = ElevatedButton.styleFrom(
    minimumSize: const Size.fromHeight(48),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
  );

  static final ButtonStyle _outlineStyle = OutlinedButton.styleFrom(
    minimumSize: const Size.fromHeight(48),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
  );

  static final TextStyle _heading = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w800,
    color: AppColors.ink,
  );
  static final TextStyle _bodyStrong = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
  );
  static final TextStyle _note = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: AppColors.muted,
    height: 1.4,
  );

  Widget _card(List<Widget> children) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      );

  Widget _detail(String label, String value) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(label.toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: AppColors.muted,
                )),
            const SizedBox(height: 2),
            Text(value, style: _note.copyWith(color: AppColors.ink)),
          ],
        ),
      );

  Widget _featureRow(String f) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.check_circle, size: 18, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(f,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  )),
            ),
          ],
        ),
      );
}

/// All plans, for a shop that is already on one (renew early, Monthly to
/// Yearly or back). Payment works as for a new plan; the server adds the new
/// period after the current one ends.
class ChangePlanScreen extends StatelessWidget {
  const ChangePlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Renew or change plan')),
      body: SubscribeView(
        onUnlocked: () => Navigator.of(context).maybePop(),
      ),
    );
  }
}

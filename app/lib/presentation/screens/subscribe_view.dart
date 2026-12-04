import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/formatters.dart';
import '../../data/models/subscription_plan.dart';
import '../../services/auth_service.dart';
import '../../services/play_store.dart';
import '../../services/settings_service.dart';
import '../../services/subscription_service.dart';
import '../../theme/app_theme.dart';
import '../widgets/ui_kit.dart';
import 'razorpay_subscribe_view.dart';

/// The subscribe / paywall content, shared by the (dismissible) UpgradeScreen
/// and the (non-dismissible) LockScreen. Calls [onUnlocked] once a plan is
/// active.
///
/// Android: plans are bought with Google Play Billing, at Play's prices.
/// Windows / Mac: Razorpay with coupons (RazorpaySubscribeView).
class SubscribeView extends StatelessWidget {
  final VoidCallback? onUnlocked;

  /// The Play subscription being changed (My plan → Change plan): it isn't
  /// offered, and the new one replaces it in Google Play.
  final String? changeFrom;
  const SubscribeView({super.key, this.onUnlocked, this.changeFrom});

  @override
  Widget build(BuildContext context) {
    // Google Play where the app can buy through it (Android); Razorpay in
    // the Windows and Mac apps, with coupons.
    return context.read<SubscriptionService>().canBuy
        ? _PlaySubscribeView(onUnlocked: onUnlocked, changeFrom: changeFrom)
        : RazorpaySubscribeView(onUnlocked: onUnlocked);
  }
}

class _PlaySubscribeView extends StatefulWidget {
  final VoidCallback? onUnlocked;
  final String? changeFrom;
  const _PlaySubscribeView({this.onUnlocked, this.changeFrom});

  @override
  State<_PlaySubscribeView> createState() => _SubscribeViewState();
}

class _SubscribeViewState extends State<_PlaySubscribeView> {
  /// Google Play's page for managing this app's subscriptions.
  static Uri playSubscriptions(String? productId) => Uri.https(
        'play.google.com',
        '/store/account/subscriptions',
        <String, String>{
          'package': 'com.medikabiz.app',
          'sku': ?productId,
        },
      );

  List<SubscriptionPlan> _plans = <SubscriptionPlan>[];
  Map<String, StoreProduct> _products = <String, StoreProduct>{};
  bool _loading = true;
  bool _busy = false;
  SubscriptionPlan? _selected;
  StreamSubscription<BillingEvent>? _events;

  SubscriptionService get _sub => context.read<SubscriptionService>();

  @override
  void initState() {
    super.initState();
    _events = context.read<SubscriptionService>().events.listen(_onEvent);
    _loadPlans();
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  Future<void> _loadPlans() async {
    setState(() => _loading = true);
    final SubscriptionService sub = _sub;
    List<SubscriptionPlan> plans = await sub.fetchPlans();
    Map<String, StoreProduct> products = <String, StoreProduct>{};
    if (sub.canBuy && plans.isNotEmpty) {
      products = await sub.storeProducts(plans);
      // Only what Google Play actually sells can be bought.
      plans = plans
          .where((SubscriptionPlan p) =>
              products.containsKey(p.productId) && p.productId != widget.changeFrom)
          .toList();
    }
    if (!mounted) return;
    setState(() {
      _plans = plans;
      _products = products;
      _selected = plans.isEmpty
          ? null
          : plans.firstWhere((SubscriptionPlan p) => p.isBestValue,
              orElse: () => plans.first);
      _loading = false;
    });
  }

  int _eventsSeen = 0;

  void _onEvent(BillingEvent e) {
    _eventsSeen++;
    if (!mounted) return;
    setState(() => _busy = e.outcome == BillingOutcome.pending);
    if (e.message != null) _snack(e.message!);
    if (e.outcome == BillingOutcome.unlocked) widget.onUnlocked?.call();
  }

  Future<void> _subscribe() async {
    final StoreProduct? product =
        _selected == null ? null : _products[_selected!.productId];
    if (product == null) return;
    setState(() => _busy = true);
    // A one-time plan (lifetime) can't replace a subscription in Play; the
    // server stops the old renewal once it is bought.
    final String? error = await _sub.buy(product,
        replacing: _selected!.period == 'lifetime' ? null : widget.changeFrom);
    if (!mounted) return;
    // The result comes later, as a BillingEvent.
    setState(() => _busy = false);
    if (error != null) _snack(error);
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    final int seen = _eventsSeen;
    await _sub.restore();
    if (!mounted) return;
    setState(() => _busy = false);
    // Play says nothing when there is nothing to restore.
    await Future<void>.delayed(const Duration(seconds: 4));
    if (mounted && _eventsSeen == seen && !context.read<SettingsService>().isPremium) {
      _snack('No Google Play plan found for the Google account on this phone. '
          'Paid with another Google account? Switch to it in the Play Store.');
    }
  }

  /// Windows / Mac: re-reads the account's plan from the server.
  Future<void> _checkPlan() async {
    setState(() => _busy = true);
    final AuthService auth = context.read<AuthService>();
    final SettingsService settings = context.read<SettingsService>();
    await auth.refreshMe();
    if (!mounted) return;
    setState(() => _busy = false);
    if (settings.isPremium) {
      _snack('Medikabiz Pro is active.');
      widget.onUnlocked?.call();
    } else {
      _snack('No plan yet for ${auth.email ?? 'this account'}.');
    }
  }

  Future<void> _managePlan() async {
    try {
      await launchUrl(playSubscriptions(_selected?.productId),
          mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('[Billing] could not open Google Play: $e');
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  void _selectPlan(SubscriptionPlan p) {
    if (p == _selected) return;
    setState(() => _selected = p);
  }

  /// Play's own price on Android; the server's list price elsewhere.
  String _price(SubscriptionPlan plan, String cur) =>
      _products[plan.productId]?.price ?? Fmt.money(plan.price, symbol: cur);

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = context.watch<SettingsService>();
    final String cur = settings.currency;
    final bool canBuy = _sub.canBuy;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_plans.isEmpty) {
      return _errorState(canBuy);
    }

    final SubscriptionPlan? plan = _selected;

    return Column(
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
            children: <Widget>[
              _hero(settings),
              const SizedBox(height: 22),
              if (_plans.length > 1) ...<Widget>[
                _planToggle(cur),
                const SizedBox(height: 18),
              ],
              if (plan != null) _proCard(plan, cur),
              const SizedBox(height: 16),
              if (!canBuy) _buyOnPhoneCard(context),
              if (canBuy)
                Text(
                  'Paid through Google Play. Cancel any time in the Play '
                  'Store. Your plan works on all your devices.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
            ],
          ),
        ),
        _bottomBar(settings, canBuy),
      ],
    );
  }

  /// Windows / Mac: where to buy, and that the plan then works here too.
  Widget _buyOnPhoneCard(BuildContext context) {
    final String? email = context.read<AuthService>().email;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadii.input),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.phone_android, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Subscribe in the Medikabiz app on your Android phone, from '
              'Google Play${email == null ? '' : ', signed in as $email'}. '
              'Your plan then works on this computer too.',
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -- Hero ------------------------------------------------------------------

  Widget _hero(SettingsService settings) {
    final String trialLine = settings.isTrialActive
        ? (settings.trialDaysLeft <= 1
            ? 'Keep expiry & low-stock alerts running after your last trial day'
            : 'Keep expiry & low-stock alerts running after your '
                '${settings.trialDaysLeft}-day trial')
        : 'Keep expiry & low-stock alerts running with unlimited tracking';
    return Column(
      children: <Widget>[
        const BrandMark(size: 44),
        const SizedBox(height: 16),
        Text(
          widget.changeFrom == null ? 'Unlock Medikabiz Pro' : 'Change your plan',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.changeFrom == null
              ? trialLine
              : 'Google Play counts the days left on your current plan '
                  'towards the new one. You are never charged for both.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            fontWeight: FontWeight.w500,
            color: AppColors.muted,
          ),
        ),
      ],
    );
  }

  // -- Plan toggle -----------------------------------------------------------

  Widget _planToggle(String cur) {
    // With 3+ paid plans (plus the "BEST VALUE" badge) the segmented Row can be
    // wider than the screen and overflow. Make it horizontally scrollable, while
    // keeping it centered whenever it does fit.
    final Widget toggle = Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.page,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children:
            _plans.map((SubscriptionPlan p) => _toggleSegment(p)).toList(),
      ),
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Center(child: toggle),
          ),
        );
      },
    );
  }

  Widget _toggleSegment(SubscriptionPlan p) {
    final bool selected = _selected?.id == p.id;
    final bool hasBadge = p.badge != null && p.badge!.isNotEmpty;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _selectPlan(p),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.card : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: selected
                ? const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x14071D3B),
                      blurRadius: 10,
                      offset: Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                p.name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? AppColors.ink : AppColors.muted,
                ),
              ),
              if (hasBadge) ...<Widget>[
                const SizedBox(width: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    p.badge!.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppColors.onPrimary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // -- Pro card --------------------------------------------------------------

  Widget _proCard(SubscriptionPlan plan, String cur) {
    final List<String> features =
        plan.features.isNotEmpty ? plan.features : SubscriptionPlan.defaultFeatures;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.navyDeep,
        borderRadius: BorderRadius.circular(AppRadii.cardLg),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0xB3071D3B),
            blurRadius: 44,
            offset: Offset(0, 20),
            spreadRadius: -24,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              const Text(
                'Medikabiz Pro',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                  color: Colors.white,
                ),
              ),
              if (plan.isBestValue)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: const Text(
                    'MOST POPULAR',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryBright,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              // Play's price can be long ("₹1,099.00"): shrink, don't overflow.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _price(plan, cur),
                    style: const TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                plan.periodLabel,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.onDarkMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _priceSub(plan),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.onDarkFaint,
            ),
          ),
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(vertical: 18),
            color: Colors.white.withValues(alpha: 0.1),
          ),
          ...features.map(_featureRow),
        ],
      ),
    );
  }

  String _priceSub(SubscriptionPlan p) {
    switch (p.period) {
      case 'yearly':
        return 'Billed annually, cancel anytime';
      case 'monthly':
        return 'Billed monthly, cancel anytime';
      case 'lifetime':
        return 'One-time payment, yours forever';
      default:
        return 'Cancel anytime';
    }
  }

  Widget _featureRow(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check, size: 14, color: AppColors.primary),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.88),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -- Sticky bottom bar -----------------------------------------------------

  Widget _bottomBar(SettingsService settings, bool canBuy) {
    final String cur = settings.currency;
    final Widget spinner = const SizedBox(
      height: 22,
      width: 22,
      child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
    );
    final List<Widget> buttons;
    if (!canBuy) {
      buttons = <Widget>[
        ElevatedButton(
          onPressed: _busy ? null : _checkPlan,
          child: _busy ? spinner : const Text("I've subscribed, check now"),
        ),
      ];
    } else if (settings.isPremium && widget.changeFrom == null) {
      // Already paid: changing or cancelling the plan happens in Play.
      buttons = <Widget>[
        ElevatedButton(
          onPressed: _managePlan,
          child: const Text('Manage in Google Play'),
        ),
      ];
    } else {
      final SubscriptionPlan? plan = _selected;
      buttons = <Widget>[
        ElevatedButton(
          onPressed: _busy || plan == null ? null : _subscribe,
          child: _busy
              ? spinner
              : Text(plan == null
                  ? 'Subscribe'
                  : '${widget.changeFrom == null ? 'Subscribe' : 'Switch to ${plan.name}'}'
                      ' · ${_price(plan, cur)}'),
        ),
        if (widget.changeFrom == null) ...<Widget>[
          const SizedBox(height: 4),
          TextButton(
            onPressed: _busy ? null : _restore,
            child: const Text('Restore purchase'),
          ),
        ],
      ];
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      // The paywall runs edge-to-edge; keep the CTA above the nav bar.
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: buttons,
        ),
      ),
    );
  }

  // -- Error state -----------------------------------------------------------

  Widget _errorState(bool canBuy) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.wifi_off, size: 48, color: AppColors.muted),
            const SizedBox(height: 12),
            Text(
              'Could not load plans',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              canBuy
                  ? 'Check your internet connection and that Google Play is '
                      'on this phone, then try again.'
                  : 'Check your internet connection and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 160,
              child: SecondaryButton(label: 'Retry', onPressed: _loadPlans),
            ),
          ],
        ),
      ),
    );
  }
}

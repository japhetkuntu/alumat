import 'dart:async';

import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/confirm.dart';
import 'package:alumunion_app/core/widgets/fit_text.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/give/presentation/campaign_extras.dart';
import 'package:alumunion_app/features/give/presentation/payment_celebration.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Takes the member through paying: Paystack's own page inside the app, then a screen that waits for the payment to
/// be confirmed. Returns how it ended, or null if checkout could not start (the member has been told why).
///
/// [returnPath] is a page of the institution's portal. Paystack sends the member there when they finish; the app
/// stops at that address instead of loading it, which is how it knows checkout is over. The server only accepts
/// return addresses on the institution's own portal.
///
/// On an iPhone, a gift to a fundraiser is paid in Safari instead: Apple only lets approved non-profits collect
/// donations inside an app. Dues, tickets, services and the store stay in the app.
Future<PaymentOutcome?> runCheckout(
  BuildContext context,
  WidgetRef ref, {
  required String returnPath,
  required Future<CheckoutStart> Function(String callbackUrl) start,
  required Future<PaymentStatus> Function(String reference) status,
  required String title,
  double? amount,
  Campaign? campaign,
}) async {
  final institution = ref.read(sessionControllerProvider).value?.current?.institution;
  if (institution == null) return null;
  final inBrowser =
      defaultTargetPlatform == TargetPlatform.iOS &&
      campaign != null &&
      !campaign.isMembershipCampaign;
  // Safari has no signed-in session, so it comes back to a page anyone can open.
  final returnUrl = ref
      .read(appConfigProvider)
      .institutionWebUrl(institution.slug, inBrowser ? 'app-payment' : returnPath);
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);

  final CheckoutStart checkout;
  try {
    checkout = await start(returnUrl.toString());
  } on Object catch (e, stack) {
    messenger.showSnackBar(
      SnackBar(content: ToastContent.error(ApiException.messageFor(e, stack))),
    );
    return null;
  }

  var finished = true;
  final payUrl = checkout.authorizationUrl;
  if (payUrl != null && payUrl.isNotEmpty && inBrowser) {
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(payUrl), mode: LaunchMode.externalApplication);
    } on Object {
      opened = false;
    }
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(content: ToastContent.error("Couldn't open Safari to take the payment.")),
      );
      return null;
    }
  } else if (payUrl != null && payUrl.isNotEmpty) {
    finished =
        await navigator.push<bool>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) =>
                PaystackCheckoutScreen(checkoutUrl: Uri.parse(payUrl), returnUrl: returnUrl),
          ),
        ) ??
        false;
  }

  return await navigator.push<PaymentOutcome>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PaymentResultScreen(
        reference: checkout.reference,
        check: status,
        title: title,
        amount: amount,
        campaign: campaign,
        onShare: campaign == null || campaign.isMembershipCampaign
            ? null
            // The amount is the member's business, so it is not in the message.
            : (shareContext) => shareFundraiser(
                shareContext,
                ref,
                campaign,
                lead: 'I just gave to ${campaign.title}. Will you join me?',
              ),
        checkoutFinished: finished,
        inBrowser: inBrowser,
      ),
    ),
  );
}

/// Paystack's checkout page. Pops true once Paystack sends the member to [returnUrl], false if they leave first.
class PaystackCheckoutScreen extends StatefulWidget {
  const PaystackCheckoutScreen({required this.checkoutUrl, required this.returnUrl, super.key});

  final Uri checkoutUrl;
  final Uri returnUrl;

  @override
  State<PaystackCheckoutScreen> createState() => _PaystackCheckoutScreenState();
}

class _PaystackCheckoutScreenState extends State<PaystackCheckoutScreen> {
  late final WebViewController _web;
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    _web = WebViewController();
    // Set up in order: the delegate must be in place before the first page loads.
    unawaited(_setUp());
  }

  Future<void> _setUp() async {
    await _web.setJavaScriptMode(JavaScriptMode.unrestricted);
    await _web.setBackgroundColor(AppColors.surface);
    await _web.setNavigationDelegate(
      NavigationDelegate(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        onNavigationRequest: _onNavigation,
      ),
    );
    await _web.loadRequest(widget.checkoutUrl);
  }

  NavigationDecision _onNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null) return NavigationDecision.prevent;
    if (_isReturn(uri)) {
      Navigator.pop(context, true);
      return NavigationDecision.prevent;
    }
    // The payment page builds parts of itself in blank, data and blob frames: those stay in the page.
    if (const {'http', 'https', 'about', 'data', 'blob'}.contains(uri.scheme)) {
      return NavigationDecision.navigate;
    }
    // Bank and mobile-money apps open from links like "tel:" or an app's own scheme. Only the page
    // itself opens them: a hidden frame asking for one is not something the member chose.
    if (request.isMainFrame) openSystemLink(context, uri);
    return NavigationDecision.prevent;
  }

  bool _isReturn(Uri uri) =>
      uri.host == widget.returnUrl.host &&
      uri.port == widget.returnUrl.port &&
      uri.path.replaceAll(RegExp(r'/+$'), '') ==
          widget.returnUrl.path.replaceAll(RegExp(r'/+$'), '');

  Future<void> _leave() async {
    final leave = await askToConfirm(
      context,
      icon: Icons.lock_clock_rounded,
      title: 'Leave checkout?',
      message: 'If you have already paid, the payment is still recorded.',
      confirm: 'Leave',
      cancel: 'Stay',
      safeFirst: true,
    );
    if (leave && mounted) Navigator.pop(context, false);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_leave());
    },
    child: Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Row(
          children: [
            Icon(Icons.lock_outline, size: 18, color: AppColors.mutedForeground),
            SizedBox(width: Gap.sm),
            Text('Secure payment'),
          ],
        ),
        actions: [
          IconButton(tooltip: 'Leave checkout', icon: const Icon(Icons.close), onPressed: _leave),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: _progress < 100
              ? LinearProgressIndicator(value: _progress / 100, minHeight: 2)
              : const Divider(height: 2, thickness: 1),
        ),
      ),
      body: WebViewWidget(controller: _web),
    ),
  );
}

/// Waits for the server to confirm a payment, then says how it went. Pops with the outcome.
class PaymentResultScreen extends StatefulWidget {
  const PaymentResultScreen({
    required this.reference,
    required this.check,
    required this.title,
    this.amount,
    this.campaign,
    this.onShare,
    this.checkoutFinished = true,
    this.inBrowser = false,
    super.key,
  });

  final String reference;
  final Future<PaymentStatus> Function(String reference) check;
  final String title;
  final double? amount;

  /// The dues or fundraiser being paid, as it stood beforehand, to show what the payment did.
  final Campaign? campaign;
  final Future<void> Function(BuildContext context)? onShare;

  /// False when the member left Paystack's page before it finished.
  final bool checkoutFinished;

  /// True when the member is paying in Safari, and comes back here when they are done.
  final bool inBrowser;

  @override
  State<PaymentResultScreen> createState() => _PaymentResultScreenState();
}

class _PaymentResultScreenState extends State<PaymentResultScreen> {
  PaymentOutcome _outcome = PaymentOutcome.pending;
  String? _message;
  bool _checking = true;
  int _attempts = 0;
  Timer? _timer;

  // Paystack usually confirms within seconds; check often at first, then ease off.
  static const _quickAttempts = 10;

  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    if (widget.inBrowser) {
      // Coming back from Safari is the moment to look again, quickly.
      _lifecycle = AppLifecycleListener(
        onResume: () {
          if (_outcome != PaymentOutcome.pending || _checking) return;
          _attempts = 0;
          unawaited(_check());
        },
      );
    }
    unawaited(_check());
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    _timer?.cancel();
    setState(() => _checking = true);
    try {
      final status = await widget.check(widget.reference);
      if (!mounted) return;
      setState(() {
        _outcome = status.outcome;
        _message = status.message;
      });
      if (status.outcome == PaymentOutcome.successful) confirmHaptic();
    } on Object catch (e, stack) {
      if (!mounted) return;
      setState(() => _message = ApiException.messageFor(e, stack));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
    // A member who left checkout early most likely did not pay: check once, then let them decide.
    if (mounted && _outcome == PaymentOutcome.pending && widget.checkoutFinished) {
      _attempts++;
      _timer = Timer(Duration(seconds: _attempts < _quickAttempts ? 3 : 10), _check);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final waiting = _outcome == PaymentOutcome.pending;
    final abandoned = waiting && !widget.checkoutFinished;
    final longWait = waiting && _attempts >= _quickAttempts;

    final (IconData icon, Color color, String heading, String body) = switch (_outcome) {
      PaymentOutcome.successful => (
        Icons.check_circle,
        AppColors.success,
        'Payment received',
        'Thank you. It is recorded and shows in your payment history.',
      ),
      PaymentOutcome.failed => (
        Icons.error_outline,
        AppColors.destructive,
        "The payment didn't go through",
        _message ?? 'You were not charged. You can try again.',
      ),
      PaymentOutcome.pending when abandoned => (
        Icons.info_outline,
        AppColors.mutedForeground,
        'Checkout was closed',
        'The payment was not finished. If money did leave your account, it will show in your history shortly.',
      ),
      PaymentOutcome.pending when longWait => (
        Icons.schedule,
        AppColors.warning,
        'Still confirming',
        'Paystack has not confirmed this payment yet. Please do not pay again: '
            'it will show in your history as soon as it is confirmed.',
      ),
      PaymentOutcome.pending when widget.inBrowser => (
        Icons.open_in_browser_rounded,
        AppColors.mutedForeground,
        'Finish paying in Safari',
        'Pay on the page that opened, then come back here. It shows as soon as it is confirmed.',
      ),
      PaymentOutcome.pending => (
        Icons.schedule,
        AppColors.mutedForeground,
        'Confirming your payment',
        'This usually takes a few seconds. Please do not pay again.',
      ),
    };

    if (_outcome == PaymentOutcome.successful) return _celebration(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _outcome);
      },
      child: Scaffold(
        appBar: AppBar(automaticallyImplyLeading: false),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xl, Gap.page, Gap.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (waiting && !abandoned && !longWait)
                  const SizedBox.square(
                    dimension: 40,
                    child: CircularProgressIndicator.adaptive(strokeWidth: 3),
                  )
                else
                  Icon(icon, size: 44, color: color),
                const SizedBox(height: Gap.xl),
                Semantics(
                  liveRegion: true,
                  child: Text(heading, style: theme.textTheme.headlineSmall),
                ),
                const SizedBox(height: Gap.sm),
                Text(
                  body,
                  style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.mutedForeground),
                ),
                const SizedBox(height: Gap.xl),
                DecoratedBox(
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(Gap.lg),
                    child: Row(
                      children: [
                        Expanded(child: Text(widget.title, style: theme.textTheme.titleSmall)),
                        if (widget.amount != null)
                          Flexible(
                            child: FitText(
                              Format.money(widget.amount!),
                              alignment: Alignment.centerRight,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontFeatures: tabularFigures,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                if (waiting && (abandoned || longWait || widget.inBrowser))
                  Padding(
                    padding: const EdgeInsets.only(bottom: Gap.sm),
                    child: OutlinedButton(
                      onPressed: _checking ? null : _check,
                      child: Text(_checking ? 'Checking…' : 'Check again'),
                    ),
                  ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, _outcome),
                  child: Text(_outcome == PaymentOutcome.failed ? 'Close' : 'Done'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _celebration(BuildContext context) {
    final theme = Theme.of(context);
    final share = widget.onShare;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _outcome);
      },
      child: Scaffold(
        body: Stack(
          children: [
            SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(Gap.page),
                        child: Column(
                          children: [
                            TweenAnimationBuilder<double>(
                              tween: Tween(
                                begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0,
                                end: 1,
                              ),
                              duration: const Duration(milliseconds: 700),
                              curve: Curves.elasticOut,
                              builder: (_, t, child) => Transform.scale(scale: t, child: child),
                              child: Container(
                                width: 96,
                                height: 96,
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.check_rounded,
                                  size: 60,
                                  color: theme.colorScheme.onPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(height: Gap.xl),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                'Payment received',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineSmall,
                              ),
                            ),
                            const SizedBox(height: Gap.sm),
                            Text(
                              'Thank you. It is recorded and shows in your payment history.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: AppColors.mutedForeground,
                              ),
                            ),
                            const SizedBox(height: Gap.xl),
                            if (widget.campaign != null && widget.amount != null) ...[
                              PaymentImpactCard(campaign: widget.campaign!, amount: widget.amount!),
                              const SizedBox(height: Gap.md),
                            ],
                            PaymentReceipt(
                              title: widget.title,
                              reference: widget.reference,
                              amount: widget.amount,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (share != null) ...[
                          Builder(
                            builder: (buttonContext) => OutlinedButton.icon(
                              onPressed: () => share(buttonContext),
                              icon: Icon(Icons.adaptive.share, size: 18),
                              label: const Text('Ask others to give too'),
                            ),
                          ),
                          const SizedBox(height: Gap.sm),
                        ],
                        FilledButton(
                          onPressed: () => Navigator.pop(context, _outcome),
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Positioned.fill(child: Confetti()),
          ],
        ),
      ),
    );
  }
}

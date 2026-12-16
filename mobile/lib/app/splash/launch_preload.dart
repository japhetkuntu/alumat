import 'dart:async';

import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/features/events/data/events_repository.dart';
import 'package:alumunion_app/features/events/presentation/events_providers.dart';
import 'package:alumunion_app/features/give/presentation/give_providers.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:alumunion_app/features/introductions/domain/introduction_models.dart';
import 'package:alumunion_app/features/introductions/presentation/introductions_providers.dart';
import 'package:alumunion_app/features/news/presentation/news_providers.dart';
import 'package:alumunion_app/features/notifications/presentation/notifications_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

/// Fetches what a member is likely to look at first, as the app opens: Home, and the first page
/// of each tab, so switching tabs doesn't start with a spinner.
///
/// The screens read the same providers, so nothing is requested twice. What is fetched here is
/// held for [_holdFor]; after that it is each screen's again and reloads as it always has.
class LaunchPreload {
  LaunchPreload(this._ref, {required this.onChanged});

  final WidgetRef _ref;
  final void Function() onChanged;

  static const _holdFor = Duration(seconds: 60);

  final _held = <ProviderSubscription<Object?>>[];
  Timer? _release;
  bool _started = false;
  ProviderSubscription<AsyncValue<CommunitySettings>>? _settings;
  ProviderSubscription<AsyncValue<Object?>>? _profile;

  /// Whether the first screen can be shown without its main content popping in.
  bool get ready {
    if (!_started) return false;
    bool settled(AsyncValue<Object?>? v) => v == null || v.hasValue || v.hasError;
    return settled(_settings?.read()) && settled(_profile?.read());
  }

  void start({required bool signedIn}) {
    if (_started) return;
    _started = true;
    if (!signedIn) return;

    _profile = _ref.listenManual(myProfileProvider, (_, _) => onChanged());
    var warmed = false;
    _settings = _ref.listenManual(communitySettingsProvider, (_, next) {
      onChanged();
      // Which tabs exist depends on the community, so those wait for its settings.
      final settings = next.value;
      if (settings == null || warmed) return;
      warmed = true;
      scheduleMicrotask(() => _warm(settings));
    }, fireImmediately: true);
    _held.add(_settings!);
    _release = Timer(_holdFor, _letGo);
  }

  void _warm(CommunitySettings settings) {
    if (_release?.isActive != true) return;
    void hold(ProviderListenable<Object?> provider) =>
        _held.add(_ref.listenManual<Object?>(provider, (_, _) {}));

    hold(unreadNotificationsProvider);
    if (settings.has(Feature.contributions)) {
      hold(membershipStatusProvider);
      hold(unpaidDuesProvider);
      hold(contributionSummaryProvider);
      hold(openCampaignsProvider);
      hold(paymentHistoryProvider);
    }
    if (settings.has(Feature.events)) {
      hold(eventListProvider(EventListKind.upcoming));
      hold(myRsvpsProvider);
    }
    if (settings.has(Feature.introductions)) {
      hold(introSummaryProvider);
      hold(introBoxListProvider(IntroBox.chats));
    }
    if (settings.has(Feature.news)) hold(newsListProvider);
    hold(homeFeedProvider);
  }

  void _letGo() {
    for (final s in _held) {
      s.close();
    }
    _held.clear();
    _settings = null;
  }

  void dispose() {
    _release?.cancel();
    _letGo();
    _profile?.close();
  }
}

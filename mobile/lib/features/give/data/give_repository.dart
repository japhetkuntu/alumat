import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'give_repository.g.dart';

class GiveRepository {
  const GiveRepository(this._api);

  final MemberApi _api;

  Future<List<Campaign>> campaigns({int pageSize = 50}) => _api.get(
    'campaigns',
    (d) => Paged.fromJson(d, Campaign.fromJson).items,
    query: {'page': 1, 'pageSize': pageSize},
  );

  Future<Campaign> campaign(String id) =>
      _api.get('campaigns/$id', (d) => Campaign.fromJson(asMap(d)));

  /// The names of givers who chose to be thanked publicly.
  Future<List<String>> supporters(String id) => _api.get(
    'campaigns/$id/wall-of-support',
    (d) => [
      for (final e in d as List<dynamic>? ?? const [])
        if ((asMap(e)['name'] as String? ?? '').trim().isNotEmpty) asMap(e)['name'] as String,
    ],
  );

  /// Whether the community published this fundraiser for anyone to see. If that can't be told,
  /// it counts as not published.
  Future<bool> hasPublicPage(String id) async {
    try {
      return await _api.get('campaigns/$id/public-page', (_) => true);
    } on ApiException {
      return false;
    }
  }

  Future<List<Pledge>> pledges() => _api.get(
    'pledges',
    (d) => [for (final e in d as List<dynamic>? ?? const []) Pledge.fromJson(asMap(e))],
  );

  Future<void> pledge(String campaignId, double amount, DateTime due) => _api.post(
    'pledges',
    (_) {},
    body: {
      'campaignId': campaignId,
      'amount': amount,
      // A calendar date: sending local midnight as an instant could land on the day before.
      'dueDate': DateTime.utc(due.year, due.month, due.day).toIso8601String(),
    },
  );

  Future<void> cancelPledge(String id) => _api.delete('pledges/$id');

  Future<Paged<Contribution>> contributions({int page = 1, int pageSize = 20}) => _api.get(
    'contributions',
    (d) => Paged.fromJson(d, Contribution.fromJson),
    query: {'page': page, 'pageSize': pageSize},
  );

  Future<DuesOptions> duesOptions(String campaignId) => _api.get(
    'contributions/membership/options/$campaignId',
    (d) => DuesOptions.fromJson(asMap(d)),
  );

  /// Starts paying [amount] towards [campaign]. Dues go through the renewal endpoint, which sets the amount itself from [dues].
  /// Paystack sends the member to [callbackUrl] when they finish.
  Future<CheckoutStart> startPayment(
    Campaign campaign,
    double amount,
    String callbackUrl, {
    DuesChoice? dues,
  }) => campaign.isMembershipCampaign
      ? _api.post(
          'contributions/membership/renew',
          (d) => CheckoutStart.fromJson(asMap(d)),
          body: {
            'campaignId': campaign.id,
            'years': 1,
            'paymentMethod': 'online',
            'callbackUrl': callbackUrl,
            'plan': ?dues?.plan.value,
            'months': ?dues?.months,
          },
        )
      : _api.post(
          'contributions/paystack/initiate',
          (d) => CheckoutStart.fromJson(asMap(d)),
          body: {'campaignId': campaign.id, 'amount': amount, 'callbackUrl': callbackUrl},
        );

  Future<PaymentStatus> paymentStatus(String reference) =>
      _api.get('contributions/paystack/status/$reference', (d) => PaymentStatus.fromJson(asMap(d)));

  Future<CheckoutStart> startTicket(String eventId, String callbackUrl, {String? optionId}) =>
      _api.post(
        'events/$eventId/ticket',
        (d) => CheckoutStart.fromJson(asMap(d)),
        body: {'callbackUrl': callbackUrl, 'optionId': ?optionId},
      );

  Future<PaymentStatus> ticketStatus(String reference) =>
      _api.get('events/tickets/$reference/status', (d) => PaymentStatus.fromJson(asMap(d)));
}

@riverpod
Future<List<String>> supporters(Ref ref, String campaignId) =>
    ref.watch(giveRepositoryProvider).supporters(campaignId);

@riverpod
Future<List<Pledge>> myPledges(Ref ref) => ref.watch(giveRepositoryProvider).pledges();

@Riverpod(keepAlive: true)
GiveRepository giveRepository(Ref ref) => GiveRepository(ref.watch(memberApiProvider));

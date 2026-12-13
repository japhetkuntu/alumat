import 'package:alumunion_app/core/api/api_call.dart';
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

  Future<Paged<Contribution>> contributions({int page = 1, int pageSize = 20}) => _api.get(
    'contributions',
    (d) => Paged.fromJson(d, Contribution.fromJson),
    query: {'page': page, 'pageSize': pageSize},
  );

  /// Starts paying [amount] towards [campaign]. Dues go through the renewal endpoint, which sets the amount itself.
  /// Paystack sends the member to [callbackUrl] when they finish.
  Future<CheckoutStart> startPayment(Campaign campaign, double amount, String callbackUrl) =>
      campaign.isMembershipCampaign
      ? _api.post(
          'contributions/membership/renew',
          (d) => CheckoutStart.fromJson(asMap(d)),
          body: {
            'campaignId': campaign.id,
            'years': 1,
            'paymentMethod': 'online',
            'callbackUrl': callbackUrl,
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

@Riverpod(keepAlive: true)
GiveRepository giveRepository(Ref ref) => GiveRepository(ref.watch(memberApiProvider));

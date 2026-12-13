import 'package:freezed_annotation/freezed_annotation.dart';

part 'event_models.freezed.dart';
part 'event_models.g.dart';

@freezed
abstract class AlumniEvent with _$AlumniEvent {
  const factory AlumniEvent({
    required String id,
    required String title,
    required DateTime startDate,
    DateTime? endDate,
    @Default('') String venue,
    String? description,
    String? communityName,
    int? capacity,
    @Default(0) int rsvpCount,
    @Default(false) bool registrationClosed,
    @Default(false) bool isTicketed,
    double? ticketPrice,
    @Default(<PriceOption>[]) List<PriceOption> priceOptions,
    @Default('Upcoming') String status,
    String? googleLocationUrl,
    String? bannerImageUrl,
    @Default(<String>[]) List<String> imageUrls,
    @Default(<String>[]) List<String> youtubeVideoUrls,
  }) = _AlumniEvent;

  const AlumniEvent._();

  factory AlumniEvent.fromJson(Map<String, dynamic> json) => _$AlumniEventFromJson(json);

  bool get isPast => status == 'Completed' || status == 'Cancelled';
  bool get isHappeningNow => status == 'Ongoing';
  bool get isCancelled => status == 'Cancelled';

  /// Seats left, when the event has a limit.
  int? get spacesLeft => capacity == null ? null : (capacity! - rsvpCount).clamp(0, capacity!);
  bool get isFull => spacesLeft == 0;

  String? get coverImage => bannerImageUrl ?? (imageUrls.isEmpty ? null : imageUrls.first);

  /// Every picture of the event, the cover first, each once.
  List<String> get photos => {
    if (bannerImageUrl?.isNotEmpty ?? false) bannerImageUrl!,
    ...imageUrls.where((u) => u.trim().isNotEmpty),
  }.toList();

  List<PriceOption> get onSale => priceOptions.where((o) => o.isActive).toList();
}

@freezed
abstract class PriceOption with _$PriceOption {
  const factory PriceOption({
    required String id,
    required String name,
    required double price,
    String? description,
    @Default(true) bool isActive,
  }) = _PriceOption;

  factory PriceOption.fromJson(Map<String, dynamic> json) => _$PriceOptionFromJson(json);
}

/// The member's own registration for an event.
@freezed
abstract class EventRsvp with _$EventRsvp {
  const factory EventRsvp({
    required String id,
    required String eventId,
    String? eventTitle,
    @Default('Confirmed') String status,
    double? amountPaid,
    String? priceOptionName,
  }) = _EventRsvp;

  factory EventRsvp.fromJson(Map<String, dynamic> json) => _$EventRsvpFromJson(json);
}

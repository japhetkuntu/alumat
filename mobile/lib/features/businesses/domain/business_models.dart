import 'package:freezed_annotation/freezed_annotation.dart';

part 'business_models.freezed.dart';
part 'business_models.g.dart';

/// A member's business in the directory. Other members only ever get approved, visible ones; the owner
/// gets their own in any state, with the reviewer's notes and any edit still waiting for review.
@freezed
abstract class BusinessListing with _$BusinessListing {
  const factory BusinessListing({
    required String id,
    required String businessName,
    @Default('') String description,
    @Default('') String location,
    String? logoUrl,
    String? bannerUrl,
    String? phoneNumber,
    String? email,
    String? websiteUrl,
    String? externalLinkUrl,
    String? memberId,
    String? memberName,
    @Default('Pending') String status,
    String? adminNotes,
    @Default(false) bool isHiddenByMember,
    @Default(false) bool hasPendingEdit,
    BusinessChanges? pendingChanges,
    DateTime? createdAt,
  }) = _BusinessListing;

  const BusinessListing._();

  factory BusinessListing.fromJson(Map<String, dynamic> json) => _$BusinessListingFromJson(json);

  bool get isApproved => status == 'Approved';
  bool get isPending => status == 'Pending';
  bool get isRejected => status == 'Rejected';

  /// Taken down by an administrator: it can't be changed, only hidden.
  bool get isTakenDown => status == 'Blacklisted';

  /// Members can find it in the directory right now.
  bool get isLive => isApproved && !isHiddenByMember;

  bool get hasContact => [phoneNumber, email, websiteUrl, externalLinkUrl].any(_present);

  static bool _present(String? v) => v != null && v.trim().isNotEmpty;
}

/// An edit to a live listing that waits for an administrator. Members keep seeing the live version until then.
@freezed
abstract class BusinessChanges with _$BusinessChanges {
  const factory BusinessChanges({
    String? businessName,
    String? description,
    String? location,
    String? logoUrl,
    String? bannerUrl,
    String? phoneNumber,
    String? email,
    String? websiteUrl,
    String? externalLinkUrl,
  }) = _BusinessChanges;

  factory BusinessChanges.fromJson(Map<String, dynamic> json) => _$BusinessChangesFromJson(json);
}

/// What the owner fills in. Pictures are paths on the phone, sent only when newly chosen; the server keeps
/// the ones it has otherwise.
class BusinessForm {
  const BusinessForm({
    required this.businessName,
    required this.description,
    required this.location,
    this.phoneNumber = '',
    this.email = '',
    this.websiteUrl = '',
    this.externalLinkUrl = '',
    this.logoPath,
    this.bannerPath,
  });

  final String businessName;
  final String description;
  final String location;
  final String phoneNumber;
  final String email;
  final String websiteUrl;
  final String externalLinkUrl;
  final String? logoPath;
  final String? bannerPath;
}

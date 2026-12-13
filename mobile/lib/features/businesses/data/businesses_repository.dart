import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/businesses/domain/business_models.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'businesses_repository.g.dart';

class BusinessesRepository {
  const BusinessesRepository(this._api);

  final MemberApi _api;

  /// Approved listings their owners haven't hidden, newest first. [search] matches the business name.
  Future<Paged<BusinessListing>> list({String search = '', int page = 1, int pageSize = 20}) =>
      _api.get(
        'business-directory',
        (d) => Paged.fromJson(d, BusinessListing.fromJson),
        query: {
          'page': page,
          'pageSize': pageSize,
          'sortDir': 'desc',
          if (search.trim().isNotEmpty) 'search': search.trim(),
        },
      );

  Future<BusinessListing> byId(String id) =>
      _api.get('business-directory/$id', (d) => BusinessListing.fromJson(asMap(d)));

  /// This member's own listing, in whatever state it is. A member has at most one.
  Future<BusinessListing?> mine() => _api.get('business-directory/mine', (d) {
    final list = d is List ? d : const <Object?>[];
    return list.isEmpty ? null : BusinessListing.fromJson(asMap(list.first));
  });

  /// Sends a new listing for review.
  Future<BusinessListing> submit(BusinessForm form) async => await _api.post(
    'business-directory',
    (d) => BusinessListing.fromJson(asMap(d)),
    body: await _formData(form),
  );

  /// Changes the owner's listing. A live one keeps showing as it is while the change waits for review.
  Future<BusinessListing> update(String id, BusinessForm form) async => await _api.put(
    'business-directory/$id',
    (d) => BusinessListing.fromJson(asMap(d)),
    body: await _formData(form),
  );

  Future<BusinessListing> setHidden(String id, {required bool hidden}) => _api.put(
    'business-directory/$id/${hidden ? 'hide' : 'unhide'}',
    (d) => BusinessListing.fromJson(asMap(d)),
  );

  /// Takes back a listing nobody has reviewed yet.
  Future<void> withdraw(String id) => _api.delete('business-directory/$id');

  static Future<FormData> _formData(BusinessForm f) async {
    final data = FormData.fromMap({
      'businessName': f.businessName.trim(),
      'description': f.description.trim(),
      'location': f.location.trim(),
      'phoneNumber': f.phoneNumber.trim(),
      'email': f.email.trim(),
      'websiteUrl': f.websiteUrl.trim(),
      'externalLinkUrl': f.externalLinkUrl.trim(),
    });
    if (f.logoPath != null) {
      data.files.add(MapEntry('logo', await MultipartFile.fromFile(f.logoPath!)));
    }
    if (f.bannerPath != null) {
      data.files.add(MapEntry('banner', await MultipartFile.fromFile(f.bannerPath!)));
    }
    return data;
  }
}

@Riverpod(keepAlive: true)
BusinessesRepository businessesRepository(Ref ref) =>
    BusinessesRepository(ref.watch(memberApiProvider));

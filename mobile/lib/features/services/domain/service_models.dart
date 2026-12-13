import 'package:alumunion_app/core/forms/question.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'service_models.freezed.dart';
part 'service_models.g.dart';

/// Something the institution does on request, such as issuing a transcript, for a fee.
@freezed
abstract class ServiceType with _$ServiceType {
  const factory ServiceType({
    required String id,
    required String name,
    @Default('') String description,
    @Default(0) double price,
    @Default(<Question>[]) List<Question> fields,
    @Default(<String>[]) List<String> stages,
    String? imageUrl,
  }) = _ServiceType;

  factory ServiceType.fromJson(Map<String, dynamic> json) => _$ServiceTypeFromJson(json);
}

@freezed
abstract class ServiceRequestUpdate with _$ServiceRequestUpdate {
  const factory ServiceRequestUpdate({
    required DateTime changedAt,
    String? stage,
    String? note,
    String? attachmentUrl,
    String? changedByStaffName,
  }) = _ServiceRequestUpdate;

  factory ServiceRequestUpdate.fromJson(Map<String, dynamic> json) =>
      _$ServiceRequestUpdateFromJson(json);
}

/// Where a request stands, as the member sees it.
enum RequestState { unpaid, failed, inProgress, done }

/// One request the member made: what they asked for, what they sent, and how far the institution has got.
@freezed
abstract class ServiceRequest with _$ServiceRequest {
  const factory ServiceRequest({
    required String id,
    required DateTime createdAt,
    @Default('') String requestNumber,
    @Default('') String serviceTypeId,
    @Default('') String serviceTypeName,
    @Default(0) double amount,
    @Default(<String, String>{}) Map<String, String> fieldAnswers,
    @Default(<String, String>{}) Map<String, String> attachments,
    @Default('Pending') String paymentStatus,
    String? transactionRef,
    DateTime? confirmedAt,
    @Default('') String currentStage,
    @Default(<ServiceRequestUpdate>[]) List<ServiceRequestUpdate> updates,
  }) = _ServiceRequest;

  const ServiceRequest._();

  factory ServiceRequest.fromJson(Map<String, dynamic> json) => _$ServiceRequestFromJson(json);

  bool get paid => paymentStatus == 'Successful' || paymentStatus == 'NotRequired';

  /// Where it stands, given the service's [stages] (empty when the service is no longer offered).
  RequestState stateFor(List<String> stages) {
    if (paymentStatus == 'Pending') return RequestState.unpaid;
    if (paymentStatus == 'Failed') return RequestState.failed;
    return stages.isNotEmpty && currentStage == stages.last
        ? RequestState.done
        : RequestState.inProgress;
  }
}

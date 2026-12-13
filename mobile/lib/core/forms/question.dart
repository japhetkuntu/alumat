import 'package:freezed_annotation/freezed_annotation.dart';

part 'question.freezed.dart';
part 'question.g.dart';

/// A question set by the institution, asked before the member pays: a shop's "size of lettering", a service's
/// "index number". The same shape comes from shop items and services.
@freezed
abstract class Question with _$Question {
  const factory Question({
    required String key,
    required String label,
    @Default('Text') String type,
    @Default(false) bool required,
    @Default(<String>[]) List<String> options,
    String? helpText,
  }) = _Question;

  const Question._();

  factory Question.fromJson(Map<String, dynamic> json) => _$QuestionFromJson(json);

  bool get isFile => type == 'File';
}

/// The member's answers to a set of questions, in two parts: about the thing itself, and about delivery.
class Answers {
  const Answers({this.details = const {}, this.delivery = const {}, this.files = const {}});

  final Map<String, String> details;
  final Map<String, String> delivery;

  /// Files to send, as paths on the phone, by "details:key" or "delivery:key".
  final Map<String, String> files;

  static String fileKey(bool delivery, String key) => '${delivery ? 'delivery' : 'details'}:$key';

  String? valueOf(Question field, {bool delivery = false}) => field.isFile
      ? files[fileKey(delivery, field.key)]
      : (delivery ? this.delivery : details)[field.key];

  Answers withValue(Question field, String? value, {bool delivery = false}) {
    Map<String, String> put(Map<String, String> m, String key) {
      final next = Map.of(m);
      if (value == null || value.isEmpty) {
        next.remove(key);
      } else {
        next[key] = value;
      }
      return next;
    }

    if (field.isFile) {
      return Answers(
        details: details,
        delivery: this.delivery,
        files: put(files, fileKey(delivery, field.key)),
      );
    }
    return delivery
        ? Answers(details: details, delivery: put(this.delivery, field.key), files: files)
        : Answers(details: put(details, field.key), delivery: this.delivery, files: files);
  }

  /// The first required question left blank, if any.
  Question? missing(List<Question> details, [List<Question> delivery = const []]) {
    for (final (fields, isDelivery) in [(details, false), (delivery, true)]) {
      for (final f in fields) {
        if (f.required && (valueOf(f, delivery: isDelivery)?.trim() ?? '').isEmpty) return f;
      }
    }
    return null;
  }
}

import 'package:freezed_annotation/freezed_annotation.dart';

part 'introduction_models.freezed.dart';
part 'introduction_models.g.dart';

/// The shortest and longest note a member can send with a request, as on the web.
const introReasonMin = 10;
const introReasonMax = 300;
const introMessageMax = 2000;

/// Just enough about another member to show them. Never an email or phone.
@freezed
abstract class IntroPerson with _$IntroPerson {
  const factory IntroPerson({
    required String id,
    @Default('') String name,
    String? photoUrl,
    int? graduationYear,

    /// Job title and company, only when they show their company in the directory.
    String? headline,
  }) = _IntroPerson;

  const IntroPerson._();

  factory IntroPerson.fromJson(Map<String, dynamic> json) => _$IntroPersonFromJson(json);

  String get firstName {
    final first = name.trim().split(RegExp(r'\s+')).first;
    return first.isEmpty ? 'This member' : first;
  }
}

/// Where the member stands with one other member.
enum IntroStateKind {
  /// Can ask.
  none,

  /// Asked; no answer yet.
  pending,

  /// They asked; waiting on this member.
  incoming,
  connected,

  /// This member ended a conversation and can reopen it.
  resumable,

  /// They ended one; this member can ask them to reopen it.
  reconnectable,
  blocked,

  /// Can't be asked, for a reason that is never shown.
  unavailable,
  self;

  static IntroStateKind parse(String? value) =>
      values.firstWhere((v) => v.name == value, orElse: () => unavailable);
}

@freezed
abstract class IntroState with _$IntroState {
  const factory IntroState({
    @JsonKey(fromJson: IntroStateKind.parse)
    @Default(IntroStateKind.unavailable)
    IntroStateKind state,
    String? introductionId,
    DateTime? askedAt,
  }) = _IntroState;

  factory IntroState.fromJson(Map<String, dynamic> json) => _$IntroStateFromJson(json);
}

/// How a conversation stands for the member looking at it.
enum IntroCondition {
  open,
  ended,
  blocked,
  unavailable;

  static IntroCondition parse(String? value) =>
      values.firstWhere((v) => v.name == value, orElse: () => open);
}

/// One conversation or request in a list.
@freezed
abstract class IntroItem with _$IntroItem {
  const factory IntroItem({
    required String id,
    required IntroPerson other,
    required DateTime createdAt,

    /// "Pending", "Accepted", "Declined", "Withdrawn" or "Ended".
    @Default('Pending') String status,

    /// This member sent the request.
    @Default(false) bool mine,
    String? reason,
    String? lastMessagePreview,
    DateTime? lastMessageAt,
    @Default(false) bool unread,
    @Default(false) bool lastMessageMine,
    @JsonKey(fromJson: IntroCondition.parse) @Default(IntroCondition.open) IntroCondition condition,
    @Default(false) bool endedByMe,

    /// For a request from someone this member talked to before: accepting reopens that conversation.
    String? reopensIntroductionId,
  }) = _IntroItem;

  const IntroItem._();

  factory IntroItem.fromJson(Map<String, dynamic> json) => _$IntroItemFromJson(json);

  bool get isPending => status == 'Pending';
  bool get waitingForMe => isPending && !mine;
  bool get waitingForThem => isPending && mine;
  bool get wasConnected => status == 'Accepted' || status == 'Ended';
}

@freezed
abstract class IntroMessage with _$IntroMessage {
  const factory IntroMessage({
    required String id,
    required DateTime createdAt,
    @Default(false) bool mine,
    @Default('') String body,
  }) = _IntroMessage;

  factory IntroMessage.fromJson(Map<String, dynamic> json) => _$IntroMessageFromJson(json);
}

@freezed
abstract class IntroDetail with _$IntroDetail {
  const factory IntroDetail({
    required IntroItem item,
    @Default(false) bool canSend,
    @Default(<IntroMessage>[]) List<IntroMessage> messages,

    /// When the other member last opened the conversation, so the chat can say "Seen".
    DateTime? otherReadAt,
    @Default(false) bool hasMoreBefore,
    @Default(false) bool hasMoreAfter,
  }) = _IntroDetail;

  factory IntroDetail.fromJson(Map<String, dynamic> json) => _$IntroDetailFromJson(json);
}

@freezed
abstract class IntroSummary with _$IntroSummary {
  const factory IntroSummary({
    @Default(0) int unreadChats,
    @Default(0) int incomingRequests,
    @Default(0) int archivedChats,
  }) = _IntroSummary;

  const IntroSummary._();

  factory IntroSummary.fromJson(Map<String, dynamic> json) => _$IntroSummaryFromJson(json);

  /// What the menu badge counts: chats to read and requests to answer.
  int get waiting => unreadChats + incomingRequests;
}

/// The lists the API keeps: open chats, ended or blocked ones, requests to answer and requests sent.
enum IntroBox { chats, archived, incoming, sent }

/// Starting lines for the note, as on the web.
const introStarters = [
  "We're from the same programme and I'd love to connect.",
  "I'm exploring a similar path and would value your advice.",
  'I came across your profile and would like to say hello.',
];

const reconnectStarters = [
  "I'd love to pick our conversation back up.",
  "Something came up that I'd like to talk to you about.",
  "I'd like to say thank you and keep in touch.",
];

/// Ways to break the ice once connected.
List<String> chatStarters(String firstName) => [
  'Hi $firstName, thanks for connecting!',
  'Could we find 15 minutes for a call this week?',
  "I'd love your advice on something. Do you have a moment?",
];

namespace ReservEase.Alumni.Platform.Api.Models;

/// <summary>
/// How much members use introductions and private chat, across the platform and institution by institution. Counts only:
/// platform staff, like institution admins, never see who asked whom, a note, or a message.
/// </summary>
public record IntroductionUsageDto(
    IntroductionUsageTotals Overall,
    List<IntroductionUsageMonth> Months,
    List<IntroductionUsageRow> Institutions);

public record IntroductionUsageTotals(
    int InstitutionsUsing, int InstitutionsOn, int InstitutionsOff,
    int RequestsLast30Days, int AcceptedLast30Days, int ActiveConversations, int MessagesLast30Days, int OpenReports,
    int RequestsAllTime);

public record IntroductionUsageMonth(int Year, int Month, int Requests, int Messages);

public record IntroductionUsageRow(
    string InstitutionId, string Name, bool Enabled, int Members,
    int RequestsLast30Days, int AcceptedLast30Days, int ActiveConversations, int MessagesLast30Days, int OpenReports,
    int RequestsAllTime, DateTime? LastRequestAt);

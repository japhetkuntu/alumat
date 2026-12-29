using ReservEase.Alumni.Operations.Worker.Workflows.Reports;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.Reports.Sdk.Models;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.Operations.Worker.Tests;

public class ReportDataBuilderTests
{
    private const string Ours = "inst-ours";
    private const string Theirs = "inst-theirs";
    private static readonly int ThisYear = DateTime.UtcNow.Year;

    /// <summary>Seeds rows exactly as given (each carries its own InstitutionId) into a context with no tenant, as the worker runs.</summary>
    private static async Task<ReportDataBuilder> Create(params object[] seed)
    {
        var name = TestDb.NewName();
        using (var db = TestDb.Create(name))
        {
            db.AddRange(seed);
            await db.SaveChangesAsync();
        }
        return ReportRig.Builder(TestDb.Create(name));
    }

    private static Member Person(string id, int year = 2014, string status = "Active", string institution = Ours, string? jobTitle = null, string? location = null) => new()
    {
        Id = id, InstitutionId = institution, FirstName = id, LastName = "Mensah", Email = $"{id}@x.com",
        GraduationYear = year, Status = status, DepartmentId = "mining", JobTitle = jobTitle, Location = location,
    };

    private static ReportJob Job(string type, Dictionary<string, string>? parameters = null, bool scoped = false, List<int>? years = null, List<string>? communities = null) => new()
    {
        ReportType = type, InstitutionId = Ours, Audience = ReportAudiences.Institution, RequestedById = "admin-1",
        Parameters = parameters ?? [], RequesterIsScoped = scoped, ScopeYearGroups = years ?? [], ScopeCommunityIds = communities ?? [],
    };

    private static async Task<(ReportData Data, List<object?[]> Rows)> Run(ReportDataBuilder builder, ReportJob job)
    {
        var data = builder.Build(job);
        return (data, await ReportRig.Rows(data));
    }

    [Fact]
    public void An_unknown_report_type_is_refused_rather_than_producing_an_empty_file()
        => Assert.Throws<ReportNotSupportedException>(() => ReportRig.Builder(TestDb.Create()).Build(Job("no-such-report")));

    [Fact]
    public void Every_report_in_the_catalog_has_a_builder()
    {
        var builder = ReportRig.Builder(TestDb.Create());
        foreach (var definition in ReportCatalog.All)
            Assert.NotEmpty(builder.Build(new ReportJob { ReportType = definition.Key, InstitutionId = Ours }).Columns);
    }

    // ── Members ─────────────────────────────────────────────────────────────

    [Fact]
    public async Task The_member_roster_never_includes_another_institutions_members()
    {
        var builder = await Create(Person("ama"), Person("kofi"), Person("stranger", institution: Theirs));

        var (data, rows) = await Run(builder, Job(ReportTypes.Members));

        Assert.Equal(["ama", "kofi"], ReportRig.Column(data, rows, "First name"));
    }

    [Fact]
    public async Task The_member_roster_adds_a_column_for_each_of_the_communitys_own_questions()
    {
        var community = new Institution
        {
            Id = Ours, Name = "Grace", Slug = "grace",
            RegistrationFields =
            [
                new() { Id = "chapter", Label = "Which chapter are you in?", Type = RegistrationFieldTypes.Select, Options = ["Accra", "Kumasi"] },
                new() { Id = "profession", Label = "Profession" },
            ],
        };
        var ama = Person("ama"); ama.CustomFields = new() { ["chapter"] = "Kumasi", ["profession"] = "Nurse" };
        var kofi = Person("kofi"); kofi.CustomFields = new() { ["chapter"] = "Accra" };   // left one blank
        var esi = Person("esi");                                                         // joined before the questions existed
        var builder = await Create(community, ama, kofi, esi);

        var (data, rows) = await Run(builder, Job(ReportTypes.Members));

        // The standard columns come first and the questions follow, in the order they are asked.
        Assert.Equal(["Which chapter are you in?", "Profession"], data.Columns.TakeLast(2).Select(c => c.Header));
        // Rows are sorted by name: ama, esi (joined before the questions), kofi.
        Assert.Equal(["Kumasi", null, "Accra"], ReportRig.Column(data, rows, "Which chapter are you in?"));
        Assert.Equal(["Nurse", null, null], ReportRig.Column(data, rows, "Profession"));
    }

    [Fact]
    public async Task The_member_roster_can_be_limited_to_a_saved_segment_and_still_respects_the_requesters_scope()
    {
        var kumasi = new Community { Id = "kumasi", InstitutionId = Ours, Name = "Kumasi", Kind = "Chapter" };
        var segment = new AudienceSegment { Id = "seg-1", InstitutionId = Ours, Name = "Chapters", Criteria = new SegmentCriteria { GroupKinds = ["Chapter"], Status = "Active" } };
        var builder = await Create(
            Person("ama", 2014), Person("kofi", 2015), Person("esi", 2014), Person("pending", 2014, "Pending"), Person("stranger", 2014, institution: Theirs),
            kumasi, segment,
            new CommunityMembership { Id = "m1", InstitutionId = Ours, CommunityId = "kumasi", MemberId = "ama", Status = "Approved", Role = "Member" },
            new CommunityMembership { Id = "m2", InstitutionId = Ours, CommunityId = "kumasi", MemberId = "kofi", Status = "Approved", Role = "Member" },
            new CommunityMembership { Id = "m3", InstitutionId = Ours, CommunityId = "kumasi", MemberId = "pending", Status = "Approved", Role = "Member" });

        // Everyone in the chapters who is Active ("esi" is in no chapter; "pending" is not Active).
        var (data, rows) = await Run(builder, Job(ReportTypes.Members, new() { [ReportParameters.Segment] = "seg-1" }));
        Assert.Equal(["ama", "kofi"], ReportRig.Column(data, rows, "First name"));

        // A requester scoped to the 2014 year group sees only the segment's members within 2014.
        var (d2, r2) = await Run(builder, Job(ReportTypes.Members, new() { [ReportParameters.Segment] = "seg-1" }, scoped: true, years: [2014]));
        Assert.Equal(["ama"], ReportRig.Column(d2, r2, "First name"));

        // A segment that does not exist describes no one rather than everyone.
        var (d3, r3) = await Run(builder, Job(ReportTypes.Members, new() { [ReportParameters.Segment] = "nope" }));
        Assert.Empty(ReportRig.Column(d3, r3, "First name"));
    }

    [Fact]
    public async Task A_community_without_extra_questions_gets_the_standard_roster_unchanged()
    {
        var builder = await Create(new Institution { Id = Ours, Name = "Grace", Slug = "grace" }, Person("ama"));

        var (data, _) = await Run(builder, Job(ReportTypes.Members));

        Assert.Equal("Last signed in", data.Columns.Last().Header);
    }

    [Fact]
    public async Task The_member_roster_shows_the_department_by_name_and_no_internal_ids()
    {
        var builder = await Create(Person("ama"), new Department { Id = "mining", InstitutionId = Ours, Name = "Mining Engineering" });

        var (data, rows) = await Run(builder, Job(ReportTypes.Members));

        Assert.Equal("Mining Engineering", ReportRig.Column(data, rows, "Department").Single());
        Assert.DoesNotContain(data.Columns, c => c.Header.Contains("Id", StringComparison.Ordinal));
    }

    [Fact]
    public async Task Member_filters_narrow_the_roster_and_text_filters_ignore_case()
    {
        var builder = await Create(
            Person("nurse", 2010, jobTitle: "Senior Nurse", location: "Kumasi"),
            Person("engineer", 2010, jobTitle: "Engineer", location: "Kumasi"),
            Person("old-nurse", 1990, jobTitle: "Nurse", location: "Accra"),
            Person("pending-nurse", 2010, "Pending", jobTitle: "Nurse", location: "Kumasi"));

        var (data, rows) = await Run(builder, Job(ReportTypes.Members, new()
        {
            [ReportParameters.Status] = "Active", [ReportParameters.YearFrom] = "2000", [ReportParameters.YearTo] = "2020",
            [ReportParameters.Profession] = "nurse", [ReportParameters.Location] = "KUMASI",
        }));

        Assert.Equal(["nurse"], ReportRig.Column(data, rows, "First name"));
    }

    [Fact]
    public async Task A_scoped_admin_gets_only_their_year_groups_and_their_communities_approved_members()
    {
        var builder = await Create(
            Person("in-year", 2014), Person("other-year", 1999), Person("in-community", 1999), Person("pending-in-community", 1999),
            new CommunityMembership { InstitutionId = Ours, CommunityId = "c1", MemberId = "in-community", Status = "Approved" },
            new CommunityMembership { InstitutionId = Ours, CommunityId = "c1", MemberId = "pending-in-community", Status = "Pending" });

        var (data, rows) = await Run(builder, Job(ReportTypes.Members, scoped: true, years: [2014], communities: ["c1"]));

        Assert.Equal(["in-community", "in-year"], ReportRig.Column(data, rows, "First name").Order());
    }

    [Fact]
    public async Task A_roster_longer_than_one_page_comes_out_whole_and_in_order()
    {
        var people = Enumerable.Range(0, 1203).Select(i => (object)Person($"m{i:D4}")).ToArray();

        var (data, rows) = await Run(await Create(people), Job(ReportTypes.Members));

        var names = ReportRig.Column(data, rows, "First name");
        Assert.Equal(1203, names.Distinct().Count());
        Assert.Equal(names.Order(), names);
    }

    // ── Dues standing ───────────────────────────────────────────────────────

    private static Campaign Dues(string id, int year, List<int>? yearGroups = null, string institution = Ours) => new()
    {
        Id = id, InstitutionId = institution, Title = $"Dues {year}", IsMembershipCampaign = true, MembershipYear = year, YearGroups = yearGroups,
    };

    private static Contribution Paid(string memberId, string campaignId, decimal amount = 100, string status = "Successful", DateTime? on = null, string institution = Ours) => new()
    {
        InstitutionId = institution, MemberId = memberId, CampaignId = campaignId, Amount = amount, NetAmountToInstitution = amount,
        Status = status, PaymentMethod = "Paystack", ConfirmedAt = on ?? DateTime.UtcNow, CreatedAt = on ?? DateTime.UtcNow,
    };

    [Fact]
    public async Task Dues_standing_says_who_has_paid_this_year_and_who_still_owes()
    {
        var builder = await Create(
            Dues("dues", ThisYear), Person("paid"), Person("owing"), Person("only-tried"),
            Paid("paid", "dues", 150), Paid("only-tried", "dues", status: "Pending"));

        var (data, rows) = await Run(builder, Job(ReportTypes.DuesStanding));

        var standing = ReportRig.Column(data, rows, "First name").Zip(ReportRig.Column(data, rows, "Standing")).ToDictionary(x => x.First!, x => x.Second);
        Assert.Equal("Paid", standing["paid"]);
        Assert.Equal("Owing", standing["owing"]);
        Assert.Equal("Owing", standing["only-tried"]);
        Assert.Equal(150m, ReportRig.Column(data, rows, "Amount paid").Single(v => v is not null));
    }

    [Fact]
    public async Task Dues_standing_leaves_out_people_the_dues_do_not_fall_on()
    {
        var builder = await Create(
            Dues("dues", ThisYear, yearGroups: [2014]),
            Person("targeted", 2014), Person("other-class", 2010), Person("not-approved", 2014, "Pending"), Person("stranger", 2014, institution: Theirs));

        var (data, rows) = await Run(builder, Job(ReportTypes.DuesStanding));

        Assert.Equal(["targeted"], ReportRig.Column(data, rows, "First name"));
    }

    [Fact]
    public async Task Dues_standing_can_list_only_those_owing_and_only_counts_the_chosen_year()
    {
        var builder = await Create(
            Dues("this", ThisYear), Dues("last", ThisYear - 1), Person("paid-last-year-only"), Person("paid-this-year"),
            Paid("paid-last-year-only", "last"), Paid("paid-this-year", "this"));

        var (data, rows) = await Run(builder, Job(ReportTypes.DuesStanding, new() { [ReportParameters.Status] = "Owing" }));

        Assert.Equal(["paid-last-year-only"], ReportRig.Column(data, rows, "First name"));
    }

    [Fact]
    public async Task Dues_standing_says_how_each_member_paid_and_counts_lifetime_from_any_year()
    {
        Contribution Plan(string member, string campaign, string plan, params int[] months)
        { var c = Paid(member, campaign); c.DuesPlan = plan; c.DuesMonths = months.Length == 0 ? null : [.. months]; return c; }
        var dues = Dues("this", ThisYear); dues.MonthlyAmount = 10;
        var builder = await Create(dues, Dues("last", ThisYear - 1), Person("life"), Person("year"), Person("months"),
            Plan("life", "last", "Lifetime"), Plan("year", "this", "Yearly"), Plan("months", "this", "Monthly", [.. Enumerable.Range(1, 12)]));

        var (data, rows) = await Run(builder, Job(ReportTypes.DuesStanding));

        Assert.All(ReportRig.Column(data, rows, "Standing"), standing => Assert.Equal("Paid", standing));
        var paidBy = ReportRig.Column(data, rows, "First name").Zip(ReportRig.Column(data, rows, "Paid by")).ToDictionary(x => x.First!, x => x.Second);
        Assert.Equal(("Lifetime", "Year", "Month"), (paidBy["life"], paidBy["year"], paidBy["months"]));
    }

    [Fact]
    public async Task With_no_dues_set_for_the_year_the_standing_report_is_empty_not_everyone_owing()
        => Assert.Empty((await Run(await Create(Person("ama")), Job(ReportTypes.DuesStanding))).Rows);

    // ── Payments ────────────────────────────────────────────────────────────

    [Fact]
    public async Task The_payments_ledger_covers_whole_days_at_both_ends_of_the_range()
    {
        var fund = new Campaign { Id = "fund", InstitutionId = Ours, Title = "Lab fund" };
        DateTime At(int day, int hour) => new(2026, 3, day, hour, 0, 0, DateTimeKind.Utc);
        var builder = await Create(fund, Person("ama"),
            Paid("ama", "fund", 1, on: At(9, 23)), Paid("ama", "fund", 2, on: At(10, 0)),
            Paid("ama", "fund", 3, on: At(11, 23)), Paid("ama", "fund", 4, on: At(12, 0)));

        var (data, rows) = await Run(builder, Job(ReportTypes.Payments, new() { [ReportParameters.From] = "2026-03-10", [ReportParameters.To] = "2026-03-11" }));

        Assert.Equal([2m, 3m], ReportRig.Column(data, rows, "Amount").Order());
    }

    [Fact]
    public async Task The_payments_ledger_names_the_payer_and_the_fundraiser_and_marks_dues()
    {
        var builder = await Create(
            new Campaign { Id = "fund", InstitutionId = Ours, Title = "Lab fund" }, Dues("dues", ThisYear), Person("ama"),
            Paid("ama", "fund"), Paid("ama", "dues"), Paid("ama", "fund", institution: Theirs));

        var (data, rows) = await Run(builder, Job(ReportTypes.Payments));

        Assert.Equal(2, rows.Count);
        Assert.All(ReportRig.Column(data, rows, "Paid by"), name => Assert.Equal("ama Mensah", name));
        Assert.Equal(["Dues", "Fundraiser"], ReportRig.Column(data, rows, "Kind").Order());
        Assert.Contains("Lab fund", ReportRig.Column(data, rows, "Paid towards"));
    }

    [Fact]
    public async Task The_payments_ledger_never_has_a_fee_or_net_column_because_institutions_receive_their_full_amount()
    {
        var builder = await Create(new Campaign { Id = "fund", InstitutionId = Ours, Title = "Lab fund" }, Person("ama"),
            Paid("ama", "fund", 100), Paid("ama", "fund", status: "Pending"));

        var (data, rows) = await Run(builder, Job(ReportTypes.Payments));

        var headers = data.Columns.Select(c => c.Header).ToList();
        Assert.Contains("Amount", headers);
        Assert.DoesNotContain(headers, h => System.Text.RegularExpressions.Regex.IsMatch(h, "(?i)fee|net|reached|deduct|charge|commission"));
        Assert.Equal(2, rows.Count);
    }

    // ── Pledges ─────────────────────────────────────────────────────────────

    private static readonly DateTime LongAgo = DateTime.UtcNow.AddDays(-30);

    private static Campaign Fund(string id, string title = "Endowment fund", bool allowPledges = true, List<int>? yearGroups = null, string institution = Ours) => new()
    {
        Id = id, InstitutionId = institution, Title = title, AllowPledges = allowPledges, YearGroups = yearGroups, Deadline = DateTime.UtcNow.AddYears(3),
    };

    private static Pledge Promise(string memberId, string campaignId, decimal amount, DateTime? due = null, string status = PledgeStatuses.Open, string institution = Ours) => new()
    {
        InstitutionId = institution, MemberId = memberId, CampaignId = campaignId, MemberName = $"{memberId} Mensah",
        Amount = amount, DueDate = due ?? DateTime.UtcNow.Date.AddMonths(6), Status = status, CreatedAt = LongAgo,
    };

    [Fact]
    public async Task The_pledges_report_has_the_pledgers_details_and_the_institutions_own_questions()
    {
        var institution = new Institution
        {
            Id = Ours, Name = "UMaT", Slug = "umat",
            RegistrationFields = [new() { Id = "chapter", Label = "Chapter" }, new() { Id = "profession", Label = "Profession" }],
        };
        var ama = Person("ama", year: 2009);
        ama.Program = "BSc Mining Engineering"; ama.Phone = "+233200000001"; ama.MemberNumber = "UM-001";
        ama.CustomFields = new() { ["chapter"] = "Tarkwa" };
        var builder = await Create(institution, Fund("endow"), ama,
            Promise("ama", "endow", 5000, due: new DateTime(2027, 6, 30, 0, 0, 0, DateTimeKind.Utc)), Paid("ama", "endow", 1500));

        var (data, rows) = await Run(builder, Job(ReportTypes.Pledges));

        var row = Assert.Single(rows);
        Assert.Equal("Endowment fund", ReportRig.Column(data, rows, "Fundraiser")[0]);
        Assert.Equal("UM-001", ReportRig.Column(data, rows, "Member number")[0]);
        Assert.Equal("BSc Mining Engineering", ReportRig.Column(data, rows, "Programme")[0]);
        Assert.Equal(2009, ReportRig.Column(data, rows, "Graduation year")[0]);
        Assert.Equal("+233200000001", ReportRig.Column(data, rows, "Phone")[0]);
        Assert.Equal("ama@x.com", ReportRig.Column(data, rows, "Email")[0]);
        Assert.Equal(5000m, ReportRig.Column(data, rows, "Amount pledged")[0]);
        Assert.Equal(1500m, ReportRig.Column(data, rows, "Paid so far")[0]);
        Assert.Equal(3500m, ReportRig.Column(data, rows, "Still to come")[0]);
        Assert.Equal(new DateTime(2027, 6, 30, 0, 0, 0, DateTimeKind.Utc), ReportRig.Column(data, rows, "Will pay by")[0]);
        Assert.Equal("Part-paid", ReportRig.Column(data, rows, "Status")[0]);
        Assert.Equal("Tarkwa", ReportRig.Column(data, rows, "Chapter")[0]);
        Assert.Null(ReportRig.Column(data, rows, "Profession")[0]);
    }

    [Fact]
    public async Task The_pledges_report_can_be_limited_to_one_fundraiser_a_status_and_a_pay_by_range()
    {
        DateTime Due(int month) => new(2027, month, 15, 0, 0, 0, DateTimeKind.Utc);
        var builder = await Create(Fund("endow"), Fund("library", "Library appeal"), Person("ama"), Person("kofi"), Person("esi"),
            Promise("ama", "endow", 1000, Due(3)), Promise("kofi", "endow", 2000, Due(6)), Promise("esi", "library", 3000, Due(6)),
            Promise("esi", "endow", 400, Due(6), status: PledgeStatuses.WrittenOff));

        var (data, rows) = await Run(builder, Job(ReportTypes.Pledges, new()
        {
            [ReportParameters.Fundraiser] = "endow", [ReportParameters.Status] = "Pledged",
            [ReportParameters.From] = "2027-06-01", [ReportParameters.To] = "2027-06-30",
        }));

        Assert.Equal(["kofi"], ReportRig.Column(data, rows, "First name"));
    }

    [Fact]
    public async Task The_pledges_report_never_shows_another_institutions_pledges_or_dues()
    {
        var builder = await Create(Fund("ours"), Fund("theirs", institution: Theirs), Dues("dues", ThisYear),
            Person("ama"), Person("stranger", institution: Theirs),
            Promise("ama", "ours", 100), Promise("stranger", "theirs", 300, institution: Theirs), Promise("ama", "dues", 50));

        var (data, rows) = await Run(builder, Job(ReportTypes.Pledges));

        Assert.Equal(["ama"], ReportRig.Column(data, rows, "First name"));
        Assert.Equal([100m], ReportRig.Column(data, rows, "Amount pledged"));
    }

    // The scoped (year-group / community) cases use a Postgres array match the in-memory test database can't run, as with the
    // other reports' scoped fundraiser filters; they are checked against Postgres instead.

    [Fact]
    public async Task Fundraiser_performance_keeps_pledged_and_still_to_come_apart_from_collected()
    {
        var endow = Fund("endow");
        endow.CollectedAmount = 600;
        var builder = await Create(endow, Fund("plain", "No pledges", allowPledges: false), Dues("dues", ThisYear),
            Person("ama"), Person("kofi"), Person("esi"),
            Promise("ama", "endow", 1000), Paid("ama", "endow", 600),
            Promise("kofi", "endow", 500),
            Promise("esi", "endow", 900, status: PledgeStatuses.Cancelled));

        var (data, rows) = await Run(builder, Job(ReportTypes.Fundraisers));

        var titles = ReportRig.Column(data, rows, "Title");
        object? Cell(string header, string title) => ReportRig.Column(data, rows, header)[titles.IndexOf(title)];
        Assert.Equal(600m, Cell("Collected", "Endowment fund"));
        Assert.Equal(1500m, Cell("Pledged", "Endowment fund"));       // live pledges only; the cancelled one is left out
        Assert.Equal(900m, Cell("Still to come", "Endowment fund"));  // 400 + 500
        Assert.Null(Cell("Pledged", "No pledges"));
        Assert.Null(Cell("Pledged", $"Dues {ThisYear}"));
    }

    // ── Platform ────────────────────────────────────────────────────────────

    [Fact]
    public async Task The_institutions_overview_counts_each_institutions_own_members_and_money()
    {
        var builder = await Create(
            new Institution { Id = Ours, Name = "Alpha", Slug = "alpha" }, new Institution { Id = Theirs, Name = "Beta", Slug = "beta" },
            Person("a1"), Person("a2", status: "Pending"), Person("b1", institution: Theirs),
            Paid("a1", "c", 100), Paid("a1", "c", 50, status: "Pending"), Paid("b1", "c", 30, institution: Theirs));

        var data = builder.Build(new ReportJob { ReportType = ReportTypes.PlatformInstitutions, Audience = ReportAudiences.Platform });
        var rows = await ReportRig.Rows(data);

        Assert.Equal(["Alpha", "Beta"], ReportRig.Column(data, rows, "Institution"));
        Assert.Equal([2, 1], ReportRig.Column(data, rows, "Members"));
        Assert.Equal([1, 1], ReportRig.Column(data, rows, "Approved members"));
        Assert.Equal([100m, 30m], ReportRig.Column(data, rows, "Collected, all time"));
    }

    [Fact]
    public async Task Revenue_by_institution_has_one_row_per_institution_per_month_of_successful_payments()
    {
        var march = new DateTime(2026, 3, 5, 0, 0, 0, DateTimeKind.Utc);
        var builder = await Create(
            new Institution { Id = Ours, Name = "Alpha", Slug = "alpha" },
            Paid("a", "c", 100, on: march), Paid("a", "c", 25, on: march.AddDays(3)), Paid("a", "c", 40, on: march.AddMonths(1)), Paid("a", "c", 999, "Failed", on: march),
            new StoreOrder { InstitutionId = Ours, Status = "Successful", TotalAmount = 60, PlatformFeeAmount = 3, ConfirmedAt = march, CreatedAt = march });

        var data = builder.Build(new ReportJob
        {
            ReportType = ReportTypes.PlatformRevenue, Audience = ReportAudiences.Platform,
            Parameters = new() { [ReportParameters.From] = "2026-01-01", [ReportParameters.To] = "2026-12-31" },
        });
        var rows = await ReportRig.Rows(data);

        Assert.Equal(["Mar 2026", "Apr 2026"], ReportRig.Column(data, rows, "Month"));
        Assert.Equal([185m, 40m], ReportRig.Column(data, rows, "Collected"));
        Assert.Equal([60m, 0m], ReportRig.Column(data, rows, "Store"));
        Assert.Equal([3, 1], ReportRig.Column(data, rows, "Payments"));
    }

    [Fact]
    public async Task Paid_event_tickets_are_money_collected_in_the_overview_and_the_monthly_revenue()
    {
        var march = new DateTime(2026, 3, 5, 0, 0, 0, DateTimeKind.Utc);
        var builder = await Create(
            new Institution { Id = Ours, Name = "Alpha", Slug = "alpha" },
            Paid("a", "c", 100, on: march),
            new EventRsvp { InstitutionId = Ours, EventId = "e", MemberId = "a", Status = EventRsvpStatuses.Confirmed, AmountPaid = 30, PlatformFeeAmount = 1, PaidAt = march, CreatedAt = march, TransactionRef = "t1" },
            new EventRsvp { InstitutionId = Ours, EventId = "e", MemberId = "b", Status = EventRsvpStatuses.PendingPayment, AmountPaid = 30, CreatedAt = march, TransactionRef = "t2" },
            new EventRsvp { InstitutionId = Ours, EventId = "e", MemberId = "c", Status = EventRsvpStatuses.Confirmed, AmountPaid = 0, PaidAt = march, CreatedAt = march });

        var overview = builder.Build(new ReportJob { ReportType = ReportTypes.PlatformInstitutions, Audience = ReportAudiences.Platform });
        Assert.Equal([130m], ReportRig.Column(overview, await ReportRig.Rows(overview), "Collected, all time"));

        var revenue = builder.Build(new ReportJob
        {
            ReportType = ReportTypes.PlatformRevenue, Audience = ReportAudiences.Platform,
            Parameters = new() { [ReportParameters.From] = "2026-01-01", [ReportParameters.To] = "2026-12-31" },
        });
        var rows = await ReportRig.Rows(revenue);
        Assert.Equal([30m], ReportRig.Column(revenue, rows, "Tickets"));
        Assert.Equal([130m], ReportRig.Column(revenue, rows, "Collected"));
        Assert.Equal([2], ReportRig.Column(revenue, rows, "Payments"));
    }

    [Fact]
    public async Task The_payments_export_lists_event_tickets_that_were_paid_for_or_tried_but_not_free_rsvps()
    {
        var at = new DateTime(2026, 3, 5, 0, 0, 0, DateTimeKind.Utc);
        var builder = await Create(
            new Institution { Id = Ours, Name = "Alpha", Slug = "alpha" },
            new EventRsvp { InstitutionId = Ours, EventId = "e", MemberId = "a", Status = EventRsvpStatuses.Confirmed, AmountPaid = 30, PaidAt = at, CreatedAt = at, TransactionRef = "t1" },
            new EventRsvp { InstitutionId = Ours, EventId = "e", MemberId = "b", Status = EventRsvpStatuses.PendingPayment, AmountPaid = 30, CreatedAt = at, TransactionRef = "t2" },
            new EventRsvp { InstitutionId = Ours, EventId = "e", MemberId = "c", Status = EventRsvpStatuses.Confirmed, AmountPaid = 0, PaidAt = at, CreatedAt = at });

        var all = builder.Build(new ReportJob { ReportType = ReportTypes.PlatformPayments, Audience = ReportAudiences.Platform });
        var rows = await ReportRig.Rows(all);
        Assert.Equal(["Event ticket", "Event ticket"], ReportRig.Column(all, rows, "Source"));

        var paid = builder.Build(new ReportJob
        {
            ReportType = ReportTypes.PlatformPayments, Audience = ReportAudiences.Platform,
            Parameters = new() { [ReportParameters.Status] = "Successful" },
        });
        Assert.Equal([30m], ReportRig.Column(paid, await ReportRig.Rows(paid), "Amount"));
    }

    // ── Ledger ──────────────────────────────────────────────────────────────

    private static object[] LedgerSeed()
    {
        var march = (int day) => new DateOnly(2026, 3, day);
        LedgerEntry Entry(string id, string direction, decimal amount, DateOnly date, string? category, string? activity = "act-home", string? counterparty = null, string? proof = null, string institution = Ours) => new()
        {
            Id = id, InstitutionId = institution, Direction = direction, Amount = amount, EntryDate = date, Month = new DateOnly(date.Year, date.Month, 1),
            ActivityId = activity, CategoryId = category, MethodId = "m-bank", Counterparty = counterparty, ProofUrl = proof, CreatedBy = "boss",
            CreatedAt = new DateTime(2026, 3, 20, 9, 0, 0, DateTimeKind.Utc),
        };
        var opening = Entry("opening", "Income", 8500m, new DateOnly(2025, 12, 31), null, activity: null);
        opening.Kind = "Opening"; opening.Description = "Opening balance";
        var voided = Entry("voided", "Expense", 250m, march(15), "c-food", counterparty: "Wrong caterer");
        voided.Status = "Voided"; voided.VoidReason = "Entered twice";
        return
        [
            new LedgerActivity { Id = "act-home", InstitutionId = Ours, Name = "Homecoming 2027" },
            new LedgerActivity { Id = "act-run", InstitutionId = Ours, Name = "Running costs" },
            new LedgerCategory { Id = "c-spons", InstitutionId = Ours, Name = "Sponsorship", Direction = "Income" },
            new LedgerCategory { Id = "c-food", InstitutionId = Ours, Name = "Catering", Direction = "Expense" },
            new LedgerMethod { Id = "m-bank", InstitutionId = Ours, Name = "Bank transfer" },
            new InstitutionStaff { Id = "boss", InstitutionId = Ours, FirstName = "Ama", LastName = "Boateng" },
            opening,
            Entry("in", "Income", 1000m, march(10), "c-spons", counterparty: "Brightside Ltd", proof: "https://files.example/r1.png"),
            Entry("out", "Expense", 400m, march(12), "c-food", counterparty: "Accra Caterers"),
            Entry("run", "Expense", 75m, march(20), "c-food", activity: "act-run", counterparty: "Printer"),
            voided,
            Entry("theirs", "Expense", 999m, march(11), "c-food", institution: Theirs),
        ];
    }

    private static List<string?> Ids(List<object?[]> rows, ReportData data) =>
        ReportRig.Column(data, rows, "From or to").Select(v => v as string).ToList();

    [Fact]
    public async Task The_ledger_report_lists_the_institutions_entries_oldest_first_with_money_in_and_out_apart()
    {
        var (data, rows) = await Run(await Create(LedgerSeed()), Job(ReportTypes.Ledger));

        Assert.Equal(["Opening balance", "Income", "Expense", "Expense"], ReportRig.Column(data, rows, "Type"));
        Assert.Equal([8500m, 1000m, null, null], ReportRig.Column(data, rows, "Money in"));
        Assert.Equal([null, null, 400m, 75m], ReportRig.Column(data, rows, "Money out"));
        Assert.Equal([null, "Homecoming 2027", "Homecoming 2027", "Running costs"], ReportRig.Column(data, rows, "Activity"));
        Assert.Equal([null, "Sponsorship", "Catering", "Catering"], ReportRig.Column(data, rows, "Category"));
        Assert.Equal("Bank transfer", ReportRig.Column(data, rows, "Method")[1]);
        Assert.Equal("Ama Boateng", ReportRig.Column(data, rows, "Recorded by")[1]);
        Assert.Equal("https://files.example/r1.png", ReportRig.Column(data, rows, "Receipt")[1]);
        Assert.All(ReportRig.Column(data, rows, "Status"), s => Assert.Equal("Recorded", s));
        Assert.DoesNotContain(999m, ReportRig.Column(data, rows, "Money out")); // another institution's entry
    }

    [Fact]
    public async Task Voided_entries_appear_only_when_asked_for_and_never_in_the_money_columns()
    {
        var builder = await Create(LedgerSeed());
        var (data, rows) = await Run(builder, Job(ReportTypes.Ledger, new() { [ReportParameters.IncludeVoided] = "true" }));

        Assert.Equal(5, rows.Count);
        var index = ReportRig.Column(data, rows, "Status").IndexOf("Voided");
        Assert.True(index >= 0);
        Assert.Null(ReportRig.Column(data, rows, "Money out")[index]);
        Assert.Equal(250m, ReportRig.Column(data, rows, "Voided amount")[index]);
        Assert.Equal("Entered twice", ReportRig.Column(data, rows, "Voided because")[index]);
        Assert.Equal(475m, ReportRig.Column(data, rows, "Money out").OfType<decimal>().Sum());
    }

    [Fact]
    public async Task The_ledger_report_takes_the_same_filters_as_the_page()
    {
        var builder = await Create(LedgerSeed());
        async Task<List<string?>> Who(Dictionary<string, string> p) { var (d, r) = await Run(builder, Job(ReportTypes.Ledger, p)); return Ids(r, d); }

        Assert.Equal(["Accra Caterers", "Printer"], await Who(new() { [ReportParameters.Direction] = "Expense" }));
        Assert.Equal(["Accra Caterers"], await Who(new() { [ReportParameters.Search] = "caterers" }));
        Assert.Equal(["Brightside Ltd"], await Who(new() { [ReportParameters.Search] = "homecoming", [ReportParameters.Direction] = "Income" })); // matches the activity's name
        Assert.Equal(["Printer"], await Who(new() { [ReportParameters.Activity] = "act-run" }));
        Assert.Equal(["Accra Caterers", "Printer"], await Who(new() { [ReportParameters.Proof] = "Without" }));
        Assert.Equal(["Brightside Ltd"], await Who(new() { [ReportParameters.Proof] = "With" }));
        Assert.Equal(["Accra Caterers", "Printer"], await Who(new() { [ReportParameters.From] = "2026-03-11" }));
        Assert.Equal(["Brightside Ltd"], await Who(new() { [ReportParameters.From] = "2026-03-01", [ReportParameters.To] = "2026-03-10" }));
        Assert.Equal(["Accra Caterers"], await Who(new() { [ReportParameters.MinAmount] = "100", [ReportParameters.MaxAmount] = "500", [ReportParameters.Direction] = "Expense" }));
        Assert.Equal(["Accra Caterers", "Printer"], await Who(new() { [ReportParameters.Category] = "c-food" }));
    }
}

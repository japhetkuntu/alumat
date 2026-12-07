using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Services;

namespace ReservEase.Alumni.PostgresDb.Tests;

/// <summary>
/// The parts of member grouping that do not need Postgres. Counting custom answers in SQL (jsonb_extract_path_text) can only run
/// against a real Postgres, so it is not covered here.
/// </summary>
public class MemberGroupingTests
{
    private static Institution Community(string yearMode = GraduationYearModes.Required, params RegistrationField[] fields)
    {
        var i = new Institution { RegistrationFields = fields.ToList() };
        i.UseGraduationYears(yearMode);
        return i;
    }

    private static readonly RegistrationField Chapter = new() { Id = "chapter", Label = "Chapter", Type = RegistrationFieldTypes.Select, Options = ["Accra", "Kumasi"] };
    private static readonly RegistrationField Profession = new() { Id = "profession", Label = "Profession", Type = RegistrationFieldTypes.Text };

    [Fact]
    public void Offers_the_communitys_own_questions_and_leaves_out_what_it_does_not_collect()
    {
        var dims = MemberGrouping.For(Community(GraduationYearModes.Off, Chapter, Profession), hasDepartments: false);
        var keys = dims.Select(d => d.Key).ToList();

        Assert.DoesNotContain("yearGroup", keys);
        Assert.DoesNotContain("department", keys);
        Assert.DoesNotContain("program", keys);
        Assert.Contains("location", keys);
        Assert.Equal(MemberDimensionKinds.Choice, dims.Single(d => d.Key == "q:chapter").Kind);
        Assert.Equal(MemberDimensionKinds.Text, dims.Single(d => d.Key == "q:profession").Kind);
        Assert.All(dims.Where(d => d.Key.StartsWith("q:")), d => Assert.True(d.IsCustom));
    }

    [Fact]
    public void Written_answers_group_regardless_of_case_and_spacing_and_blanks_are_not_provided()
    {
        var dim = MemberGrouping.Find(MemberGrouping.For(Community(GraduationYearModes.Required, Profession), false), "q:profession")!;
        var members = new[]
        {
            new Member { CustomFields = new() { ["profession"] = "Engineer" } },
            new Member { CustomFields = new() { ["profession"] = "engineer " } },
            new Member { CustomFields = new() { ["profession"] = "Geologist" } },
            new Member { CustomFields = null },
            new Member { CustomFields = new() { ["other"] = "x" } },
        };

        var groups = MemberGrouping.CountInMemory(members, dim);

        Assert.Equal(new[] { "engineer", "geologist", MemberGrouping.NotProvided }, groups.Select(g => g.Key));
        Assert.Equal(new[] { 2, 1, 2 }, groups.Select(g => g.Count));
        Assert.Equal("Engineer", groups[0].Label);
        Assert.Equal("not provided", groups[^1].Label.ToLowerInvariant());
        Assert.Equal("engineer", MemberGrouping.KeyOf(dim, members[1]));
        Assert.Equal(MemberGrouping.NotProvided, MemberGrouping.KeyOf(dim, members[3]));
    }

    [Fact]
    public void An_answer_typed_all_in_lower_case_is_shown_with_a_capital()
    {
        var dim = MemberGrouping.Find(MemberGrouping.For(Community(), false), "location")!;
        var groups = MemberGrouping.CountInMemory([new Member { Location = "kumasi" }, new Member { Location = "LONDON" }], dim);

        Assert.Contains(groups, g => g.Key == "kumasi" && g.Label == "Kumasi");
        Assert.Contains(groups, g => g.Key == "london" && g.Label == "LONDON");
    }

    [Fact]
    public void Year_groups_are_newest_first_and_a_missing_year_is_not_provided()
    {
        var dim = MemberGrouping.Find(MemberGrouping.For(Community(), false), "yearGroup")!;
        var members = new[] { 2009, 2021, 0, 2015, 2021 }.Select(y => new Member { GraduationYear = y });

        var groups = MemberGrouping.CountInMemory(members, dim);

        Assert.Equal(new[] { "2021", "2015", "2009", MemberGrouping.NotProvided }, groups.Select(g => g.Key));
        Assert.Equal(2, groups[0].Count);
    }

    [Fact]
    public void Past_the_limit_the_smallest_groups_fold_into_other_and_the_counts_still_add_up()
    {
        var dim = MemberGrouping.Find(MemberGrouping.For(Community(), false), "company")!;
        var members = Enumerable.Range(0, MemberGrouping.MaxGroups + 20)
            .SelectMany(i => Enumerable.Repeat(new Member { Company = $"Firm {i:000}" }, i < 10 ? 5 : 1))
            .ToList();

        var groups = MemberGrouping.CountInMemory(members, dim);

        Assert.Equal(MemberGrouping.MaxGroups, groups.Count);
        Assert.Equal(MemberGrouping.OtherKey, groups[^1].Key);
        Assert.Equal(members.Count, groups.Sum(g => g.Count));
        Assert.Equal(5, groups[0].Count);
    }

    [Fact]
    public void In_group_filters_match_the_group_keys_including_not_provided_and_other()
    {
        var dim = MemberGrouping.Find(MemberGrouping.For(Community(), false), "status")!;
        var members = new[] { "Active", "Active", "Pending", "Banned" }.Select(s => new Member { Status = s }).ToList();

        int Count(string key, IReadOnlyCollection<string>? shown = null) =>
            members.AsQueryable().Count(MemberGrouping.InGroup(dim, key, shown));

        Assert.Equal(2, Count("Active"));
        Assert.Equal(0, Count(MemberGrouping.NotProvided));
        Assert.Equal(1, Count(MemberGrouping.OtherKey, ["Active", "Pending"]));
    }

    [Fact]
    public void And_joins_two_filters_on_the_same_member()
    {
        var combined = MemberGrouping.And(m => m.Status == "Active", x => x.GraduationYear > 2010);
        var members = new[]
        {
            new Member { Status = "Active", GraduationYear = 2015 },
            new Member { Status = "Active", GraduationYear = 2005 },
            new Member { Status = "Pending", GraduationYear = 2015 },
        };

        Assert.Single(members.AsQueryable().Where(combined));
    }
}

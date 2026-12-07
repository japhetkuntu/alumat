using System.Linq.Expressions;
using System.Reflection;
using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;

namespace ReservEase.Alumni.PostgresDb.Sdk.Services;

/// <summary>Functions that only exist inside a database query. Calling them in ordinary code throws.</summary>
public static class AlumniDbFunctions
{
    /// <summary>
    /// One answer from <see cref="Member.CustomFields"/>, read by the database (<c>jsonb_extract_path_text</c>), so a query can
    /// filter, sort and group on what members wrote without loading their rows.
    /// </summary>
    public static string? AnswerOf(Dictionary<string, string>? answers, string key) =>
        throw new InvalidOperationException($"{nameof(AnswerOf)} can only be used inside a database query.");

    internal static readonly MethodInfo AnswerOfMethod = typeof(AlumniDbFunctions).GetMethod(nameof(AnswerOf))!;
}

/// <summary>How a dimension's values behave: a year sorts as a number, a written answer is matched without regard to case or spacing.</summary>
public static class MemberDimensionKinds
{
    public const string Year = "year";
    public const string Choice = "choice";
    public const string Text = "text";
}

/// <summary>
/// One thing administrators can group members by: a profile field everyone has, or one of the community's own questions.
/// <see cref="Value"/> is the group key the database computes; <see cref="Compute"/> is the same key worked out for a member
/// already in memory, and the two must always agree.
/// </summary>
public sealed record MemberDimension(
    string Key,
    string Label,
    string Kind,
    Expression<Func<Member, string?>> Value,
    Func<Member, string?> Compute,
    Expression<Func<Member, string?>>? Display = null,
    bool IsCustom = false,
    Func<Member, string?>? Original = null);

/// <summary>One group: its key (what to filter by), how to show it, and how many members are in it.</summary>
public sealed record MemberGroupCount(string Key, string Label, int Count);

/// <summary>
/// Grouping members by any of their datapoints. Counting happens in the database as a single GROUP BY over the members the
/// administrator may see, so it costs the same whether a community has a hundred members or fifty thousand; members themselves
/// are only read a page at a time when a group is opened.
/// </summary>
public static class MemberGrouping
{
    /// <summary>The key of the group of members who have not given this datapoint.</summary>
    public const string NotProvided = "__none";

    /// <summary>Written answers can vary endlessly; past this many groups the smallest are folded into "Other".</summary>
    public const int MaxGroups = 100;

    public const string OtherKey = "__other";

    /// <summary>The dimensions this community can group by. Anything it does not collect is left out.</summary>
    public static List<MemberDimension> For(Institution institution, bool hasDepartments)
    {
        var list = new List<MemberDimension>();

        if (institution.GraduationYearMode != GraduationYearModes.Off)
            list.Add(new("yearGroup", "Year group", MemberDimensionKinds.Year,
                m => m.GraduationYear == 0 ? null : m.GraduationYear.ToString(),
                m => m.GraduationYear == 0 ? null : m.GraduationYear.ToString()));

        if (hasDepartments)
            list.Add(new("department", "Department", MemberDimensionKinds.Choice,
                m => m.DepartmentId == "" ? null : m.DepartmentId,
                m => string.IsNullOrEmpty(m.DepartmentId) ? null : m.DepartmentId));

        if (institution.ProgramOfStudyEnabled)
            list.Add(TextColumn("program", "Programme", m => m.Program, m => m.Program));

        list.Add(new("status", "Status", MemberDimensionKinds.Choice, m => m.Status, m => m.Status));
        list.Add(new("membership", "Membership", MemberDimensionKinds.Choice,
            m => m.IsMembershipActive ? "Active" : "Not active",
            m => m.IsMembershipActive ? "Active" : "Not active"));
        list.Add(new("employment", "Employment status", MemberDimensionKinds.Choice,
            m => m.EmploymentStatus == "" ? null : m.EmploymentStatus,
            m => string.IsNullOrEmpty(m.EmploymentStatus) ? null : m.EmploymentStatus));
        list.Add(TextColumn("location", "Location", m => m.Location, m => m.Location));
        list.Add(TextColumn("company", "Employer", m => m.Company, m => m.Company));
        list.Add(TextColumn("jobTitle", "Job title", m => m.JobTitle, m => m.JobTitle));
        list.Add(TextColumn("house", "House", m => m.House, m => m.House));
        list.Add(new("studentStatus", "Day or boarding", MemberDimensionKinds.Choice,
            m => m.StudentStatus == "" ? null : m.StudentStatus,
            m => string.IsNullOrEmpty(m.StudentStatus) ? null : m.StudentStatus));
        list.Add(new("joinedYear", "Year joined", MemberDimensionKinds.Year,
            m => m.CreatedAt.Year.ToString(),
            m => m.CreatedAt.Year.ToString()));

        foreach (var field in institution.RegistrationFields)
            list.Add(CustomField(field));

        return list;
    }

    public static MemberDimension? Find(IEnumerable<MemberDimension> dimensions, string? key) =>
        string.IsNullOrWhiteSpace(key) ? null : dimensions.FirstOrDefault(d => string.Equals(d.Key, key, StringComparison.Ordinal));

    /// <summary>
    /// Counts the members of <paramref name="members"/> in each group of <paramref name="dimension"/>, in one query. Labels are
    /// filled in later by the caller for keys that are ids (departments); written answers carry the way someone actually wrote them.
    /// </summary>
    public static async Task<List<MemberGroupCount>> CountAsync(IQueryable<Member> members, MemberDimension dimension, CancellationToken ct = default)
    {
        var rows = await members.GroupBy(dimension.Value).Select(GroupSelector(dimension)).ToListAsync(ct);
        return Shape(dimension, rows.Select(r => (r.Key, r.Label, r.Count)));
    }

    /// <summary>The same groups as <see cref="CountAsync"/>, for members already loaded (when a filter can only be judged in memory).</summary>
    public static List<MemberGroupCount> CountInMemory(IEnumerable<Member> members, MemberDimension dimension)
    {
        var original = dimension.Original;
        return Shape(dimension, members
            .GroupBy(m => dimension.Compute(m) ?? "")
            .Select(g => (Key: (string?)g.Key, Label: original is null ? null : g.Select(m => original(m)?.Trim()).Where(v => !string.IsNullOrEmpty(v)).Max(StringComparer.Ordinal), Count: g.Count())));
    }

    private static List<MemberGroupCount> Shape(MemberDimension dimension, IEnumerable<(string? Key, string? Label, int Count)> raw)
    {
        var rows = raw.ToList();
        // "" and null both mean the member left it blank.
        var none = rows.Where(r => string.IsNullOrEmpty(r.Key)).Sum(r => r.Count);
        var groups = rows.Where(r => !string.IsNullOrEmpty(r.Key))
            .Select(r => new MemberGroupCount(r.Key!, Tidy(string.IsNullOrWhiteSpace(r.Label) ? r.Key! : r.Label!.Trim()), r.Count))
            .ToList();

        groups = dimension.Kind == MemberDimensionKinds.Year
            ? groups.OrderByDescending(g => int.TryParse(g.Key, out var y) ? y : 0).ToList()
            : groups.OrderByDescending(g => g.Count).ThenBy(g => g.Label, StringComparer.OrdinalIgnoreCase).ToList();

        if (groups.Count > MaxGroups)
        {
            var rest = groups.Skip(MaxGroups - 1).Sum(g => g.Count);
            groups = groups.Take(MaxGroups - 1).Append(new MemberGroupCount(OtherKey, "Other", rest)).ToList();
        }
        if (none > 0) groups.Add(new MemberGroupCount(NotProvided, "Not provided", none));
        return groups;
    }

    /// <summary>
    /// Only the members in one group of <paramref name="dimension"/>. "Other" is every value outside <paramref name="shownKeys"/>
    /// (the groups that were listed by name), so its members always add up to its count.
    /// </summary>
    public static Expression<Func<Member, bool>> InGroup(MemberDimension dimension, string groupKey, IReadOnlyCollection<string>? shownKeys = null)
    {
        var p = dimension.Value.Parameters[0];
        var value = dimension.Value.Body;
        var nullString = Expression.Constant(null, typeof(string));
        var empty = Expression.Constant("", typeof(string));
        var blank = Expression.OrElse(Expression.Equal(value, nullString), Expression.Equal(value, empty));

        Expression body;
        if (groupKey == NotProvided)
            body = blank;
        else if (groupKey == OtherKey)
        {
            var keys = (shownKeys ?? []).Where(k => k != OtherKey && k != NotProvided).ToList();
            var contains = Expression.Call(typeof(Enumerable), nameof(Enumerable.Contains), [typeof(string)], Captured(keys), value);
            body = Expression.AndAlso(Expression.Not(blank), Expression.Not(contains));
        }
        else
        {
            var wanted = dimension.Kind == MemberDimensionKinds.Text ? groupKey.Trim().ToLowerInvariant() : groupKey;
            body = Expression.Equal(value, Captured(wanted));
        }
        return Expression.Lambda<Func<Member, bool>>(body, p);
    }

    /// <summary>Puts the members in group order, so one page of a grouped list is never split across distant pages.</summary>
    public static IOrderedQueryable<Member> OrderByGroup(IQueryable<Member> members, MemberDimension dimension) =>
        dimension.Kind == MemberDimensionKinds.Year
            ? members.OrderByDescending(dimension.Value).ThenBy(m => m.LastName).ThenBy(m => m.FirstName)
            : members.OrderBy(dimension.Value).ThenBy(m => m.LastName).ThenBy(m => m.FirstName);

    /// <summary>Joins two filters on the same member into one, so the result can still go to the repository as a single predicate.</summary>
    public static Expression<Func<Member, bool>> And(Expression<Func<Member, bool>> left, Expression<Func<Member, bool>> right)
    {
        var p = left.Parameters[0];
        var rightBody = new ReplaceParameter(right.Parameters[0], p).Visit(right.Body)!;
        return Expression.Lambda<Func<Member, bool>>(Expression.AndAlso(left.Body, rightBody), p);
    }

    /// <summary>The group key for a member already loaded, the same as the database computes it (blank becomes <see cref="NotProvided"/>).</summary>
    public static string KeyOf(MemberDimension dimension, Member member)
    {
        var v = dimension.Compute(member);
        return string.IsNullOrEmpty(v) ? NotProvided : v;
    }

    // ── internals ──

    /// <summary>A label someone typed all in lower case ("engineer") is shown with a capital, since the group mixes spellings anyway.</summary>
    private static string Tidy(string label) =>
        label.Length > 0 && label == label.ToLowerInvariant() && char.IsLetter(label[0]) ? char.ToUpperInvariant(label[0]) + label[1..] : label;

    private static MemberDimension TextColumn(string key, string label, Expression<Func<Member, string?>> column, Func<Member, string?> read)
    {
        // lower(btrim(col)): "Kumasi", "kumasi " and "KUMASI" are one group. The label keeps someone's own spelling.
        var p = column.Parameters[0];
        var trimmed = Expression.Call(column.Body, typeof(string).GetMethod(nameof(string.Trim), Type.EmptyTypes)!);
        var lowered = Expression.Call(trimmed, typeof(string).GetMethod(nameof(string.ToLower), Type.EmptyTypes)!);
        var value = Expression.Lambda<Func<Member, string?>>(lowered, p);
        var display = Expression.Lambda<Func<Member, string?>>(trimmed, p);
        return new(key, label, MemberDimensionKinds.Text, value, m => read(m)?.Trim().ToLowerInvariant(), display, Original: read);
    }

    private static MemberDimension CustomField(RegistrationField field)
    {
        var id = field.Id;
        var p = Expression.Parameter(typeof(Member), "m");
        var answer = Expression.Call(AlumniDbFunctions.AnswerOfMethod,
            Expression.Property(p, nameof(Member.CustomFields)), Captured(id));
        var key = $"q:{id}";

        if (field.Type == RegistrationFieldTypes.Select)
        {
            // Answers to a choice question are already stored as the listed option, so they group exactly.
            return new(key, field.Label, MemberDimensionKinds.Choice,
                Expression.Lambda<Func<Member, string?>>(answer, p),
                m => m.CustomFields is not null && m.CustomFields.TryGetValue(id, out var v) ? v : null,
                IsCustom: true);
        }

        var trimmed = Expression.Call(answer, typeof(string).GetMethod(nameof(string.Trim), Type.EmptyTypes)!);
        var lowered = Expression.Call(trimmed, typeof(string).GetMethod(nameof(string.ToLower), Type.EmptyTypes)!);
        return new(key, field.Label, MemberDimensionKinds.Text,
            Expression.Lambda<Func<Member, string?>>(lowered, p),
            m => m.CustomFields is not null && m.CustomFields.TryGetValue(id, out var v) ? v?.Trim().ToLowerInvariant() : null,
            Expression.Lambda<Func<Member, string?>>(trimmed, p),
            IsCustom: true,
            Original: m => m.CustomFields is not null && m.CustomFields.TryGetValue(id, out var v) ? v : null);
    }

    private sealed class GroupRow
    {
        public string? Key { get; set; }
        public string? Label { get; set; }
        public int Count { get; set; }
    }

    private static readonly MethodInfo CountMethod = typeof(Enumerable).GetMethods()
        .Single(m => m.Name == nameof(Enumerable.Count) && m.GetParameters().Length == 1).MakeGenericMethod(typeof(Member));

    private static readonly MethodInfo MaxMethod = typeof(Enumerable).GetMethods()
        .Single(m => m.Name == nameof(Enumerable.Max) && m.IsGenericMethodDefinition && m.GetGenericArguments().Length == 2 && m.GetParameters().Length == 2)
        .MakeGenericMethod(typeof(Member), typeof(string));

    /// <summary>g => new GroupRow { Key = g.Key, Count = g.Count(), Label = g.Max(display) }, built by hand because the display column varies.</summary>
    private static Expression<Func<IGrouping<string?, Member>, GroupRow>> GroupSelector(MemberDimension dimension)
    {
        var g = Expression.Parameter(typeof(IGrouping<string?, Member>), "g");
        var bindings = new List<MemberBinding>
        {
            Expression.Bind(typeof(GroupRow).GetProperty(nameof(GroupRow.Key))!, Expression.Property(g, nameof(IGrouping<string, Member>.Key))),
            Expression.Bind(typeof(GroupRow).GetProperty(nameof(GroupRow.Count))!, Expression.Call(CountMethod, g)),
        };
        if (dimension.Display is not null)
            bindings.Add(Expression.Bind(typeof(GroupRow).GetProperty(nameof(GroupRow.Label))!, Expression.Call(MaxMethod, g, dimension.Display)));
        return Expression.Lambda<Func<IGrouping<string?, Member>, GroupRow>>(
            Expression.MemberInit(Expression.New(typeof(GroupRow)), bindings), g);
    }

    /// <summary>A value the query reads as a parameter (not baked into the SQL text), so plans are reused and nothing is injected.</summary>
    private static Expression Captured<T>(T value)
    {
        var box = new Box<T>(value);
        return Expression.Property(Expression.Constant(box), nameof(Box<T>.Value));
    }

    private sealed class Box<T>(T value) { public T Value { get; } = value; }

    private sealed class ReplaceParameter(ParameterExpression from, ParameterExpression to) : ExpressionVisitor
    {
        protected override Expression VisitParameter(ParameterExpression node) => node == from ? to : base.VisitParameter(node);
    }
}

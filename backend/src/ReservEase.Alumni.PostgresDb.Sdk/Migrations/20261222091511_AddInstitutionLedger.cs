using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace ReservEase.Alumni.PostgresDb.Sdk.Migrations
{
    /// <inheritdoc />
    public partial class AddInstitutionLedger : Migration
    {
        private static readonly (string Table, string Column)[] TrigramTargets =
        [
            ("LedgerEntries", "Counterparty"), ("LedgerEntries", "Description"), ("LedgerEntries", "Reference"),
            ("LedgerActivities", "Name"),
        ];

        private static string IndexName(string table, string column) => $"ix_{table.ToLowerInvariant()}_{column.ToLowerInvariant()}_trgm";

        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "LedgerActivities",
                schema: "alumni",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    InstitutionId = table.Column<string>(type: "text", nullable: false),
                    Name = table.Column<string>(type: "text", nullable: false),
                    Description = table.Column<string>(type: "text", nullable: true),
                    Status = table.Column<string>(type: "text", nullable: false),
                    StartDate = table.Column<DateOnly>(type: "date", nullable: true),
                    EndDate = table.Column<DateOnly>(type: "date", nullable: true),
                    YearGroup = table.Column<int>(type: "integer", nullable: true),
                    CommunityId = table.Column<string>(type: "text", nullable: true),
                    CreatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                    CreatedBy = table.Column<string>(type: "text", nullable: false),
                    UpdatedBy = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_LedgerActivities", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "LedgerBalances",
                schema: "alumni",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    InstitutionId = table.Column<string>(type: "text", nullable: false),
                    Month = table.Column<DateOnly>(type: "date", nullable: false),
                    ActivityId = table.Column<string>(type: "text", nullable: false),
                    CategoryId = table.Column<string>(type: "text", nullable: false),
                    Direction = table.Column<string>(type: "text", nullable: false),
                    Total = table.Column<decimal>(type: "numeric(18,4)", precision: 18, scale: 4, nullable: false),
                    EntryCount = table.Column<int>(type: "integer", nullable: false),
                    CreatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                    CreatedBy = table.Column<string>(type: "text", nullable: false),
                    UpdatedBy = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_LedgerBalances", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "LedgerCategories",
                schema: "alumni",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    InstitutionId = table.Column<string>(type: "text", nullable: false),
                    Name = table.Column<string>(type: "text", nullable: false),
                    Direction = table.Column<string>(type: "text", nullable: false),
                    IsRetired = table.Column<bool>(type: "boolean", nullable: false),
                    SortOrder = table.Column<int>(type: "integer", nullable: false),
                    CreatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                    CreatedBy = table.Column<string>(type: "text", nullable: false),
                    UpdatedBy = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_LedgerCategories", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "LedgerEntries",
                schema: "alumni",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    InstitutionId = table.Column<string>(type: "text", nullable: false),
                    Kind = table.Column<string>(type: "text", nullable: false),
                    Direction = table.Column<string>(type: "text", nullable: false),
                    ActivityId = table.Column<string>(type: "text", nullable: true),
                    CategoryId = table.Column<string>(type: "text", nullable: true),
                    MethodId = table.Column<string>(type: "text", nullable: true),
                    Amount = table.Column<decimal>(type: "numeric(18,4)", precision: 18, scale: 4, nullable: false),
                    EntryDate = table.Column<DateOnly>(type: "date", nullable: false),
                    Month = table.Column<DateOnly>(type: "date", nullable: false),
                    Counterparty = table.Column<string>(type: "text", nullable: true),
                    Description = table.Column<string>(type: "text", nullable: true),
                    Reference = table.Column<string>(type: "text", nullable: true),
                    ProofUrl = table.Column<string>(type: "text", nullable: true),
                    CampaignId = table.Column<string>(type: "text", nullable: true),
                    Status = table.Column<string>(type: "text", nullable: false),
                    VoidReason = table.Column<string>(type: "text", nullable: true),
                    VoidedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                    VoidedBy = table.Column<string>(type: "text", nullable: true),
                    CorrectsEntryId = table.Column<string>(type: "text", nullable: true),
                    CreatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                    CreatedBy = table.Column<string>(type: "text", nullable: false),
                    UpdatedBy = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_LedgerEntries", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "LedgerMethods",
                schema: "alumni",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    InstitutionId = table.Column<string>(type: "text", nullable: false),
                    Name = table.Column<string>(type: "text", nullable: false),
                    IsRetired = table.Column<bool>(type: "boolean", nullable: false),
                    SortOrder = table.Column<int>(type: "integer", nullable: false),
                    CreatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                    CreatedBy = table.Column<string>(type: "text", nullable: false),
                    UpdatedBy = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_LedgerMethods", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "LedgerSettings",
                schema: "alumni",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    InstitutionId = table.Column<string>(type: "text", nullable: false),
                    CurrencyCode = table.Column<string>(type: "text", nullable: false),
                    FinancialYearStartMonth = table.Column<int>(type: "integer", nullable: false),
                    ProofRule = table.Column<string>(type: "text", nullable: false),
                    ProofThreshold = table.Column<decimal>(type: "numeric(18,4)", precision: 18, scale: 4, nullable: true),
                    SetupCompletedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                    CreatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                    CreatedBy = table.Column<string>(type: "text", nullable: false),
                    UpdatedBy = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_LedgerSettings", x => x.Id);
                });

            migrationBuilder.CreateIndex(
                name: "IX_LedgerActivities_InstitutionId",
                schema: "alumni",
                table: "LedgerActivities",
                column: "InstitutionId");

            migrationBuilder.CreateIndex(
                name: "IX_LedgerActivities_InstitutionId_Status",
                schema: "alumni",
                table: "LedgerActivities",
                columns: new[] { "InstitutionId", "Status" });

            migrationBuilder.CreateIndex(
                name: "IX_LedgerBalances_InstitutionId",
                schema: "alumni",
                table: "LedgerBalances",
                column: "InstitutionId");

            migrationBuilder.CreateIndex(
                name: "IX_LedgerBalances_InstitutionId_Month_ActivityId_CategoryId_Di~",
                schema: "alumni",
                table: "LedgerBalances",
                columns: new[] { "InstitutionId", "Month", "ActivityId", "CategoryId", "Direction" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_LedgerCategories_InstitutionId",
                schema: "alumni",
                table: "LedgerCategories",
                column: "InstitutionId");

            migrationBuilder.CreateIndex(
                name: "IX_LedgerCategories_InstitutionId_Direction_SortOrder",
                schema: "alumni",
                table: "LedgerCategories",
                columns: new[] { "InstitutionId", "Direction", "SortOrder" });

            migrationBuilder.CreateIndex(
                name: "IX_LedgerEntries_Active",
                schema: "alumni",
                table: "LedgerEntries",
                columns: new[] { "InstitutionId", "EntryDate" },
                filter: "\"Status\" = 'Active'");

            migrationBuilder.CreateIndex(
                name: "IX_LedgerEntries_CorrectsEntryId",
                schema: "alumni",
                table: "LedgerEntries",
                column: "CorrectsEntryId");

            migrationBuilder.CreateIndex(
                name: "IX_LedgerEntries_InstitutionId",
                schema: "alumni",
                table: "LedgerEntries",
                column: "InstitutionId");

            migrationBuilder.CreateIndex(
                name: "IX_LedgerEntries_InstitutionId_ActivityId_EntryDate",
                schema: "alumni",
                table: "LedgerEntries",
                columns: new[] { "InstitutionId", "ActivityId", "EntryDate" },
                descending: new[] { false, false, true });

            migrationBuilder.CreateIndex(
                name: "IX_LedgerEntries_InstitutionId_Amount_Id",
                schema: "alumni",
                table: "LedgerEntries",
                columns: new[] { "InstitutionId", "Amount", "Id" },
                descending: new[] { false, true, true });

            migrationBuilder.CreateIndex(
                name: "IX_LedgerEntries_InstitutionId_CategoryId_EntryDate",
                schema: "alumni",
                table: "LedgerEntries",
                columns: new[] { "InstitutionId", "CategoryId", "EntryDate" },
                descending: new[] { false, false, true });

            migrationBuilder.CreateIndex(
                name: "IX_LedgerEntries_InstitutionId_Direction_EntryDate",
                schema: "alumni",
                table: "LedgerEntries",
                columns: new[] { "InstitutionId", "Direction", "EntryDate" },
                descending: new[] { false, false, true });

            migrationBuilder.CreateIndex(
                name: "IX_LedgerEntries_InstitutionId_EntryDate_Id",
                schema: "alumni",
                table: "LedgerEntries",
                columns: new[] { "InstitutionId", "EntryDate", "Id" },
                descending: new[] { false, true, true });

            migrationBuilder.CreateIndex(
                name: "IX_LedgerMethods_InstitutionId",
                schema: "alumni",
                table: "LedgerMethods",
                column: "InstitutionId");

            migrationBuilder.CreateIndex(
                name: "IX_LedgerMethods_InstitutionId_SortOrder",
                schema: "alumni",
                table: "LedgerMethods",
                columns: new[] { "InstitutionId", "SortOrder" });

            migrationBuilder.CreateIndex(
                name: "IX_LedgerSettings_InstitutionId",
                schema: "alumni",
                table: "LedgerSettings",
                column: "InstitutionId",
                unique: true);

            // Search types words in any order and matches anywhere in the text, which is a lower(column) LIKE '%word%' (see TextSearch).
            // A plain btree index cannot serve that, so each searched column gets a trigram index on the same expression, as in
            // AddSearchTrigramIndexes. The table is new and empty, so these can be created inside the migration's transaction.
            migrationBuilder.Sql("CREATE EXTENSION IF NOT EXISTS pg_trgm;");
            foreach (var (table, column) in TrigramTargets)
            {
                migrationBuilder.Sql(
                    $"CREATE INDEX IF NOT EXISTS \"{IndexName(table, column)}\" " +
                    $"ON alumni.\"{table}\" USING gin (lower(\"{column}\") gin_trgm_ops);");
            }
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            // Dropping the tables drops their indexes; the shared pg_trgm extension is left in place because other tables use it.
            migrationBuilder.DropTable(
                name: "LedgerActivities",
                schema: "alumni");

            migrationBuilder.DropTable(
                name: "LedgerBalances",
                schema: "alumni");

            migrationBuilder.DropTable(
                name: "LedgerCategories",
                schema: "alumni");

            migrationBuilder.DropTable(
                name: "LedgerEntries",
                schema: "alumni");

            migrationBuilder.DropTable(
                name: "LedgerMethods",
                schema: "alumni");

            migrationBuilder.DropTable(
                name: "LedgerSettings",
                schema: "alumni");
        }
    }
}

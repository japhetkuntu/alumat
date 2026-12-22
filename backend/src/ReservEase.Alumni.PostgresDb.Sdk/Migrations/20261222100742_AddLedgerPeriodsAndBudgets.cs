using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace ReservEase.Alumni.PostgresDb.Sdk.Migrations
{
    /// <inheritdoc />
    public partial class AddLedgerPeriodsAndBudgets : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<DateOnly>(
                name: "ClosedThrough",
                schema: "alumni",
                table: "LedgerSettings",
                type: "date",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "LedgerBudgetLines",
                schema: "alumni",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    InstitutionId = table.Column<string>(type: "text", nullable: false),
                    ActivityId = table.Column<string>(type: "text", nullable: false),
                    CategoryId = table.Column<string>(type: "text", nullable: false),
                    Planned = table.Column<decimal>(type: "numeric(18,4)", precision: 18, scale: 4, nullable: false),
                    Note = table.Column<string>(type: "text", nullable: true),
                    CreatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                    CreatedBy = table.Column<string>(type: "text", nullable: false),
                    UpdatedBy = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_LedgerBudgetLines", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "LedgerPeriodEvents",
                schema: "alumni",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    InstitutionId = table.Column<string>(type: "text", nullable: false),
                    Action = table.Column<string>(type: "text", nullable: false),
                    ClosedThrough = table.Column<DateOnly>(type: "date", nullable: true),
                    PreviousClosedThrough = table.Column<DateOnly>(type: "date", nullable: true),
                    Reason = table.Column<string>(type: "text", nullable: true),
                    CreatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                    CreatedBy = table.Column<string>(type: "text", nullable: false),
                    UpdatedBy = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_LedgerPeriodEvents", x => x.Id);
                });

            migrationBuilder.CreateIndex(
                name: "IX_LedgerBudgetLines_InstitutionId",
                schema: "alumni",
                table: "LedgerBudgetLines",
                column: "InstitutionId");

            migrationBuilder.CreateIndex(
                name: "IX_LedgerBudgetLines_InstitutionId_ActivityId_CategoryId",
                schema: "alumni",
                table: "LedgerBudgetLines",
                columns: new[] { "InstitutionId", "ActivityId", "CategoryId" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_LedgerPeriodEvents_InstitutionId",
                schema: "alumni",
                table: "LedgerPeriodEvents",
                column: "InstitutionId");

            migrationBuilder.CreateIndex(
                name: "IX_LedgerPeriodEvents_InstitutionId_CreatedAt",
                schema: "alumni",
                table: "LedgerPeriodEvents",
                columns: new[] { "InstitutionId", "CreatedAt" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "LedgerBudgetLines",
                schema: "alumni");

            migrationBuilder.DropTable(
                name: "LedgerPeriodEvents",
                schema: "alumni");

            migrationBuilder.DropColumn(
                name: "ClosedThrough",
                schema: "alumni",
                table: "LedgerSettings");
        }
    }
}

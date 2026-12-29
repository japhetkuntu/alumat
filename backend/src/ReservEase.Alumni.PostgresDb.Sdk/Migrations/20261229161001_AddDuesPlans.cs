using System.Collections.Generic;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace ReservEase.Alumni.PostgresDb.Sdk.Migrations
{
    /// <inheritdoc />
    public partial class AddDuesPlans : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "DuesMonthCount",
                schema: "alumni",
                table: "PaymentTransactions",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "DuesPlan",
                schema: "alumni",
                table: "PaymentTransactions",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<List<int>>(
                name: "DuesMonths",
                schema: "alumni",
                table: "Contributions",
                type: "integer[]",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "DuesPlan",
                schema: "alumni",
                table: "Contributions",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<decimal>(
                name: "LifetimeAmount",
                schema: "alumni",
                table: "Campaigns",
                type: "numeric",
                nullable: true);

            migrationBuilder.AddColumn<decimal>(
                name: "MonthlyAmount",
                schema: "alumni",
                table: "Campaigns",
                type: "numeric",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "MonthlyFromMonth",
                schema: "alumni",
                table: "Campaigns",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<decimal>(
                name: "PensionerLifetimeAmount",
                schema: "alumni",
                table: "Campaigns",
                type: "numeric",
                nullable: true);

            migrationBuilder.AddColumn<decimal>(
                name: "PensionerMonthlyAmount",
                schema: "alumni",
                table: "Campaigns",
                type: "numeric",
                nullable: true);

            migrationBuilder.CreateIndex(
                name: "IX_Contributions_InstitutionId_DuesPlan",
                schema: "alumni",
                table: "Contributions",
                columns: new[] { "InstitutionId", "DuesPlan" },
                filter: "\"DuesPlan\" = 'Lifetime'");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_Contributions_InstitutionId_DuesPlan",
                schema: "alumni",
                table: "Contributions");

            migrationBuilder.DropColumn(
                name: "DuesMonthCount",
                schema: "alumni",
                table: "PaymentTransactions");

            migrationBuilder.DropColumn(
                name: "DuesPlan",
                schema: "alumni",
                table: "PaymentTransactions");

            migrationBuilder.DropColumn(
                name: "DuesMonths",
                schema: "alumni",
                table: "Contributions");

            migrationBuilder.DropColumn(
                name: "DuesPlan",
                schema: "alumni",
                table: "Contributions");

            migrationBuilder.DropColumn(
                name: "LifetimeAmount",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "MonthlyAmount",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "MonthlyFromMonth",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "PensionerLifetimeAmount",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "PensionerMonthlyAmount",
                schema: "alumni",
                table: "Campaigns");
        }
    }
}

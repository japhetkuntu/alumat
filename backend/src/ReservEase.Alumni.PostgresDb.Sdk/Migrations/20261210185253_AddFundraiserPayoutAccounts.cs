using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace ReservEase.Alumni.PostgresDb.Sdk.Migrations
{
    /// <inheritdoc />
    public partial class AddFundraiserPayoutAccounts : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<bool>(
                name: "FundraiserAccountsEnabled",
                schema: "alumni",
                table: "Institutions",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.AddColumn<DateTime>(
                name: "PayoutDecidedAt",
                schema: "alumni",
                table: "Campaigns",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "PayoutDecidedBy",
                schema: "alumni",
                table: "Campaigns",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "PayoutDecisionNote",
                schema: "alumni",
                table: "Campaigns",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "PayoutStatus",
                schema: "alumni",
                table: "Campaigns",
                type: "text",
                nullable: false,
                defaultValue: "None");

            migrationBuilder.AddColumn<string>(
                name: "PaystackSubaccountCode",
                schema: "alumni",
                table: "Campaigns",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "PendingPayoutChanges",
                schema: "alumni",
                table: "Campaigns",
                type: "jsonb",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "SettlementAccountName",
                schema: "alumni",
                table: "Campaigns",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "SettlementAccountNumber",
                schema: "alumni",
                table: "Campaigns",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "SettlementBankCode",
                schema: "alumni",
                table: "Campaigns",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "SettlementBankName",
                schema: "alumni",
                table: "Campaigns",
                type: "text",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "FundraiserAccountsEnabled",
                schema: "alumni",
                table: "Institutions");

            migrationBuilder.DropColumn(
                name: "PayoutDecidedAt",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "PayoutDecidedBy",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "PayoutDecisionNote",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "PayoutStatus",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "PaystackSubaccountCode",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "PendingPayoutChanges",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "SettlementAccountName",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "SettlementAccountNumber",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "SettlementBankCode",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "SettlementBankName",
                schema: "alumni",
                table: "Campaigns");
        }
    }
}

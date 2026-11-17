using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace ReservEase.Alumni.PostgresDb.Sdk.Migrations
{
    /// <inheritdoc />
    public partial class AddPlatformMfa : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<DateTime>(
                name: "MfaEnabledAt",
                schema: "alumni",
                table: "PlatformStaff",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.AddColumn<DateTime>(
                name: "MfaFailWindowStart",
                schema: "alumni",
                table: "PlatformStaff",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "MfaFailedAttempts",
                schema: "alumni",
                table: "PlatformStaff",
                type: "integer",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.AddColumn<long>(
                name: "MfaLastStep",
                schema: "alumni",
                table: "PlatformStaff",
                type: "bigint",
                nullable: false,
                defaultValue: 0L);

            migrationBuilder.AddColumn<string>(
                name: "MfaRecoveryCodes",
                schema: "alumni",
                table: "PlatformStaff",
                type: "jsonb",
                nullable: false,
                defaultValueSql: "'[]'::jsonb");

            migrationBuilder.AddColumn<string>(
                name: "MfaSecret",
                schema: "alumni",
                table: "PlatformStaff",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "MfaVersion",
                schema: "alumni",
                table: "PlatformStaff",
                type: "integer",
                nullable: false,
                defaultValue: 0);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "MfaEnabledAt",
                schema: "alumni",
                table: "PlatformStaff");

            migrationBuilder.DropColumn(
                name: "MfaFailWindowStart",
                schema: "alumni",
                table: "PlatformStaff");

            migrationBuilder.DropColumn(
                name: "MfaFailedAttempts",
                schema: "alumni",
                table: "PlatformStaff");

            migrationBuilder.DropColumn(
                name: "MfaLastStep",
                schema: "alumni",
                table: "PlatformStaff");

            migrationBuilder.DropColumn(
                name: "MfaRecoveryCodes",
                schema: "alumni",
                table: "PlatformStaff");

            migrationBuilder.DropColumn(
                name: "MfaSecret",
                schema: "alumni",
                table: "PlatformStaff");

            migrationBuilder.DropColumn(
                name: "MfaVersion",
                schema: "alumni",
                table: "PlatformStaff");
        }
    }
}

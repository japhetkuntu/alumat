using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace ReservEase.Alumni.PostgresDb.Sdk.Migrations
{
    /// <inheritdoc />
    public partial class AddFundraiserGivingRules : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "AfterDeadline",
                schema: "alumni",
                table: "Campaigns",
                type: "text",
                nullable: false,
                defaultValue: "Everyone");  // existing fundraisers keep taking payments after their deadline, as before

            migrationBuilder.AddColumn<bool>(
                name: "PledgeOnly",
                schema: "alumni",
                table: "Campaigns",
                type: "boolean",
                nullable: false,
                defaultValue: false);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "AfterDeadline",
                schema: "alumni",
                table: "Campaigns");

            migrationBuilder.DropColumn(
                name: "PledgeOnly",
                schema: "alumni",
                table: "Campaigns");
        }
    }
}

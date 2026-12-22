using ReservEase.Alumni.PostgresDb.Sdk.Engagement;
using Serilog;
using Serilog.Events;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Institution.Api.Extensions;
using ReservEase.Alumni.Institution.Api.Options;
using ReservEase.Alumni.Institution.Api.Services;
using ReservEase.Alumni.Institution.Api.Services.Implementations;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Mailtrap.Sdk.Extensions;
using ReservEase.Alumni.Paystack.Sdk.Extensions;
using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using ReservEase.Alumni.PostgresDb.Sdk.Middleware;
using ReservEase.Alumni.Reports.Sdk.Extensions;
using ReservEase.Alumni.Redis.Sdk.Extensions;
using ReservEase.Alumni.Storage.Sdk.Extensions;
using ReservEase.Alumni.Temporal.Sdk;
using ReservEase.Alumni.WebPush.Sdk.Options;

var builder = WebApplication.CreateBuilder(args);

// Configuration layering: base → environment-specific → environment variables
builder.Configuration
    .AddJsonFile("appsettings.json", optional: false, reloadOnChange: true)
    .AddJsonFile($"appsettings.{builder.Environment.EnvironmentName}.json", optional: true, reloadOnChange: true)
    .AddEnvironmentVariables();

// Serilog
// The framework and the database layer narrate every request at Information level, several lines each, and every line is written
// to the console and the file while the request waits. That was costing as much as the work itself under load (the same traffic
// served twice as fast with it quiet), so only their warnings and errors are kept. Our own messages stay, and the request line
// below says which requests are slow. appsettings can still raise any of this.
builder.Host.UseSerilog((ctx, lc) => lc
    .MinimumLevel.Information()
    .MinimumLevel.Override("Microsoft", LogEventLevel.Warning)
    .MinimumLevel.Override("System", LogEventLevel.Warning)
    .WriteTo.Console()
    .WriteTo.File("logs/admin-api.log", rollingInterval: RollingInterval.Day, buffered: true, flushToDiskInterval: TimeSpan.FromSeconds(2))
    .ReadFrom.Configuration(ctx.Configuration));

// Token config
var tokenConfig = builder.Configuration
    .GetSection(nameof(BearerTokenConfig))
    .Get<BearerTokenConfig>()!;
builder.Services.Configure<BearerTokenConfig>(
    builder.Configuration.GetSection(nameof(BearerTokenConfig)));
builder.Services.Configure<WebPushConfig>(
    builder.Configuration.GetSection(nameof(WebPushConfig)));

// Data + cache + external services
builder.Services.AddAlumniPostgresSdk(builder.Configuration, "AlumniConnection");
builder.Services.AddRedisDatabase<InstitutionRedisConfig>(builder.Configuration);
builder.Services.AddRedisDatabase<PublicContentCacheConfig>(builder.Configuration);
builder.Services.AddRedisDatabase<TenantResolutionCacheConfig>(builder.Configuration);
builder.Services.AddStorageService(builder.Configuration);
builder.Services.AddMailtrapEmailService(builder.Configuration);
builder.Services.AddHttpContextAccessor();
builder.Services.AddPaystackService(builder.Configuration);
builder.Services.AddTemporalClientProvider(builder.Configuration);

// Auth + API
builder.Services.AddCors(options => options.AddDefaultPolicy(policy =>
    // WithExposedHeaders: without it, browsers hide Content-Disposition from
    // JS on a cross-origin response (frontend/backend are different origins
    // in every real deployment) — the Reports page's CSV export reads it to
    // name the downloaded file, and would otherwise silently fall back to a
    // generic filename.
    policy.AllowAnyOrigin().AllowAnyHeader().AllowAnyMethod().WithExposedHeaders("Content-Disposition")));
builder.Services.AddAlumniRateLimiting();
builder.Services.AddBearerAuth(tokenConfig);
builder.Services.AddGoogleAuth(builder.Configuration);
builder.Services.AddApiVersioning(1);
builder.Services.AddSwagger("Institution API");
builder.Services.AddAlumniControllers();

// Application services
builder.Services.AddScoped<IInstitutionAuthService, InstitutionAuthService>();
builder.Services.AddScoped<ReservEase.Alumni.Institution.Api.Services.Implementations.IStructureService, ReservEase.Alumni.Institution.Api.Services.Implementations.StructureService>();
builder.Services.AddScoped<ReservEase.Alumni.PostgresDb.Sdk.Services.AudienceSegmentResolver>();
builder.Services.AddScoped<ReservEase.Alumni.Institution.Api.Services.Implementations.ISegmentService, ReservEase.Alumni.Institution.Api.Services.Implementations.SegmentService>();
builder.Services.AddScoped<ReservEase.Alumni.Institution.Api.Services.Implementations.ISampleContentService, ReservEase.Alumni.Institution.Api.Services.Implementations.SampleContentService>();
builder.Services.AddScoped<ReservEase.Alumni.Institution.Api.Services.Implementations.IStaffInstitutionsService, ReservEase.Alumni.Institution.Api.Services.Implementations.StaffInstitutionsService>();
builder.Services.AddScoped<IMemberManagementService, MemberManagementService>();
builder.Services.AddScoped<ICampaignService, CampaignService>();
builder.Services.AddScoped<ICampaignPayoutService, CampaignPayoutService>();
builder.Services.AddScoped<IContributionService, ContributionService>();
builder.Services.AddScoped<IPayoutService, PayoutService>();
builder.Services.AddScoped<ReservEase.Alumni.PostgresDb.Sdk.Integrations.IntegrationService>();
builder.Services.AddScoped<ReservEase.Alumni.PostgresDb.Sdk.Integrations.IntegrationStatusCache>();
builder.Services.AddScoped<ReservEase.Alumni.PostgresDb.Sdk.Services.MemberSessionGuard>();
builder.Services.AddScoped<ReservEase.Alumni.Institution.Api.Services.Implementations.IIntegrationStatusService, ReservEase.Alumni.Institution.Api.Services.Implementations.IntegrationStatusService>();
builder.Services.AddScoped<IJobService, JobService>();
builder.Services.AddScoped<IReportService, ReportService>();
builder.Services.AddScoped<IAnalyticsService, AnalyticsService>();
builder.Services.AddScoped<EngagementEngine>();
builder.Services.AddScoped<IEngagementService, EngagementService>();
builder.Services.AddScoped<IPendingWorkService, PendingWorkService>();
builder.Services.AddScoped<IOpportunitySuggestionService, OpportunitySuggestionService>();
builder.Services.AddReportJobs();
builder.Services.AddScoped<IUploadService, UploadService>();
builder.Services.AddScoped<IEventService, EventService>();
builder.Services.AddScoped<IEventUpdateService, EventUpdateService>();
builder.Services.AddScoped<INewsService, NewsService>();
builder.Services.AddScoped<IForumService, ForumService>();
builder.Services.AddScoped<IMentorshipService, MentorshipService>();
builder.Services.AddScoped<IResourceService, ResourceService>();
builder.Services.AddScoped<IInstitutionStaffService, InstitutionStaffService>();
builder.Services.AddScoped<IInstitutionSpotlightService, InstitutionSpotlightService>();
builder.Services.AddScoped<IInstitutionAuditLogService, InstitutionAuditLogService>();
builder.Services.AddScoped<IBatchService, BatchService>();
builder.Services.AddScoped<ICommunityService, CommunityService>();
builder.Services.AddScoped<ILeadershipService, LeadershipService>();
builder.Services.AddScoped<ReservEase.Alumni.PostgresDb.Sdk.Services.LeadershipAccess>();
builder.Services.AddScoped<IBroadcastService, BroadcastService>();
builder.Services.AddScoped<ISupportTicketService, SupportTicketService>();
builder.Services.AddScoped<IStoreService, StoreService>();
builder.Services.AddScoped<IServiceService, ServiceService>();
builder.Services.AddScoped<ReservEase.Alumni.PostgresDb.Sdk.Polls.PollEngine>();
builder.Services.AddScoped<IPollService, PollService>();
builder.Services.AddScoped<ReservEase.Alumni.PostgresDb.Sdk.Ledger.LedgerBalances>();
builder.Services.AddScoped<ILedgerSetupService, LedgerSetupService>();
builder.Services.AddScoped<ILedgerEntryService, LedgerEntryService>();
builder.Services.AddScoped<ILedgerPlanningService, LedgerPlanningService>();
builder.Services.AddScoped<ILedgerViewService, LedgerViewService>();
builder.Services.AddScoped<IAlbumService, AlbumService>();
builder.Services.AddScoped<IWebsiteService, WebsiteService>();
builder.Services.AddScoped<IWebsiteContentService, WebsiteContentService>();
builder.Services.AddScoped<IBusinessDirectoryService, BusinessDirectoryService>();
builder.Services.AddScoped<INotificationPreferenceService, NotificationPreferenceService>();

// Request body size limit (50 MB)
builder.WebHost.ConfigureKestrel(o => o.Limits.MaxRequestBodySize = 50 * 1024 * 1024);

builder.Services.AddEndpointsApiExplorer();
builder.Services.AddHealthChecks();

builder.Services.AddWebSession();

var app = builder.Build();

// Establish (or attempt) the Temporal connection at startup so a failure is visible
// immediately in logs, rather than surfacing silently on the first notification.
app.Services.GetRequiredService<ITemporalClientProvider>();

var enableSwagger = builder.Configuration.GetValue<bool>("ENABLE_SWAGGER", false);

// Swagger only in development, or when explicitly enabled in production.
if (app.Environment.IsDevelopment() || enableSwagger)
{
    app.UseSwagger();
    app.UseSwaggerUI(c => c.SwaggerEndpoint("/swagger/v1/swagger.json", "Institution API v1"));
}

if (!app.Environment.IsDevelopment())
{
    app.UseHsts();

    var useHttpsRedirect = builder.Configuration.GetValue<bool>("USE_HTTPS_REDIRECT", false);
    if (useHttpsRedirect)
    {
        app.UseHttpsRedirection();
    }
}

// Global exception handler — never expose server errors to the frontend
app.UseExceptionHandler(!app.Environment.IsProduction());

// One line per request, but only the ones worth reading: failures, and anything slower than the half second we aim for.
app.UseSerilogRequestLogging(o => o.GetLevel = (http, elapsedMs, ex) =>
    ex is not null || http.Response.StatusCode >= 500 ? LogEventLevel.Error
    : elapsedMs > 500 ? LogEventLevel.Warning
    : http.Response.StatusCode >= 400 ? LogEventLevel.Information
    : LogEventLevel.Debug);
app.UseWebSession("inst");   // before routing: it supplies the Authorization header from the web portals' cookies
app.UseRouting();
app.UseCors();
app.UseRateLimiter();
app.UseTenantResolution();
app.UseAuthentication();
app.UseAuthorization();
app.MapControllers();
app.MapHealthChecks("/health");

await PostgresExtensionService.ApplyMigrationsAsync(app.Services);
if (!app.Environment.IsDevelopment())
{
    await DataSeeder.SeedAsync(app.Services);
}


await app.RunAsync();


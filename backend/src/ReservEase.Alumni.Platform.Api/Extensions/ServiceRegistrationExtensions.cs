using ReservEase.Alumni.PostgresDb.Sdk.Services;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Versioning;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi.Models;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Platform.Api.Services.Implementations;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;

namespace ReservEase.Alumni.Platform.Api.Extensions;

public static class ServiceRegistrationExtensions
{
    public static IServiceCollection AddPlatformBearerAuth(
        this IServiceCollection services, BearerTokenConfig config)
    {
        services.AddAuthentication(x =>
            {
                x.DefaultAuthenticateScheme = JwtBearerDefaults.AuthenticationScheme;
                x.DefaultChallengeScheme = JwtBearerDefaults.AuthenticationScheme;
            })
            .AddJwtBearer(opts =>
            {
                opts.SaveToken = true;
                opts.TokenValidationParameters = new TokenValidationParameters
                {
                    ValidateIssuer = true,
                    ValidateAudience = true,
                    ValidateLifetime = true,
                    ValidateIssuerSigningKey = true,
                    RequireExpirationTime = true,
                    ValidIssuer = config.Issuer,
                    ValidAudience = config.Audience,
                    IssuerSigningKeys = new[]
                    {
                        new SymmetricSecurityKey(Encoding.UTF8.GetBytes(config.PlatformSigningKey)),
                    },
                    RoleClaimType = ClaimTypes.Role,
                };
                opts.Events = new JwtBearerEvents { OnTokenValidated = ValidateStaffTokenAsync };
            });

        services.AddAuthorization();
        return services;
    }

    /// <summary>
    /// A signed token alone is not enough: the staff account must still exist, be enabled and hold the same role, so disabling or
    /// demoting someone takes effect on their next request rather than when their token expires.
    /// </summary>
    public static async Task ValidateStaffTokenAsync(TokenValidatedContext context)
    {
        var staffId = context.Principal?.FindFirst(ClaimTypes.NameIdentifier)?.Value;
        var role = context.Principal?.FindFirst(ClaimTypes.Role)?.Value;
        var repo = context.HttpContext.RequestServices.GetRequiredService<IAlumniPgRepository<PlatformStaff>>();
        var staff = string.IsNullOrEmpty(staffId) ? null : await repo.GetOneAsync(s => s.Id == staffId);
        if (staff is null || staff.IsDisabled || staff.Role != role)
        {
            context.Fail("This account's access has changed.");
            return;
        }
        var guard = context.HttpContext.RequestServices.GetService<MemberSessionGuard>();
        if (guard is not null && await guard.IsEndedAsync(staff.Id, context.Principal?.FindFirst(JwtRegisteredClaimNames.Nbf)?.Value,
                context.Principal?.FindFirst(JwtRegisteredClaimNames.Jti)?.Value))
        {
            context.Fail("Your password was changed. Please sign in again.");
            return;
        }
        await RecordStaffActivityAsync(context);
    }

    /// <summary>Marks the signed-in staff member as active. Never rejects the request.</summary>
    public static async Task RecordStaffActivityAsync(TokenValidatedContext context)
    {
        var staffId = context.Principal?.FindFirst(ClaimTypes.NameIdentifier)?.Value;
        if (string.IsNullOrEmpty(staffId)) return;
        var services = context.HttpContext.RequestServices;
        var tracker = services.GetService<StaffActivityTracker>();
        var repo = services.GetService<IAlumniPgRepository<PlatformStaff>>();
        if (tracker is null || repo is null) return;
        await tracker.TouchAsync(staffId, repo);
    }

    public static IServiceCollection AddApiVersioning(
        this IServiceCollection services, int majorVersion = 1)
    {
        services.AddApiVersioning(opts =>
        {
            opts.DefaultApiVersion = new ApiVersion(majorVersion, 0);
            opts.AssumeDefaultVersionWhenUnspecified = true;
            opts.ReportApiVersions = true;
            opts.ApiVersionReader = ApiVersionReader.Combine(
                new UrlSegmentApiVersionReader(),
                new HeaderApiVersionReader("x-api-version"),
                new MediaTypeApiVersionReader("x-api-version"));
        });

        services.AddVersionedApiExplorer(opts =>
        {
            opts.GroupNameFormat = "'v'VVV";
            opts.SubstituteApiVersionInUrl = true;
        });

        return services;
    }

    public static IServiceCollection AddSwagger(this IServiceCollection services, string title)
    {
        services.AddSwaggerGen(c =>
        {
            c.SwaggerDoc("v1", new OpenApiInfo
            {
                Title = title,
                Version = "v1",
                Description = "API for platform operators — onboarding institutions, managing plans, billing, and platform staff.",
                Contact = new OpenApiContact { Name = "Platform Team", Email = "support@example.com" },
            });
            c.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme
            {
                Name = "Authorization",
                Description = "Enter your JWT token in the format: Bearer {token}",
                Type = SecuritySchemeType.Http,
                Scheme = "Bearer",
                BearerFormat = "JWT",
                In = ParameterLocation.Header,
            });
            c.AddSecurityRequirement(new OpenApiSecurityRequirement
            {
                {
                    new OpenApiSecurityScheme
                    {
                        Reference = new OpenApiReference { Type = ReferenceType.SecurityScheme, Id = "Bearer" }
                    },
                    Array.Empty<string>()
                }
            });
            c.EnableAnnotations();
            c.OrderActionsBy(d => d.RelativePath);
        });

        return services;
    }

    public static IServiceCollection AddPlatformControllers(this IServiceCollection services)
    {
        services.Configure<RouteOptions>(opts => opts.LowercaseUrls = true);

        services.AddControllers(opts =>
            {
                opts.SuppressImplicitRequiredAttributeForNonNullableReferenceTypes = true;
            })
            .AddNewtonsoftJson(opts =>
            {
                // ProcessDictionaryKeys: false — see Institution.Api/Member.Api's identical
                // change for why (CamelCasePropertyNamesContractResolver camel-cases
                // Dictionary<string,T> keys by default, corrupting arbitrary user data).
                opts.SerializerSettings.ContractResolver = new Newtonsoft.Json.Serialization.DefaultContractResolver
                {
                    NamingStrategy = new Newtonsoft.Json.Serialization.CamelCaseNamingStrategy { ProcessDictionaryKeys = false },
                };
                opts.SerializerSettings.NullValueHandling = Newtonsoft.Json.NullValueHandling.Ignore;
                opts.SerializerSettings.DateTimeZoneHandling = Newtonsoft.Json.DateTimeZoneHandling.Utc;
            })
            .ConfigureApiBehaviorOptions(opts =>
            {
                opts.InvalidModelStateResponseFactory = context =>
                {
                    var errors = context.ModelState
                        .Where(e => e.Value?.Errors?.Count > 0)
                        .Select(e => new { Field = e.Key, ErrorMessage = e.Value?.Errors?.FirstOrDefault()?.ErrorMessage ?? "Invalid" })
                        .ToList();

                    var response = new ApiResponse<object>
                    {
                        Message = "Validation errors",
                        Code = 400,
                        Errors = errors,
                    };
                    return new BadRequestObjectResult(response);
                };
            });

        return services;
    }
}

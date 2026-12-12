using System;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Moq;
using ReservEase.Alumni.Institution.Api.Services.Implementations;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Mailtrap.Sdk.Options;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Storage.Sdk.Services;
using ReservEase.Alumni.Redis.Sdk.Services;
using ReservEase.Alumni.Common.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using Xunit;

using StaffEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.InstitutionStaff;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;
using InstitutionEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Institution;

namespace ReservEase.Alumni.Institution.Api.Tests;

public class ServiceConstructorTests
{
    [Fact]
    public void CanConstructAllServiceImplementations()
    {
        var adminRepo = new Mock<IAlumniPgRepository<StaffEntity>>();
        var memberRepo = new Mock<IAlumniPgRepository<MemberEntity>>();
        var campaignRepo = new Mock<IAlumniPgRepository<Campaign>>();
        var contributionRepo = new Mock<IAlumniPgRepository<Contribution>>();
        var eventRepo = new Mock<IAlumniPgRepository<AlumniEvent>>();
        var eventRsvpRepo = new Mock<IAlumniPgRepository<EventRsvp>>();
        var jobRepo = new Mock<IAlumniPgRepository<Job>>();
        var newsRepo = new Mock<IAlumniPgRepository<NewsPost>>();
        var forumCategoryRepo = new Mock<IAlumniPgRepository<ForumCategory>>();
        var forumThreadRepo = new Mock<IAlumniPgRepository<ForumThread>>();
        var forumPostRepo = new Mock<IAlumniPgRepository<ForumPost>>();
        var mentorProfileRepo = new Mock<IAlumniPgRepository<MentorProfile>>();
        var mentorshipRequestRepo = new Mock<IAlumniPgRepository<MentorshipRequest>>();
        var resourceRepo = new Mock<IAlumniPgRepository<Resource>>();
        var institutionRepo = new Mock<IAlumniPgRepository<InstitutionEntity>>();
        var membershipRepo = new Mock<IAlumniPgRepository<CommunityMembership>>();
        var storeOrderRepo = new Mock<IAlumniPgRepository<StoreOrder>>();
        var serviceRequestRepo = new Mock<IAlumniPgRepository<ServiceRequest>>();
        var currentTenant = new Mock<ICurrentTenantService>();
        var campaignUpdateRepo = new Mock<IAlumniPgRepository<CampaignUpdate>>();
        var storageService = new Mock<IStorageService>();
        var redisService = new Mock<IRedisService<ReservEase.Alumni.Institution.Api.Options.InstitutionRedisConfig>>();
        var publicCache = new Mock<IRedisService<PublicContentCacheConfig>>();
        var tokenOptions = Microsoft.Extensions.Options.Options.Create(new BearerTokenConfig { InstitutionSigningKey = "x", Issuer = "x", Audience = "x", AccessTokenLifetime = 1, RefreshTokenLifetime = 1 });

        var auditLog = new Mock<IInstitutionAuditLogService>();
        var temporalProvider = Mock.Of<ITemporalClientProvider>(t => t.IsAvailable == false);
        var httpContextAccessor = new Mock<IHttpContextAccessor>();
        var mailtrapOptions = Microsoft.Extensions.Options.Options.Create(new MailtrapConfig());
        var googleTokenVerifier = new Mock<IGoogleTokenVerifier>();

        var _ = new InstitutionAuthService(
            adminRepo.Object, institutionRepo.Object, currentTenant.Object, httpContextAccessor.Object,
            redisService.Object, tokenOptions, mailtrapOptions, temporalProvider, googleTokenVerifier.Object, Mock.Of<IStaffActivityRecorder>(), new NullLogger<InstitutionAuthService>());
        var __ = new InstitutionStaffService(adminRepo.Object, Mock.Of<IInstitutionAuthService>(), auditLog.Object, new NullLogger<InstitutionStaffService>());
        var ___ = new CampaignService(campaignRepo.Object, contributionRepo.Object, memberRepo.Object, campaignUpdateRepo.Object, Mock.Of<IAlumniPgRepository<PaymentTransaction>>(), Mock.Of<IAlumniPgRepository<Pledge>>(), Mock.Of<IAlumniPgRepository<RecurringContribution>>(), Mock.Of<IAlumniPgRepository<ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Notification>>(), storageService.Object, temporalProvider, currentTenant.Object, auditLog.Object, new NullLogger<CampaignService>());
        var ____ = new EventService(eventRepo.Object, eventRsvpRepo.Object, memberRepo.Object, institutionRepo.Object, new Mock<IAlumniPgRepository<EventUpdate>>().Object, storageService.Object, temporalProvider, currentTenant.Object, publicCache.Object, auditLog.Object, new NullLogger<EventService>());
        var _____ = new ForumService(forumCategoryRepo.Object, forumThreadRepo.Object, memberRepo.Object, auditLog.Object, new NullLogger<ForumService>());
        var ______ = new JobService(jobRepo.Object, storageService.Object, temporalProvider, currentTenant.Object, auditLog.Object, new NullLogger<JobService>());
        var _______ = new MemberManagementService(memberRepo.Object, campaignRepo.Object, contributionRepo.Object, institutionRepo.Object, membershipRepo.Object, new Mock<IAlumniPgRepository<Referral>>().Object, Mock.Of<IAlumniPgRepository<Department>>(), currentTenant.Object, Mock.Of<IConfiguration>(), mailtrapOptions, temporalProvider, auditLog.Object, new NullLogger<MemberManagementService>());
        var ________ = new MentorshipService(mentorProfileRepo.Object, mentorshipRequestRepo.Object, memberRepo.Object, temporalProvider, currentTenant.Object, new NullLogger<MentorshipService>());
        var _________ = new NewsService(newsRepo.Object, adminRepo.Object, storageService.Object, currentTenant.Object, publicCache.Object, auditLog.Object, new NullLogger<NewsService>());
        var __________ = new ReportService(memberRepo.Object, contributionRepo.Object, campaignRepo.Object, eventRepo.Object, jobRepo.Object, membershipRepo.Object, storeOrderRepo.Object, serviceRequestRepo.Object, Mock.Of<IAlumniPgRepository<EventRsvp>>(), currentTenant.Object, redisService.Object, new NullLogger<ReportService>());
        var ___________ = new ResourceService(resourceRepo.Object, storageService.Object, currentTenant.Object, auditLog.Object, new NullLogger<ResourceService>());
        var ____________ = new UploadService(storageService.Object, currentTenant.Object, new NullLogger<UploadService>());
        var _____________ = new BroadcastService(memberRepo.Object, contributionRepo.Object, campaignRepo.Object, Mock.Of<IAlumniPgRepository<ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.AudienceSegment>>(), Mock.Of<IAlumniPgRepository<ReservEase.Alumni.PostgresDb.Sdk.Entities.Institution>>(), new ReservEase.Alumni.PostgresDb.Sdk.Services.AudienceSegmentResolver(memberRepo.Object, membershipRepo.Object, Mock.Of<IAlumniPgRepository<Community>>(), contributionRepo.Object, campaignRepo.Object), storageService.Object, temporalProvider, currentTenant.Object, new NullLogger<BroadcastService>());

        Assert.NotNull(_);
        Assert.NotNull(__);
        Assert.NotNull(___);
        Assert.NotNull(____);
        Assert.NotNull(_____);
        Assert.NotNull(______);
        Assert.NotNull(_______);
        Assert.NotNull(________);
        Assert.NotNull(_________);
        Assert.NotNull(__________);
        Assert.NotNull(___________);
        Assert.NotNull(____________);
        Assert.NotNull(_____________);
    }
}

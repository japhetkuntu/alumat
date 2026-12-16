-- Realistic demo content for the LOCAL "Demo Alumni Portal" (institution 00000000000000000000000000000001).
-- Never run against a shared or production database.
--
--   docker exec -i alumni-pg psql -U admin -d AlumniDbLocal -v ON_ERROR_STOP=1 < scripts/local-dev/seed-demo-content.sql
--
-- Safe to run again: rows it creates have ids starting with "demo-" and are replaced each run;
-- existing demo rows it improves (events, jobs, fundraisers, news, directory photos) are updated in place.
-- Photos are Unsplash images, loaded by the apps straight from images.unsplash.com.

begin;
set search_path = alumni;

create or replace function pg_temp.img(id text, w int default 1200) returns text language sql immutable as
$$ select 'https://images.unsplash.com/photo-' || id || '?auto=format&fit=crop&w=' || w || '&q=70' $$;

create or replace function pg_temp.author(member_id text) returns jsonb language sql stable as
$$ select jsonb_build_object('id', m."Id", 'email', m."Email", 'lastName', m."LastName", 'firstName', m."FirstName",
          'memberNumber', m."MemberNumber", 'profilePictureUrl', m."ProfilePictureUrl")
   from alumni."Members" m where m."Id" = member_id $$;

create or replace function pg_temp.category(category_id text) returns jsonb language sql stable as
$$ select jsonb_build_object('id', c."Id", 'name', c."Name", 'sortOrder', c."SortOrder", 'description', c."Description")
   from alumni."ForumCategories" c where c."Id" = category_id $$;

-- ───────────────────────── Directory photos ─────────────────────────
-- The generated directory reused six photos, often on someone of the other sex. Most real members
-- never upload one, so: a distinct, matching photo for a few people and initials for everyone else.
update "Members" set "ProfilePictureUrl" = null where "Id" like 'dir-%';
update "Members" m set "ProfilePictureUrl" = pg_temp.img(p.photo, 400)
from (values
  ('dir-21',  '1563132337-f159f484226c'),   -- Esi Sarpong
  ('dir-40',  '1573497019940-1c28c88b4f3e'), -- Afia Mensah
  ('dir-12',  '1507152832244-10d45c7eda57'), -- Adwoa Bonsu
  ('dir-130', '1611432579402-7037e3e2c1e4'), -- Esther Dogbe
  ('dir-8',   '1523824921871-d6f1a15151f1'), -- Dzifa Addo
  ('dir-32',  '1632765854612-9b02b6ec2b15'), -- Yaa Acheampong
  ('dir-37',  '1531727991582-cfd25ce79613'), -- Ruth Cudjoe
  ('96c96a61b689459e874a1288a62fafc8', '1531123897727-8f129e1688ce'), -- Ama Mensah
  ('6b029fd7f7cf46a785bf9bf6da8064d4', '1522529599102-193c0d76b5b6'), -- Kofi Boateng
  ('dir-4',   '1615813967515-e1838c1c5116'), -- Kwesi Boateng
  ('dir-136', '1531384441138-2736e62e0919'), -- Samuel Boateng
  ('dir-27',  '1612214070475-1e73f478188c'), -- Kwame Boateng
  ('dir-11',  '1546456073-92b9f0a8d413'),    -- Kwabena Appiah
  ('dir-30',  '1507003211169-0a1dd7228f2d')  -- Emmanuel Eshun
) as p(id, photo)
where m."Id" = p.id;

update "Members" set "JobTitle" = 'Logistics Supervisor', "Company" = 'Maersk Ghana', "Location" = 'Kumasi',
  "Bio" = 'Logistics at Maersk, based in Kumasi. Happy to talk to anyone moving from engineering into supply chain.'
where "Id" = '6b029fd7f7cf46a785bf9bf6da8064d4';
update "Members" set "JobTitle" = 'Senior Geologist', "Company" = 'AngloGold Ashanti', "Location" = 'Obuasi'
where "Id" = '96c96a61b689459e874a1288a62fafc8';
update "Members" set "JobTitle" = 'Mine Planning Engineer', "Company" = 'Gold Fields Ghana', "Location" = 'Tarkwa' where "Id" = 'dir-130';
update "Members" set "JobTitle" = 'Software Engineer', "Company" = 'Hubtel', "Location" = 'Accra' where "Id" = 'dir-21';
update "Members" set "JobTitle" = 'Brand Manager', "Company" = 'Unilever UK', "Location" = 'London' where "Id" = 'dir-40';
update "Members" set "JobTitle" = 'Operations Manager', "Company" = 'Zipline', "Location" = 'Accra' where "Id" = 'dir-30';
update "Members" set "JobTitle" = 'Metallurgist', "Company" = 'Newmont Ghana', "Location" = 'Kenyasi' where "Id" = 'dir-8';
update "Members" set "JobTitle" = 'Mining Engineer', "Company" = 'Golden Star Wassa', "Location" = 'Takoradi' where "Id" = 'dir-116';

-- A few people have put themselves on the alumni map, at town level.
update "Members" m set "ShowOnAlumniMap" = true, "Location" = p.place, "MapLatitude" = p.lat, "MapLongitude" = p.lng
from (values
  ('6b029fd7f7cf46a785bf9bf6da8064d4', 'Kumasi, Ghana',   6.7, -1.6),
  ('96c96a61b689459e874a1288a62fafc8', 'Obuasi, Ghana',   6.2, -1.7),
  ('dir-130', 'Tarkwa, Ghana',   5.3, -2.0),
  ('dir-116', 'Takoradi, Ghana', 4.9, -1.8),
  ('dir-21',  'Accra, Ghana',    5.6, -0.2),
  ('dir-30',  'Accra, Ghana',    5.6, -0.2),
  ('dir-12',  'Accra, Ghana',    5.6, -0.2),
  ('dir-8',   'Kenyasi, Ghana',  7.0, -2.4),
  ('dir-40',  'London, UK',     51.5, -0.1),
  ('dir-4',   'Toronto, Canada', 43.7, -79.4),
  ('dir-27',  'Perth, Australia', -32.0, 115.9)
) as p(id, place, lat, lng)
where m."Id" = p.id;

-- ───────────────────────── Groups ─────────────────────────
delete from "ForumPosts" where "Id" like 'demo-%';
delete from "ForumThreads" where "Id" like 'demo-%';
delete from "CommunityMemberships" where "Id" like 'demo-%';
delete from "Events" where "Id" like 'demo-%';
delete from "Communities" where "Id" like 'demo-%';

insert into "Communities" ("Id","InstitutionId","Name","Description","CoverImageUrl","IsActive","CreatedAt","CreatedBy","Kind","IsPublic","AutoApproveMembers") values
('demo-grp-accra','00000000000000000000000000000001','Accra Chapter',
 $$<p>Old students living and working in Greater Accra. We meet on the last Friday of every month, run a careers evening each quarter and organise the Accra table at homecoming.</p><p>New in town or back from abroad? Ask to join and a chapter leader will let you in.</p>$$,
 pg_temp.img('1517486808906-6ca8b3f04846'), true, now() - interval '400 days', 'seed', 'Chapter', false, false),
('demo-grp-kumasi','00000000000000000000000000000001','Kumasi Chapter',
 $$<p>For alumni in Kumasi and across the Ashanti Region. Monthly meet-ups at Golden Tulip, site visits to Obuasi, and a mentoring circle for final-year students on industrial attachment.</p>$$,
 pg_temp.img('1529156069898-49953e39b3ac'), true, now() - interval '380 days', 'seed', 'Chapter', false, false),
('demo-grp-takoradi','00000000000000000000000000000001','Western Region Chapter',
 $$<p>Takoradi, Tarkwa, Prestea and the mines in between. Most of us work on site, so meet-ups are on Sunday afternoons. Anyone in the region is welcome: you're in as soon as you join.</p>$$,
 pg_temp.img('1578575437130-527eed3abbec'), true, now() - interval '300 days', 'seed', 'Chapter', false, true),
('demo-grp-uk','00000000000000000000000000000001','UK & Europe Chapter',
 $$<p>Alumni in the UK, Germany, the Netherlands and beyond. We hold a video call every other month, meet in London each summer and help members with visas, conversions and finding work in the resources sector abroad.</p>$$,
 pg_temp.img('1565008447742-97f6f38c985c'), true, now() - interval '250 days', 'seed', 'Chapter', false, false),
('demo-grp-wime','00000000000000000000000000000001','Women in Mining & Engineering',
 $$<p>A committee of alumnae working in mining, petroleum, geomatics and engineering. We pair final-year women students with mentors, run a breakfast each quarter and push for better facilities for women on site.</p>$$,
 pg_temp.img('1573164574572-cb89e39749b4'), true, now() - interval '200 days', 'seed', 'Committee', false, false),
('demo-grp-football','00000000000000000000000000000001','Old Students Football Club',
 $$<p>Five-a-side every Saturday at 7am at the UMaT Sports Complex, and the annual alumni-versus-students match at homecoming. All levels welcome; bring your own boots.</p>$$,
 pg_temp.img('1574629810360-7efbbe195018'), true, now() - interval '150 days', 'seed', 'Team', false, true);

insert into "CommunityMemberships" ("Id","InstitutionId","CommunityId","MemberId","Status","Role","RequestedAt","DecidedAt","DecidedBy","CreatedAt","CreatedBy")
select 'demo-ms-' || g || '-' || m, '00000000000000000000000000000001', 'demo-grp-' || g, m, s, r,
       now() - (d || ' days')::interval, case when s = 'Approved' then now() - (d || ' days')::interval + interval '1 day' end,
       case when s = 'Approved' then 'seed' end, now() - (d || ' days')::interval, 'seed'
from (values
  -- The signed-in QA member leads Accra and belongs to Women in Mining & Engineering.
  ('accra','qa-app-demo','Approved','Leader',300), ('accra','dir-21','Approved','Member',280), ('accra','dir-37','Approved','Member',260),
  ('accra','dir-30','Approved','Leader',250), ('accra','dir-12','Approved','Member',200), ('accra','dir-22','Approved','Member',190),
  ('accra','dir-2','Approved','Member',150), ('accra','dir-41','Approved','Member',90), ('accra','dir-112','Approved','Member',40),
  ('accra','dir-4','Pending','Member',2), ('accra','dir-32','Pending','Member',1),
  ('kumasi','6b029fd7f7cf46a785bf9bf6da8064d4','Approved','Leader',350), ('kumasi','dir-34','Approved','Member',300),
  ('kumasi','dir-27','Approved','Member',220), ('kumasi','dir-11','Approved','Member',120), ('kumasi','dir-3','Approved','Member',60),
  ('takoradi','dir-116','Approved','Leader',290), ('takoradi','dir-122','Approved','Member',200), ('takoradi','dir-84','Approved','Member',100),
  ('takoradi','dir-17','Approved','Member',30),
  ('uk','dir-40','Approved','Leader',240), ('uk','dir-76','Approved','Member',100), ('uk','dir-136','Approved','Member',80),
  ('wime','dir-130','Approved','Leader',190), ('wime','qa-app-demo','Approved','Member',120), ('wime','dir-21','Approved','Member',180),
  ('wime','dir-40','Approved','Member',170), ('wime','dir-12','Approved','Member',160), ('wime','dir-8','Approved','Member',150),
  ('wime','dir-37','Approved','Member',100), ('wime','dir-63','Approved','Member',70), ('wime','96c96a61b689459e874a1288a62fafc8','Approved','Member',50),
  ('football','dir-136','Approved','Leader',140), ('football','dir-11','Approved','Member',130), ('football','dir-9','Approved','Member',100),
  ('football','dir-24','Approved','Member',60), ('football','dir-64','Approved','Member',20), ('football','dir-4','Approved','Member',10)
) as v(g, m, s, r, d);

-- ───────────────────────── Events ─────────────────────────
insert into "Events" ("Id","InstitutionId","CommunityId","Title","Description","StartDate","EndDate","Venue","GoogleLocationUrl","Capacity","RsvpCount","IsTicketed","Status","BannerImageUrl","ImageUrls","YoutubeVideoUrls","CreatedAt","CreatedBy","RegistrationClosed","IsPublic","PriceOptions") values
('demo-ev-accra-xmas','00000000000000000000000000000001','demo-grp-accra','Accra Chapter end-of-year get-together',
 $$<p>Our last meet-up of the year: grilled tilapia, kelewele and a live highlife band on the rooftop. We'll also hand over the chapter's 2026 accounts and pick two volunteers for the homecoming committee.</p><p>Free for chapter members. Partners are welcome; please RSVP for them too.</p>$$,
 '2026-12-19 18:00+00','2026-12-19 22:00+00','Skybar 25, Villaggio Vista, Airport Residential, Accra','https://maps.google.com/?q=Skybar+25+Accra',
 80, 34, false, 'Upcoming', pg_temp.img('1517457373958-b7bdd4587205'), '[]', '[]', now() - interval '20 days', 'seed', false, false, '[]'),
('demo-ev-wime-breakfast','00000000000000000000000000000001','demo-grp-wime','Mentoring breakfast: your first two years on site',
 $$<p>Three alumnae (a mine planning engineer at Gold Fields, a metallurgist at Newmont and a geologist at AngloGold Ashanti) share what they wish they had known in their first years on site. Final-year students are paired with mentors over breakfast.</p>$$,
 '2027-01-23 09:00+00','2027-01-23 12:00+00','Kempinski Hotel Gold Coast City, Accra','https://maps.google.com/?q=Kempinski+Gold+Coast+City',
 60, 41, false, 'Upcoming', pg_temp.img('1573164713988-8665fc963095'), '[]', '[]', now() - interval '12 days', 'seed', false, false, '[]'),
('demo-ev-football','00000000000000000000000000000001','demo-grp-football','Saturday five-a-side',
 $$<p>Weekly kick-about on the main pitch. Teams are picked on the day. Water is provided; bring a light and a dark shirt.</p>$$,
 '2026-12-19 07:00+00','2026-12-19 09:00+00','UMaT Sports Complex, Tarkwa','https://maps.google.com/?q=UMaT+Tarkwa',
 30, 14, false, 'Upcoming', pg_temp.img('1431324155629-1a6deb1dec8d'), '[]', '[]', now() - interval '6 days', 'seed', false, false, '[]'),
('demo-ev-founders','00000000000000000000000000000001',null,'Founders'' Day Lecture 2027',
 $$<p>This year's lecture, <strong>"Responsible mining and Ghana's next fifty years"</strong>, is given by the Chief Executive of the Minerals Commission, followed by a panel of alumni from industry and government.</p><p>Doors open at 3:30pm. Refreshments and networking follow in the Great Hall foyer.</p>$$,
 '2027-02-12 16:00+00','2027-02-12 19:00+00','UMaT Great Hall, Tarkwa','https://maps.google.com/?q=UMaT+Great+Hall',
 400, 187, false, 'Upcoming', pg_temp.img('1475721027785-f74eccf877e2'), '[]', '[]', now() - interval '30 days', 'seed', false, true, '[]'),
('demo-ev-cv-clinic','00000000000000000000000000000001',null,'Career clinic: CVs, interviews and assessment centres',
 $$<p>An online evening with recruiters from the mining and energy sector. Send your CV in advance and get live feedback, then practise interview questions in small breakout rooms.</p><p>The Zoom link is emailed the day before.</p>$$,
 '2027-01-09 17:00+00','2027-01-09 19:00+00','Online (Zoom)',null,
 150, 62, false, 'Upcoming', pg_temp.img('1505373877841-8d25f7d46678'), '[]', '[]', now() - interval '9 days', 'seed', false, false, '[]');

update "Events" set "Title" = 'Accra Networking Evening',
  "Description" = $$<p>An informal evening to meet members from every year group working in and around Accra. Short welcome from the alumni president at 5:30pm, then drinks and small chops.</p><p>Bring business cards if you have them.</p>$$,
  "BannerImageUrl" = pg_temp.img('1529070538774-1843cb3265df')
where "Id" = 'qaappfreeevent';
update "Events" set "Description" = $$<p>Meet alumni working across mining, banking, telecoms and tech. Each table hosts one industry; move every twenty minutes.</p>$$,
  "BannerImageUrl" = pg_temp.img('1556761175-5973dc0f32e7')
where "Id" = 'cb4ae2d9a9844a4187e84c0e80e530ae';
update "Events" set "Description" = $$<p>Our biggest careers day of the year: talks from senior alumni, an employers' fair with twenty companies and CV reviews all afternoon. Open to alumni and final-year students.</p>$$,
  "BannerImageUrl" = pg_temp.img('1540575467063-178a50c2df87')
where "Id" = '12857492333f426fb60e84c330ce1a5a';

-- ───────────────────────── Jobs ─────────────────────────
delete from "Jobs" where "Id" like 'demo-%';
insert into "Jobs" ("Id","InstitutionId","Title","Company","Location","Type","Description","ApplyUrl","Deadline","Status","PostedBy","BannerImageUrl","CreatedAt","CreatedBy","CommunityId","IsPublic") values
('demo-job-gf-grad','00000000000000000000000000000001','Graduate Mine Engineer','Gold Fields Ghana','Tarkwa','Full-time',
 $$<p>Gold Fields' Tarkwa Mine is taking on graduate engineers for its two-year development programme, rotating through drill-and-blast, load-and-haul and short-term planning.</p><ul><li>BSc Mining Engineering, second class upper or better</li><li>Completed national service</li><li>Willing to work a 14/7 roster on site</li></ul><p>Alumni at Tarkwa are happy to answer questions in the forum.</p>$$,
 'https://careers.goldfields.com/', now() + interval '12 days', 'Active', 'seed', pg_temp.img('1541888946425-d81bb19240f5'), now() - interval '3 days', 'seed', null, false),
('demo-job-newmont-met','00000000000000000000000000000001','Process Plant Metallurgist','Newmont Ghana','Kenyasi, Ahafo','Full-time',
 $$<p>Join the Ahafo processing team to run metallurgical accounting, optimise CIL recovery and lead plant trials.</p><ul><li>BSc Minerals Engineering or Metallurgy</li><li>3+ years in a gold processing plant</li><li>Strong Excel; experience with SCADA data is a plus</li></ul>$$,
 'https://www.newmont.com/careers', now() + interval '3 days', 'Active', 'seed', pg_temp.img('1611273426858-450d8e3c9fce'), now() - interval '18 days', 'seed', null, false),
('demo-job-mtn-data','00000000000000000000000000000001','Data Analyst, Network Performance','MTN Ghana','Accra','Full-time',
 $$<p>Analyse network performance across 6,000 sites, build dashboards for the operations team and find where capacity is needed next.</p><ul><li>Degree in a numerate field (geomatics and maths graduates welcome)</li><li>SQL and Python or R</li><li>Power BI or Tableau</li></ul>$$,
 'https://mtn.com.gh/careers/', now() + interval '21 days', 'Active', 'seed', pg_temp.img('1460925895917-afdab827c52f'), now() - interval '1 day', 'seed', null, false),
('demo-job-gmc-intern','00000000000000000000000000000001','Maintenance Engineering Intern','Ghana Manganese Company','Nsuta','Internship',
 $$<p>A six-month paid internship with the mobile equipment maintenance team: planned maintenance, failure analysis and spare-parts planning for the haul fleet.</p><p>Open to final-year Mechanical and Electrical Engineering students and recent graduates.</p>$$,
 'https://www.ghanamanganese.com', now() + interval '15 days', 'Active', 'seed', pg_temp.img('1504917595217-d4dc5ebe6122'), now() - interval '6 days', 'seed', null, false),
('demo-job-gpha-logistics','00000000000000000000000000000001','Logistics Coordinator, Bulk Cargo','Ghana Ports and Harbours Authority','Takoradi','Contract',
 $$<p>Coordinate manganese and bauxite shipments through Takoradi Port: vessel scheduling, stockpile reconciliation and liaison with mining companies' logistics teams. Twelve-month contract with a view to permanent.</p>$$,
 'https://www.ghanaports.gov.gh', now() + interval '30 days', 'Active', 'seed', pg_temp.img('1578575437130-527eed3abbec'), now() - interval '9 days', 'seed', 'demo-grp-takoradi', false),
('demo-job-umat-msc','00000000000000000000000000000001','MSc Scholarship in Mineral Resources Engineering','UMaT School of Postgraduate Studies','Tarkwa','Scholarship',
 $$<p>Fully funded MSc places for 2027/28, covering tuition, accommodation and a monthly stipend, sponsored by the Alumni Endowment Fund.</p><ul><li>First class or second class upper in an engineering degree</li><li>At least one year of industry experience</li><li>Personal statement and two references</li></ul>$$,
 'https://umat.edu.gh', now() + interval '45 days', 'Active', 'seed', pg_temp.img('1532094349884-543bc11b234d'), now() - interval '12 days', 'seed', null, false),
('demo-job-hubtel-dev','00000000000000000000000000000001','Junior Software Developer','Hubtel','Accra','Full-time',
 $$<p>Build payment and commerce features used by millions of Ghanaians. You'll work in a small squad with a senior mentor and ship to production in your first month.</p><ul><li>Any degree; computer science or engineering preferred</li><li>Some experience with C#, Kotlin or TypeScript</li></ul>$$,
 'https://hubtel.com/careers', null, 'Active', 'seed', pg_temp.img('1528901166007-3784c7dd3653'), now() - interval '4 days', 'seed', null, false);

update "Jobs" set "Title" = 'Software Engineer, Payments', "Company" = 'Zeepay', "Location" = 'Accra', "Type" = 'Full-time',
  "Description" = $$<p>Work on Zeepay's mobile money remittance platform: APIs, reconciliation and partner integrations across Africa.</p><ul><li>3+ years building backend services</li><li>Experience with payments or fintech is a plus</li></ul>$$,
  "ApplyUrl" = 'https://myzeepay.com', "Deadline" = now() + interval '25 days', "BannerImageUrl" = pg_temp.img('1504384308090-c894fdcc538d')
where "Id" = '7123689e42954476845faa4721c2689a';
update "Jobs" set "Title" = 'Project Analyst, Infrastructure', "Company" = 'Ghana Infrastructure Investment Fund', "Location" = 'Accra', "Type" = 'Contract',
  "Description" = $$<p>Support the appraisal and monitoring of road, energy and water projects: financial models, site visit reports and board papers. Eighteen-month contract.</p>$$,
  "ApplyUrl" = 'https://giif.gov.gh', "Deadline" = now() + interval '9 days', "BannerImageUrl" = pg_temp.img('1542744173-8e7e53415bb0')
where "Id" = '36e2fd155a6d48428da6bd554ea9611f';

-- ───────────────────────── Forum ─────────────────────────
insert into "ForumThreads" ("Id","InstitutionId","CommunityId","CategoryId","Category","Title","AuthorId","Author","IsPinned","IsClosed","ReplyCount","CreatedAt","CreatedBy") values
('demo-th-accra-carpool','00000000000000000000000000000001','demo-grp-accra','e4a67abe07c245808bee29c28a6842b2',pg_temp.category('e4a67abe07c245808bee29c28a6842b2'),
 'Carpooling to Tarkwa for Founders'' Day?','dir-21',pg_temp.author('dir-21'),false,false,0,now() - interval '2 days','dir-21'),
('demo-th-wime-site','00000000000000000000000000000001','demo-grp-wime','9424b486dfce4989b67aee91f0fa9f03',pg_temp.category('9424b486dfce4989b67aee91f0fa9f03'),
 'First posting on a mine site: what do you wish someone had told you?','dir-8',pg_temp.author('dir-8'),false,false,0,now() - interval '5 days','dir-8');

insert into "ForumPosts" ("Id","InstitutionId","ThreadId","Thread","AuthorId","Author","Content","IsDeleted","CreatedAt","CreatedBy")
select v.id, '00000000000000000000000000000001', v.thread, jsonb_build_object('id', t."Id", 'title', t."Title"),
       v.author, pg_temp.author(v.author), v.content, false, now() - (v.ago)::interval, v.author
from (values
  ('demo-p-carpool-0','demo-th-accra-carpool','dir-21',$$I'm driving down to Tarkwa on Friday 12 February, leaving East Legon at 6am, and have three free seats. Happy to split fuel. Anyone else going from Accra?$$,'2 days'),
  ('demo-p-carpool-1','demo-th-accra-carpool','dir-30',$$Count me in for one seat. I can pick up anyone along the Spintex Road on the way.$$,'47 hours'),
  ('demo-p-carpool-2','demo-th-accra-carpool','dir-37',$$I'll take one too. Can we stop in Cape Coast on the way back? I promised my mum a visit.$$,'40 hours'),
  ('demo-p-carpool-3','demo-th-accra-carpool','dir-12',$$If more people want to go, my brother has a Hiace we could hire for the day. Reply here and I'll ask him for a price.$$,'1 day'),
  ('demo-p-site-0','demo-th-wime-site','dir-8',$$I start at Ahafo in January as a graduate metallurgist. It's my first time living on a mine site. For those of you who've done it: what do you wish you'd known in your first few months?$$,'5 days'),
  ('demo-p-site-1','demo-th-wime-site','dir-130',$$Congratulations! Three things: buy your own properly fitted boots and PPE (the standard issue is cut for men), find the other women on site in your first week, and keep a notebook of every task you do. It makes your first appraisal much easier.$$,'5 days'),
  ('demo-p-site-2','demo-th-wime-site','dir-40',$$Ask questions in the morning toolbox meeting, not after. Nobody remembers the graduate who asked a "silly" question, but everyone remembers the one who got it wrong quietly.$$,'4 days'),
  ('demo-p-site-3','demo-th-wime-site','dir-12',$$Plan your days off properly. The 14/7 roster sounds fine until you realise you've spent three rotations doing nothing but sleeping. Book something for the first weekend off.$$,'3 days'),
  ('demo-p-pm-1','4d13d0cb94c642a782d11f53a9258348','dir-2',$$I made that move four years ago, from process engineering at Tullow to product at GCB. Start by owning a small internal tool where you are now: you'll learn to write requirements and work with developers before you switch titles.$$,'6 days'),
  ('demo-p-pm-2','4d13d0cb94c642a782d11f53a9258348','dir-21',$$From the engineering side of a product team: the PMs I trust most are the ones who can read a dashboard and talk to customers. Your engineering background is a real advantage there.$$,'5 days'),
  ('demo-p-hc-1','abb899842a4d4dfd871b90201ccd7160','dir-12',$$I'm coming with my husband. Put us down for two seats at the 2016 table.$$,'8 days'),
  ('demo-p-hc-2','abb899842a4d4dfd871b90201ccd7160','dir-30',$$I'll be there. Is the dress code still "African print, formal"?$$,'7 days'),
  ('demo-p-hc-3','abb899842a4d4dfd871b90201ccd7160','96c96a61b689459e874a1288a62fafc8',$$Yes, African print or formal. I'm driving up from Obuasi with two others from the 2015 set.$$,'7 days'),
  ('demo-p-farm-1','6bf56c13521d466fa5adb887d2abe795','dir-30',$$I ran sales for an agritech startup in Techiman before Zipline. Happy to have a call this week and share what worked with aggregators.$$,'10 days'),
  ('demo-p-farm-2','6bf56c13521d466fa5adb887d2abe795','dir-112',$$Not a co-founder, but I'd be glad to help with your pricing data. Send me a message.$$,'9 days'),
  ('demo-p-k18-1','8a8aedf2f598453299fa7506e1d60cff','dir-3',$$Kofi! Afia here, also 2018 and also in Kumasi. We should get the set together before Christmas.$$,'12 days'),
  ('demo-p-k18-2','8a8aedf2f598453299fa7506e1d60cff','dir-37',$$Good to see you here. I'm in Accra now but home in Kumasi for the holidays. Count me in.$$,'11 days'),
  ('demo-p-hello-1','5173d73633254ac2aef998f2dd49cdcd','dir-27',$$Welcome, Ama. Glad to see more of the 2015 set here.$$,'14 days')
) as v(id, thread, author, content, ago)
join "ForumThreads" t on t."Id" = v.thread;

update "ForumThreads" t set "ReplyCount" = greatest(0, (select count(*) from "ForumPosts" p where p."ThreadId" = t."Id" and not p."IsDeleted") - 1)
where t."InstitutionId" = '00000000000000000000000000000001';
-- Keep the stored author snapshots in step with the photos above.
update "ForumThreads" set "Author" = pg_temp.author("AuthorId") where "InstitutionId" = '00000000000000000000000000000001';
update "ForumPosts" set "Author" = pg_temp.author("AuthorId") where "InstitutionId" = '00000000000000000000000000000001';

-- ───────────────────────── Fundraisers ─────────────────────────
update "Campaigns" set "BannerImageUrl" = pg_temp.img('1481627834876-b7833e8f5570'),
  "Description" = $$<p>The campus library has not been refurbished since 1998. This appeal pays for new reading desks, reliable air conditioning and a quiet study floor open 24 hours during exams.</p><p>Every donor is listed on the library wall unless you ask us not to.</p>$$
where "Id" = '3fb9fe1968dc4d36b05b1919de1dbbda';
update "Campaigns" set "BannerImageUrl" = pg_temp.img('1543269865-cbf427effbad'),
  "Description" = $$<p>Ten years since we graduated. Our class gift will fund two final-year project bursaries every year for the next five years.</p>$$
where "Id" = 'sim-c-year';
update "Campaigns" set "BannerImageUrl" = pg_temp.img('1509062522246-3755977927d7'),
  "Description" = $$<p>Repainting and re-roofing the PENSA hall, with new chairs and a projector for weekly meetings.</p>$$
where "Id" = 'sim-c-group';
update "Campaigns" set "BannerImageUrl" = pg_temp.img('1532094349884-543bc11b234d')
where "Id" = '7d47427da3c74d58b71cf7e3c33a8ba3';
update "Campaigns" set "BannerImageUrl" = pg_temp.img('1507842217343-583bb7270b66'),
  "Description" = $$<p>Help us restock the library with current textbooks in mining, geomatics and petroleum engineering. GHS 400 buys one core textbook for the reference shelf.</p>$$
where "Id" = '9c5a379f8ec943c3a5141dde0652a278';

-- ───────────────────────── News ─────────────────────────
update "NewsPosts" set "ImageUrls" = jsonb_build_array(pg_temp.img('1529390079861-591de354faf5')),
  "Content" = $$<p>Thanks to your generosity, the Alumni Scholarship Fund has passed <strong>GHS 50,000</strong>, its first milestone, three months ahead of plan.</p><p>That is enough to pay full fees for twelve first-year students from rural districts next academic year. The selection panel, made up of two lecturers and three alumni, will publish the criteria in February.</p><p>Thank you to the 214 members who gave, and especially to the Class of 2010, who gave the most as a year group.</p>$$
where "Id" = 'c68c8c1cb13744bf83a3b471fe04bdac';
update "NewsPosts" set "ImageUrls" = jsonb_build_array(pg_temp.img('1562774053-701939374585')),
  "Content" = $$<p>Homecoming 2027 will run from <strong>Friday 9 to Sunday 11 April</strong> on the main campus in Tarkwa.</p><ul><li>Friday: Founders' walk and the alumni-versus-students football match</li><li>Saturday: year-group reunions and the gala dinner at the Great Hall</li><li>Sunday: thanksgiving service and a farewell brunch</li></ul><p>Registration opens in January. Year groups ending in 2 and 7 celebrate milestone anniversaries this year.</p>$$
where "Id" = '5e4ec4b0fe0240df8deb913e75c1792d';

delete from "NewsPosts" where "Id" like 'demo-%';
insert into "NewsPosts" ("Id","InstitutionId","Title","Content","Category","IsPinned","Status","PublishedAt","AuthorId","Author","ImageUrls","CreatedAt","CreatedBy","IsPublic")
select v.id, '00000000000000000000000000000001', v.title, v.content, v.category, false, 'Published', now() - (v.ago)::interval,
       n."AuthorId", n."Author", jsonb_build_array(pg_temp.img(v.photo)), now() - (v.ago)::interval, n."CreatedBy", false
from (values
  ('demo-news-mentoring','Mentoring programme pairs 60 students with alumni',
   $$<p>Sixty final-year students have been paired with alumni mentors for the 2026/27 academic year, the largest group since the programme began.</p><p>Mentors meet their students once a month, online or on campus, and help with industrial attachment, CVs and the move into the first job. Applications to become a mentor for next year open in June.</p>$$,
   'Announcements','1522202176988-66273c2fd55f','3 days'),
  ('demo-news-council','Meet your 2027 alumni council',
   $$<p>Members elected seven councillors at the annual general meeting in November. The new council includes, for the first time, representatives from the UK & Europe Chapter and from Women in Mining & Engineering.</p><p>The council's first job is the 2027 budget, which will be shared with members for comment before it is approved in January.</p>$$,
   'Announcements','1552664730-d307ca884978','9 days')
) as v(id, title, content, category, photo, ago)
cross join (select "AuthorId", "Author", "CreatedBy" from "NewsPosts" where "Id" = 'c68c8c1cb13744bf83a3b471fe04bdac') n;


-- Introductions for qa-app-demo (Ama Member). Stored as plain text; the member API encrypts it on its next start.
-- Esther: open chat, newest message unread. Emmanuel: open chat, last word Ama's and seen. Afia: older chat.
-- Kwame: Ama ended it (resumable). Esi and Dzifa: asking Ama. Samuel: Ama asked, no answer yet.
delete from "IntroductionMessages" where "IntroductionId" like 'demo-intro-%';
delete from "Introductions" where "Id" like 'demo-intro-%';

insert into "Introductions" ("Id","InstitutionId","RequesterId","RecipientId","Reason","Status","RespondedAt","EndedById",
  "RequesterReadAt","RecipientReadAt","CreatedAt","CreatedBy","LastActivityAt")
select v.id, '00000000000000000000000000000001', v.req, v.rec, v.reason, v.status,
  case when v.status in ('Accepted','Ended') then now() - v.asked + interval '3 hours' end,
  v.ended_by, now() - v.req_read, now() - v.rec_read, now() - v.asked, v.req, now() - v.asked
from (values
  ('demo-intro-esther','qa-app-demo','dir-130',
   'We were both in Women in Mining and I''m looking at moving from operations into mine planning. I''d value twenty minutes of your advice on how you made the switch.',
   'Accepted', null, interval '20 hours', interval '1 hour', interval '6 days'),
  ('demo-intro-emmanuel','dir-30','qa-app-demo',
   'I lead the Accra Chapter with you and would like to plan the networking evening together. Could we connect here so we stop losing each other in email?',
   'Accepted', null, interval '30 minutes', interval '5 minutes', interval '12 days'),
  ('demo-intro-afia','qa-app-demo','dir-40',
   'I''m weighing a move to London next year and saw you lead the UK Chapter. I''d love to hear what the first six months were like.',
   'Accepted', null, interval '8 days', interval '8 days', interval '24 days'),
  ('demo-intro-kwame','dir-27','qa-app-demo',
   'Same year group, different programmes. I''m putting together a list of alumni accountants for a mentoring scheme at GCB and wondered if you''d join.',
   'Ended', 'qa-app-demo', interval '40 days', interval '40 days', interval '60 days'),
  ('demo-intro-esi','dir-21','qa-app-demo',
   'Hi Ama, I''m a software engineer at Hubtel and I''m building a small tool for tracking haul-truck maintenance. Could I ask you a few questions about how mine sites log this today?',
   'Pending', null, null, null, interval '5 hours'),
  ('demo-intro-dzifa','dir-8','qa-app-demo',
   'We met briefly at the 2024 homecoming. I''m preparing for the GhIE exams and heard you passed last year. Would you share what helped most?',
   'Pending', null, null, null, interval '2 days'),
  ('demo-intro-samuel','qa-app-demo','dir-136',
   'You''ve worked at both Ghana Gas and on mine sites, which is the move I''m considering. Could I ask about the transition over a short call?',
   'Pending', null, null, null, interval '3 days')
) as v(id, req, rec, reason, status, ended_by, req_read, rec_read, asked);

insert into "IntroductionMessages" ("Id","InstitutionId","IntroductionId","SenderId","Body","CreatedAt","CreatedBy")
select 'demo-im-' || v.intro || '-' || v.n, '00000000000000000000000000000001', 'demo-intro-' || v.intro, v.sender, v.body,
  now() - v.ago, v.sender
from (values
  ('esther',1,'dir-130','Hi Ama, happy to help. Mine planning was the best move I made. What are you doing at the moment?', interval '5 days 20 hours'),
  ('esther',2,'qa-app-demo','Thank you! I''m a shift supervisor in the pit at Tarkwa. I like the work but I want to be closer to the long-range decisions.', interval '5 days 19 hours'),
  ('esther',3,'qa-app-demo','Did you do any extra training before you moved?', interval '5 days 19 hours'),
  ('esther',4,'dir-130','Yes. I did a short Deswik course and spent a lot of evenings with the planning team''s models. Knowing the pit from the floor helped more than I expected.', interval '5 days 2 hours'),
  ('esther',5,'dir-130','If you can, ask to sit in on the weekly reconciliation meeting. That''s where you see how plans meet reality.', interval '5 days 2 hours'),
  ('esther',6,'qa-app-demo','That''s a good idea. I''ll ask my superintendent on Monday.', interval '4 days 22 hours'),
  ('esther',7,'qa-app-demo','Would you be open to a call next week? Thursday evening works for me.', interval '1 day 3 hours'),
  ('esther',8,'dir-130','Thursday at 7pm works. I''ll send you a short reading list before then, mostly on scheduling and cut-off grades.', interval '50 minutes'),
  ('esther',9,'dir-130','And bring one question from the reconciliation meeting if you get in!', interval '48 minutes'),
  ('emmanuel',1,'qa-app-demo','Good idea. Email threads with eight people in them are impossible.', interval '11 days'),
  ('emmanuel',2,'dir-30','Ha, agreed. The venue at Osu has confirmed the 20th. They need final numbers a week before.', interval '10 days 20 hours'),
  ('emmanuel',3,'qa-app-demo','Registrations are at 46 so far. I''ll post a reminder in the group this weekend.', interval '3 days'),
  ('emmanuel',4,'dir-30','Great. Can you also ask Kwesi if Vodafone will sponsor the drinks again?', interval '2 days'),
  ('emmanuel',5,'qa-app-demo','Done. He says yes, same as last year. I''ll send you the invoice details tomorrow.', interval '40 minutes'),
  ('afia',1,'dir-40','Hello Ama! The first six months are a lot, but the chapter helped me settle quickly. What kind of role are you looking at?', interval '23 days'),
  ('afia',2,'qa-app-demo','Mostly mining consultancy. A couple of firms in London hire geologists and engineers for African projects.', interval '22 days'),
  ('afia',3,'dir-40','Then talk to Samuel Boateng, he moved over in 2021. And get your degree certificate verified early, it took me four months.', interval '22 days'),
  ('afia',4,'qa-app-demo','Very helpful, thank you. I''ll reach out to him.', interval '9 days'),
  ('kwame',1,'qa-app-demo','Thanks Kwame. I''m not an accountant, but I can introduce you to two who are.', interval '58 days'),
  ('kwame',2,'dir-27','That would be perfect. Their emails or numbers would do.', interval '57 days'),
  ('kwame',3,'qa-app-demo','I''ve asked them to request an introduction to you here. All the best with the scheme.', interval '45 days')
) as v(intro, n, sender, body, ago);

update "Introductions" i set
  "LastMessageAt" = m."CreatedAt", "LastMessageSenderId" = m."SenderId",
  "LastMessagePreview" = case when length(m."Body") > 80 then rtrim(left(m."Body", 80)) || '…' else m."Body" end,
  "LastActivityAt" = m."CreatedAt"
from (select distinct on ("IntroductionId") * from "IntroductionMessages"
      where "IntroductionId" like 'demo-intro-%' order by "IntroductionId", "CreatedAt" desc, "Id" desc) m
where i."Id" = m."IntroductionId";


-- ── Mentorship for qa-app-demo (Ama) ─────────────────────────────────────────
-- Six mentors with a free place; Afia and Kwame are full, so they drop out of the
-- list but still show in Ama's requests. Ama mentors too, with requests waiting.
delete from "MentorshipRequests" where "Id" like 'demo-mreq-%';
delete from "MentorProfiles" where "Id" like 'demo-mentor-%';

insert into "MentorProfiles" ("Id","MemberId","Member","Area","Bio","MaxMentees","CurrentMenteeCount","Status",
  "CreatedAt","UpdatedAt","CreatedBy","InstitutionId","ContactLinkedInUrl","ContactPhoneNumber")
select v.id, m."Id",
  jsonb_build_object('id',m."Id",'firstName',m."FirstName",'lastName',m."LastName",'email',m."Email",'profilePictureUrl',m."ProfilePictureUrl"),
  v.area, v.bio, v.maxm, v.cur, v.status, now() - v.age, now() - v.age, m."Id",
  '00000000000000000000000000000001', v.linkedin, v.phone
from (values
  ('demo-mentor-emmanuel','dir-30','Mine planning and ventilation',
   'Twelve years in underground gold, now senior mine planner at a mine in the Ashanti belt. I can help with Deswik and Datamine, shift life underground, and getting through the first two years as a graduate engineer.',
   3,1,'Approved',interval '220 days','https://www.linkedin.com/in/emmanuel-eshun-mining','+233 24 418 2207'),
  ('demo-mentor-ruth','dir-37','GIS and remote sensing careers',
   'I run a small geospatial consultancy in Accra doing land-use mapping for district assemblies. Happy to talk about moving from geomatics into GIS work, freelancing, and building a portfolio people pay for.',
   4,1,'Approved',interval '180 days','https://www.linkedin.com/in/ruth-cudjoe-gis',null),
  ('demo-mentor-adwoa','dir-12','Starting and running a small business',
   'Left a site job in 2019 to start a mining equipment supply business in Tarkwa. I can share what went wrong in the first year, registering with the GRA, and finding your first three customers.',
   2,0,'Approved',interval '150 days',null,'+233 20 771 5530'),
  ('demo-mentor-kwesi','dir-4','Mineral processing and metallurgy',
   'Plant metallurgist on a CIL circuit for nine years. I mentor graduates preparing for plant roles and anyone thinking about a master''s in extractive metallurgy.',
   3,0,'Approved',interval '120 days','https://www.linkedin.com/in/kwesi-boateng-metallurgy',null),
  ('demo-mentor-kwabena','dir-11','Moving from engineering into software',
   'Studied petroleum engineering, now a backend developer at a fintech in Accra. If you are teaching yourself to code and wondering whether it is worth it, I am glad to help you plan the move.',
   3,2,'Approved',interval '90 days','https://www.linkedin.com/in/kwabena-appiah-dev','+233 55 902 3318'),
  ('demo-mentor-yaa','dir-32','Scholarships and postgraduate study abroad',
   'Did my MSc in Leoben on a full scholarship and my PhD in Perth. I read statements of purpose, help with shortlisting programmes, and can tell you what the interviews are really like.',
   5,1,'Approved',interval '60 days','https://www.linkedin.com/in/yaa-acheampong-phd',null),
  ('demo-mentor-afia','dir-40','Environmental and social safeguards',
   'Safeguards lead on World Bank funded projects. I help early-career environmental scientists understand ESIA work and the consulting route.',
   2,2,'Approved',interval '300 days','https://www.linkedin.com/in/afia-mensah-esg','+233 24 655 0192'),
  ('demo-mentor-kwame','dir-27','Health and safety leadership',
   'HSE superintendent at a surface mine. Currently full with mentees until the new year.',
   3,3,'Approved',interval '260 days',null,null),
  ('demo-mentor-ama','qa-app-demo','Environmental compliance and EIA reporting',
   'Environmental officer for six years. I can help with EPA permits, writing EIA reports that pass review the first time, and getting started in compliance work.',
   3,1,'Approved',interval '40 days','https://www.linkedin.com/in/ama-member-demo','+233 24 000 1122')
) as v(id, member, area, bio, maxm, cur, status, age, linkedin, phone)
join "Members" m on m."Id" = v.member;

insert into "MentorshipRequests" ("Id","MentorProfileId","MentorProfile","MenteeId","Mentee","Area","Message","Status",
  "CreatedAt","UpdatedAt","CreatedBy","InstitutionId")
select v.id, p."Id",
  jsonb_build_object('id',p."Id",'memberId',p."MemberId",'member',p."Member",'area',p."Area",'bio',p."Bio",
    'maxMentees',p."MaxMentees",'currentMenteeCount',p."CurrentMenteeCount",'status',p."Status",
    'contactLinkedInUrl',p."ContactLinkedInUrl",'contactPhoneNumber',p."ContactPhoneNumber"),
  m."Id",
  jsonb_build_object('id',m."Id",'firstName',m."FirstName",'lastName',m."LastName",'email',m."Email",'profilePictureUrl',m."ProfilePictureUrl"),
  v.area, v.message, v.status, now() - v.age, now() - v.age, m."Id", '00000000000000000000000000000001'
from (values
  -- Ama asks for help
  ('demo-mreq-afia','demo-mentor-afia','qa-app-demo','Moving into ESIA consulting',
   'I have been doing compliance monitoring for six years and would like to move into consulting on bigger projects. I would value your view on the certifications that matter.',
   'Accepted',interval '45 days'),
  ('demo-mreq-emmanuel','demo-mentor-emmanuel','qa-app-demo','Understanding mine planning as an environmental officer',
   'I work closely with the planning team and want to understand their constraints better, so our closure plans are realistic.',
   'Pending',interval '3 days'),
  ('demo-mreq-kwame','demo-mentor-kwame','qa-app-demo','Leading a safety team',
   'I may be asked to lead the joint HSE and environment team next year and would like advice on the first months.',
   'Rejected',interval '30 days'),
  -- Others ask Ama
  ('demo-mreq-esi','demo-mentor-ama','dir-21','Writing my first EIA report',
   'I joined a consultancy in Takoradi two months ago and have been asked to draft the baseline chapter of an EIA. Could you look at how I am structuring it?',
   'Pending',interval '1 day'),
  ('demo-mreq-samuel','demo-mentor-ama','dir-136','Getting into environmental compliance',
   'I finished national service at a quarry and enjoyed the environmental side. I would like to know what to study or which certificates to get.',
   'Pending',interval '4 days'),
  ('demo-mreq-esther','demo-mentor-ama','dir-130','EPA permit renewals',
   'We have three permits up for renewal this year and I am doing them alone for the first time.',
   'Accepted',interval '25 days')
) as v(id, profile, mentee, area, message, status, age)
join "MentorProfiles" p on p."Id" = v.profile
join "Members" m on m."Id" = v.mentee;


-- ── Polls and elections ──────────────────────────────────────────────────────
-- An open election Ama has not voted in (results after close), a live venue poll she
-- has voted in, a Class of 2020 vote that opens soon, and a closed amendment with results.
-- Who voted is in PollParticipations; the anonymous ballots in PollVotes match it.
delete from "PollVotes" where "PollId" like 'demo-poll-%';
delete from "PollParticipations" where "PollId" like 'demo-poll-%';
delete from "PollAspirants" where "PollId" like 'demo-poll-%';
delete from "PollPositions" where "PollId" like 'demo-poll-%';
delete from "Polls" where "Id" like 'demo-poll-%';

insert into "Polls" ("Id","InstitutionId","Title","Description","Status","OpensAt","ClosesAt","YearGroups","ResultsMode","ResultsPublishedAt","PublishedAt","CreatedAt","UpdatedAt","CreatedBy")
values
  ('demo-poll-exec','00000000000000000000000000000001','2027 National Executive Election',
   'Choose the alumni association''s officers for the next two years. The new executive takes office at the AGM in March.',
   'Published', now() - interval '2 days', now() + interval '5 days', null, 'AfterClose', null, now() - interval '9 days', now() - interval '9 days', now(), 'system'),
  ('demo-poll-homecoming','00000000000000000000000000000001','Where should Homecoming 2027 be held?',
   'The planning committee has three venues that can take 400 guests. Results show as votes come in.',
   'Published', now() - interval '4 days', now() + interval '3 days', null, 'Live', null, now() - interval '5 days', now() - interval '5 days', now(), 'system'),
  ('demo-poll-class2020','00000000000000000000000000000001','Class of 2020 representative',
   'Pick who speaks for the Class of 2020 on the alumni council for the next year.',
   'Published', now() + interval '3 days', now() + interval '10 days', '{2020}', 'AfterClose', null, now() - interval '1 day', now() - interval '1 day', now(), 'system'),
  ('demo-poll-amendment','00000000000000000000000000000001','Constitution amendment: two-year executive terms',
   'Proposal to change executive terms from one year to two, with a limit of two terms in a row.',
   'Published', now() - interval '20 days', now() - interval '13 days', null, 'AfterClose', null, now() - interval '25 days', now() - interval '25 days', now(), 'system');

insert into "PollPositions" ("Id","InstitutionId","PollId","Title","Description","SortOrder","CreatedAt","CreatedBy") values
  ('demo-pos-president','00000000000000000000000000000001','demo-poll-exec','President','Leads the executive and chairs council meetings.',1,now(),'system'),
  ('demo-pos-secretary','00000000000000000000000000000001','demo-poll-exec','General Secretary','Keeps the records and runs communication with members.',2,now(),'system'),
  ('demo-pos-treasurer','00000000000000000000000000000001','demo-poll-exec','Treasurer','Only one aspirant stood, so members vote Yes or No.',3,now(),'system'),
  ('demo-pos-venue','00000000000000000000000000000001','demo-poll-homecoming','Venue',null,1,now(),'system'),
  ('demo-pos-rep','00000000000000000000000000000001','demo-poll-class2020','Class representative',null,1,now(),'system'),
  ('demo-pos-terms','00000000000000000000000000000001','demo-poll-amendment','Adopt two-year terms?',null,1,now(),'system');

insert into "PollAspirants" ("Id","InstitutionId","PollId","PositionId","Name","Details","PhotoUrl","MemberId","SortOrder","CreatedAt","CreatedBy")
select v.id, '00000000000000000000000000000001', v.poll, v.pos,
  coalesce(m."FirstName" || ' ' || m."LastName", v.name), v.details, coalesce(m."ProfilePictureUrl", v.photo), v.member, v.sort, now(), 'system'
from (values
  ('demo-asp-kwesi','demo-poll-exec','demo-pos-president','dir-4',null,
   'Plant metallurgist and two-term branch chair in Tarkwa. Wants a mentoring scheme for every final-year student and a yearly audited report to members.',null,1),
  ('demo-asp-adwoa','demo-poll-exec','demo-pos-president','dir-12',null,
   'Runs a mining equipment supply business. Promises to double scholarship giving by bringing in alumni-owned businesses as sponsors, and to hold council meetings online so members abroad can join.',null,2),
  ('demo-asp-ruth','demo-poll-exec','demo-pos-president','dir-37',null,
   'Geospatial consultant in Accra and current General Secretary. Focus on chapters outside Ghana and a proper alumni directory.',null,3),
  ('demo-asp-yaa','demo-poll-exec','demo-pos-secretary','dir-32',null,
   'Researcher and scholarship mentor. Will publish council minutes within a week of every meeting.',null,1),
  ('demo-asp-kwabena','demo-poll-exec','demo-pos-secretary','dir-11',null,
   'Backend developer. Wants a monthly members'' newsletter and a single place for every association document.',null,2),
  ('demo-asp-afia','demo-poll-exec','demo-pos-treasurer','dir-40',null,
   'Safeguards lead with ten years of donor-fund reporting. Will publish the accounts every quarter.',null,1),
  ('demo-asp-campus','demo-poll-homecoming','demo-pos-venue',null,'UMaT campus, Tarkwa',
   'Great Hall and the sports complex, with a campus tour for families. Rooms in the guest house and nearby hotels.',
   'https://images.unsplash.com/photo-1562774053-701939374585?auto=format&fit=crop&w=600&q=70',1),
  ('demo-asp-accra','demo-poll-homecoming','demo-pos-venue',null,'Conference hotel, Accra',
   'Easiest for members flying in. Ballroom for the dinner and breakout rooms for class reunions.',
   'https://images.unsplash.com/photo-1519167758481-83f550bb49b3?auto=format&fit=crop&w=600&q=70',2),
  ('demo-asp-takoradi','demo-poll-homecoming','demo-pos-venue',null,'Beach resort, Takoradi',
   'A weekend by the sea: dinner on the Friday, sports and a beach party on the Saturday.',
   'https://images.unsplash.com/photo-1464366400600-7168b8af9bc3?auto=format&fit=crop&w=600&q=70',3),
  ('demo-asp-esther','demo-poll-class2020','demo-pos-rep','dir-130',null,
   'Environmental officer in Obuasi. Plans a yearly class reunion and a shared board for job openings.',null,1),
  ('demo-asp-samuel','demo-poll-class2020','demo-pos-rep','dir-136',null,
   'Quarry supervisor. Wants to set up a class fund for members who lose their jobs.',null,2),
  ('demo-asp-terms','demo-poll-amendment','demo-pos-terms',null,'Amendment 4: two-year terms',
   'Article 9 changes so that officers serve two years, and may serve at most two terms in a row.',
   'https://images.unsplash.com/photo-1450101499163-c8848c66ca85?auto=format&fit=crop&w=600&q=70',1)
) as v(id, poll, pos, member, name, details, photo, sort)
left join "Members" m on m."Id" = v.member;

-- Voters: active members of the demo institution, in a fixed order, with Ama added where she voted.
create temp table demo_voters on commit drop as
select "Id" as member_id, row_number() over (order by "Id") as rn
from "Members" where "InstitutionId" = '00000000000000000000000000000001' and "Status" = 'Active' and "Id" <> 'qa-app-demo';

create temp table demo_turnout on commit drop as
select poll, member_id, rn from (
  select 'demo-poll-exec' as poll, member_id, rn from demo_voters where rn <= 38
  union all select 'demo-poll-homecoming', member_id, rn from demo_voters where rn <= 63
  union all select 'demo-poll-homecoming', 'qa-app-demo', 64
  union all select 'demo-poll-amendment', member_id, rn from demo_voters where rn <= 96
  union all select 'demo-poll-amendment', 'qa-app-demo', 97
) t;

insert into "PollParticipations" ("Id","InstitutionId","PollId","MemberId","CreatedAt","CreatedBy")
select 'demo-pp-' || poll || '-' || rn, '00000000000000000000000000000001', poll, member_id,
  (select "OpensAt" from "Polls" where "Id" = poll) + (rn || ' hours')::interval, member_id
from demo_turnout;

-- One anonymous ballot per voter per position, spread so the results look like a real vote.
insert into "PollVotes" ("Id","InstitutionId","PollId","PositionId","AspirantId","Choice","CreatedAt","CreatedBy")
select 'demo-pv-' || t.poll || '-' || p.pos || '-' || t.rn, '00000000000000000000000000000001', t.poll, p.pos,
  case when c.choice = 'Abstain' then null else c.aspirant end, c.choice, now(), 'system'
from demo_turnout t
join (values ('demo-poll-exec','demo-pos-president'),('demo-poll-exec','demo-pos-secretary'),('demo-poll-exec','demo-pos-treasurer'),
             ('demo-poll-homecoming','demo-pos-venue'),('demo-poll-amendment','demo-pos-terms')) as p(poll, pos) on p.poll = t.poll
cross join lateral (select case p.pos
    when 'demo-pos-president' then case when t.rn % 10 < 4 then 'demo-asp-adwoa' when t.rn % 10 < 7 then 'demo-asp-kwesi' when t.rn % 10 < 9 then 'demo-asp-ruth' end
    when 'demo-pos-secretary' then case when t.rn % 5 < 3 then 'demo-asp-yaa' when t.rn % 5 < 4 then 'demo-asp-kwabena' end
    when 'demo-pos-treasurer' then 'demo-asp-afia'
    when 'demo-pos-venue' then case when t.rn % 8 < 4 then 'demo-asp-campus' when t.rn % 8 < 6 then 'demo-asp-accra' when t.rn % 8 < 7 then 'demo-asp-takoradi' end
    when 'demo-pos-terms' then 'demo-asp-terms' end as aspirant) a
cross join lateral (select case
    when p.pos = 'demo-pos-treasurer' then case when t.rn % 6 < 4 then 'Yes' when t.rn % 6 < 5 then 'No' else 'Abstain' end
    when p.pos = 'demo-pos-terms' then case when t.rn % 7 < 4 then 'Yes' when t.rn % 7 < 6 then 'No' else 'Abstain' end
    when a.aspirant is null then 'Abstain'
    else 'Candidate' end as choice, a.aspirant) c;

-- ── Resources ────────────────────────────────────────────────────────────────
-- Institution-wide guides, links and talks, one for Women in Mining & Engineering
-- (Ama is a member) and one for the UK & Europe Chapter (Ama is still waiting, so
-- she must not see it). Files and links point at real public pages.
delete from "Resources" where "Id" like 'demo-res-%';
insert into "Resources" ("Id","InstitutionId","CommunityId","Title","Description","Category","Type","ExternalUrl","FileUrl","BannerImageUrl","UploadedBy","DownloadCount","CreatedAt","CreatedBy") values
('demo-res-ifc-mining','00000000000000000000000000000001',null,'Environmental, Health and Safety Guidelines for Mining (IFC)',
 'The World Bank Group''s reference for mine sites: dust and noise limits, tailings, water, blasting safety and closure. Lenders and most large operators in Ghana hold projects to it, so it is worth knowing before an interview or an audit.',
 'Technical','PDF',null,'https://www.ifc.org/content/dam/ifc/doc/2000/2007-mining-ehs-guidelines-en.pdf',pg_temp.img('1503387762-592deb58ef4e'),'seed',214, now() - interval '40 days','seed'),
('demo-res-ifc-ps','00000000000000000000000000000001',null,'IFC Performance Standards on Environmental and Social Sustainability',
 'The eight standards behind most project finance in mining: community health, land acquisition and resettlement, biodiversity and labour. Useful for anyone moving into sustainability, community relations or consulting.',
 'Professional','PDF',null,'https://www.ifc.org/content/dam/ifc/doc/2010/2012-ifc-performance-standards-en.pdf',pg_temp.img('1589829545856-d10d557cf95f'),'seed',96, now() - interval '33 days','seed'),
('demo-res-csc-masters','00000000000000000000000000000001',null,'Commonwealth Master''s Scholarships: who can apply and when',
 'Fully funded one-year master''s degrees in the UK for Ghanaian graduates. Applications usually open in September and close in October. Three of our alumni won one last year and are happy to read drafts; ask in the forum.',
 'Scholarship','Link','https://cscuk.fcdo.gov.uk/scholarships/commonwealth-masters-scholarships/',null,pg_temp.img('1524178232363-1fb2b075b655'),'seed',158, now() - interval '21 days','seed'),
('demo-res-mcf','00000000000000000000000000000001',null,'Mastercard Foundation Scholars Program',
 'Scholarships for undergraduate and postgraduate study at partner universities in Africa and abroad, with leadership training and a give-back year. Read the eligibility page closely: each university runs its own intake.',
 'Scholarship','Link','https://www.mastercardfdn.org/en/what-we-do/our-programs/mastercard-foundation-scholars-program/',null,pg_temp.img('1531482615713-2afd69097998'),'seed',87, now() - interval '18 days','seed'),
('demo-res-ghie','00000000000000000000000000000001',null,'Becoming a registered professional engineer (GhIE)',
 'The Ghana Institution of Engineering explains the route from graduate member to professional engineer: logbook, mentor, technical report and interview. Start your logbook in your first job; it saves months later.',
 'Professional','Link','https://www.ghie.org.gh/',null,pg_temp.img('1581092160562-40aa08e78837'),'seed',73, now() - interval '14 days','seed'),
('demo-res-mincom','00000000000000000000000000000001',null,'Minerals Commission: licences, permits and regulations',
 'Where to find the current mining regulations, the licence types and how small-scale and community mining permits work. Handy for anyone in compliance, consulting or setting up a contracting business.',
 'Technical','Link','https://www.mincom.gov.gh/',null,pg_temp.img('1454165804606-c3d57bc86b40'),'seed',41, now() - interval '9 days','seed'),
('demo-res-cuddy','00000000000000000000000000000001',null,'Before your interview: Amy Cuddy on body language',
 'A 21-minute TED talk on how posture changes the way others see you, and the way you feel, before a big moment. The careers committee shares it with every final-year class before recruitment season.',
 'Career','Video','https://www.youtube.com/watch?v=Ks-_Mh1QhMc',null,pg_temp.img('1551836022-d5d88e9218df'),'seed',129, now() - interval '6 days','seed'),
('demo-res-stanford','00000000000000000000000000000001',null,'Think Fast, Talk Smart: speaking when you are put on the spot',
 'Stanford lecturer Matt Abrahams on answering questions in meetings, interviews and site briefings without freezing. Practical, and short enough for a lunch break.',
 'Professional','Video','https://www.youtube.com/watch?v=HAnw168huqA',null,pg_temp.img('1517245386807-bb43f82c33c4'),'seed',64, now() - interval '3 days','seed'),
('demo-res-linkedin','00000000000000000000000000000001',null,'Free short courses on CVs, interviews and Excel',
 'LinkedIn Learning has short courses on writing a CV, interview practice and Excel for engineers. Many public libraries and employers give free access; check before you pay.',
 'Career','Link','https://www.linkedin.com/learning/',null,pg_temp.img('1586281380349-632531db7ed4'),'seed',52, now() - interval '1 day','seed'),
('demo-res-wime-speak','00000000000000000000000000000001','demo-grp-wime','Speaking up in site meetings: our March session',
 'The talk we watched together at the March circle, Julian Treasure on how to be heard. Notes from the discussion are in the group forum. Only members of Women in Mining & Engineering can see this.',
 'Professional','Video','https://www.youtube.com/watch?v=eIho2S0ZahI',null,pg_temp.img('1434030216411-0b793f4b4173'),'seed',23, now() - interval '12 days','seed'),
('demo-res-uk-daad','00000000000000000000000000000001','demo-grp-uk','Studying or working in Germany: DAAD scholarships',
 'The chapter''s starting point for members thinking about Germany: scholarships, recognition of your degree and language requirements. Members in Freiberg and Aachen can tell you what it is really like.',
 'Scholarship','Link','https://www.daad.de/en/studying-in-germany/scholarships/',null,pg_temp.img('1522202176988-66273c2fd55f'),'seed',18, now() - interval '25 days','seed');


-- ── Photo albums ─────────────────────────────────────────────────────────────
-- Three albums everyone sees (homecoming, career clinic, site visit), one for Women in
-- Mining & Engineering (Ama is a member), one for the UK & Europe Chapter (Ama is still
-- waiting) and one for the Class of 2015 (Ama is Class of 2020). She must not see the last two.
-- Photos are newest first, as the API returns them, so each album reads from the start.
delete from "AlbumPhotos" where "AlbumId" like 'demo-alb-%';
delete from "PhotoAlbums" where "Id" like 'demo-alb-%';

insert into "PhotoAlbums" ("Id","InstitutionId","CommunityId","YearGroups","Title","Description","CoverImageUrl","PhotoCount","CreatedAt","CreatedBy")
values ('demo-alb-homecoming','00000000000000000000000000000001',null,null,'Homecoming Weekend 2026','Three days back in Tarkwa: the Friday mixer, the Saturday talks in the Great Hall and the floodlit match against the current students. Thank you to everyone who travelled.',pg_temp.img('1517457373958-b7bdd4587205'),9, now() - interval '3 days','seed');
insert into "AlbumPhotos" ("Id","InstitutionId","AlbumId","Url","Caption","CreatedAt","CreatedBy") values
('demo-alb-homecoming-01','00000000000000000000000000000001','demo-alb-homecoming',pg_temp.img('1517457373958-b7bdd4587205', 1600),'Friday evening mixer in the staff club courtyard', now() - interval '3 days' + interval '9 minutes','seed'),
('demo-alb-homecoming-02','00000000000000000000000000000001','demo-alb-homecoming',pg_temp.img('1475721027785-f74eccf877e2', 1600),'Open mic before the vice-chancellor''s welcome', now() - interval '3 days' + interval '8 minutes','seed'),
('demo-alb-homecoming-03','00000000000000000000000000000001','demo-alb-homecoming',pg_temp.img('1540575467063-178a50c2df87', 1600),'A full Great Hall for the Saturday morning talks', now() - interval '3 days' + interval '7 minutes','seed'),
('demo-alb-homecoming-04','00000000000000000000000000000001','demo-alb-homecoming',pg_temp.img('1505373877841-8d25f7d46678', 1600),'Kofi Asante on ten years of automation at Tarkwa', now() - interval '3 days' + interval '6 minutes','seed'),
('demo-alb-homecoming-05','00000000000000000000000000000001','demo-alb-homecoming',pg_temp.img('1529156069898-49953e39b3ac', 1600),'Class of 2012 back together, first time since graduation', now() - interval '3 days' + interval '5 minutes','seed'),
('demo-alb-homecoming-06','00000000000000000000000000000001','demo-alb-homecoming',pg_temp.img('1517486808906-6ca8b3f04846', 1600),'The Accra Chapter committee on the steps of the library', now() - interval '3 days' + interval '4 minutes','seed'),
('demo-alb-homecoming-07','00000000000000000000000000000001','demo-alb-homecoming',pg_temp.img('1562774053-701939374585', 1600),'The main admin block, freshly painted for the weekend', now() - interval '3 days' + interval '3 minutes','seed'),
('demo-alb-homecoming-08','00000000000000000000000000000001','demo-alb-homecoming',pg_temp.img('1431324155629-1a6deb1dec8d', 1600),'Alumni 3, students 2: the floodlit match on Saturday night', now() - interval '3 days' + interval '2 minutes','seed'),
('demo-alb-homecoming-09','00000000000000000000000000000001','demo-alb-homecoming',pg_temp.img('1574629810360-7efbbe195018', 1600),'The match ball, signed by both teams', now() - interval '3 days' + interval '1 minutes','seed');

insert into "PhotoAlbums" ("Id","InstitutionId","CommunityId","YearGroups","Title","Description","CoverImageUrl","PhotoCount","CreatedAt","CreatedBy")
values ('demo-alb-career','00000000000000000000000000000001',null,null,'Career Clinic, March 2026','CV reviews, mock interviews and a panel on the first two years on site. 140 final-year students came through in one afternoon.',pg_temp.img('1524178232363-1fb2b075b655'),8, now() - interval '40 days','seed');
insert into "AlbumPhotos" ("Id","InstitutionId","AlbumId","Url","Caption","CreatedAt","CreatedBy") values
('demo-alb-career-01','00000000000000000000000000000001','demo-alb-career',pg_temp.img('1524178232363-1fb2b075b655', 1600),'Opening session: what recruiters look for in a graduate CV', now() - interval '40 days' + interval '8 minutes','seed'),
('demo-alb-career-02','00000000000000000000000000000001','demo-alb-career',pg_temp.img('1509062522246-3755977927d7', 1600),'Mock assessment centre briefing', now() - interval '40 days' + interval '7 minutes','seed'),
('demo-alb-career-03','00000000000000000000000000000001','demo-alb-career',pg_temp.img('1522202176988-66273c2fd55f', 1600),'One-to-one CV reviews in the library annexe', now() - interval '40 days' + interval '6 minutes','seed'),
('demo-alb-career-04','00000000000000000000000000000001','demo-alb-career',pg_temp.img('1543269865-cbf427effbad', 1600),'Mentors and mentees after the speed-mentoring round', now() - interval '40 days' + interval '5 minutes','seed'),
('demo-alb-career-05','00000000000000000000000000000001','demo-alb-career',pg_temp.img('1556761175-5973dc0f32e7', 1600),'Panel: your first two years on site', now() - interval '40 days' + interval '4 minutes','seed'),
('demo-alb-career-06','00000000000000000000000000000001','demo-alb-career',pg_temp.img('1542744173-8e7e53415bb0', 1600),'Recruiters from four mining houses compare notes', now() - interval '40 days' + interval '3 minutes','seed'),
('demo-alb-career-07','00000000000000000000000000000001','demo-alb-career',pg_temp.img('1529390079861-591de354faf5', 1600),'Writing the personal statement, with help', now() - interval '40 days' + interval '2 minutes','seed'),
('demo-alb-career-08','00000000000000000000000000000001','demo-alb-career',pg_temp.img('1529070538774-1843cb3265df', 1600),'Notebooks out for the interview workshop', now() - interval '40 days' + interval '1 minutes','seed');

insert into "PhotoAlbums" ("Id","InstitutionId","CommunityId","YearGroups","Title","Description","CoverImageUrl","PhotoCount","CreatedAt","CreatedBy")
values ('demo-alb-sitevisit','00000000000000000000000000000001',null,null,'Site visit: Tarkwa mine and Takoradi port','Final-year Mining and Mineral Engineering students followed the ore from the pit to the port, hosted by alumni at each stop.',pg_temp.img('1541888946425-d81bb19240f5'),6, now() - interval '75 days','seed');
insert into "AlbumPhotos" ("Id","InstitutionId","AlbumId","Url","Caption","CreatedAt","CreatedBy") values
('demo-alb-sitevisit-01','00000000000000000000000000000001','demo-alb-sitevisit',pg_temp.img('1541888946425-d81bb19240f5', 1600),'Safety briefing before going on to the pad', now() - interval '75 days' + interval '6 minutes','seed'),
('demo-alb-sitevisit-02','00000000000000000000000000000001','demo-alb-sitevisit',pg_temp.img('1504917595217-d4dc5ebe6122', 1600),'In the maintenance workshop: welding a crusher liner', now() - interval '75 days' + interval '5 minutes','seed'),
('demo-alb-sitevisit-03','00000000000000000000000000000001','demo-alb-sitevisit',pg_temp.img('1581092160562-40aa08e78837', 1600),'Reading the plant layout drawings with the shift engineer', now() - interval '75 days' + interval '4 minutes','seed'),
('demo-alb-sitevisit-04','00000000000000000000000000000001','demo-alb-sitevisit',pg_temp.img('1503387762-592deb58ef4e', 1600),'Mine planning office: this quarter''s pit design', now() - interval '75 days' + interval '3 minutes','seed'),
('demo-alb-sitevisit-05','00000000000000000000000000000001','demo-alb-sitevisit',pg_temp.img('1611273426858-450d8e3c9fce', 1600),'The processing plant from the tailings road', now() - interval '75 days' + interval '2 minutes','seed'),
('demo-alb-sitevisit-06','00000000000000000000000000000001','demo-alb-sitevisit',pg_temp.img('1578575437130-527eed3abbec', 1600),'Takoradi port, where the concentrate is shipped', now() - interval '75 days' + interval '1 minutes','seed');

insert into "PhotoAlbums" ("Id","InstitutionId","CommunityId","YearGroups","Title","Description","CoverImageUrl","PhotoCount","CreatedAt","CreatedBy")
values ('demo-alb-wime','00000000000000000000000000000001','demo-grp-wime',null,'Women in Mining & Engineering: mentoring day','Our first full mentoring day, pairing members on site with students in their final year. Only members of the group can see these photos.',pg_temp.img('1573164574572-cb89e39749b4'),4, now() - interval '20 days','seed');
insert into "AlbumPhotos" ("Id","InstitutionId","AlbumId","Url","Caption","CreatedAt","CreatedBy") values
('demo-alb-wime-01','00000000000000000000000000000001','demo-alb-wime',pg_temp.img('1573164574572-cb89e39749b4', 1600),'Opening circle and introductions', now() - interval '20 days' + interval '4 minutes','seed'),
('demo-alb-wime-02','00000000000000000000000000000001','demo-alb-wime',pg_temp.img('1528901166007-3784c7dd3653', 1600),'Working through a mine scheduling exercise together', now() - interval '20 days' + interval '3 minutes','seed'),
('demo-alb-wime-03','00000000000000000000000000000001','demo-alb-wime',pg_temp.img('1531482615713-2afd69097998', 1600),'Pair work: building a first project portfolio', now() - interval '20 days' + interval '2 minutes','seed'),
('demo-alb-wime-04','00000000000000000000000000000001','demo-alb-wime',pg_temp.img('1573164713988-8665fc963095', 1600),'Tour of the data centre with Esi, Class of 2014', now() - interval '20 days' + interval '1 minutes','seed');

insert into "PhotoAlbums" ("Id","InstitutionId","CommunityId","YearGroups","Title","Description","CoverImageUrl","PhotoCount","CreatedAt","CreatedBy")
values ('demo-alb-uk','00000000000000000000000000000001','demo-grp-uk',null,'UK & Europe Chapter: London reunion dinner','Forty members and partners at the chapters annual dinner in London.',pg_temp.img('1565008447742-97f6f38c985c'),2, now() - interval '60 days','seed');
insert into "AlbumPhotos" ("Id","InstitutionId","AlbumId","Url","Caption","CreatedAt","CreatedBy") values
('demo-alb-uk-01','00000000000000000000000000000001','demo-alb-uk',pg_temp.img('1565008447742-97f6f38c985c', 1600),'The view from the venue in Canary Wharf', now() - interval '60 days' + interval '2 minutes','seed'),
('demo-alb-uk-02','00000000000000000000000000000001','demo-alb-uk',pg_temp.img('1543269865-cbf427effbad', 1600),'Catching up before dinner', now() - interval '60 days' + interval '1 minutes','seed');

insert into "PhotoAlbums" ("Id","InstitutionId","CommunityId","YearGroups","Title","Description","CoverImageUrl","PhotoCount","CreatedAt","CreatedBy")
values ('demo-alb-2015','00000000000000000000000000000001',null,array[2015],'Class of 2015: ten-year reunion','The Class of 2015 back in Tarkwa for the ten-year reunion.',pg_temp.img('1529156069898-49953e39b3ac'),2, now() - interval '90 days','seed');
insert into "AlbumPhotos" ("Id","InstitutionId","AlbumId","Url","Caption","CreatedAt","CreatedBy") values
('demo-alb-2015-01','00000000000000000000000000000001','demo-alb-2015',pg_temp.img('1529156069898-49953e39b3ac', 1600),'Ten years on, same friends', now() - interval '90 days' + interval '2 minutes','seed'),
('demo-alb-2015-02','00000000000000000000000000000001','demo-alb-2015',pg_temp.img('1517486808906-6ca8b3f04846', 1600),'Group photo outside the Great Hall', now() - interval '90 days' + interval '1 minutes','seed');


-- ── Several pictures and videos on news and events ───────────────────────────
-- So the app's photo layouts, gallery and video cards have real content to show.
update "NewsPosts" set
  "ImageUrls" = jsonb_build_array(pg_temp.img('1562774053-701939374585'), pg_temp.img('1517457373958-b7bdd4587205'),
                                  pg_temp.img('1540575467063-178a50c2df87'), pg_temp.img('1431324155629-1a6deb1dec8d'),
                                  pg_temp.img('1529156069898-49953e39b3ac'))
where "Id" = '5e4ec4b0fe0240df8deb913e75c1792d';
update "NewsPosts" set
  "ImageUrls" = jsonb_build_array(pg_temp.img('1522202176988-66273c2fd55f'), pg_temp.img('1543269865-cbf427effbad'),
                                  pg_temp.img('1524178232363-1fb2b075b655')),
  "YoutubeVideoUrls" = jsonb_build_array('https://www.youtube.com/watch?v=HAnw168huqA')
where "Id" = 'demo-news-mentoring';
update "Events" set
  "ImageUrls" = jsonb_build_array(pg_temp.img('1574629810360-7efbbe195018'), pg_temp.img('1517486808906-6ca8b3f04846'))
where "Id" = 'demo-ev-football';
update "Events" set
  "ImageUrls" = jsonb_build_array(pg_temp.img('1540575467063-178a50c2df87'), pg_temp.img('1475721027785-f74eccf877e2'),
                                  pg_temp.img('1562774053-701939374585'), pg_temp.img('1505373877841-8d25f7d46678')),
  "YoutubeVideoUrls" = jsonb_build_array('https://www.youtube.com/watch?v=Ks-_Mh1QhMc', 'https://youtu.be/eIho2S0ZahI')
where "Id" = 'demo-ev-founders';


-- ───────────────────────── Spotlights ─────────────────────────
-- Five published stories (one a shared birthday), and three still under review or declined:
-- Ama's own (qa-app-demo sees both of hers) and Kofi's (pending, so nobody else may open it).
-- Stories are plain text with blank lines between paragraphs, as the web forms save them.
create or replace function pg_temp.snap(mid text) returns jsonb language sql as $f$
  select jsonb_build_object('id', m."Id", 'firstName', m."FirstName", 'lastName', m."LastName",
                            'email', m."Email", 'profilePictureUrl', m."ProfilePictureUrl")
  from alumni."Members" m where m."Id" = mid
$f$;

update "Spotlights" set "Title" = 'From the lecture hall to the boardroom',
  "Story" = $$Ama finished her BSc in Geological Engineering in 2015 and joined AngloGold Ashanti at Obuasi as a graduate geologist the same year. Today she is a senior geologist leading a team of forty across exploration and grade control.

"My first supervisor made me log core for six months before I touched a model," she says. "I hated it then. Now it is the first thing I teach."

She mentors two final-year students every year and is part of the panel that reviews the department's industrial attachment reports.$$
where "Id" = 'ad7a2ee27b37476a90e6cee9655f5e9f';

delete from "Spotlights" where "Id" like 'demo-spot-%';
insert into "Spotlights" ("Id","InstitutionId","MemberId","Member","MemberIds","Members","Title","Story","ImageUrl","Status","Type","FeaturedMonth","IsFeatured","AdminNotes","CreatedAt","CreatedBy")
select v.id, '00000000000000000000000000000001', v.mid, pg_temp.snap(v.mid),
       to_jsonb(v.mids), (select jsonb_agg(pg_temp.snap(x)) from unnest(v.mids) x),
       v.title, v.story, v.img, v.status, v.kind, v.month, v.featured, v.notes, now() - (v.ago)::interval, v.mid
from (values
  ('demo-spot-esther', 'dir-130', array['dir-130'],
   'Planning the pit that feeds Tarkwa''s plant',
   $$Esther Dogbe (Mine Planning, 2016) builds the quarterly pit designs at Gold Fields Ghana: which benches are blasted, in what order, and how many trucks it takes to keep the plant fed.

She started as a graduate surveyor and moved into planning after teaching herself the scheduling software at night. Last year her team cut haul distances by eleven percent by re-sequencing two pushbacks.

"The plan is only as good as the people who carry it out," she says. "I spend half my week on the pit floor, not at a desk."$$,
   pg_temp.img('1503387762-592deb58ef4e', 1200), 'Approved', 'Manual', date_trunc('month', now()), true, null, '12 days'),
  ('demo-spot-emmanuel', 'dir-30', array['dir-30'],
   'Supply chains, from Takoradi port to Zipline',
   $$Emmanuel Eshun (Class of 2010) spent his first six years moving concentrate through Takoradi port for a shipping agent. He now runs operations for Zipline's Western Region hub, which delivers blood and vaccines to forty-two clinics.

He credits the logistics electives he took in his final year, and the alumni who answered his emails when he wanted to change industries.

Emmanuel is happy to talk to anyone thinking about operations roles outside mining. Find him in the directory.$$,
   pg_temp.img('1578575437130-527eed3abbec', 1200), 'Approved', 'Manual', date_trunc('month', now()) - interval '1 month', false, null, '40 days'),
  ('demo-spot-afia', 'dir-40', array['dir-40'],
   'A mining engineer in marketing, in London',
   $$Afia Mensah graduated in Mining Engineering in 2016 and is now a brand manager at Unilever UK, looking after two of its home-care brands.

"Everyone asks how I got from blasting patterns to shampoo," she laughs. "The answer is data. Engineering taught me to trust numbers, and that is rare in marketing."

She leads the London chapter's career evenings and wants more alumni to know that the degree opens doors well beyond the mine.$$,
   pg_temp.img('1542744173-8e7e53415bb0', 1200), 'Approved', 'Manual', date_trunc('month', now()) - interval '2 months', false, null, '70 days'),
  ('demo-spot-bday', 'dir-11', array['dir-11','dir-8'],
   'Happy Birthday, Kwabena & Dzifa!',
   'Two birthdays today! Join us in wishing Kwabena Appiah and Dzifa Addo a very happy birthday.',
   null, 'Approved', 'Birthday', null, false, null, '2 days'),
  ('demo-spot-ama-pending', 'qa-app-demo', array['qa-app-demo'],
   'My first site safety audit',
   $$Three months into my graduate role I was asked to run the quarterly safety audit for the crusher area. I want to share what I learned about asking questions when you are the youngest person in the room.$$,
   pg_temp.img('1541888946425-d81bb19240f5', 1200), 'Pending', 'Manual', null, false, null, '3 days'),
  ('demo-spot-ama-declined', 'qa-app-demo', array['qa-app-demo'],
   'Why I almost did not finish my degree',
   $$In my second year I nearly dropped out to support my family. A lecturer found me a bursary and a weekend job in the library. This is a thank-you to her.$$,
   null, 'Rejected', 'Manual', null, false, 'Lovely story. We would like to run it with the lecturer''s permission; please ask her and send it again.', '30 days'),
  ('demo-spot-kofi-pending', '6b029fd7f7cf46a785bf9bf6da8064d4', array['6b029fd7f7cf46a785bf9bf6da8064d4'],
   'Running night shifts at Tema',
   $$What eight years of logistics night shifts taught me about sleep, safety and people.$$,
   null, 'Pending', 'Manual', null, false, null, '1 day')
) as v(id, mid, mids, title, story, img, status, kind, month, featured, notes, ago);

-- ── Leaderboard: dues, gifts and event RSVPs across the year groups ─────────
-- Directory members pay this year's dues at a rate that differs by year group, about one in three
-- gives to a fundraiser, and some RSVP to the free events. Who does what follows a hash of their id, so
-- the board looks the same every run. Ama (qa-app-demo) is left out: her dues stay unpaid for the Pay demo.
-- Rows are inserted once; campaign totals grow only by what is actually inserted.
with counted as (
  select m."Id", m."GraduationYear",
         abs(hashtext(m."Id" || ':when')) % 320 as day
  from "Members" m
  where m."InstitutionId" = '00000000000000000000000000000001' and m."Id" like 'dir-%'
    and m."Status" = 'Active' and m."GraduationYear" > 0
),
payers as (
  select * from counted
  where abs(hashtext("Id" || ':dues')) % 100 < 15 + ("GraduationYear" * 53) % 70
),
ins as (
  insert into "Contributions" ("Id", "InstitutionId", "CampaignId", "MemberId", "Amount", "PaymentMethod", "Status",
    "TransactionRef", "ConfirmedAt", "CreatedAt", "CreatedBy", "NetAmountToInstitution", "GrossChargeAmount",
    "Campaign", "Member")
  select 'demo-dues-' || p."Id", '00000000000000000000000000000001', 'dab69998c6064169afb5c2b3d9a6946d', p."Id", 150,
    'Paystack', 'Successful', 'demo-dues-' || p."Id",
    timestamptz '2026-01-15 09:00+00' + p.day * interval '1 day', timestamptz '2026-01-15 09:00+00' + p.day * interval '1 day',
    p."Id", 150, 150,
    jsonb_build_object('id', 'dab69998c6064169afb5c2b3d9a6946d', 'title', '2026 Annual Dues'), pg_temp.snap(p."Id")
  from payers p
  on conflict ("Id") do nothing
  returning "CampaignId", "Amount", "MemberId", "ConfirmedAt"
),
paid_up as (
  update "Members" m set "IsMembershipActive" = true,
    "MembershipExpiry" = timestamptz '2026-12-31 23:59:59+00', "MembershipYearsPaid" = 1, "LastMembershipPaidAt" = i."ConfirmedAt"
  from ins i where m."Id" = i."MemberId"
  returning m."Id"
)
update "Campaigns" c set "CollectedAmount" = c."CollectedAmount" + t.total, "PaidCount" = c."PaidCount" + t.n
from (select "CampaignId", sum("Amount") total, count(*) n from ins group by 1) t
where c."Id" = t."CampaignId";

with givers as (
  select m."Id",
         (array['3fb9fe1968dc4d36b05b1919de1dbbda', '7d47427da3c74d58b71cf7e3c33a8ba3', '9c5a379f8ec943c3a5141dde0652a278'])
           [abs(hashtext(m."Id" || ':fund')) % 3 + 1] as campaign,
         (array[50, 100, 100, 150, 200, 250, 500, 1000])[abs(hashtext(m."Id" || ':amt')) % 8 + 1] as amount,
         abs(hashtext(m."Id" || ':gday')) % 330 as day
  from "Members" m
  where m."InstitutionId" = '00000000000000000000000000000001' and m."Id" like 'dir-%'
    and m."Status" = 'Active' and m."GraduationYear" > 0
    and abs(hashtext(m."Id" || ':gift')) % 100 < 32
),
ins as (
  insert into "Contributions" ("Id", "InstitutionId", "CampaignId", "MemberId", "Amount", "PaymentMethod", "Status",
    "TransactionRef", "ConfirmedAt", "CreatedAt", "CreatedBy", "NetAmountToInstitution", "GrossChargeAmount",
    "ShowOnWallOfSupport", "Campaign", "Member")
  select 'demo-gift-' || g."Id", '00000000000000000000000000000001', g.campaign, g."Id", g.amount,
    'Paystack', 'Successful', 'demo-gift-' || g."Id",
    timestamptz '2026-01-05 10:00+00' + g.day * interval '1 day', timestamptz '2026-01-05 10:00+00' + g.day * interval '1 day',
    g."Id", g.amount, g.amount, abs(hashtext(g."Id" || ':wall')) % 2 = 0,
    jsonb_build_object('id', c."Id", 'title', c."Title"), pg_temp.snap(g."Id")
  from givers g join "Campaigns" c on c."Id" = g.campaign
  on conflict ("Id") do nothing
  returning "CampaignId", "Amount"
)
update "Campaigns" c set "CollectedAmount" = c."CollectedAmount" + t.total, "PaidCount" = c."PaidCount" + t.n
from (select "CampaignId", sum("Amount") total, count(*) n from ins group by 1) t
where c."Id" = t."CampaignId";

insert into "EventRsvps" ("Id", "InstitutionId", "EventId", "MemberId", "Status", "CreatedAt", "CreatedBy", "AmountPaid",
  "GatewayFeeAmount", "GrossChargeAmount", "PlatformFeeAmount", "TransactionChargeAmount")
select 'demo-rsvp-' || e.id || '-' || m."Id", '00000000000000000000000000000001', e.id, m."Id", 'Confirmed',
  timestamptz '2026-11-20 12:00+00' + (abs(hashtext(m."Id" || e.id)) % 20) * interval '1 day', m."Id", 0, 0, 0, 0, 0
from "Members" m
cross join (values ('demo-ev-founders', 30), ('demo-ev-cv-clinic', 18), ('demo-ev-accra-xmas', 14), ('demo-ev-football', 8)) e(id, pct)
where m."InstitutionId" = '00000000000000000000000000000001' and m."Id" like 'dir-%'
  and m."Status" = 'Active' and m."GraduationYear" > 0
  and abs(hashtext(m."Id" || ':' || e.id)) % 100 < e.pct
on conflict ("Id") do nothing;

-- ── Referrals: who brought whom in ──────────────────────────────────────────
-- Each joined referral names a real directory member, and "paid dues" only where that member's dues are paid above.
-- Ama (qa-app-demo) has one who paid, one who joined and two invitations still open, which puts her third.
insert into "Referrals" ("Id", "InstitutionId", "ReferrerId", "Referrer", "ReferredEmail", "ReferredMemberId", "ReferredMember",
  "Status", "Channel", "CreatedAt", "CreatedBy")
select 'demo-ref-' || v.id, '00000000000000000000000000000001', v.referrer, pg_temp.snap(v.referrer),
  coalesce(m."Email", v.email), v.referred, case when v.referred is null then null else pg_temp.snap(v.referred) end,
  v.status, v.channel, now() - v.ago::interval, v.referrer
from (values
  ('ama-kwesi',    'qa-app-demo', 'dir-4',  null,                         'MembershipPaid', 'Link',  '52 days'),
  ('ama-musa',     'qa-app-demo', 'dir-22', null,                         'Registered',     'Email', '44 days'),
  ('ama-efua',     'qa-app-demo', null,     'efua.ankrah@example.com',    'Pending',        'Email', '9 days'),
  ('ama-yaw',      'qa-app-demo', null,     'yaw.darko@example.com',      'Pending',        'Email', '2 days'),
  ('esther-esi',   'dir-130',     'dir-21', null,                         'MembershipPaid', 'Link',  '70 days'),
  ('esther-zainab','dir-130',     'dir-19', null,                         'MembershipPaid', 'Link',  '61 days'),
  ('esther-kofi',  'dir-130',     'dir-24', null,                         'Registered',     'Email', '48 days'),
  ('emma-esi',     'dir-30',      'dir-14', null,                         'MembershipPaid', 'Link',  '66 days'),
  ('emma-ayisha',  'dir-30',      'dir-17', null,                         'MembershipPaid', 'Email', '58 days'),
  ('emma-open',    'dir-30',      null,     'selasi.agbeko@example.com',  'Pending',        'Email', '12 days'),
  ('afia-ibrahim', 'dir-40',      'dir-25', null,                         'Registered',     'Link',  '50 days'),
  ('afia-mawuli',  'dir-40',      'dir-26', null,                         'Registered',     'Email', '46 days'),
  ('afia-open',    'dir-40',      null,     'nii.lartey@example.com',     'Pending',        'Email', '6 days'),
  ('kwabena-elikem','dir-11',     'dir-28', null,                         'MembershipPaid', 'Link',  '57 days')
) as v(id, referrer, referred, email, status, channel, ago)
left join "Members" m on m."Id" = v.referred
on conflict ("Id") do nothing;

update "Members" m set "ReferredById" = r."ReferrerId"
from "Referrals" r
where r."Id" like 'demo-ref-%' and r."ReferredMemberId" = m."Id" and m."ReferredById" is distinct from r."ReferrerId";

-- ── Shop ────────────────────────────────────────────────────────────────
-- Products that use what the shop can do: options with their own stock and price, a per-night price with no
-- stock count, questions for the buyer, delivery details and the steps after an order. Ama has a paid order on
-- its way, one finished, and one she never paid for.
insert into "StoreProducts" ("Id","InstitutionId","Name","Description","Price","ImageUrls","QuantityAvailable","DeliveryInfo","Status",
  "CreatedAt","UpdatedAt","CreatedBy","VariantOptionTypes","DeliveryFields","Details","Fields","PriceLabel","Stages","TrackStock","ShowOnWebsite")
values
('demo-shop-gown','00000000000000000000000000000001','Graduation gown hire',
 $$<p>The full UMaT gown, hood and cap in the faculty colours, cleaned and pressed. Hire it for the congregation and bring it back within three days.</p><p>Tell us when you will collect it and we will have it ready at the Alumni Office.</p>$$,
 150, jsonb_build_array(pg_temp.img('1686213011624-8578b598ef0f'), pg_temp.img('1594750852563-5ed8e0421d40')), 0,
 'Collect from the Alumni Office, Block C, Tarkwa campus, 9am to 4pm on weekdays.','Active', now() - interval '60 days', now() - interval '2 days','seed',
 '["Size"]'::jsonb,
 '[{"key":"collect-on","label":"Collection date","type":"Date","required":true,"helpText":"At least two days before the congregation."}]'::jsonb,
 '[{"label":"Includes","value":"Gown, hood and cap"},{"label":"Hire period","value":"Up to 3 days"},{"label":"Late return","value":"GH₵30 a day"}]'::jsonb,
 '[{"key":"faculty","label":"Faculty","type":"Select","required":true,"options":["Engineering","Mineral Resources Technology","Integrated Management Science","Geosciences and Environmental Studies"]},{"key":"proof","label":"Student ID or congregation letter","type":"File","required":false,"helpText":"Graduands are served first in congregation week."}]'::jsonb,
 'for the ceremony', '["Ordered","Ready for pickup","Collected","Returned"]'::jsonb, true, false),
('demo-shop-guesthouse','00000000000000000000000000000001','Campus guest house room',
 $$<p>A quiet en-suite room at the university guest house, a short walk from the Great Hall. Breakfast is served from 7am.</p><p>Buy one night for each night of your stay. The front desk will confirm your booking by phone.</p>$$,
 250, jsonb_build_array(pg_temp.img('1670528148572-9270351b95bd'), pg_temp.img('1562774053-701939374585')), 0,
 null,'Active', now() - interval '45 days', now() - interval '5 days','seed', '[]'::jsonb,
 '[]'::jsonb,
 '[{"label":"Check-in","value":"From 2pm"},{"label":"Check-out","value":"By 11am"},{"label":"Breakfast","value":"Included"},{"label":"Room","value":"Double bed, en-suite, air conditioning"}]'::jsonb,
 '[{"key":"arrival","label":"Arrival date","type":"Date","required":true},{"key":"phone","label":"Phone number for the front desk","type":"Text","required":true},{"key":"notes","label":"Anything we should know","type":"TextArea","required":false,"helpText":"Late arrival, ground floor, extra bed for a child."}]'::jsonb,
 'per night', '["Booked","Confirmed by the front desk"]'::jsonb, false, true),
('demo-shop-brick','00000000000000000000000000000001','Library donor wall brick',
 $$<p>Put your name on the donor wall at the entrance of the new library wing. Every brick pays for books and study desks for current students.</p><p>Bricks are engraved in batches each term, and we send you a photo once yours is up.</p>$$,
 500, jsonb_build_array(pg_temp.img('1481627834876-b7833e8f5570'), pg_temp.img('1507842217343-583bb7270b66')), 0,
 null,'Active', now() - interval '90 days', now() - interval '10 days','seed', '[]'::jsonb, '[]'::jsonb,
 '[{"label":"Size","value":"20 × 10 cm granite"},{"label":"Lettering","value":"Two lines, up to 24 characters each"}]'::jsonb,
 '[{"key":"line-1","label":"First line","type":"Text","required":true,"helpText":"Usually your name."},{"key":"line-2","label":"Second line","type":"Text","required":false,"helpText":"For example: Class of 2020, Mining Engineering."}]'::jsonb,
 null, '["Ordered","Engraved","On the wall"]'::jsonb, false, true),
('demo-shop-print','00000000000000000000000000000001','Framed drawing of the Great Hall',
 $$<p>A pen-and-ink drawing of the Great Hall by Kojo Asante (Class of 2011), printed on heavy cotton paper and framed in Ghanaian sapele.</p>$$,
 280, jsonb_build_array(pg_temp.img('1503387762-592deb58ef4e')), 0,
 'Delivered in Accra, Kumasi and Tarkwa within five working days. Elsewhere, collect from the Alumni Office.','Active', now() - interval '30 days', now() - interval '3 days','seed',
 '["Size"]'::jsonb,
 '[{"key":"address","label":"Delivery address","type":"TextArea","required":true},{"key":"phone","label":"Phone number for the rider","type":"Text","required":true}]'::jsonb,
 '[{"label":"Frame","value":"Sapele hardwood, glass front"},{"label":"Edition","value":"Signed, 200 copies"}]'::jsonb,
 '[]'::jsonb, null, '["Ordered","Framed","Out for delivery","Delivered"]'::jsonb, true, true),
('demo-shop-ball','00000000000000000000000000000001','Old Students match ball',
 $$<p>A full-size match ball printed with the association crest, the same ball used at the homecoming five-a-side.</p>$$,
 180, jsonb_build_array(pg_temp.img('1574629810360-7efbbe195018')), 12,
 'Collect from the Alumni Office, or at any five-a-side Saturday.','Active', now() - interval '20 days', now() - interval '1 day','seed',
 '[]'::jsonb, '[]'::jsonb, '[{"label":"Size","value":"5"},{"label":"Material","value":"Hand-stitched PU"}]'::jsonb, '[]'::jsonb,
 null, '[]'::jsonb, true, false)
on conflict do nothing;

insert into "StoreProductVariants" ("Id","InstitutionId","ProductId","Options","Sku","QuantityAvailable","ImageUrl","CreatedAt","UpdatedAt","CreatedBy","PriceAdjustment")
values
('demo-shop-gown-s','00000000000000000000000000000001','demo-shop-gown','{"Size":"S"}','GOWN-S',4,null,now(),now(),'seed',0),
('demo-shop-gown-m','00000000000000000000000000000001','demo-shop-gown','{"Size":"M"}','GOWN-M',6,null,now(),now(),'seed',0),
('demo-shop-gown-l','00000000000000000000000000000001','demo-shop-gown','{"Size":"L"}','GOWN-L',0,null,now(),now(),'seed',0),
('demo-shop-gown-xl','00000000000000000000000000000001','demo-shop-gown','{"Size":"XL"}','GOWN-XL',2,null,now(),now(),'seed',20),
('demo-shop-print-a3','00000000000000000000000000000001','demo-shop-print','{"Size":"A3"}','HALL-A3',15,null,now(),now(),'seed',0),
('demo-shop-print-a2','00000000000000000000000000000001','demo-shop-print','{"Size":"A2"}','HALL-A2',5,null,now(),now(),'seed',120)
on conflict do nothing;

-- The product's own count is the sum of its options, as the shop keeps it.
update "StoreProducts" p set "QuantityAvailable" = v.total
from (select "ProductId", sum("QuantityAvailable") total from "StoreProductVariants" where "Id" like 'demo-shop-%' group by 1) v
where p."Id" = v."ProductId" and p."QuantityAvailable" <> v.total;

insert into "StoreOrders" ("Id","InstitutionId","MemberId","Member","Items","TotalAmount","Status","PaymentMethod","TransactionRef",
  "PlatformFeeAmount","GatewayFeeAmount","TransactionChargeAmount","GrossChargeAmount","ConfirmedAt","CreatedAt","UpdatedAt","CreatedBy",
  "DeliveryStatusHistory","OrderNumber")
values
('demo-order-gown','00000000000000000000000000000001','qa-app-demo',pg_temp.snap('qa-app-demo'),
 jsonb_build_array(jsonb_build_object('productId','demo-shop-gown','productName','Graduation gown hire',
   'productImageUrl',pg_temp.img('1686213011624-8578b598ef0f',400),'unitPrice',150,'quantity',1,
   'deliveryInfo','Collect from the Alumni Office, Block C, Tarkwa campus, 9am to 4pm on weekdays.',
   'variantId','demo-shop-gown-m','variantOptions',jsonb_build_object('Size','M'),'sku','GOWN-M',
   'answers',jsonb_build_array(
     jsonb_build_object('section','Details','key','faculty','label','Faculty','type','Select','value','Engineering'),
     jsonb_build_object('section','Delivery','key','collect-on','label','Collection date','type','Date','value',to_char(now() + interval '4 days','YYYY-MM-DD'))),
   'stages','["Ordered","Ready for pickup","Collected","Returned"]'::jsonb,'currentStage','Ready for pickup',
   'updates',jsonb_build_array(jsonb_build_object('changedAt',now() - interval '1 day','stage','Ready for pickup',
     'note','Your gown is pressed and waiting at the Alumni Office, Block C. Bring your student or staff ID.',
     'changedByStaffName','Akosua Frimpong')))),
 150,'Successful','Paystack','demo-ref-shop-gown',0,0,0,150,now() - interval '6 days',now() - interval '6 days',now() - interval '1 day','qa-app-demo','[]'::jsonb,'G7K2M4QA'),
('demo-order-brick','00000000000000000000000000000001','qa-app-demo',pg_temp.snap('qa-app-demo'),
 jsonb_build_array(jsonb_build_object('productId','demo-shop-brick','productName','Library donor wall brick',
   'productImageUrl',pg_temp.img('1481627834876-b7833e8f5570',400),'unitPrice',500,'quantity',1,
   'answers',jsonb_build_array(
     jsonb_build_object('section','Details','key','line-1','label','First line','type','Text','value','Ama Member'),
     jsonb_build_object('section','Details','key','line-2','label','Second line','type','Text','value','Class of 2020, Mining Engineering')),
   'stages','["Ordered","Engraved","On the wall"]'::jsonb,'currentStage','On the wall',
   'updates',jsonb_build_array(
     jsonb_build_object('changedAt',now() - interval '40 days','stage','Engraved','note',null,'changedByStaffName','Akosua Frimpong'),
     jsonb_build_object('changedAt',now() - interval '25 days','stage','On the wall',
       'note','Your brick is up, third row from the top on the left of the entrance. Thank you for supporting the library.',
       'changedByStaffName','Akosua Frimpong')))),
 500,'Successful','Paystack','demo-ref-shop-brick',0,0,0,500,now() - interval '52 days',now() - interval '52 days',now() - interval '25 days','qa-app-demo','[]'::jsonb,'B3R9W1LD'),
('demo-order-ball','00000000000000000000000000000001','qa-app-demo',pg_temp.snap('qa-app-demo'),
 jsonb_build_array(jsonb_build_object('productId','demo-shop-ball','productName','Old Students match ball',
   'productImageUrl',pg_temp.img('1574629810360-7efbbe195018',400),'unitPrice',180,'quantity',2,
   'answers','[]'::jsonb,'stages','[]'::jsonb,'updates','[]'::jsonb)),
 360,'Pending','Paystack','demo-ref-shop-ball',0,0,0,360,null,now() - interval '2 days',now() - interval '2 days','qa-app-demo','[]'::jsonb,'P5N8D2XC')
on conflict do nothing;


-- ── Services ────────────────────────────────────────────────────────────
-- Documents the Registry issues on request, each with its own form and steps. Ama has a transcript on its way,
-- an attestation ready to collect, and a letter she never paid for.
insert into "ServiceTypes" ("Id","InstitutionId","Name","Description","Price","Status","Fields","Stages","CreatedAt","UpdatedAt",
  "CreatedBy","CommunityId","SettlementTarget","ShowOnWebsite","ImageUrl")
values
('demo-svc-transcript','00000000000000000000000000000001','Official academic transcript',
 $$<p>A full record of your courses and grades, printed on security paper and sealed by the Registry. Most employers, graduate schools and the Ghana Tertiary Education Commission ask for one.</p><p>Allow five working days for collection, and up to ten for courier.</p>$$,
 120,'Active',
 $$[{"key":"index","label":"Index number","type":"Text","required":true,"helpText":"As printed on your certificate, for example 9420718."},
    {"key":"year","label":"Year you completed","type":"Number","required":true},
    {"key":"programme","label":"Programme","type":"Select","required":true,"options":["BSc Mining Engineering","BSc Geological Engineering","BSc Mineral Engineering","BSc Petroleum Engineering","BSc Computer Science and Engineering","BSc Environmental and Safety Engineering"]},
    {"key":"copies","label":"Number of sealed copies","type":"Select","required":true,"options":["1","2","3"]},
    {"key":"delivery","label":"How you want it","type":"Select","required":true,"options":["Collect at the Registry, Tarkwa","Courier within Ghana","Send straight to an institution"]},
    {"key":"address","label":"Address to send it to","type":"TextArea","required":false,"helpText":"Only if it is going by courier or straight to an institution."},
    {"key":"id-card","label":"Ghana Card or passport","type":"File","required":true,"helpText":"A clear photo or scan of the photo page."}]$$::jsonb,
 '["Received","Checking records","Printing and sealing","Ready or sent"]'::jsonb,
 now() - interval '200 days', now() - interval '30 days','demo-admin',null,null,true,pg_temp.img('1481627834876-b7833e8f5570')),
('demo-svc-attestation','00000000000000000000000000000001','Attestation of certificate',
 $$<p>The Registry checks your certificate against our records and stamps and signs a copy as genuine. Embassies and overseas employers often ask for this.</p>$$,
 80,'Active',
 $$[{"key":"index","label":"Index number","type":"Text","required":true},
    {"key":"purpose","label":"What it is for","type":"Select","required":true,"options":["Employment","Further study","Visa or immigration","Professional licensing"]},
    {"key":"certificate","label":"Scan of your certificate","type":"File","required":true,"helpText":"PDF or a clear photo, both sides if anything is written on the back."}]$$::jsonb,
 '["Received","Verifying","Signed","Ready for collection"]'::jsonb,
 now() - interval '200 days', now() - interval '30 days','demo-admin',null,null,true,pg_temp.img('1686213011624-8578b598ef0f')),
('demo-svc-letter','00000000000000000000000000000001','Letter of introduction',
 $$<p>A signed letter from the Alumni Office confirming you studied here and introducing you to an employer or organisation.</p>$$,
 50,'Active',
 $$[{"key":"addressed-to","label":"Who the letter is for","type":"Text","required":true,"helpText":"Name and organisation, for example: The HR Manager, Gold Fields Ghana, Tarkwa."},
    {"key":"notes","label":"Anything to mention","type":"TextArea","required":false}]$$::jsonb,
 '["Received","Drafting","Signed and sent"]'::jsonb,
 now() - interval '120 days', now() - interval '30 days','demo-admin',null,null,false,pg_temp.img('1503387762-592deb58ef4e'))
on conflict ("Id") do nothing;

insert into "ServiceRequests" ("Id","InstitutionId","RequestNumber","MemberId","Member","ServiceTypeId","ServiceTypeName","Amount",
  "FieldAnswers","Attachments","PaymentStatus","PaymentMethod","TransactionRef","PlatformFeeAmount","GatewayFeeAmount",
  "TransactionChargeAmount","GrossChargeAmount","ConfirmedAt","CurrentStage","Updates","CreatedAt","UpdatedAt","CreatedBy")
values
('demo-req-transcript','00000000000000000000000000000001','T4X8K2PA','qa-app-demo',pg_temp.snap('qa-app-demo'),
 'demo-svc-transcript','Official academic transcript',120,
 jsonb_build_object('index','9420718','year','2020','programme','BSc Mining Engineering','copies','2',
   'delivery','Send straight to an institution','address','The Admissions Office, School of Graduate Studies, KNUST, Kumasi'),
 '{}'::jsonb,'Successful','Paystack','demo-ref-svc-transcript',0,0,0,120,now() - interval '5 days','Printing and sealing',
 jsonb_build_array(
   jsonb_build_object('changedAt',now() - interval '5 days','stage','Received','note',null,'changedByStaffName',null),
   jsonb_build_object('changedAt',now() - interval '3 days','stage','Checking records',
     'note','Your records for 2020, BSc Mining Engineering, are confirmed.','changedByStaffName','Kwame Asante, Registry'),
   jsonb_build_object('changedAt',now() - interval '1 day','stage','Printing and sealing',
     'note','Both copies are printed. We will courier them to KNUST on Thursday and send you the tracking number.',
     'changedByStaffName','Kwame Asante, Registry')),
 now() - interval '5 days',now() - interval '1 day','qa-app-demo'),
('demo-req-attestation','00000000000000000000000000000001','A9C3L7MN','qa-app-demo',pg_temp.snap('qa-app-demo'),
 'demo-svc-attestation','Attestation of certificate',80,
 jsonb_build_object('index','9420718','purpose','Visa or immigration'),
 '{}'::jsonb,'Successful','Paystack','demo-ref-svc-attestation',0,0,0,80,now() - interval '34 days','Ready for collection',
 jsonb_build_array(
   jsonb_build_object('changedAt',now() - interval '34 days','stage','Received','note',null,'changedByStaffName',null),
   jsonb_build_object('changedAt',now() - interval '30 days','stage','Signed','note',null,'changedByStaffName','Kwame Asante, Registry'),
   jsonb_build_object('changedAt',now() - interval '28 days','stage','Ready for collection',
     'note','Collect it from the Registry front desk, Administration Block, with your Ghana Card. Open 8.30am to 4pm.',
     'changedByStaffName','Kwame Asante, Registry')),
 now() - interval '34 days',now() - interval '28 days','qa-app-demo'),
('demo-req-letter','00000000000000000000000000000001','L2Q6V8RS','qa-app-demo',pg_temp.snap('qa-app-demo'),
 'demo-svc-letter','Letter of introduction',50,
 jsonb_build_object('addressed-to','The HR Manager, Gold Fields Ghana, Tarkwa'),
 '{}'::jsonb,'Pending','Paystack','demo-ref-svc-letter',0,0,0,50,null,'Received','[]'::jsonb,
 now() - interval '1 day',now() - interval '1 day','qa-app-demo')
on conflict ("Id") do nothing;


-- ── Business directory ──────────────────────────────────────────────────
-- Businesses old students run. Six are live; one waits for review and one its owner hid, so neither shows to other
-- members. Ama has none, so the "list your business" form can be tried. Logos are square crops of each cover.
create or replace function pg_temp.logo(id text) returns text language sql immutable as
$$ select 'https://images.unsplash.com/photo-' || id || '?auto=format&fit=crop&w=400&h=400&q=70' $$;

insert into "BusinessListings" ("Id","InstitutionId","MemberId","Member","BusinessName","Description","LogoUrl","BannerUrl",
  "Location","PhoneNumber","Email","WebsiteUrl","ExternalLinkUrl","Status","AdminNotes","IsHiddenByMember","PendingChanges",
  "HasPendingEdit","CreatedAt","UpdatedAt","CreatedBy")
values
('demo-biz-fabrication','00000000000000000000000000000001','dir-137',pg_temp.author('dir-137'),
 'Nyarko Steel & Fabrication',
 $$Structural steel, conveyor guards, ore chutes and platform walkways for mines and processing plants in the Western Region. We cut, weld and paint in our own yard and fit on site.

Certified welders, a 10-tonne overhead crane and our own low-bed truck. Fixed quotes within three working days.$$,
 pg_temp.logo('1504917595217-d4dc5ebe6122'),pg_temp.img('1504917595217-d4dc5ebe6122'),
 'Kansaworado Industrial Area, Takoradi','+233 24 412 7781','works@nyarkosteel.example.com','nyarkosteel.example.com',null,
 'Approved',null,false,null,false,now() - interval '160 days',now() - interval '20 days','dir-137'),
('demo-biz-freight','00000000000000000000000000000001','dir-131',pg_temp.author('dir-131'),
 'Gold Coast Freight & Clearing',
 $$Customs clearing and haulage for mining spares, drill rigs and plant parts coming through Tema and Takoradi ports. We handle the ICUMS entries, duty exemptions and the truck to site.

Alumni get their first clearance at our handling fee only.$$,
 pg_temp.logo('1578575437130-527eed3abbec'),pg_temp.img('1578575437130-527eed3abbec'),
 'Community 1, Tema','+233 30 221 9045','clearing@gcfreight.example.com','gcfreight.example.com','https://www.linkedin.com/company/example',
 'Approved',null,false,null,false,now() - interval '120 days',now() - interval '120 days','dir-131'),
('demo-biz-survey','00000000000000000000000000000001','dir-132',pg_temp.author('dir-132'),
 'Kyei Survey & Drafting',
 $$Mine and land surveying, drone mapping, pit volume reports and AutoCAD drafting. We also prepare the site plans the Minerals Commission asks for with a licence application.

Two licensed surveyors, a DJI Matrice and RTK GPS. Small-scale miners welcome.$$,
 pg_temp.logo('1581092160562-40aa08e78837'),pg_temp.img('1581092160562-40aa08e78837'),
 'Tamso Road, Tarkwa','+233 20 778 3310',null,'kyeisurvey.example.com',null,
 'Approved',null,false,null,false,now() - interval '90 days',now() - interval '10 days','dir-132'),
('demo-biz-law','00000000000000000000000000000001','dir-123',pg_temp.author('dir-123'),
 'Nkrumah & Partners, Solicitors',
 $$Mining and minerals law: licence applications and renewals, community and compensation agreements, joint ventures and employment matters.

Joseph Nkrumah practised as a mining engineer for eight years before the bar, so we read the technical reports too.$$,
 pg_temp.logo('1589829545856-d10d557cf95f'),pg_temp.img('1589829545856-d10d557cf95f'),
 'Airport Residential Area, Accra','+233 30 296 1172','chambers@nkrumahpartners.example.com','nkrumahpartners.example.com',null,
 'Approved',null,false,null,false,now() - interval '70 days',now() - interval '70 days','dir-123'),
('demo-biz-data','00000000000000000000000000000001','dir-135',pg_temp.author('dir-135'),
 'OreSight Analytics',
 $$Dashboards and reports from your fleet, plant and grade-control data. We connect to the systems you already use and show tonnes, grades and downtime on one screen.

Started by two Computer Science and Engineering graduates from the class of 2018.$$,
 pg_temp.logo('1460925895917-afdab827c52f'),pg_temp.img('1460925895917-afdab827c52f'),
 'East Legon, Accra (we work remotely too)',null,'hello@oresight.example.com','oresight.example.com',null,
 'Approved',null,false,null,false,now() - interval '40 days',now() - interval '40 days','dir-135'),
('demo-biz-hub','00000000000000000000000000000001','dir-139',pg_temp.author('dir-139'),
 'The Bench, Takoradi',
 $$Desks, meeting rooms and fast internet by the day or month, two minutes from Market Circle. Evening talks most Thursdays.

Old students get 20% off a monthly desk.$$,
 pg_temp.logo('1556761175-5973dc0f32e7'),pg_temp.img('1556761175-5973dc0f32e7'),
 'Liberation Road, Takoradi','+233 55 902 4417','desk@thebench.example.com',null,'https://www.instagram.com/example',
 'Approved',null,false,null,false,now() - interval '15 days',now() - interval '15 days','dir-139'),
('demo-biz-build','00000000000000000000000000000001','dir-122',pg_temp.author('dir-122'),
 'Pobee Build Consult',
 $$Quantity surveying and site supervision for offices and staff housing.$$,
 null,pg_temp.img('1565008447742-97f6f38c985c'),
 'Adum, Kumasi','+233 24 600 1182',null,null,null,
 'Pending',null,false,null,false,now() - interval '2 days',now() - interval '2 days','dir-122'),
('demo-biz-hidden','00000000000000000000000000000001','dir-136',pg_temp.author('dir-136'),
 'Boateng Drilling Supplies',
 $$Drill bits, rods and consumables for exploration drilling.$$,
 null,null,
 'Obuasi','+233 24 118 9930',null,null,null,
 'Approved',null,true,null,false,now() - interval '200 days',now() - interval '30 days','dir-136')
on conflict ("Id") do nothing;

commit;

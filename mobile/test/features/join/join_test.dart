import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_clients.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/auth/data/social_auth.dart';
import 'package:alumunion_app/features/auth/presentation/welcome_picture.dart';
import 'package:alumunion_app/features/join/data/join_repository.dart';
import 'package:alumunion_app/features/join/join_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

class FakeSocial implements SocialAuth {
  FakeSocial(this.answer);

  FakeSocial.google()
    : answer = const SocialCredential(
        provider: SocialProvider.google,
        idToken: 'id-token',
        email: 'ama@gmail.test',
      );

  FakeSocial.apple({String? firstName, String? lastName})
    : answer = SocialCredential(
        provider: SocialProvider.apple,
        idToken: 'apple-token',
        email: 'ama@icloud.test',
        nonce: 'n-1',
        firstName: firstName,
        lastName: lastName,
      );

  SocialCredential? answer;

  @override
  Future<SocialCredential?> pickAccount() async => answer;
}

/// One institution's public API, as sign-up and password reset see it.
class FakeJoinServer {
  FakeJoinServer() {
    adapter = FakeAdapter(_handle);
  }

  late final FakeAdapter adapter;

  Map<String, Object?> theme = {
    'institutionId': 'inst-demo',
    'slug': 'demo',
    'displayName': 'Demo Alumni',
    'primaryColorHex': '#0E7143',
    'requireStudentId': true,
    'collectMemberId': true,
    'organizationType': 'Alumni',
    'graduationYearMode': 'Required',
    'programOfStudyEnabled': false,
    'registrationFields': [
      {
        'id': 'chapter',
        'label': 'Chapter',
        'type': 'select',
        'required': false,
        'options': ['Accra', 'Kumasi'],
      },
    ],
  };

  /// What verifying the code answers: waiting for review unless set.
  Map<String, Object?> verified = {'approved': false, 'session': null};

  String onboardingState = 'valid';
  bool emailTaken = false;
  bool domainCheckFails = false;

  List<RequestOptions> get requests => adapter.requests;

  Map<String, Object?> sent(String path) =>
      (requests.lastWhere((r) => r.path == path).data as Map).cast<String, Object?>();

  (int, Object?) _handle(RequestOptions r) => switch ((r.method, r.path)) {
    ('GET', 'public/institution/theme') => (200, ok(theme)),
    ('GET', 'app/communities') => (200, ok(<Object?>[])),
    ('GET', 'portal-addresses/check') when domainCheckFails => (
      500,
      {'code': 500, 'message': 'Something went wrong'},
    ),
    ('GET', 'portal-addresses/check') => (
      200,
      ok(
        r.queryParameters['host'] == 'alumni.school.edu'
            ? {'isPortal': true, 'slug': 'demo'}
            : {'isPortal': false, 'slug': null},
      ),
    ),
    ('GET', 'batches') => (
      200,
      ok([
        {'id': 'b1', 'name': 'Batch of 2020', 'year': 2020},
        {'id': 'b2', 'name': 'Pioneers', 'year': 2019},
      ]),
    ),
    ('GET', 'departments') => (200, ok(<Object?>[])),
    ('GET', final p) when p.startsWith('public/onboarding-link/') => (
      200,
      ok({'state': onboardingState, 'studentId': 'UM-77', 'portalName': 'Partner Portal'}),
    ),
    ('POST', 'auth/register') when emailTaken => (
      409,
      {'code': 409, 'message': 'Email already registered'},
    ),
    (
      'POST',
      'auth/register' || 'auth/resend-otp' || 'auth/forgot-password' || 'auth/reset-password',
    ) =>
      (200, ok(null)),
    ('POST', 'auth/verify-otp' || 'auth/google-register' || 'auth/apple-register') => (
      200,
      ok(verified),
    ),
    _ => (404, {'code': 404, 'message': 'Not found: ${r.method} ${r.path}'}),
  };
}

void main() {
  late InMemorySessionStore store;
  late FakeJoinServer join;
  FakeSocial? google;
  FakeSocial? apple;

  setUp(() => google = apple = null);

  Future<void> openApp(WidgetTester tester, {SessionState saved = const SessionState()}) async {
    tester.view.physicalSize = const Size(1170, 2760);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    store = InMemorySessionStore(saved);
    final dio = Dio(BaseOptions(baseUrl: 'https://demo.localhost/api/v1/'))
      ..httpClientAdapter = join.adapter;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          googleAuthProvider.overrideWithValue(google),
          appleAuthProvider.overrideWithValue(apple),
          FakeMemberServer().override,
          platformClientProvider.overrideWithValue(dio),
          joinRepositoryProvider.overrideWithValue(JoinRepository((_) => dio)),
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> go(WidgetTester tester, String location) async {
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String label, String text) =>
      tester.enterText(find.widgetWithText(TextField, label), text);

  Future<void> tapText(WidgetTester tester, String text) async {
    // A long form builds its rows lazily: scroll until the one wanted exists.
    if (find.text(text).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(text),
        300,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  /// Opens a pick-from-a-list field by its label.
  Future<void> openPicker(WidgetTester tester, String label) async {
    final field = find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first;
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.tap(field);
    await tester.pumpAndSettle();
  }

  Future<void> fillAboutYou(WidgetTester tester) async {
    await type(tester, 'First name', 'Kofi');
    await type(tester, 'Last name', 'Boateng');
    await type(tester, 'Email address', ' Kofi@Example.test ');
    await type(tester, 'Mobile number', '+233 20 111 2222');
    await tapText(tester, "I'm 18 or older, and I accept the terms of use and privacy policy.");
  }

  Future<void> choosePassword(WidgetTester tester) async {
    await type(tester, 'Password', 'correct-horse');
    await type(tester, 'Type it again', 'correct-horse');
    await tapText(tester, 'Create account');
  }

  setUp(() => join = FakeJoinServer());

  testWidgets("a pasted link on the institution's own domain opens its sign-up", (tester) async {
    await openApp(tester);
    await tapText(tester, 'Join a community');
    await tapText(tester, 'I have a sign-up link');
    await tester.enterText(
      find.widgetWithText(TextField, 'Sign-up link'),
      'https://alumni.school.edu/register?ref=R1',
    );

    // A failed check says so and can be tried again, rather than blaming the link.
    join.domainCheckFails = true;
    await tapText(tester, 'Continue');
    expect(find.textContaining("isn't a sign-up link we know"), findsNothing);
    expect(find.text('I have a sign-up link'), findsOneWidget);
    expect(find.text('Join Demo Alumni'), findsNothing);

    join.domainCheckFails = false;
    await tapText(tester, 'Continue');
    expect(find.text('Join Demo Alumni'), findsOneWidget);
  });

  testWidgets('a pasted sign-up link opens the sign-up, which ends waiting for approval', (
    tester,
  ) async {
    await openApp(tester);
    await tapText(tester, 'Join a community');
    await tapText(tester, 'I have a sign-up link');
    await tester.enterText(find.widgetWithText(TextField, 'Sign-up link'), 'example.test/register');
    await tapText(tester, 'Continue');
    expect(find.textContaining("isn't a sign-up link we know"), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Sign-up link'),
      ' demo.localhost/register?ref=R1&src=WhatsApp ',
    );
    await tapText(tester, 'Continue');
    expect(find.text('Join Demo Alumni'), findsOneWidget);
    expect(find.text('Step 1 of 3'), findsOneWidget);

    // Nothing moves on until the terms are accepted.
    await type(tester, 'First name', 'Kofi');
    await tapText(tester, 'Continue');
    expect(find.text('Please confirm to continue'), findsOneWidget);
    expect(find.text('Enter your last name'), findsOneWidget);

    await fillAboutYou(tester);
    await tapText(tester, 'Continue');
    expect(find.text('Your membership'), findsOneWidget);

    await tapText(tester, 'Continue');
    expect(find.text('Choose your graduation year'), findsOneWidget);
    expect(find.text('Enter your student or member ID'), findsOneWidget);

    await type(tester, 'Student or member ID', 'UM-1001');
    await openPicker(tester, 'Graduation year');
    await tapText(tester, 'Pioneers (2019)'); // the institution's own name, with the year
    await openPicker(tester, 'Chapter (optional)');
    await tapText(tester, 'Kumasi');
    await tapText(tester, 'Continue');

    expect(find.text('Choose a password'), findsOneWidget);
    await type(tester, 'Password', 'short');
    await tapText(tester, 'Create account');
    expect(find.text('At least 8 characters'), findsOneWidget);
    await choosePassword(tester);

    final sent = join.sent('auth/register');
    expect(sent['email'], 'kofi@example.test');
    expect(sent['studentId'], 'UM-1001');
    expect(sent['graduationYear'], 2019);
    expect(sent['customFields'], {'chapter': 'Kumasi'});
    expect(sent['acceptedTerms'], true);
    expect(sent['referralCode'], 'R1');
    expect(sent['channel'], 'whatsapp');

    expect(find.text('Check your email'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Code'), '123456');
    await tester.pumpAndSettle();

    expect(join.sent('auth/verify-otp'), {'email': 'kofi@example.test', 'otp': '123456'});
    expect(find.text('Waiting for approval'), findsOneWidget);
    expect(store.saved.sessions, isEmpty);
  });

  testWidgets('a community that approves straight away signs the new member in', (tester) async {
    join.verified = {
      'approved': true,
      'session': {
        'user': {'id': 'new-1', 'email': 'kofi@example.test', 'firstName': 'Kofi', 'lastName': 'B'},
        'tokens': {'accessToken': 'a', 'refreshToken': 'r'},
      },
    };
    // A community with no years, IDs or questions has no membership step.
    join.theme = {
      ...join.theme,
      'organizationType': 'Community',
      'graduationYearMode': 'Off',
      'collectMemberId': false,
      'registrationFields': <Object?>[],
    };
    await openApp(tester);
    await go(tester, Routes.joinLink('demo'));

    expect(find.text('Step 1 of 2'), findsOneWidget);
    await fillAboutYou(tester);
    await tapText(tester, 'Continue');
    expect(find.text('Choose a password'), findsOneWidget);
    await choosePassword(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Code'), '654321');
    await tester.pumpAndSettle();

    expect(store.saved.currentInstitutionId, 'inst-demo');
    expect(store.saved.current?.member.id, 'new-1');
    expect(find.text('Welcome to Demo Alumni'), findsOneWidget);
  });

  testWidgets('a partner link fixes the student ID, and a used one stops sign-up', (tester) async {
    await openApp(tester);
    await go(tester, Routes.joinLink('demo', ob: 'tok'));
    await fillAboutYou(tester);
    await tapText(tester, 'Continue');
    expect(find.text('UM-77'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Student or member ID'), findsNothing);

    join.onboardingState = 'used';
    await go(tester, Routes.joinLink('demo', ob: 'tok2'));
    expect(find.text("This link can't be used"), findsOneWidget);
    expect(find.textContaining('already been used'), findsOneWidget);
  });

  testWidgets('an email already registered offers to sign in instead', (tester) async {
    join
      ..emailTaken = true
      ..theme = {...join.theme, 'graduationYearMode': 'Optional', 'requireStudentId': false};
    await openApp(tester);
    await go(tester, Routes.joinLink('demo'));
    await fillAboutYou(tester);
    await tapText(tester, 'Continue');
    await tapText(tester, 'Continue'); // nothing on this step is required here
    await choosePassword(tester);

    expect(find.text('Email already registered'), findsOneWidget);
    await tapText(tester, 'Sign in instead');
    expect(find.text('Sign in to Demo Alumni'), findsOneWidget);
  });

  for (final (name, size, shown) in [
    ('an iPhone 17', const Size(1206, 2622), true),
    ('a short phone', const Size(1125, 2001), false),
  ]) {
    testWidgets('a returning member ${shown ? 'sees' : 'does not see'} the picture on $name', (
      tester,
    ) async {
      final demo = institution('inst-demo').copyWith(slug: 'demo', name: 'Demo Alumni');
      await openApp(tester, saved: SessionState(lastInstitution: demo));
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();

      expect(find.byType(WelcomePicture), shown ? findsOneWidget : findsNothing);
      expect(find.text('Sign in with your password'), findsOneWidget);
    });
  }

  testWidgets('a forgotten password can be reset by email link', (tester) async {
    final demo = institution('inst-demo').copyWith(slug: 'demo', name: 'Demo Alumni');
    await openApp(tester, saved: SessionState(lastInstitution: demo));
    await tapText(tester, 'Sign in with your password');

    await tapText(tester, 'Forgot password?');
    await tapText(tester, 'Email me a reset link');
    expect(find.textContaining('Enter your email address'), findsOneWidget);

    await type(tester, 'Email address', 'Kofi@Example.test');
    await tapText(tester, 'Forgot password?');
    await tapText(tester, 'Email me a reset link');
    expect(join.sent('auth/forgot-password'), {'email': 'kofi@example.test'});
    expect(find.textContaining('we have sent it a link'), findsOneWidget);

    await go(
      tester,
      Routes.resetPasswordLink('demo', token: 'reset_abc', email: 'kofi@example.test'),
    );
    expect(find.text('Set a new password'), findsOneWidget);
    await type(tester, 'New password', 'new-password-1');
    await type(tester, 'Type it again', 'new-password-2');
    await tapText(tester, 'Save password');
    expect(find.text('The passwords do not match.'), findsOneWidget);

    await type(tester, 'Type it again', 'new-password-1');
    await tapText(tester, 'Save password');
    expect(join.sent('auth/reset-password'), {
      'email': 'kofi@example.test',
      'token': 'reset_abc',
      'newPassword': 'new-password-1',
    });
    expect(find.text('Sign in to Demo Alumni'), findsOneWidget);
  });

  test('institution links lead to sign-up or password reset; others are ignored', () {
    const config = AppConfig(environment: AppEnvironment.prod, platformDomain: 'alumunion.app');
    expect(
      appLocationForLink(
        Uri.parse('https://umat.alumunion.app/register?ref=R1&community=c1&src=WA&ob='),
        config,
      ),
      '/join/umat?ref=R1&community=c1&src=wa',
    );
    expect(
      appLocationForLink(Uri.parse('https://umat.alumunion.app/register/'), config),
      '/join/umat',
    );
    expect(
      appLocationForLink(
        Uri.parse('https://umat.alumunion.app/reset-password?token=t&email=a%40b.c'),
        config,
      ),
      '/reset-password/umat?token=t&email=a%40b.c',
    );
    expect(
      appLocationForLink(Uri.parse('https://umat.alumunion.app/reset-password'), config),
      isNull,
    );
    expect(
      appLocationForLink(Uri.parse('https://admin.umat.alumunion.app/register'), config),
      isNull,
    );
    expect(appLocationForLink(Uri.parse('https://umat.example.com/register'), config), isNull);
    expect(appLocationForLink(Uri.parse('https://umat.alumunion.app/events/1'), config), isNull);
    expect(appLocationForText('  UMAT.alumunion.app/register ', config), '/join/umat');
    expect(appLocationForText('', config), isNull);
  });

  test(
    "a pasted link on an institution's own domain is looked up; other links never are",
    () async {
      const config = AppConfig(environment: AppEnvironment.prod, platformDomain: 'alumunion.app');
      final asked = <String>[];
      Future<String?> find(String text) => findAppLocationForText(text, config, (domain) async {
        asked.add(domain);
        return domain == 'alumni.school.edu' ? 'umat' : null;
      });

      expect(await find(' Alumni.School.edu/register?ref=R1&src=WA '), '/join/umat?ref=R1&src=wa');
      expect(await find('https://evil.example/register'), isNull);
      expect(asked, ['alumni.school.edu', 'evil.example']);

      asked.clear();
      expect(await find('umat.alumunion.app/register'), '/join/umat');
      expect(await find('https://alumni.school.edu/events/1'), isNull);
      expect(await find('http://alumni.school.edu/register'), isNull);
      expect(await find('https://admin.umat.alumunion.app/register'), isNull);
      expect(await find('register'), isNull);
      expect(asked, isEmpty);
    },
  );

  group('signing up with Google', () {
    setUp(() {
      join = FakeJoinServer();
      join.theme = {
        ...join.theme,
        'organizationType': 'Community',
        'graduationYearMode': 'Off',
        'collectMemberId': false,
        'registrationFields': <Object?>[],
      };
    });

    testWidgets('is not offered where the build has no Google settings', (tester) async {
      await openApp(tester);
      await go(tester, '/join/demo');
      expect(find.text('Sign up with Google'), findsNothing);
    });

    testWidgets('asks only for a phone number and the terms, then registers', (tester) async {
      google = FakeSocial.google();
      await openApp(tester);
      await go(tester, '/join/demo');

      await tapText(tester, 'Sign up with Google');
      expect(find.text('ama@gmail.test'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'First name'), findsNothing);

      await type(tester, 'Mobile number', '+233 20 000 0000');
      await tester.tap(find.byType(Checkbox));
      await tapText(tester, 'Create account');

      final sent = join.sent('auth/google-register');
      expect(sent['idToken'], 'id-token');
      expect(sent['phone'], '+233 20 000 0000');
      expect(sent['acceptedTerms'], true);
      expect(sent.containsKey('password'), isFalse);
      expect(join.requests.where((r) => r.path == 'auth/register'), isEmpty);
    });

    testWidgets('with Apple, a name Apple gave is not asked for again', (tester) async {
      apple = FakeSocial.apple(firstName: 'Ama', lastName: 'Mensah');
      await openApp(tester);
      await go(tester, '/join/demo');

      await tapText(tester, 'Sign up with Apple');
      expect(find.widgetWithText(TextField, 'First name'), findsNothing);

      await type(tester, 'Mobile number', '+233 20 000 0000');
      await tester.tap(find.byType(Checkbox));
      await tapText(tester, 'Create account');

      final sent = join.sent('auth/apple-register');
      expect(sent['idToken'], 'apple-token');
      expect(sent['nonce'], 'n-1');
      expect((sent['firstName'], sent['lastName']), ('Ama', 'Mensah'));
    });

    testWidgets('with Apple, a name Apple kept back is asked for', (tester) async {
      apple = FakeSocial.apple();
      await openApp(tester);
      await go(tester, '/join/demo');

      await tapText(tester, 'Sign up with Apple');
      expect(find.widgetWithText(TextField, 'First name'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Email address'), findsNothing);
    });

    testWidgets('closing the account picker leaves the form as it was', (tester) async {
      google = FakeSocial(null);
      await openApp(tester);
      await go(tester, '/join/demo');

      await tapText(tester, 'Sign up with Google');
      expect(find.widgetWithText(TextField, 'First name'), findsOneWidget);
    });

    testWidgets('can be swapped back for the email form', (tester) async {
      google = FakeSocial.google();
      await openApp(tester);
      await go(tester, '/join/demo');

      await tapText(tester, 'Sign up with Google');
      await tapText(tester, 'Use my email instead');
      expect(find.widgetWithText(TextField, 'First name'), findsOneWidget);
    });
  });
}

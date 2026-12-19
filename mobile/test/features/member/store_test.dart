import 'dart:convert';
import 'dart:io';

import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/core/forms/question_fields.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:alumunion_app/features/store/data/cart.dart';
import 'package:alumunion_app/features/store/data/store_repository.dart';
import 'package:alumunion_app/features/store/domain/store_models.dart';
import 'package:alumunion_app/features/store/presentation/product_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<(FakeMemberServer, MemoryCartStore)> openShop(
    WidgetTester tester, {
    void Function(FakeMemberServer, MemoryCartStore)? setUp,
  }) async {
    tester.view.physicalSize = const Size(1206, 2622); // iPhone 17 Pro at 3x
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = FakeMemberServer();
    final carts = MemoryCartStore();
    setUp?.call(server, carts);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(SessionState(sessions: [session('a')], currentInstitutionId: 'a')),
          ),
          server.override,
          cartStoreProvider.overrideWithValue(carts),
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Shop'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Shop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shop'));
    await tester.pumpAndSettle();
    return (server, carts);
  }

  Future<void> addGown(WidgetTester tester, String size) async {
    await tester.tap(find.text('Graduation gown hire'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(size));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to cart'));
    await tester.pumpAndSettle();
  }

  testWidgets('the shop shows each item with its price, from the lowest when options cost more', (
    tester,
  ) async {
    await openShop(tester);

    expect(find.text('Graduation gown hire'), findsOneWidget);
    expect(find.textContaining('From GH₵150.00'), findsOneWidget);
    expect(find.textContaining('for the ceremony'), findsOneWidget);
    expect(find.text('Old Students match ball'), findsOneWidget);
    expect(find.textContaining('GH₵180.00'), findsOneWidget);
  });

  testWidgets(
    'an item with options waits for a choice, shows what is left and stops at the stock',
    (tester) async {
      await openShop(tester);
      await tester.tap(find.text('Graduation gown hire'));
      await tester.pumpAndSettle();

      expect(find.text('Choose size'), findsOneWidget);
      expect(find.bySemanticsLabel('L, sold out'), findsOneWidget);

      await tester.tap(find.text('XL'));
      await tester.pumpAndSettle();
      expect(find.textContaining('GH₵170.00'), findsOneWidget);
      expect(find.text('Only 2 left'), findsOneWidget);

      await tester.tap(find.byTooltip('One more Graduation gown hire'));
      await tester.pump();
      // (The tab bar's own "2" is the Connections badge.)
      expect(
        find.descendant(of: find.byType(ProductScreen), matching: find.text('2')),
        findsOneWidget,
      );
      // There are only two.
      expect(
        tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add)).onPressed,
        isNull,
      );

      await tester.tap(find.text('Add to cart'));
      await tester.pumpAndSettle();
      expect(find.text('Your cart has all 2 that are left'), findsOneWidget);
      expect(find.byTooltip('Cart, 2 items'), findsOneWidget);
    },
  );

  testWidgets('the cart asks the shop questions, then pays with the answers and empties', (
    tester,
  ) async {
    final (server, carts) = await openShop(tester);
    await addGown(tester, 'M');
    await tester.tap(find.byTooltip('Cart, 1 item'));
    await tester.pumpAndSettle();

    expect(find.text('Details for this item'), findsOneWidget);
    await tester.tap(find.text('Pay GH₵150.00'));
    await tester.pumpAndSettle();
    expect(find.text('Fill this in to continue'), findsOneWidget);
    expect(server.checkouts, isEmpty);

    await tester.tap(find.text('Faculty'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Engineering'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay GH₵150.00'));
    await tester.pumpAndSettle();

    final sent = server.checkouts.single;
    expect(sent['items'], [
      {
        'productId': 'gown',
        'quantity': 1,
        'variantId': 'gown-m',
        'answers': {'faculty': 'Engineering'},
      },
    ]);
    expect(sent['callbackUrl'], contains('store/callback'));
    expect(find.text('Payment received'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Your orders'), findsOneWidget);
    expect(carts.saved, isEmpty);
  });

  testWidgets('the cart is kept for the community and flags an item the shop no longer sells', (
    tester,
  ) async {
    await openShop(
      tester,
      setUp: (server, carts) {
        server.products[1]['status'] = 'Hidden';
        carts.saved['a'] = jsonEncode([
          {'productId': 'ball', 'quantity': 2},
        ]);
      },
    );
    await tester.tap(find.byTooltip('Cart, 2 items'));
    await tester.pumpAndSettle();

    expect(find.text('No longer in the shop'), findsOneWidget);
    expect(find.text('Sort out your cart to pay'), findsOneWidget);

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Your cart is empty'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Your cart is empty'), findsNothing);
    expect(find.text('No longer in the shop'), findsOneWidget);
  });

  testWidgets('a file question offers a photo or a document, and is needed before paying', (
    tester,
  ) async {
    await openShop(
      tester,
      setUp: (server, carts) {
        server.products[1]['fields'] = [
          {'key': 'id-card', 'label': 'Student ID', 'type': 'File', 'required': true},
        ];
        carts.saved['a'] = jsonEncode([
          {'productId': 'ball', 'quantity': 1},
        ]);
      },
    );
    await tester.tap(find.byTooltip('Cart, 1 item'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pay GH₵180.00'));
    await tester.pumpAndSettle();
    expect(find.text('Add this to continue'), findsOneWidget);

    await tester.tap(find.text('Add a file'));
    await tester.pumpAndSettle();
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Choose from your photos'), findsOneWidget);
    expect(find.text('Choose a document'), findsOneWidget);
    expect(find.text('PDF, Word or a picture, up to 10 MB'), findsOneWidget);
  });

  test('a cart with a file goes as a form, the file named for its line and question', () async {
    final server = FakeMemberServer();
    final dir = Directory.systemTemp.createTempSync('cart');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/id.pdf')..writeAsStringSync('%PDF-1.4');
    final repo = StoreRepository(
      MemberApi(
        Dio(BaseOptions(baseUrl: 'https://test.example/api/v1/'))
          ..httpClientAdapter = server.adapter,
      ),
    );

    await repo.checkout([
      const CheckoutLine(productId: 'gown', variantId: 'gown-m', quantity: 1),
      CheckoutLine(productId: 'ball', quantity: 1, files: {'details:id-card': file.path}),
    ], 'https://a.test/store/callback');

    final form = server.adapter.requests.last.data as FormData;
    expect(form.files.single.key, '1:details:id-card');
    expect(form.files.single.value.filename, 'id.pdf');
    expect(server.checkouts.single['items'], hasLength(2));
  });

  test('a picked file shows by its name, or as a photo when it is a picture', () {
    expect(fileName('/var/mobile/tmp/Transcript 2020.pdf'), 'Transcript 2020.pdf');
    expect(isPicture('/tmp/IMG_0042.HEIC'), isTrue);
    expect(isPicture('/tmp/scan.jpeg'), isTrue);
    expect(isPicture('/tmp/letter.docx'), isFalse);
  });

  testWidgets('orders show how far the shop has got and what the member told it', (tester) async {
    await openShop(tester);
    await tester.tap(find.text('Your orders'));
    await tester.pumpAndSettle();

    expect(find.text('Library donor wall brick'), findsOneWidget);
    expect(find.text('Engraved'), findsOneWidget); // where it is now

    await tester.tap(find.text('Library donor wall brick'));
    await tester.pumpAndSettle();
    expect(find.text('Order B3R9W1LD'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 2 of 3: Engraved, now'), findsOneWidget);
    expect(find.text('It goes up with the next batch.'), findsOneWidget);
    expect(find.text('Ama Mensah'), findsOneWidget);
  });

  test('options in stock lead somewhere; a choice of every type picks one', () {
    const p = StoreProduct(
      id: 'p',
      name: 'Shirt',
      variantOptionTypes: ['Size', 'Colour'],
      variants: [
        StoreVariant(id: 'm-blue', options: {'Size': 'M', 'Colour': 'Blue'}, quantityAvailable: 1),
        StoreVariant(id: 'l-blue', options: {'Size': 'L', 'Colour': 'Blue'}),
        StoreVariant(id: 'l-red', options: {'Size': 'L', 'Colour': 'Red'}, quantityAvailable: 3),
      ],
    );
    expect(p.canPick('Colour', 'Blue', {'Size': 'L'}), isFalse);
    expect(p.canPick('Colour', 'Red', {'Size': 'L'}), isTrue);
    expect(p.variantFor({'Size': 'L'}), isNull);
    expect(p.variantFor({'Size': 'L', 'Colour': 'Red'})?.id, 'l-red');
    expect(p.soldOut, isFalse);
  });

  test('shop links in notifications open the shop', () {
    expect(appRouteFor('https://a.test/store'), Routes.store);
    expect(appRouteFor('/store/orders'), Routes.storeOrders);
    expect(appRouteFor('/store/callback?reference=x'), Routes.storeOrders);
    expect(appRouteFor('/store/p1'), Routes.storeProduct('p1'));
  });
}

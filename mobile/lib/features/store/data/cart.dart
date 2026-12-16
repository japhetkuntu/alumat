import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:alumunion_app/core/forms/question.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/features/store/domain/store_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'cart.g.dart';

/// Something in the cart. Only what to buy is kept: names, prices and stock are read fresh from the shop.
class CartLine {
  const CartLine({required this.productId, required this.quantity, this.variantId});

  factory CartLine.fromJson(Map<String, dynamic> json) => CartLine(
    productId: json['productId'] as String,
    variantId: json['variantId'] as String?,
    quantity: (json['quantity'] as num?)?.toInt() ?? 1,
  );

  final String productId;
  final String? variantId;
  final int quantity;

  /// The same product in another option is another line.
  String get key => keyFor(productId, variantId);

  static String keyFor(String productId, String? variantId) => '$productId:${variantId ?? ''}';

  CartLine withQuantity(int quantity) =>
      CartLine(productId: productId, variantId: variantId, quantity: quantity);

  Map<String, Object?> toJson() => {
    'productId': productId,
    'variantId': ?variantId,
    'quantity': quantity,
  };
}

/// Where carts are kept between visits: one per community, so switching community never mixes them.
abstract interface class CartStore {
  Future<String?> read(String institutionId);
  Future<void> write(String institutionId, String? json);
}

/// Keeps each cart as a small file in the app's own storage. A cart that can't be read or saved just starts empty.
class FileCartStore implements CartStore {
  Future<File> _file(String institutionId) async {
    final dir = await getApplicationSupportDirectory();
    final safe = institutionId.replaceAll(RegExp('[^A-Za-z0-9_-]'), '_');
    return File('${dir.path}/carts/$safe.json');
  }

  @override
  Future<String?> read(String institutionId) async {
    try {
      final file = await _file(institutionId);
      return file.existsSync() ? await file.readAsString() : null;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String institutionId, String? json) async {
    try {
      final file = await _file(institutionId);
      if (json == null) {
        if (file.existsSync()) await file.delete();
        return;
      }
      await file.parent.create(recursive: true);
      await file.writeAsString(json);
    } on Object {
      // Not saved: the cart still works until the app closes.
    }
  }
}

class MemoryCartStore implements CartStore {
  final Map<String, String> saved = {};

  @override
  Future<String?> read(String institutionId) async => saved[institutionId];

  @override
  Future<void> write(String institutionId, String? json) async {
    if (json == null) {
      saved.remove(institutionId);
    } else {
      saved[institutionId] = json;
    }
  }
}

@Riverpod(keepAlive: true)
CartStore cartStore(Ref ref) => FileCartStore();

/// The current community's cart.
@Riverpod(keepAlive: true)
class Cart extends _$Cart {
  String? _institutionId;

  @override
  List<CartLine> build() {
    _institutionId = ref.watch(
      sessionControllerProvider.select((s) => s.value?.currentInstitutionId),
    );
    final id = _institutionId;
    if (id != null) unawaited(_load(id));
    return const [];
  }

  Future<void> _load(String id) async {
    final raw = await ref.read(cartStoreProvider).read(id);
    if (raw == null || id != _institutionId) return;
    try {
      final saved = (jsonDecode(raw) as List<dynamic>)
          .map((e) => CartLine.fromJson(e as Map<String, dynamic>))
          .where((l) => l.quantity > 0);
      // Anything added while the saved cart was loading stays.
      final added = {for (final l in state) l.key};
      state = [...saved.where((l) => !added.contains(l.key)), ...state];
    } on Object {
      // A damaged cart file: start again.
    }
  }

  void _set(List<CartLine> lines) {
    state = lines;
    final id = _institutionId;
    if (id == null) return;
    unawaited(
      ref
          .read(cartStoreProvider)
          .write(id, lines.isEmpty ? null : jsonEncode([for (final l in lines) l.toJson()])),
    );
  }

  int get count => state.fold(0, (n, l) => n + l.quantity);

  /// Adds [quantity] of [product] in [variant], up to what is in stock. Returns how many the cart now holds.
  int add(StoreProduct product, StoreVariant? variant, {int quantity = 1}) {
    final key = CartLine.keyFor(product.id, variant?.id);
    final existing = state.where((l) => l.key == key).firstOrNull;
    final stock = product.stockFor(variant);
    var wanted = (existing?.quantity ?? 0) + quantity;
    if (stock != null && wanted > stock) wanted = stock;
    if (wanted <= 0) return 0;
    _set(
      existing == null
          ? [...state, CartLine(productId: product.id, variantId: variant?.id, quantity: wanted)]
          : [
              for (final l in state)
                if (l.key == key) l.withQuantity(wanted) else l,
            ],
    );
    return wanted;
  }

  /// Sets a line's quantity; zero takes it out.
  void setQuantity(String key, int quantity) {
    if (quantity <= 0) return remove(key);
    _set([
      for (final l in state)
        if (l.key == key) l.withQuantity(quantity) else l,
    ]);
  }

  void remove(String key) {
    _set([
      for (final l in state)
        if (l.key != key) l,
    ]);
    ref.read(cartAnswersProvider.notifier).forget(key);
  }

  /// Puts back a line that was just removed, where it was, with the answers it had.
  void restore(CartLine line, int index, Answers? answers) {
    if (state.any((l) => l.key == line.key)) return;
    _set([...state]..insert(index.clamp(0, state.length), line));
    if (answers != null) ref.read(cartAnswersProvider.notifier).set(line.key, answers);
  }

  /// Empties the cart once its order is paid for.
  void clear() {
    _set(const []);
    ref.read(cartAnswersProvider.notifier).clear();
  }
}

/// Answers stay while the app is open, so going back to look at a product loses nothing. They are not
/// saved with the cart: the photos they point to may not last.
@Riverpod(keepAlive: true)
class CartAnswers extends _$CartAnswers {
  @override
  Map<String, Answers> build() {
    ref.watch(sessionControllerProvider.select((s) => s.value?.currentInstitutionId));
    return const {};
  }

  void set(String lineKey, Answers answers) => state = {...state, lineKey: answers};

  void forget(String lineKey) => state = {...state}..remove(lineKey);

  void clear() => state = const {};
}

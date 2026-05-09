import 'package:flutter/foundation.dart';

import '../data/models.dart';

@immutable
class CartLine {
  final String drugId;
  final String name;
  final String strength;
  final int quantity;
  final double pricePerUnit;
  final bool rxOnly;

  const CartLine({
    required this.drugId,
    required this.name,
    required this.strength,
    required this.quantity,
    required this.pricePerUnit,
    required this.rxOnly,
  });

  double get lineTotal => pricePerUnit * quantity;

  CartLine copyWith({int? quantity}) => CartLine(
        drugId: drugId,
        name: name,
        strength: strength,
        quantity: quantity ?? this.quantity,
        pricePerUnit: pricePerUnit,
        rxOnly: rxOnly,
      );

  Map<String, Object?> toJson() => {
        'drugId': drugId,
        'name': name,
        'strength': strength,
        'quantity': quantity,
        'pricePerUnit': pricePerUnit,
        'lineTotal': lineTotal,
      };
}

class CartState extends ChangeNotifier {
  final List<CartLine> _lines = [];

  List<CartLine> get lines => List.unmodifiable(_lines);

  double get total =>
      _lines.fold(0.0, (sum, l) => sum + l.lineTotal);

  bool get isEmpty => _lines.isEmpty;

  void add({
    required Drug drug,
    required String strength,
    int quantity = 1,
  }) {
    final idx = _lines.indexWhere(
      (l) => l.drugId == drug.id && l.strength == strength,
    );
    if (idx >= 0) {
      _lines[idx] = _lines[idx].copyWith(
        quantity: _lines[idx].quantity + quantity,
      );
    } else {
      _lines.add(CartLine(
        drugId: drug.id,
        name: drug.name,
        strength: strength,
        quantity: quantity,
        pricePerUnit: drug.pricePerUnit,
        rxOnly: drug.rxOnly,
      ));
    }
    notifyListeners();
  }

  void clear() {
    if (_lines.isEmpty) return;
    _lines.clear();
    notifyListeners();
  }

  Map<String, Object?> toJson() => {
        'currency': '\$',
        'items': [for (final l in _lines) l.toJson()],
        'total': total,
      };
}

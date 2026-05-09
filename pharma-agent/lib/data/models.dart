import 'package:flutter/foundation.dart';

@immutable
class Drug {
  final String id;
  final String name;
  final String generic;
  final List<String> strengths;
  final double pricePerUnit;
  final bool rxOnly;
  final int stock;
  final String category;
  final List<String> indications;
  final List<String> sideEffects;
  final List<String> commonInteractions;

  const Drug({
    required this.id,
    required this.name,
    required this.generic,
    required this.strengths,
    required this.pricePerUnit,
    required this.rxOnly,
    required this.stock,
    required this.category,
    required this.indications,
    required this.sideEffects,
    required this.commonInteractions,
  });

  factory Drug.fromJson(Map<String, dynamic> json) => Drug(
        id: json['id'] as String,
        name: json['name'] as String,
        generic: json['generic'] as String,
        strengths: (json['strengths'] as List).cast<String>(),
        pricePerUnit: (json['pricePerUnit'] as num).toDouble(),
        rxOnly: json['rxOnly'] as bool,
        stock: json['stock'] as int,
        category: json['category'] as String,
        indications: (json['indications'] as List).cast<String>(),
        sideEffects: (json['sideEffects'] as List).cast<String>(),
        commonInteractions: (json['commonInteractions'] as List).cast<String>(),
      );

  Map<String, dynamic> toSummaryJson() => {
        'id': id,
        'name': name,
        'generic': generic,
        'strengths': strengths,
        'pricePerUnit': pricePerUnit,
        'rxOnly': rxOnly,
        'stock': stock,
        'category': category,
      };

  Map<String, dynamic> toDetailJson() => {
        ...toSummaryJson(),
        'indications': indications,
        'sideEffects': sideEffects,
        'commonInteractions': commonInteractions,
      };
}

@immutable
class InteractionFinding {
  final String drugA;
  final String drugB;
  final String severity;
  final String reason;

  const InteractionFinding({
    required this.drugA,
    required this.drugB,
    required this.severity,
    required this.reason,
  });

  Map<String, dynamic> toJson() => {
        'drugA': drugA,
        'drugB': drugB,
        'severity': severity,
        'reason': reason,
      };
}

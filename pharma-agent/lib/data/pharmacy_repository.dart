import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'models.dart';

abstract class PharmacyRepository {
  Future<List<Drug>> all();
  Future<List<Drug>> search(String query, {bool? rxOnly, int limit = 10});
  Future<Drug?> byId(String id);
  Future<List<InteractionFinding>> checkInteractions(List<String> drugIds);
}

class LocalPharmacyRepository implements PharmacyRepository {
  LocalPharmacyRepository({this.assetPath = 'assets/pharmacy_data.json'});

  final String assetPath;
  List<Drug>? _cache;

  Future<List<Drug>> _load() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.loadString(assetPath);
    final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    _cache = list.map(Drug.fromJson).toList(growable: false);
    return _cache!;
  }

  @override
  Future<List<Drug>> all() => _load();

  @override
  Future<List<Drug>> search(String query, {bool? rxOnly, int limit = 10}) async {
    final all = await _load();
    final q = query.trim().toLowerCase();
    final matches = all.where((d) {
      if (rxOnly != null && d.rxOnly != rxOnly) return false;
      if (q.isEmpty) return true;
      return d.name.toLowerCase().contains(q) ||
          d.generic.toLowerCase().contains(q) ||
          d.category.toLowerCase().contains(q) ||
          d.indications.any((i) => i.toLowerCase().contains(q));
    }).toList();
    return matches.take(limit).toList();
  }

  @override
  Future<Drug?> byId(String id) async {
    final all = await _load();
    for (final d in all) {
      if (d.id == id) return d;
    }
    return null;
  }

  @override
  Future<List<InteractionFinding>> checkInteractions(List<String> drugIds) async {
    if (drugIds.length < 2) return const [];
    final all = await _load();
    final selected = <Drug>[
      for (final id in drugIds)
        if (all.any((d) => d.id == id)) all.firstWhere((d) => d.id == id),
    ];

    final findings = <InteractionFinding>[];
    for (var i = 0; i < selected.length; i++) {
      for (var j = i + 1; j < selected.length; j++) {
        final a = selected[i];
        final b = selected[j];
        final hit = _matchInteraction(a, b);
        if (hit != null) findings.add(hit);
      }
    }
    return findings;
  }

  InteractionFinding? _matchInteraction(Drug a, Drug b) {
    final aHits = a.commonInteractions
        .where((token) =>
            b.name.toLowerCase().contains(token) ||
            b.generic.toLowerCase().contains(token) ||
            b.category.toLowerCase().contains(token))
        .toList();
    final bHits = b.commonInteractions
        .where((token) =>
            a.name.toLowerCase().contains(token) ||
            a.generic.toLowerCase().contains(token) ||
            a.category.toLowerCase().contains(token))
        .toList();

    if (aHits.isEmpty && bHits.isEmpty) return null;
    final reasons = {...aHits, ...bHits}.join(', ');
    final severity = _severityFor(a, b);
    return InteractionFinding(
      drugA: a.name,
      drugB: b.name,
      severity: severity,
      reason: 'Shared interaction triggers: $reasons',
    );
  }

  String _severityFor(Drug a, Drug b) {
    final highRisk = {'warfarin', 'maoi', 'lithium'};
    final names = '${a.generic} ${b.generic}'.toLowerCase();
    if (highRisk.any(names.contains)) return 'major';
    if (a.rxOnly || b.rxOnly) return 'moderate';
    return 'minor';
  }
}

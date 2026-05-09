import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:genui/genui.dart';
import 'package:google_generative_ai/google_generative_ai.dart' as gen;

import '../data/models.dart';
import '../data/pharmacy_repository.dart';
import '../widgets/pharma_catalog.dart';
import 'cart_state.dart';

class PharmaAgent {
  PharmaAgent({
    required this.apiKey,
    required this.repository,
    required this.cart,
    this.modelId = 'gemini-2.5-flash',
  });

  final String apiKey;
  final PharmacyRepository repository;
  final CartState cart;
  final String modelId;

  late final Catalog _catalog = pharmaCatalog();

  late final SurfaceController controller =
      SurfaceController(catalogs: [_catalog]);

  late final A2uiTransportAdapter transport =
      A2uiTransportAdapter(onSend: _onSend);

  late final Conversation conversation = Conversation(
    controller: controller,
    transport: transport,
  );

  late final PromptBuilder _promptBuilder = PromptBuilder.chat(
    catalog: _catalog,
    systemPromptFragments: [pharmaCatalogRules],
  );

  late final gen.GenerativeModel _model = gen.GenerativeModel(
    model: modelId,
    apiKey: apiKey,
    systemInstruction: gen.Content.system(_assembleSystemPrompt()),
    generationConfig: gen.GenerationConfig(
      temperature: 0.4,
      responseMimeType: 'text/plain',
    ),
    // Suppress UNEXPECTED_TOOL_CALL: the A2UI prompt mentions protocol verbs
    // like `createSurface` which Gemini 2.5 otherwise tries to invoke as
    // function calls.
    toolConfig: gen.ToolConfig(
      functionCallingConfig:
          gen.FunctionCallingConfig(mode: gen.FunctionCallingMode.none),
    ),
  );

  // Cached drug inventory snapshot for the system prompt.
  String? _inventoryBlockCache;

  // Conversation history sent to Gemini on every turn.
  final List<gen.Content> _history = [];

  Future<String> _inventoryBlock() async {
    if (_inventoryBlockCache != null) return _inventoryBlockCache!;
    final drugs = await repository.all();
    final summaries = drugs.map(_drugForPrompt).toList();
    _inventoryBlockCache =
        'AVAILABLE INVENTORY (single source of truth — do not invent items):\n'
        '${const JsonEncoder.withIndent('  ').convert(summaries)}';
    return _inventoryBlockCache!;
  }

  Map<String, Object?> _drugForPrompt(Drug d) => {
        'drugId': d.id,
        'name': d.name,
        'generic': d.generic,
        'category': d.category,
        'strengths': d.strengths,
        'pricePerUnit': d.pricePerUnit,
        'rxOnly': d.rxOnly,
        'inStock': d.stock > 0,
        'indications': d.indications,
        'sideEffects': d.sideEffects,
        'commonInteractions': d.commonInteractions,
      };

  String _assembleSystemPrompt() {
    final base = _promptBuilder.systemPromptJoined();
    return '$base\n\n[INVENTORY_PLACEHOLDER]';
  }

  Future<void> _onSend(ChatMessage message) async {
    final inventory = await _inventoryBlock();
    final cartJson =
        const JsonEncoder.withIndent('  ').convert(cart.toJson());

    // The Gemini Dart SDK doesn't allow updating systemInstruction post-init,
    // so we prepend the live state to each user turn instead.
    final userText = _renderMessage(message);
    final wrapped = '''
[CURRENT_CART]
$cartJson

[INVENTORY]
$inventory

[USER_TURN]
$userText
''';

    _history.add(gen.Content.text(wrapped));

    final buffer = StringBuffer();
    try {
      final stream = _model.generateContentStream(_history);
      await for (final chunk in stream) {
        final text = chunk.text;
        if (text == null || text.isEmpty) continue;
        buffer.write(text);
        transport.addChunk(text);
      }
    } catch (e, st) {
      debugPrint('Gemini error: $e\n$st');
      rethrow;
    } finally {
      _history.add(gen.Content.model([gen.TextPart(buffer.toString())]));
      // Apply any side-effects implied by the user's last message.
      await _applySideEffectsFor(message);
    }
  }

  String _renderMessage(ChatMessage message) {
    // ChatMessage from genui carries either user text or a serialized
    // UserActionEvent. Render both so the model sees the full picture.
    final text = message.text.trim();
    if (text.isNotEmpty) return text;
    // Fallback: dump parts JSON.
    final parts = message.parts.map((p) => p.toString()).join('\n');
    return parts.isEmpty ? '(empty message)' : parts;
  }

  Future<void> _applySideEffectsFor(ChatMessage message) async {
    // Look at the message metadata for action events; the controller
    // forwards user-action events through onSubmit which we receive as
    // ChatMessages. Their text is a JSON-ish payload we can parse.
    final raw = message.text.trim();
    if (raw.isEmpty) return;

    Map<String, Object?>? eventJson;
    try {
      // genui usually serializes the event as a JSON object.
      final maybe = jsonDecode(raw);
      if (maybe is Map<String, Object?>) eventJson = maybe;
    } catch (_) {
      // Plain user text — nothing to do.
      return;
    }

    if (eventJson == null) return;
    final name = eventJson['name'];
    final ctx = (eventJson['context'] as Map?)?.cast<String, Object?>() ?? {};

    switch (name) {
      case 'add_to_cart':
        final drugId = ctx['drugId'] as String?;
        final strength = ctx['strength'] as String? ?? '';
        if (drugId == null) return;
        final drug = await repository.byId(drugId);
        if (drug == null) return;
        if (drug.rxOnly) return; // honored by LLM rules + UI
        cart.add(drug: drug, strength: strength);
        break;
      case 'clear_cart':
        cart.clear();
        break;
    }
  }

  void dispose() {
    conversation.dispose();
    transport.dispose();
  }
}

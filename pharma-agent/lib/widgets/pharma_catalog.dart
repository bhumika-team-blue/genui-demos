import 'package:flutter/material.dart';
import 'package:genui/genui.dart';
import 'package:json_schema_builder/json_schema_builder.dart';

typedef _Json = Map<String, Object?>;

void _dispatch(
  CatalogItemContext ctx,
  String name, {
  Map<String, Object?> context = const {},
}) {
  ctx.dispatchEvent(
    UserActionEvent(
      name: name,
      sourceComponentId: ctx.id,
      context: context,
    ),
  );
}

// ---------------------------------------------------------------------------
// DrugCard
// ---------------------------------------------------------------------------

final _drugCardSchema = S.object(
  description:
      'A summary card for a single drug. Use this for any list of drug results.',
  properties: {
    'drugId': S.string(description: 'Unique drug identifier from the catalog.'),
    'name': S.string(description: 'Brand name (e.g., Advil).'),
    'generic': S.string(description: 'Generic / chemical name.'),
    'category': S.string(description: 'Therapeutic category.'),
    'strength': S.string(description: 'Strength/dose label (e.g., 200 mg).'),
    'pricePerUnit': S.number(description: 'Price per unit in USD.'),
    'rxOnly': S.boolean(description: 'True if a prescription is required.'),
    'inStock': S.boolean(description: 'Whether the item is currently in stock.'),
  },
  required: ['drugId', 'name', 'generic', 'strength', 'pricePerUnit', 'rxOnly'],
);

final drugCard = CatalogItem(
  name: 'DrugCard',
  dataSchema: _drugCardSchema,
  widgetBuilder: (ctx) {
    final d = ctx.data as _Json;
    final theme = Theme.of(ctx.buildContext);
    final rxOnly = d['rxOnly'] == true;
    final inStock = d['inStock'] != false;
    final price = (d['pricePerUnit'] as num).toDouble();

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d['name'] as String,
                          style: theme.textTheme.titleMedium),
                      Text('${d['generic']} • ${d['strength']}',
                          style: theme.textTheme.bodySmall),
                      if (d['category'] != null)
                        Text(d['category'] as String,
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: theme.hintColor)),
                    ],
                  ),
                ),
                Chip(
                  label: Text(rxOnly ? 'Rx' : 'OTC'),
                  backgroundColor: rxOnly
                      ? theme.colorScheme.errorContainer
                      : theme.colorScheme.secondaryContainer,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text('\$${price.toStringAsFixed(2)}',
                    style: theme.textTheme.titleSmall),
                const SizedBox(width: 12),
                if (!inStock)
                  const Text('Out of stock',
                      style: TextStyle(color: Colors.redAccent)),
                const Spacer(),
                OutlinedButton(
                  onPressed: () => _dispatch(ctx, 'view_details', context: {
                    'drugId': d['drugId'],
                  }),
                  child: const Text('Details'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: !inStock
                      ? null
                      : () => _dispatch(ctx, 'add_to_cart', context: {
                            'drugId': d['drugId'],
                            'name': d['name'],
                            'strength': d['strength'],
                            'pricePerUnit': d['pricePerUnit'],
                            'rxOnly': d['rxOnly'],
                          }),
                  child: Text(rxOnly ? 'Request Rx' : 'Add to cart'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  },
);

// ---------------------------------------------------------------------------
// DrugDetailSheet
// ---------------------------------------------------------------------------

final _drugDetailSchema = S.object(
  description:
      'Detailed information about a single drug. Use after the user taps "Details".',
  properties: {
    'drugId': S.string(),
    'name': S.string(),
    'generic': S.string(),
    'category': S.string(),
    'indications': S.list(items: S.string()),
    'sideEffects': S.list(items: S.string()),
    'commonInteractions': S.list(items: S.string()),
  },
  required: ['drugId', 'name', 'generic'],
);

Widget _bullets(BuildContext context, List items, {String? title}) {
  if (items.isEmpty) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Text(title, style: Theme.of(context).textTheme.labelLarge),
        for (final i in items) Text('•  $i'),
      ],
    ),
  );
}

final drugDetailSheet = CatalogItem(
  name: 'DrugDetailSheet',
  dataSchema: _drugDetailSchema,
  widgetBuilder: (ctx) {
    final d = ctx.data as _Json;
    final theme = Theme.of(ctx.buildContext);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(d['name'] as String, style: theme.textTheme.titleLarge),
            Text('${d['generic']}', style: theme.textTheme.bodyMedium),
            if (d['category'] != null)
              Text(d['category'] as String,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.hintColor)),
            _bullets(ctx.buildContext,
                (d['indications'] as List?) ?? const [],
                title: 'Indications'),
            _bullets(ctx.buildContext,
                (d['sideEffects'] as List?) ?? const [],
                title: 'Side effects'),
            _bullets(ctx.buildContext,
                (d['commonInteractions'] as List?) ?? const [],
                title: 'Known interaction triggers'),
          ],
        ),
      ),
    );
  },
);

// ---------------------------------------------------------------------------
// DosageSelector
// ---------------------------------------------------------------------------

final _dosageSchema = S.object(
  description: 'Choose a dosage strength for a drug.',
  properties: {
    'drugId': S.string(),
    'drugName': S.string(),
    'options': S.list(
      items: S.string(),
      description: 'Available strength labels, e.g. ["10 mg", "20 mg"].',
    ),
    'defaultIndex': S.integer(minimum: 0),
  },
  required: ['drugId', 'options'],
);

class _DosageSelectorWidget extends StatefulWidget {
  const _DosageSelectorWidget({required this.ctx, required this.data});
  final CatalogItemContext ctx;
  final _Json data;

  @override
  State<_DosageSelectorWidget> createState() => _DosageSelectorWidgetState();
}

class _DosageSelectorWidgetState extends State<_DosageSelectorWidget> {
  late int _idx = (widget.data['defaultIndex'] as int?) ?? 0;

  @override
  Widget build(BuildContext context) {
    final options = (widget.data['options'] as List).cast<String>();
    final clamped = _idx.clamp(0, options.length - 1);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.data['drugName'] != null
                ? 'Choose dosage for ${widget.data['drugName']}'
                : 'Choose dosage'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < options.length; i++)
                  ChoiceChip(
                    label: Text(options[i]),
                    selected: i == clamped,
                    onSelected: (_) => setState(() => _idx = i),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () => _dispatch(widget.ctx, 'select_dosage',
                    context: {
                      'drugId': widget.data['drugId'],
                      'strength': options[clamped],
                    }),
                child: const Text('Use this strength'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final dosageSelector = CatalogItem(
  name: 'DosageSelector',
  dataSchema: _dosageSchema,
  widgetBuilder: (ctx) => _DosageSelectorWidget(ctx: ctx, data: ctx.data as _Json),
);

// ---------------------------------------------------------------------------
// QuantityPicker
// ---------------------------------------------------------------------------

final _qtySchema = S.object(
  description: 'A stepper for selecting the quantity to purchase.',
  properties: {
    'drugId': S.string(),
    'min': S.integer(minimum: 1),
    'max': S.integer(),
    'value': S.integer(),
  },
  required: ['drugId'],
);

class _QtyWidget extends StatefulWidget {
  const _QtyWidget({required this.ctx, required this.data});
  final CatalogItemContext ctx;
  final _Json data;

  @override
  State<_QtyWidget> createState() => _QtyWidgetState();
}

class _QtyWidgetState extends State<_QtyWidget> {
  late int _qty = (widget.data['value'] as int?) ?? 1;

  @override
  Widget build(BuildContext context) {
    final min = (widget.data['min'] as int?) ?? 1;
    final max = (widget.data['max'] as int?) ?? 99;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Text('Quantity'),
            const SizedBox(width: 12),
            IconButton(
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: _qty > min ? () => setState(() => _qty--) : null,
            ),
            Text('$_qty', style: Theme.of(context).textTheme.titleMedium),
            IconButton(
              icon: const Icon(Icons.add_circle_outline),
              onPressed: _qty < max ? () => setState(() => _qty++) : null,
            ),
            const Spacer(),
            FilledButton(
              onPressed: () => _dispatch(widget.ctx, 'select_quantity',
                  context: {
                    'drugId': widget.data['drugId'],
                    'quantity': _qty,
                  }),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    );
  }
}

final quantityPicker = CatalogItem(
  name: 'QuantityPicker',
  dataSchema: _qtySchema,
  widgetBuilder: (ctx) => _QtyWidget(ctx: ctx, data: ctx.data as _Json),
);

// ---------------------------------------------------------------------------
// InteractionWarning
// ---------------------------------------------------------------------------

final _warningSchema = S.object(
  description:
      'Drug-drug interaction warning. Render this whenever the user mentions '
      'an existing medication that conflicts with a new recommendation.',
  properties: {
    'severity': S.string(
      description: 'Severity of the interaction.',
      enumValues: ['minor', 'moderate', 'major'],
    ),
    'headline': S.string(description: 'One-line summary of the risk.'),
    'findings': S.list(
      description: 'Per-pair findings.',
      items: S.object(
        properties: {
          'drugA': S.string(),
          'drugB': S.string(),
          'reason': S.string(),
        },
        required: ['drugA', 'drugB', 'reason'],
      ),
    ),
  },
  required: ['severity', 'headline'],
);

final interactionWarning = CatalogItem(
  name: 'InteractionWarning',
  dataSchema: _warningSchema,
  widgetBuilder: (ctx) {
    final d = ctx.data as _Json;
    final severity = d['severity'] as String? ?? 'moderate';
    final color = switch (severity) {
      'major' => Colors.red.shade700,
      'minor' => Colors.amber.shade800,
      _ => Colors.orange.shade800,
    };
    final findings = (d['findings'] as List?)?.cast<_Json>() ?? const [];

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      color: color.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: color, width: 1.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: color),
                const SizedBox(width: 8),
                Text(severity.toUpperCase(),
                    style: TextStyle(color: color, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 6),
            Text(d['headline'] as String? ?? 'Possible interaction'),
            for (final f in findings)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    '• ${f['drugA']} ↔ ${f['drugB']}: ${f['reason']}'),
              ),
          ],
        ),
      ),
    );
  },
);

// ---------------------------------------------------------------------------
// CartSummary
// ---------------------------------------------------------------------------

final _cartSchema = S.object(
  description: 'Current cart contents and total. Render after add/remove.',
  properties: {
    'currency': S.string(description: 'Currency symbol or code, default USD.'),
    'items': S.list(
      items: S.object(
        properties: {
          'drugId': S.string(),
          'name': S.string(),
          'strength': S.string(),
          'quantity': S.integer(minimum: 1),
          'lineTotal': S.number(),
        },
        required: ['name', 'quantity', 'lineTotal'],
      ),
    ),
    'total': S.number(),
  },
  required: ['items', 'total'],
);

final cartSummary = CatalogItem(
  name: 'CartSummary',
  dataSchema: _cartSchema,
  widgetBuilder: (ctx) {
    final d = ctx.data as _Json;
    final items = (d['items'] as List?)?.cast<_Json>() ?? const [];
    final total = (d['total'] as num?)?.toDouble() ?? 0;
    final currency = (d['currency'] as String?) ?? '\$';

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Cart', style: Theme.of(ctx.buildContext).textTheme.titleMedium),
            const Divider(),
            if (items.isEmpty) const Text('Cart is empty.'),
            for (final it in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                          '${it['name']} ${it['strength'] ?? ''} × ${it['quantity']}'),
                    ),
                    Text(
                        '$currency${(it['lineTotal'] as num).toStringAsFixed(2)}'),
                  ],
                ),
              ),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                Text('$currency${total.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton(
                  onPressed: () => _dispatch(ctx, 'clear_cart'),
                  child: const Text('Clear'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: items.isEmpty
                      ? null
                      : () => _dispatch(ctx, 'checkout'),
                  child: const Text('Checkout'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  },
);

// ---------------------------------------------------------------------------
// RefillScheduleCard
// ---------------------------------------------------------------------------

final _refillSchema = S.object(
  description: 'Schedule a recurring refill for a drug.',
  properties: {
    'drugId': S.string(),
    'drugName': S.string(),
    'frequencyOptions': S.list(items: S.string()),
    'defaultFrequency': S.string(),
    'startDate': S.string(description: 'ISO-8601 start date, e.g. 2026-05-15.'),
  },
  required: ['drugId', 'frequencyOptions'],
);

class _RefillWidget extends StatefulWidget {
  const _RefillWidget({required this.ctx, required this.data});
  final CatalogItemContext ctx;
  final _Json data;

  @override
  State<_RefillWidget> createState() => _RefillWidgetState();
}

class _RefillWidgetState extends State<_RefillWidget> {
  late String _frequency;
  late DateTime _start;

  @override
  void initState() {
    super.initState();
    final opts = (widget.data['frequencyOptions'] as List).cast<String>();
    _frequency = (widget.data['defaultFrequency'] as String?) ??
        (opts.isNotEmpty ? opts.first : 'monthly');
    final iso = widget.data['startDate'] as String?;
    _start = iso != null ? DateTime.tryParse(iso) ?? DateTime.now() : DateTime.now();
  }

  @override
  Widget build(BuildContext context) {
    final opts = (widget.data['frequencyOptions'] as List).cast<String>();
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.data['drugName'] != null
                ? 'Refill schedule for ${widget.data['drugName']}'
                : 'Refill schedule'),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Every:'),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: opts.contains(_frequency) ? _frequency : opts.first,
                  items: [
                    for (final o in opts)
                      DropdownMenuItem(value: o, child: Text(o))
                  ],
                  onChanged: (v) => setState(() => _frequency = v ?? _frequency),
                ),
                const SizedBox(width: 16),
                TextButton.icon(
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(_start.toIso8601String().substring(0, 10)),
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _start,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) setState(() => _start = picked);
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () => _dispatch(widget.ctx, 'schedule_refill',
                    context: {
                      'drugId': widget.data['drugId'],
                      'frequency': _frequency,
                      'startDate': _start.toIso8601String().substring(0, 10),
                    }),
                child: const Text('Schedule'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final refillScheduleCard = CatalogItem(
  name: 'RefillScheduleCard',
  dataSchema: _refillSchema,
  widgetBuilder: (ctx) => _RefillWidget(ctx: ctx, data: ctx.data as _Json),
);

// ---------------------------------------------------------------------------
// Catalog assembly
// ---------------------------------------------------------------------------

const String pharmaCatalogId = 'pharmacy-catalog';

const String pharmaCatalogRules = '''
You are a virtual pharmacy assistant. **This is a demo — never present output as
real medical advice; for serious symptoms, recommend the user see a clinician.**

CRITICAL: Every `createSurface` message MUST set `catalogId` to exactly
`pharmacy-catalog`. Never invent a different value.

Rendering rules:
- For any drug list, emit one DrugCard per result.
- When a user picks a result, emit DrugDetailSheet.
- If the user is selecting how to buy, emit DosageSelector then QuantityPicker.
- If the user mentions a current medication, call `checkInteractions` first.
  Emit InteractionWarning with severity `major` for warfarin/MAOI/lithium pairs;
  refuse to add the new drug to the cart on a `major` warning.
- After every successful add_to_cart / clear_cart event, emit CartSummary.
- For prescription-only (`rxOnly: true`) drugs, never let the user add to cart
  without first acknowledging that a prescription is required.
- Refuse to provide controlled substances or suggest workarounds for them.
''';

Catalog pharmaCatalog() {
  return BasicCatalogItems.asCatalog().copyWith(
    newItems: [
      drugCard,
      drugDetailSheet,
      dosageSelector,
      quantityPicker,
      interactionWarning,
      cartSummary,
      refillScheduleCard,
    ],
    catalogId: pharmaCatalogId,
    systemPromptFragments: [pharmaCatalogRules],
  );
}

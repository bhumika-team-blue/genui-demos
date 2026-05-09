import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:genui/genui.dart';

import 'agent/cart_state.dart';
import 'agent/pharma_agent.dart';
import 'data/pharmacy_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  runApp(const PharmaApp());
}

class PharmaApp extends StatelessWidget {
  const PharmaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pharma Agent',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: const ChatPage(),
    );
  }
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  late final PharmaAgent _agent;
  late final CartState _cart;
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_TurnEntry> _turns = [];

  bool _waiting = false;
  String? _bootError;

  @override
  void initState() {
    super.initState();

    final apiKey = dotenv.maybeGet('GEMINI_API_KEY');
    if (apiKey == null || apiKey.isEmpty) {
      _bootError = 'GEMINI_API_KEY missing from .env';
      return;
    }

    _cart = CartState();
    _agent = PharmaAgent(
      apiKey: apiKey,
      repository: LocalPharmacyRepository(),
      cart: _cart,
      modelId: dotenv.maybeGet('GEMINI_MODEL') ?? 'gemini-2.5-flash',
    );

    _agent.conversation.events.listen((event) {
      switch (event) {
        case ConversationSurfaceAdded(:final surfaceId):
          setState(() => _turns.add(_TurnEntry.surface(surfaceId)));
          _scrollToBottom();
        case ConversationSurfaceRemoved(:final surfaceId):
          setState(() => _turns.removeWhere(
                (t) => t.kind == _TurnKind.surface && t.surfaceId == surfaceId,
              ));
        case ConversationContentReceived(:final text):
          if (text.trim().isEmpty) break;
          setState(() => _turns.add(_TurnEntry.text(text, fromUser: false)));
          _scrollToBottom();
        case ConversationWaiting():
          setState(() => _waiting = true);
        case ConversationError(:final error):
          final msg = error.toString();
          final short = msg.contains('exceeded your current quota')
              ? 'Gemini free-tier rate limit hit. Wait ~60s and try again.'
              : msg.length > 240
                  ? '${msg.substring(0, 240)}…'
                  : msg;
          setState(() {
            _waiting = false;
            _turns.add(_TurnEntry.text(short, fromUser: false));
          });
        case _:
      }
    });

    _agent.conversation.state.addListener(() {
      if (_waiting != _agent.conversation.state.value.isWaiting) {
        setState(() => _waiting = _agent.conversation.state.value.isWaiting);
      }
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _waiting) return;
    _input.clear();
    setState(() => _turns.add(_TurnEntry.text(text, fromUser: true)));
    _scrollToBottom();
    await _agent.conversation.sendRequest(ChatMessage.user(text));
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    if (_bootError == null) _agent.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_bootError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_bootError!),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pharma Agent (demo)'),
        actions: [
          AnimatedBuilder(
            animation: _cart,
            builder: (context, _) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: Text(
                  'Cart: ${_cart.lines.length} • '
                  '\$${_cart.total.toStringAsFixed(2)}',
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ListView.builder(
                  controller: _scroll,
                  itemCount: _turns.length,
                  itemBuilder: (context, i) {
                    final t = _turns[i];
                    switch (t.kind) {
                      case _TurnKind.text:
                        return _MessageBubble(
                          text: t.text!,
                          fromUser: t.fromUser,
                        );
                      case _TurnKind.surface:
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Surface(
                            surfaceContext:
                                _agent.controller.contextFor(t.surfaceId!),
                          ),
                        );
                    }
                  },
                ),
              ),
            ),
            if (_waiting) const LinearProgressIndicator(minHeight: 2),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      decoration: const InputDecoration(
                        hintText: 'Ask about meds, e.g. "I have a headache"',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _waiting ? null : _send,
                    child: const Text('Send'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _TurnKind { text, surface }

class _TurnEntry {
  final _TurnKind kind;
  final String? text;
  final bool fromUser;
  final String? surfaceId;

  _TurnEntry._(this.kind,
      {this.text, this.fromUser = false, this.surfaceId});

  factory _TurnEntry.text(String text, {required bool fromUser}) =>
      _TurnEntry._(_TurnKind.text, text: text, fromUser: fromUser);

  factory _TurnEntry.surface(String surfaceId) =>
      _TurnEntry._(_TurnKind.surface, surfaceId: surfaceId);
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.text, required this.fromUser});
  final String text;
  final bool fromUser;

  @override
  Widget build(BuildContext context) {
    final color = fromUser
        ? Theme.of(context).colorScheme.primaryContainer
        : Theme.of(context).colorScheme.surfaceContainerHigh;
    return Align(
      alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(text),
      ),
    );
  }
}

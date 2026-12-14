import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

// غيّر هذين السطرين بعد رفع السيرفر (يجب أن يكون الرابط https)
const kServer = 'https://YOUR-SERVER.example.com';
const kToken = 'CHANGE_ME_TOKEN';

void main() => runApp(const AiHubApp());

class AiHubApp extends StatelessWidget {
  const AiHubApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'AI Hub',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: Colors.deepPurple, useMaterial3: true),
        home: const Directionality(textDirection: TextDirection.rtl, child: ChatPage()),
      );
}

class Msg {
  final String role, content;
  Msg(this.role, this.content);
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final List<Msg> _msgs = [];
  String _provider = 'claude';
  bool _loading = false;

  static const _names = {'claude': 'Claude', 'gemini': 'Gemini', 'llama': 'Llama (Meta)'};

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _loading) return;
    setState(() {
      _msgs.add(Msg('user', text));
      _loading = true;
      _ctrl.clear();
    });
    _toBottom();
    try {
      final r = await http
          .post(
            Uri.parse('$kServer/chat'),
            headers: {'content-type': 'application/json', 'x-app-token': kToken},
            body: jsonEncode({
              'provider': _provider,
              'messages': _msgs.map((m) => {'role': m.role, 'content': m.content}).toList(),
            }),
          )
          .timeout(const Duration(seconds: 60));
      final d = jsonDecode(utf8.decode(r.bodyBytes));
      _msgs.add(Msg('assistant', r.statusCode == 200 ? d['text'] : 'خطأ: ${d['error']}'));
    } catch (e) {
      _msgs.add(Msg('assistant', 'تعذر الاتصال بالسيرفر'));
    }
    setState(() => _loading = false);
    _toBottom();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
        }
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Hub'),
        actions: [
          DropdownButton<String>(
            value: _provider,
            underline: const SizedBox(),
            items: _names.entries
                .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            onChanged: (v) => setState(() => _provider = v!),
          ),
          IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => setState(_msgs.clear)),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(12),
            itemCount: _msgs.length,
            itemBuilder: (_, i) {
              final m = _msgs[i];
              final me = m.role == 'user';
              return Align(
                alignment: me ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(12),
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                  decoration: BoxDecoration(
                    color: me ? Colors.deepPurple.shade100 : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: SelectableText(m.content),
                ),
              );
            },
          ),
        ),
        if (_loading) const LinearProgressIndicator(),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  minLines: 1,
                  maxLines: 4,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(
                      hintText: 'اكتب رسالتك...', border: OutlineInputBorder()),
                ),
              ),
              IconButton.filled(onPressed: _send, icon: const Icon(Icons.send)),
            ]),
          ),
        ),
      ]),
    );
  }
}

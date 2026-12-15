import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';
import 'package:http/io_client.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

const kServer = 'https://ai-hub.hkufa04.workers.dev';
const kToken = 'Haider123456';
http.Client _client() {
  final c = HttpClient()
    ..badCertificateCallback =
        (cert, host, port) => host == 'ai-hub.hkufa04.workers.dev';
  return IOClient(c);
}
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
  final Uint8List? img;
  final String? mime;
  Msg(this.role, this.content, [this.img, this.mime]);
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
  String _provider = 'gemini';
  bool _loading = false;
  Uint8List? _img;
  String _mime = 'image/jpeg';

  static const _names = {'claude': 'Claude', 'gemini': 'Gemini', 'llama': 'Llama (Meta)'};

  Future<void> _pick() async {
    final x = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 1024, imageQuality: 70);
    if (x == null) return;
    final b = await x.readAsBytes();
    setState(() {
      _img = b;
      _mime = (b.isNotEmpty && b[0] == 0x89) ? 'image/png' : 'image/jpeg';
    });
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if ((text.isEmpty && _img == null) || _loading) return;
    final img = _img;
    final mime = _mime;
    setState(() {
      _msgs.add(Msg('user', text, img, mime));
      _img = null;
      _loading = true;
      _ctrl.clear();
    });
    _toBottom();
    try {
      final last = _msgs.length - 1;
      final list = <Map<String, dynamic>>[];
      for (var i = 0; i < _msgs.length; i++) {
        final m = _msgs[i];
        final empty = m.content.isEmpty;
        final map = <String, dynamic>{
          'role': m.role,
          'content': empty ? (i == last ? 'صف هذه الصورة' : '[صورة]') : m.content,
        };
        if (i == last && m.img != null) {
          map['image'] = base64Encode(m.img!);
          map['mime'] = m.mime;
        }
        list.add(map);
      }
      final r = await _client()
          .post(
            Uri.parse('$kServer/chat'),
            headers: {'content-type': 'application/json', 'x-app-token': kToken},
            body: jsonEncode({'provider': _provider, 'messages': list}),
          )
          .timeout(const Duration(seconds: 90));
      final d = jsonDecode(utf8.decode(r.bodyBytes));
      _msgs.add(Msg('assistant', r.statusCode == 200 ? d['text'] : 'خطأ: ${d['error']}'));
    } catch (e) {
      _msgs.add(Msg('assistant', 'تعذر الاتصال: $e'));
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (m.img != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(m.img!, width: 180),
                          ),
                        ),
                      if (m.content.isNotEmpty) SelectableText(m.content),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_img != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: Stack(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(_img!, height: 80),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  child: InkWell(
                    onTap: () => setState(() => _img = null),
                    child: const CircleAvatar(
                      radius: 11,
                      backgroundColor: Colors.black54,
                      child: Icon(Icons.close, size: 14, color: Colors.white),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              IconButton(onPressed: _pick, icon: const Icon(Icons.image_outlined)),
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  minLines: 1,
                  maxLines: 4,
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

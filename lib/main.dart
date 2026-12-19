import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';

void main() => runApp(const OcrApp());

class OcrApp extends StatelessWidget {
  const OcrApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'استخراج دست‌خط',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
      ),
      locale: const Locale('fa'),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String? _imagePath;
  Uint8List? _imageBytes;
  String _resultText = '';
  bool _loading = false;
  String _apiKey = '';
  final _apiKeyController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadApiKey();
  }

  Future<void> _loadApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _apiKey = prefs.getString('gemini_api_key') ?? '';
      _apiKeyController.text = _apiKey;
    });
  }

  Future<void> _saveApiKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('gemini_api_key', key);
    setState(() => _apiKey = key);
  }

  Future<void> _pickImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    setState(() {
      _imagePath = file.path;
      _imageBytes = file.bytes;
      _resultText = '';
    });
  }

  Future<void> _takePhoto() async {
    final picker = ImagePicker();
    final photo = await picker.pickImage(source: ImageSource.camera);
    if (photo == null) return;
    final bytes = await photo.readAsBytes();
    setState(() {
      _imagePath = photo.path;
      _imageBytes = bytes;
      _resultText = '';
    });
  }

  Future<void> _extractText() async {
    if (_apiKey.isEmpty) {
      _showSnack('اول کلید API رو وارد کن');
      return;
    }
    Uint8List? bytes = _imageBytes;
    if (bytes == null && _imagePath != null) {
      bytes = await File(_imagePath!).readAsBytes();
    }
    if (bytes == null) {
      _showSnack('اول یه عکس انتخاب کن');
      return;
    }

    setState(() => _loading = true);
    try {
      final base64Image = base64Encode(bytes);
      final url = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent?key=$_apiKey');
      final body = jsonEncode({
        "contents": [
          {
            "parts": [
              {
                "text":
                    "متن نوشته‌شده داخل این عکس رو دقیق استخراج کن، مخصوصاً اگه دست‌خط فارسیه. فقط خودِ متن رو برگردون، بدون هیچ توضیح یا مقدمه اضافه."
              },
              {
                "inline_data": {"mime_type": "image/jpeg", "data": base64Image}
              }
            ]
          }
        ]
      });

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: body,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final text = data['candidates']?[0]?['content']?['parts']?[0]?['text'];
        setState(() {
          _resultText = text ?? 'متنی پیدا نشد';
        });
      } else {
        setState(() {
          _resultText = 'خطا: ${response.statusCode}\n${response.body}';
        });
      }
    } catch (e) {
      setState(() => _resultText = 'خطا: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('استخراج دست‌خط از عکس')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _apiKeyController,
                decoration: const InputDecoration(
                  labelText: 'کلید Gemini API',
                  border: OutlineInputBorder(),
                ),
                obscureText: true,
                onChanged: _saveApiKey,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _pickImage,
                      icon: const Icon(Icons.image),
                      label: const Text('انتخاب از گالری'),
                    ),
                  ),
                  if (!kIsWeb && Platform.isAndroid) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _takePhoto,
                        icon: const Icon(Icons.camera_alt),
                        label: const Text('دوربین'),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              if (_imageBytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(_imageBytes!, height: 220, fit: BoxFit.contain),
                ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _loading ? null : _extractText,
                icon: _loading
                    ? const SizedBox(
                        width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.text_fields),
                label: const Text('استخراج متن'),
              ),
              const SizedBox(height: 16),
              if (_resultText.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SelectableText(
                    _resultText,
                    style: const TextStyle(fontSize: 16, height: 1.8),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

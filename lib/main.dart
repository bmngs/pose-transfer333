import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
    DeviceOrientation.portraitUp,
  ]);
  runApp(const PoseTransferApp());
}

class PoseTransferApp extends StatelessWidget {
  const PoseTransferApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pose-transfer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF07090D),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF26E6FF),
          secondary: Color(0xFF38BDF8),
        ),
      ),
      home: const PoseVisualizerScreen(),
    );
  }
}

class PoseVisualizerScreen extends StatefulWidget {
  const PoseVisualizerScreen({super.key});

  @override
  State<PoseVisualizerScreen> createState() => _PoseVisualizerScreenState();
}

class _PoseVisualizerScreenState extends State<PoseVisualizerScreen> {
  late final WebViewController _controller;
  bool _isLoading = true;
  String _status = 'Siap • 16:9';

  @override
  void initState() {
    super.initState();
    _initWebView();
  }

  void _initWebView() {
    final params = const PlatformWebViewControllerCreationParams();

    final controller = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF07090D))
      ..addJavaScriptChannel(
        'FlutterExporter',
        onMessageReceived: (JavaScriptMessage message) async {
          await _handleExportMessage(message.message);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) {
              setState(() => _isLoading = false);
            }
          },
        ),
      );

    if (controller.platform is AndroidWebViewController) {
      AndroidWebViewController.enableDebugging(false);
      final androidCtrl = controller.platform as AndroidWebViewController;
      androidCtrl.setMediaPlaybackRequiresUserGesture(false);
      androidCtrl.setOnShowFileSelector(_androidFilePicker);
    }

    controller.loadFlutterAsset('assets/index.html');
    _controller = controller;
  }

  Future<List<String>> _androidFilePicker(FileSelectorParams params) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.video,
      allowMultiple: false,
    );
    if (result != null && result.files.single.path != null) {
      final path = result.files.single.path!;
      return [Uri.file(path).toString()];
    }
    return [];
  }

  Future<void> _pickVideoNative() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.video,
      allowMultiple: false,
    );
    if (result == null || result.files.single.path == null) return;

    final file = File(result.files.single.path!);
    final bytes = await file.readAsBytes();
    final b64 = base64Encode(bytes);
    final ext = file.path.split('.').last.toLowerCase();
    final mime = ext == 'webm' ? 'video/webm' : 'video/mp4';
    final name = file.uri.pathSegments.last.replaceAll("'", "");

    setState(() => _status = 'Memuat $name...');
    await _controller.runJavaScript(
      "window.loadNativeBase64Video('$b64', '$mime', '$name');",
    );
    if (mounted) {
      setState(() => _status = 'Video: $name');
    }
  }

  Future<void> _handleExportMessage(String rawJson) async {
    try {
      final map = jsonDecode(rawJson) as Map<String, dynamic>;
      final b64 = map['base64'] as String;
      final filename = (map['filename'] as String?) ?? 'pose_transfer_16x9.webm';
      final bytes = base64Decode(b64);

      final dir = await getTemporaryDirectory();
      final outFile = File('${dir.path}/$filename');
      await outFile.writeAsBytes(bytes, flush: true);

      if (mounted) {
        setState(() => _status = 'Tersimpan: $filename');
      }
      await Share.shareXFiles(
        [XFile(outFile.path)],
        text: 'Pose-transfer Export (16:9)',
      );
    } catch (e) {
      if (mounted) {
        setState(() => _status = 'Gagal export: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 44,
        backgroundColor: const Color(0xFF0D1118),
        title: Row(
          children: [
            const Icon(Icons.movie_filter, color: Color(0xFF26E6FF), size: 18),
            const SizedBox(width: 8),
            const Text(
              'Pose-transfer',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _status,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Color(0xFF67E8F9)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _pickVideoNative,
            icon: const Icon(Icons.video_library, size: 16, color: Color(0xFF26E6FF)),
            label: const Text(
              'Pilih Video',
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
          IconButton(
            tooltip: 'Rekam & Bagikan Video 16:9',
            icon: const Icon(Icons.fiber_manual_record, color: Color(0xFFF87171), size: 18),
            onPressed: () {
              _controller.runJavaScript('window.triggerNativeExport();');
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (_isLoading)
              const Center(
                child: CircularProgressIndicator(color: Color(0xFF26E6FF)),
              ),
          ],
        ),
      ),
    );
  }
}

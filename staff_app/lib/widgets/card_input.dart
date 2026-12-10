import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../l10n/l10n.dart';

/// Reads a student card three ways: the phone camera, a USB/Bluetooth barcode scanner
/// (these type the code and press Enter), or typing the code by hand.
class CardInput extends StatefulWidget {
  const CardInput({super.key, required this.onCard, this.busy = false, this.onCameraCard});

  /// Called with the card code.
  final Future<void> Function(String token) onCard;

  /// For continuous camera scanning (gate): returns the result to show over the camera.
  final Future<Widget?> Function(String token)? onCameraCard;
  final bool busy;

  @override
  State<CardInput> createState() => _CardInputState();
}

class _CardInputState extends State<CardInput> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit(String v) async {
    if (v.trim().isEmpty || widget.busy) return;
    _text.clear();
    await widget.onCard(v.trim());
    if (mounted) _focus.requestFocus(); // ready for the next card from a handheld scanner
  }

  Future<void> _camera() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => CameraScanPage(onCode: widget.onCameraCard)),
    );
    if (code != null) await widget.onCard(code);
  }

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(
        child: TextField(
          controller: _text,
          focusNode: _focus,
          autofocus: true,
          enabled: !widget.busy,
          decoration: InputDecoration(
            labelText: tr('Card code'),
            hintText: tr('Scan the card, or type its code'),
            prefixIcon: Icon(Icons.qr_code_2),
          ),
          textInputAction: TextInputAction.go,
          onSubmitted: _submit,
        ),
      ),
      const SizedBox(width: 10),
      SizedBox(
        height: 56,
        child: FilledButton.icon(
          onPressed: widget.busy ? null : _camera,
          icon: const Icon(Icons.photo_camera_outlined),
          label: Text(tr('Camera')),
        ),
      ),
    ]);
  }
}

/// Full-screen camera. With [onCode] it keeps scanning and shows each result on top
/// (gate and bus); without, it closes and returns the first code (canteen).
class CameraScanPage extends StatefulWidget {
  const CameraScanPage({super.key, this.onCode});
  final Future<Widget?> Function(String token)? onCode;

  @override
  State<CameraScanPage> createState() => _CameraScanPageState();
}

class _CameraScanPageState extends State<CameraScanPage> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  Widget? _overlay;
  String? _last;
  DateTime _lastAt = DateTime(2000);
  bool _working = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _detect(BarcodeCapture capture) async {
    final code = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (code == null || _working) return;
    // The same card held in front of the camera is read many times a second.
    if (code == _last && DateTime.now().difference(_lastAt) < const Duration(seconds: 4)) return;
    _last = code;
    _lastAt = DateTime.now();
    if (widget.onCode == null) {
      Navigator.of(context).pop(code);
      return;
    }
    _working = true;
    final w = await widget.onCode!(code);
    if (mounted) setState(() => _overlay = w);
    _working = false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(tr('Point at the QR code')),
        backgroundColor: Colors.black,
        actions: [
          if (!kIsWeb) IconButton(tooltip: tr('Torch'), icon: const Icon(Icons.flashlight_on_outlined), onPressed: () => _controller.toggleTorch()),
          IconButton(tooltip: tr('Switch camera'), icon: const Icon(Icons.cameraswitch_outlined), onPressed: () => _controller.switchCamera()),
        ],
      ),
      body: Stack(children: [
        MobileScanner(
          controller: _controller,
          onDetect: _detect,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                error.errorCode == MobileScannerErrorCode.permissionDenied
                    ? tr('Camera permission is off. Allow it in the phone settings, or use a handheld scanner.')
                    : tr('Camera not available. Use a handheld scanner or type the card code.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
        Center(
          child: Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 3), borderRadius: BorderRadius.circular(20)),
          ),
        ),
        if (_overlay != null) Positioned(left: 16, right: 16, bottom: 24, child: _overlay!),
      ]),
    );
  }
}

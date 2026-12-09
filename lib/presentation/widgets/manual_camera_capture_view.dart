import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

class ManualCameraCaptureView extends StatefulWidget {
  final String instruction;
  final String buttonLabel;
  final void Function(Uint8List photo) onCaptured;

  const ManualCameraCaptureView({
    super.key,
    required this.instruction,
    required this.buttonLabel,
    required this.onCaptured,
  });

  @override
  State<ManualCameraCaptureView> createState() =>
      _ManualCameraCaptureViewState();
}

class _ManualCameraCaptureViewState extends State<ManualCameraCaptureView> {
  CameraController? _controller;
  String? _error;
  bool _isCapturing = false;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    CameraController? pendingController;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) setState(() => _error = 'Nenhuma câmera disponível.');
        return;
      }
      final camera = cameras.firstWhere(
        (item) => item.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      pendingController = controller;
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (_) {
      await pendingController?.dispose();
      if (mounted) {
        setState(
          () => _error = 'Não foi possível abrir a câmera. Confira a permissão do aplicativo.',
        );
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (_isCapturing || controller == null || !controller.value.isInitialized) {
      return;
    }
    setState(() => _isCapturing = true);
    try {
      final photo = await controller.takePicture();
      final Uint8List bytes;
      try {
        bytes = await photo.readAsBytes();
      } finally {
        if (!kIsWeb) {
          try {
            await File(photo.path).delete();
          } on FileSystemException {
            // The camera writes temporary files managed by the platform.
          }
        }
      }
      if (mounted) widget.onCaptured(bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível tirar a foto. Tente novamente.'),
            backgroundColor: AppColors.statusExpired,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isCapturing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.onAccent),
          ),
        ),
      );
    }

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }

    return Stack(
      children: [
        Positioned.fill(child: CameraPreview(controller)),
        Positioned(
          left: 20,
          right: 20,
          bottom: 24,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.instruction,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.onAccent,
                  fontSize: 13,
                  shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _isCapturing ? null : _capture,
                icon: const Icon(Icons.camera_alt),
                label: Text(widget.buttonLabel),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

import '../../../core/utils/barcode_validator.dart';

import 'package:camera/camera.dart' show XFile;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/constants/app_colors.dart';
import '../../providers/product_provider.dart';
import '../../routing/route_names.dart';
import '../../widgets/app_bottom_navigation_bar.dart';
import '../../widgets/manual_camera_capture_view.dart';

class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({super.key});

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen> {
  bool _isProcessing = false;

  Future<void> _handleCapturedPhoto(XFile photo) async {
    setState(() => _isProcessing = true);
    final analyzer = MobileScannerController();
    try {
      final capture = await analyzer.analyzeImage(photo.path);
      final codes =
          capture?.barcodes
              .map((item) => item.rawValue?.trim() ?? '')
              .where((value) => value.isNotEmpty)
              .toList() ??
          [];
      final barcode =
          codes.where(BarcodeValidator.isValidGtin).firstOrNull ??
          codes.firstOrNull;

      if (barcode == null) {
        if (!mounted) return;
        _showMessage(
          'Código de barras não encontrado. Aproxime o código e tente novamente.',
          AppColors.statusExpired,
        );
        return;
      }

      await _handleBarcodeScanned(barcode);
    } catch (e) {
      if (!mounted) return;
      _showMessage(
        'Falha ao ler código de barras: $e',
        AppColors.statusExpired,
      );
    } finally {
      analyzer.dispose();
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _handleBarcodeScanned(String rawBarcode) async {
    final barcode = rawBarcode.trim();
    if (barcode.isEmpty) return;

    try {
      final externalProduct = await ref
          .read(productActionsProvider)
          .findByGtinOrExternal(barcode);

      if (!mounted) return;

      if (externalProduct == null) {
        _showMessage(
          'Produto não encontrado. Cadastre os dados manualmente.',
          AppColors.statusExpired,
        );
        context.push(
          RouteNames.productForm,
          extra: {'initialGtin': barcode, 'continueToExpiration': true},
        );
        return;
      }

      final needsReview = externalProduct.isCatalogSuggestion;
      if (!needsReview) {
        context.push(
          RouteNames.batchExpirationRegister,
          extra: externalProduct,
        );
        return;
      }

      context.push(
        RouteNames.productForm,
        extra: {
          'initialGtin': barcode,
          'initialProduct': externalProduct,
          'continueToExpiration': true,
        },
      );
    } catch (e) {
      if (!mounted) return;
      _showMessage('Falha ao consultar produto: $e', AppColors.statusExpired);
    }
  }

  void _showMessage(String message, Color color) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ler Código de Barras'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: ManualCameraCaptureView(
          instruction:
              'Enquadre o código de barras e toque para bater a foto. '
              'A leitura não é automática.',
          buttonLabel: 'Bater foto do código de barras',
          isProcessing: _isProcessing,
          onCaptured: _handleCapturedPhoto,
        ),
      ),
      bottomNavigationBar: const AppBottomNavigationBar(),
    );
  }
}

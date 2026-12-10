import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/barcode_validator.dart';
import '../../providers/product_provider.dart';
import '../../routing/route_names.dart';
import '../../widgets/app_bottom_navigation_bar.dart';

class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({super.key});

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen> {
  bool _isProcessing = false;

  Future<void> _handleDetection(
    BarcodeCapture capture,
    Size previewSize,
    Rect scanWindow,
    bool isLandscape,
  ) async {
    if (!mounted ||
        _isProcessing ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }

    // Android and iOS report capture dimensions in portrait order.
    final reportsPortraitSize =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final imageSize = reportsPortraitSize && isLandscape
        ? capture.size.flipped
        : capture.size;
    if (imageSize.isEmpty) return;

    // Map the code's corners to the centered, cropped camera preview.
    final scale = math.max(
      previewSize.width / imageSize.width,
      previewSize.height / imageSize.height,
    );
    final origin = Offset(
      (previewSize.width - imageSize.width * scale) / 2,
      (previewSize.height - imageSize.height * scale) / 2,
    );
    final codes = capture.barcodes
        .where(
          (code) =>
              code.corners.length >= 4 &&
              code.corners.every(
                (corner) => scanWindow.contains(origin + corner * scale),
              ),
        )
        .map((code) => code.rawValue?.trim() ?? '')
        .where((value) => value.isNotEmpty)
        .toList();
    final barcode =
        codes.where(BarcodeValidator.isValidGtin).firstOrNull ??
        codes.firstOrNull;
    if (barcode == null) return;

    setState(() => _isProcessing = true);
    try {
      await _handleBarcodeScanned(barcode);
    } finally {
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

      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;

      if (externalProduct == null) {
        _showMessage(
          'Sem sugestão para este código. Preencha o nome do produto.',
          AppColors.statusExpired,
        );
        await context.push(
          RouteNames.productForm,
          extra: {
            'initialGtin': barcode,
            'continueToExpiration': true,
            'skipInitialGtinLookup': true,
          },
        );
        return;
      }

      final needsReview = externalProduct.isCatalogSuggestion;
      if (!needsReview) {
        await context.push(
          RouteNames.batchExpirationRegister,
          extra: externalProduct,
        );
        return;
      }

      await context.push(
        RouteNames.productForm,
        extra: {
          'initialGtin': barcode,
          'initialProduct': externalProduct,
          'continueToExpiration': true,
        },
      );
    } catch (e) {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      _showMessage('Falha ao consultar produto: $e', AppColors.statusExpired);
    }
  }

  void _showMessage(String message, Color color) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    return Scaffold(
      appBar: AppBar(title: const Text('Ler Código de Barras')),
      body: SafeArea(
        child: ModalRoute.isCurrentOf(context) == true
            ? LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.biggest;
                  final scanWindow = Rect.fromCenter(
                    center: size.center(Offset.zero),
                    width: math.min(300, size.width),
                    height: math.min(190, size.height),
                  );

                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      MobileScanner(
                        fit: BoxFit.cover,
                        scanWindow: scanWindow,
                        onDetect: (capture) => _handleDetection(
                          capture,
                          size,
                          scanWindow,
                          isLandscape,
                        ),
                      ),
                      if (_isProcessing)
                        const Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          child: LinearProgressIndicator(
                            semanticsLabel: 'Consultando produto',
                          ),
                        ),
                      Positioned.fromRect(
                        rect: scanWindow,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: AppColors.scanFrame,
                                width: 2.5,
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 20,
                        right: 20,
                        bottom: 24,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.textPrimary.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Text(
                              _isProcessing ? 'Consultando produto…' : 'Posicione todo o código de barras dentro do retângulo.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.onAccent,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              )
            : const SizedBox.shrink(),
      ),
      bottomNavigationBar: const AppBottomNavigationBar(),
    );
  }
}

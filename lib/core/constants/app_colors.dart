import 'package:flutter/material.dart';

/// Paleta da interface e dos estados de validade.
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF303136);
  static const Color primaryDark = Color(0xFF242529);
  static const Color primaryLight = Color(0xFF76777D);
  static const Color primaryContainer = Color(0xFFDDDEE1);
  static const Color onPrimaryContainer = primaryDark;
  static const Color onAccent = Color(0xFFF7F7F8);

  static const Color secondary = Color(0xFF505158);
  static const Color secondaryContainer = Color(0xFFE2E3E6);
  static const Color accent = Color(0xFF805000);

  static const Color background = Color(0xFFE9EAED);
  static const Color surface = Color(0xFFF2F2F4);
  static const Color surfaceVariant = Color(0xFFE1E2E6);
  static const Color outline = Color(0xFF82838B);
  static const Color outlineVariant = Color(0xFFD0D1D6);

  static const Color textPrimary = Color(0xFF222327);
  static const Color textSecondary = Color(0xFF45464C);
  static const Color textMuted = Color(0xFF585960);

  static const Color statusNormal = Color(0xFF006635);
  static const Color statusNear = Color(0xFF124CB7);
  static const Color statusWarning = accent;
  static const Color statusCritical = Color(0xFFA43200);
  static const Color statusExpired = Color(0xFFB5112F);

  static const Color statusNormalBg = Color(0xFFD0F6DF);
  static const Color statusNearBg = Color(0xFFDAE8FF);
  static const Color statusWarningBg = Color(0xFFFFE6A3);
  static const Color statusCriticalBg = Color(0xFFFFDCC7);
  static const Color statusExpiredBg = Color(0xFFFFD9E1);

  // Ícones de status usam cores mais vivas que os textos dos indicadores.
  static const Color statusNormalIcon = Color(0xFF087E42);
  static const Color statusNearIcon = Color(0xFF205DE0);
  static const Color statusWarningIcon = Color(0xFFAC6500);
  static const Color statusCriticalIcon = Color(0xFFD13D00);
  static const Color statusExpiredIcon = Color(0xFFDF1741);

  static const Color syncSuccess = statusNormal;
  static const Color syncPending = statusWarning;
  static const Color syncActive = statusNear;
  static const Color syncError = statusExpired;

  static const Color scanFrame = Color(0xFF60F5A3);
}

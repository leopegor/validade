import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

enum ExpirationUrgency {
  expired(
    'Vencido',
    AppColors.statusExpired,
    AppColors.statusExpiredBg,
    AppColors.statusExpiredIcon,
    Icons.dangerous_rounded,
    0,
  ),
  critical(
    'Vencimento Iminente',
    AppColors.statusCritical,
    AppColors.statusCriticalBg,
    AppColors.statusCriticalIcon,
    Icons.error_rounded,
    1,
  ),
  warning(
    'Vencendo em Breve',
    AppColors.statusWarning,
    AppColors.statusWarningBg,
    AppColors.statusWarningIcon,
    Icons.warning_amber_rounded,
    2,
  ),
  near(
    'Próximo do Vencimento',
    AppColors.statusNear,
    AppColors.statusNearBg,
    AppColors.statusNearIcon,
    Icons.schedule_rounded,
    3,
  ),
  normal(
    'Dentro da Validade',
    AppColors.statusNormal,
    AppColors.statusNormalBg,
    AppColors.statusNormalIcon,
    Icons.check_circle_rounded,
    4,
  );

  final String label;
  final Color color;
  final Color backgroundColor;
  final Color iconColor;
  final IconData icon;
  final int sortPriority; // Menor valor = maior urgência

  const ExpirationUrgency(
    this.label,
    this.color,
    this.backgroundColor,
    this.iconColor,
    this.icon,
    this.sortPriority,
  );

  static ExpirationUrgency fromCode(String? code) {
    if (code == null) return ExpirationUrgency.normal;
    return ExpirationUrgency.values.firstWhere(
      (e) => e.name == code.toLowerCase().trim(),
      orElse: () => ExpirationUrgency.normal,
    );
  }
}

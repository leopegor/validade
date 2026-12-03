import 'package:flutter/material.dart';

/// Paleta de cores moderna e profissional do aplicativo
class AppColors {
  AppColors._();

  // Cores Primárias (Emerald/Teal - Frescor, Confiança e Supermercado)
  static const Color primary = Color(0xFF0F766E);
  static const Color primaryDark = Color(0xFF115E59);
  static const Color primaryLight = Color(0xFF14B8A6);
  static const Color primaryContainer = Color(0xFFCCFBF1);
  static const Color onPrimaryContainer = Color(0xFF134E4A);

  // Cores Secundárias e Acentos
  static const Color secondary = Color(0xFF0284C7);
  static const Color secondaryContainer = Color(0xFFE0F2FE);
  static const Color accent = Color(0xFFF59E0B);

  // Superfícies e Fundos
  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF1F5F9);
  static const Color outline = Color(0xFFCBD5E1);
  static const Color outlineVariant = Color(0xFFE2E8F0);

  // Textos
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textMuted = Color(0xFF94A3B8);

  // Estados Semânticos de Vencimento
  static const Color statusNormal = Color(
    0xFF10B981,
  ); // Verde - Dentro da validade
  static const Color statusNear = Color(
    0xFF3B82F6,
  ); // Azul - Próximo (ex: 30 dias)
  static const Color statusWarning = Color(
    0xFFF59E0B,
  ); // Âmbar - Alerta (ex: 15 dias)
  static const Color statusCritical = Color(
    0xFFEA580C,
  ); // Laranja Escuro - Crítico (ex: <= 3 dias)
  static const Color statusExpired = Color(0xFFDC2626); // Vermelho - Vencido

  // Cores de Fundo Suave para Badges de Urgência
  static const Color statusNormalBg = Color(0xFFD1FAE5);
  static const Color statusNearBg = Color(0xFFDBEAFE);
  static const Color statusWarningBg = Color(0xFFFEF3C7);
  static const Color statusCriticalBg = Color(0xFFFFEDD5);
  static const Color statusExpiredBg = Color(0xFFFEE2E2);

  // Sincronização
  static const Color syncSuccess = Color(0xFF10B981);
  static const Color syncPending = Color(0xFFF59E0B);
  static const Color syncActive = Color(0xFF0284C7);
  static const Color syncError = Color(0xFFEF4444);
}

import 'package:flutter/material.dart';

import '../../widgets/app_bottom_navigation_bar.dart';

import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/security/branch_login.dart';
import '../../routing/route_names.dart';

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: const AppBottomNavigationBar(),
      appBar: AppBar(title: const Text('Administração Geral')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildAdminTile(
            context,
            icon: Icons.people_alt_rounded,
            title: 'Gerenciar Funcionários',
            subtitle: branchLoginEnabled
                ? 'Consultar usuários e gerenciar os acessos permitidos'
                : 'Cadastrar operadores, definir perfis e ativar/desativar contas',
            route: RouteNames.adminUsers,
          ),
          const SizedBox(height: 12),

          _buildAdminTile(
            context,
            icon: Icons.category_rounded,
            title: 'Gerenciar Setores',
            subtitle: 'Cadastrar corredores, laticínios, hortifrúti, mercearia e reordenar',
            route: RouteNames.adminSectors,
          ),
          const SizedBox(height: 12),

          _buildAdminTile(
            context,
            icon: Icons.tune_rounded,
            title: 'Regras de Alerta e Prazos',
            subtitle: 'Defina com quantos dias de antecedência a equipe recebe avisos',
            route: RouteNames.adminAlertRules,
          ),
          const SizedBox(height: 12),

          _buildAdminTile(
            context,
            icon: Icons.sync_rounded,
            title: 'Fila de sincronização',
            subtitle: 'Veja o que falta enviar, confira falhas e tente sincronizar novamente',
            route: RouteNames.adminSync,
          ),
        ],
      ),
    );
  }

  Widget _buildAdminTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required String route,
  }) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: AppColors.primary),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
        onTap: () => context.push(route),
      ),
    );
  }
}

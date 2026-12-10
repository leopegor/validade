import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/errors/failures.dart';
import '../../../core/security/branch_login.dart';
import '../../../core/utils/email_validation.dart';
import '../../../domain/entities/branch_login_choice.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_provider.dart';
import '../../routing/route_names.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _loadingBranchHint = branchLoginEnabled;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (branchLoginEnabled) _loadBranchHint();
  }

  Future<void> _loadBranchHint() async {
    try {
      final hint = await ref
          .read(authLocalDataSourceProvider)
          .readBranchLoginHint();
      if (mounted && hint != null) {
        _emailController.text = hint.email;
      }
    } on Exception {
      // Mantém o formulário disponível se as preferências não carregarem.
    } finally {
      if (mounted) setState(() => _loadingBranchHint = false);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_isLoading ||
        _loadingBranchHint ||
        !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final auth = ref.read(authStateProvider.notifier);
      if (!branchLoginEnabled) {
        await auth.login(_emailController.text, _passwordController.text);
      } else {
        final choices = await auth.beginBranchLogin(
          _emailController.text,
          _passwordController.text,
        );
        if (choices.isEmpty) return;
        if (!mounted) {
          await auth.logout();
          return;
        }
        _passwordController.clear();
        final selected = choices.length == 1
            ? choices.single
            : await _chooseBranch(choices);
        if (selected == null || !mounted) {
          await auth.logout();
          return;
        }
        await auth.selectLoginBranch(selected);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e is Failure
            ? e.message
            : 'Não foi possível concluir. Tente novamente.';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<BranchLoginChoice?> _chooseBranch(List<BranchLoginChoice> choices) =>
      showDialog<BranchLoginChoice>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Escolha onde quer entrar'),
          children: [
            for (final choice in choices)
              SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(choice),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(choice.branchName),
                  subtitle: Text(choice.companyName),
                ),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final requiresFirstAccess =
        ref.watch(firstAccessRequiredProvider).value == true;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: _loadingBranchHint
              ? const CircularProgressIndicator()
              : SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 24,
                  ),
                  child: Form(
                    key: _formKey,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: Image.asset(
                              'assets/branding/validade.png',
                              width: 96,
                              height: 96,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'Validade Supermercado',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Monitoramento ágil de lotes e vencimentos',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 32),

                        if (_errorMessage != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.statusExpiredBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppColors.statusExpired.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline,
                                  color: AppColors.statusExpired,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: const TextStyle(
                                      color: AppColors.statusExpired,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // Campo E-mail
                        TextFormField(
                          controller: _emailController,
                          readOnly: _isLoading,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'E-mail',
                            hintText: 'exemplo@supermercado.com',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Informe seu e-mail';
                            }
                            if (!isValidEmail(val)) {
                              return 'Informe um e-mail válido';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),

                        // Campo Senha
                        TextFormField(
                          controller: _passwordController,
                          readOnly: _isLoading,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            labelText: 'Senha',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                          ),
                          validator: (val) {
                            if (val == null || val.isEmpty) {
                              return 'Informe sua senha';
                            }
                            return null;
                          },
                          onFieldSubmitted: (_) => _handleLogin(),
                        ),
                        const SizedBox(height: 12),

                        if (passwordRecoveryAvailable) ...[
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _isLoading
                                  ? null
                                  : () =>
                                        context.push(RouteNames.resetPassword),
                              child: const Text('Esqueceu a senha?'),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // Botão Entrar
                        ElevatedButton(
                          onPressed: _isLoading ? null : _handleLogin,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: AppColors.onAccent,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Entrar no Sistema'),
                        ),
                        if (requiresFirstAccess && !branchLoginEnabled) ...[
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: _isLoading
                                ? null
                                : () => context.push(RouteNames.firstAccess),
                            icon: const Icon(Icons.person_add_alt_1_rounded),
                            label: const Text('Primeiro acesso'),
                          ),
                        ],
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/errors/failures.dart';
import '../../../core/security/branch_login.dart';
import '../../../core/utils/email_validation.dart';
import '../../providers/auth_provider.dart';
import '../../providers/app_providers.dart';
import '../../routing/route_names.dart';

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _companyController = TextEditingController();
  final _branchController = TextEditingController();
  final _emailController = TextEditingController();
  final _tokenController = TextEditingController();
  final _newPasswordController = TextEditingController();
  bool _codeRequested = false;
  bool _isLoading = false;
  bool _isSuccess = false;
  String? _errorMessage;

  @override
  void dispose() {
    _companyController.dispose();
    _branchController.dispose();
    _emailController.dispose();
    _tokenController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleReset() async {
    if (_isLoading || !(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (_codeRequested) {
        await ref
            .read(supabaseAuthDataSourceProvider)
            .completeBranchPasswordReset(
              company: normalizeBranchLoginCode(_companyController.text),
              branch: normalizeBranchLoginCode(_branchController.text),
              email: _emailController.text.trim().toLowerCase(),
              token: _tokenController.text.trim(),
              password: _newPasswordController.text,
            );
        if (mounted) setState(() => _isSuccess = true);
      } else {
        await ref
            .read(authStateProvider.notifier)
            .resetPassword(
              _emailController.text,
              company: _companyController.text,
              branch: _branchController.text,
            );
        if (mounted) {
          setState(() {
            _codeRequested = branchLoginEnabled;
            _isSuccess = !branchLoginEnabled;
          });
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e is Failure
            ? e.message
            : _codeRequested
            ? 'Confira o código e a nova senha e tente novamente.'
            : 'Não foi possível concluir. Tente novamente.';
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Redefinir Senha'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Voltar para entrar',
          onPressed: () => context.go(RouteNames.login),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: _isSuccess
              ? Center(
                  child: Column(
                    children: [
                      const SizedBox(height: 40),
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: AppColors.statusNormalBg,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.mark_email_read_rounded,
                          size: 56,
                          color: AppColors.statusNormal,
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        branchLoginEnabled
                            ? 'Senha redefinida'
                            : 'Solicitação Registrada',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        branchLoginEnabled
                            ? 'Entre com a nova senha na filial informada.'
                            : 'Se o e-mail ${_emailController.text} for correspondente a um usuário ativo, as instruções de redefinição serão processadas.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 32),
                      ElevatedButton(
                        onPressed: () => context.go(RouteNames.login),
                        child: const Text('Voltar ao Login'),
                      ),
                    ],
                  ),
                )
              : Form(
                  key: _formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Esqueceu sua senha?',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Digite o e-mail cadastrado pelo administrador para solicitar a redefinição de acesso.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 24),
                      if (_errorMessage != null) ...[
                        Text(
                          _errorMessage!,
                          style: const TextStyle(
                            color: AppColors.statusExpired,
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (branchLoginEnabled) ...[
                        TextFormField(
                          controller: _companyController,
                          readOnly: _isLoading || _codeRequested,
                          autocorrect: false,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Empresa',
                          ),
                          validator: validateBranchLoginCode,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _branchController,
                          readOnly: _isLoading || _codeRequested,
                          autocorrect: false,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Filial',
                          ),
                          validator: validateBranchLoginCode,
                        ),
                        const SizedBox(height: 16),
                      ],
                      TextFormField(
                        controller: _emailController,
                        readOnly: _isLoading || _codeRequested,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _handleReset(),
                        decoration: const InputDecoration(
                          labelText: 'E-mail cadastrado',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Informe o e-mail';
                          }
                          if (!isValidEmail(val)) return 'E-mail inválido';
                          return null;
                        },
                      ),
                      const SizedBox(height: 24),
                      if (_codeRequested) ...[
                        const Text(
                          'Se a conta estiver ativa, você receberá um código por e-mail.',
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _tokenController,
                          readOnly: _isLoading,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Código recebido',
                          ),
                          validator: (value) =>
                              RegExp(r'^\d{6,10}$')
                                  .hasMatch(value?.trim() ?? '')
                              ? null
                              : 'Informe o código enviado por e-mail',
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _newPasswordController,
                          readOnly: _isLoading,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Nova senha',
                          ),
                          validator: (value) => (value?.length ?? 0) >= 8
                              ? null
                              : 'Use pelo menos 8 caracteres',
                        ),
                        const SizedBox(height: 24),
                      ],
                      ElevatedButton(
                        onPressed: _isLoading ? null : _handleReset,
                        child: _isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: AppColors.onAccent,
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _codeRequested
                                    ? 'Redefinir senha'
                                    : 'Enviar instruções',
                              ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

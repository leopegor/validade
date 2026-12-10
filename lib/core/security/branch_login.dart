const branchLoginEnabled = bool.fromEnvironment(
  'BRANCH_LOGIN_ENABLED',
  defaultValue: true,
);
const branchRecoveryEnabled = bool.fromEnvironment('BRANCH_RECOVERY_ENABLED');
const passwordRecoveryAvailable = !branchLoginEnabled || branchRecoveryEnabled;
const boundBranchPreferenceKey = 'auth_bound_branch_id_v2';
const branchRequestTimeout = Duration(seconds: 10);

String normalizeBranchLoginCode(String value) => value.trim().toLowerCase();

String? validateBranchLoginCode(String? value) {
  final code = normalizeBranchLoginCode(value ?? '');
  if (!RegExp(r'^[a-z0-9][a-z0-9-]{1,34}[a-z0-9]$').hasMatch(code)) {
    return 'Informe um código válido';
  }
  return null;
}

typedef BranchLoginHint = ({String company, String branch, String email});

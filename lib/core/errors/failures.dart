/// Falhas representadas na camada de domínio
abstract class Failure {
  final String message;
  const Failure(this.message);

  @override
  String toString() => message;
}

class ServerFailure extends Failure {
  const ServerFailure([super.message = 'Erro no servidor remoto.']);
}

class LocalDatabaseFailure extends Failure {
  const LocalDatabaseFailure([
    super.message = 'Erro ao acessar o banco local.',
  ]);
}

class NetworkFailure extends Failure {
  const NetworkFailure([super.message = 'Sem conexão com a internet.']);
}

class NotFoundFailure extends Failure {
  const NotFoundFailure([super.message = 'Registro não encontrado.']);
}

class ValidationFailure extends Failure {
  const ValidationFailure(super.message);
}

class AuthFailure extends Failure {
  const AuthFailure(super.message);
}

class PermissionFailure extends Failure {
  const PermissionFailure([
    super.message = 'Você não tem permissão para esta ação.',
  ]);
}

class DuplicateRecordFailure extends Failure {
  final String existingRecordId;
  const DuplicateRecordFailure(super.message, this.existingRecordId);
}

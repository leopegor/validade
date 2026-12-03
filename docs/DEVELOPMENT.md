# Guia de Desenvolvimento — Validade Supermercado

Este guia orienta a configuração do ambiente, execução local, testes e boas práticas de desenvolvimento no projeto.

---

## 1. Requisitos do Sistema

- **Flutter SDK**: 3.47.x ou superior (Canal Stable).
- **Dart SDK**: 3.13.x ou superior.
- **Java/JDK**: OpenJDK 17 ou superior.
- **Android SDK**: API Level 34+ (Build Tools 34+).
- **Git** instalado.

---

## 2. Estrutura de Pastas

```
lib/
├── core/            # Utilitários, constantes, tema, formatação e rede
├── data/            # Data sources (SQLite local, Supabase remoto, APIs externas), modelos e repositórios
├── domain/          # Entidades puras, contratos de repositórios e serviços de negócio
├── presentation/    # Telas, widgets ergonômicos, rotas GoRouter e Riverpod providers
└── main.dart        # Ponto de entrada do Flutter
```

---

## 3. Configuração de Variáveis de Ambiente

O aplicativo pode funcionar em modo 100% offline local ou integrado ao Supabase.

Para configurar as credenciais do Supabase, passe via argumentos `--dart-define` (o projeto não usa `flutter_dotenv`):

```bash
flutter run --dart-define=SUPABASE_URL=https://seu-projeto.supabase.co \
            --dart-define=SUPABASE_ANON_KEY=sua-anon-key-aqui
```

Se as variáveis não forem informadas, o aplicativo opera normalmente em **Modo Local Offline**, armazenando todos os dados no SQLite local e mantendo a fila de sincronização pronta para quando o backend for acoplado.

A consulta nacional de GTIN usa a API OSCBR. Passe um token de leitura ou usuário/senha via `--dart-define`:
```bash
flutter run --dart-define=OSCBR_TOKEN=seu-token
# ou
flutter run --dart-define=OSCBR_USERNAME=seu-usuario \
            --dart-define=OSCBR_PASSWORD=sua-senha
```
Use token de leitura e jamais commite credenciais. Valores passados por `--dart-define` ficam embutidos no binário.

A leitura de código de barras usa a câmera do dispositivo e exige permissão de câmera no Android. A captura é acionada por botão. A data de validade é selecionada no calendário do cadastro do lote.

---

## 4. Comandos Essenciais

### 4.1. Instalação de Dependências
```bash
flutter pub get
```

### 4.2. Análise Estática de Código
Garante que o código siga todas as regras de lint e boas práticas do Dart/Flutter:
```bash
flutter analyze
```

### 4.3. Execução dos Testes
Executa a suíte unitária (sem Supabase ou dispositivo):
```bash
flutter test
```

### 4.4. Build Android (debug)
```bash
flutter build apk --debug
```
O app compila com Android SDK 36, `flutter_local_notifications: 22.3.1` e core library desugaring habilitado.

### 4.5. Execução no Linux (desktop)
```bash
flutter run -d linux
```
No desktop, `initializeDatabaseFactory()` configura `sqflite_common_ffi` antes do `AppDatabase`. Notificações locais ficam desativadas fora de Android/iOS.

### 4.6. Execução no Emulador ou Dispositivo Físico
```bash
flutter run -d <device_id>
```

---

## 5. Diretrizes de Qualidade e Boas Práticas

1. **Separação Rígida de Responsabilidades**: A lógica de cálculo de validade e detecção de duplicidades pertence aos `Domain Services` (`ExpirationCalculatorService`, `DuplicateDetectionService`), nunca a widgets de UI.
2. **Imutabilidade**: As entidades de domínio devem ser imutáveis, utilizando métodos `copyWith` para criar novas versões com campos alterados.
3. **Não Bloqueio da UI**: Consultas intensivas e transações do SQLite utilizam operações assíncronas do `sqflite`.
4. **Tratamento de Exceções**: Todo erro externo (timeout de API, falha de rede) é mapeado para subclasses tipadas de `Failure` ou `AppException`, exibindo mensagens amigáveis em português para o usuário.

# Validade Supermercado — Aplicativo Móvel de Monitoramento de Validades

Aplicativo móvel profissional desenvolvido em **Flutter** para **Android**, projetado especificamente para supermercados realizarem o controle e monitoramento de lotes, quantidades e datas de validade de produtos de maneira ágil, segura e com operação **Offline-First**.

---

## 🎯 Objetivo e Princípio Central

Este aplicativo **NÃO** é um sistema de frente de caixa (PDV), nem módulo de vendas, nem ERP fiscal. Seu propósito é estritamente:

- Identificar produtos via leitor de código de barras ou busca manual.
- Registrar quantidades aproximadas ou exatas.
- Registrar datas de validade e lotes (múltiplos lotes por produto no mesmo fluxo).
- Organizar produtos por setores físicos do supermercado.
- Monitorar automaticamente vencimentos iminentes e produtos já vencidos.
- Notificar funcionários e administradores proativamente.
- Permitir operação 100% autônoma offline com fila outbox, sincronização incremental e resolução de conflitos por LWW via Supabase.

---

## 🛠️ Tecnologias e Bibliotecas

- **Linguagem & Framework**: Flutter 3.47+ / Dart 3.13+
- **Gerenciamento de Estado**: [Flutter Riverpod](https://pub.dev/packages/flutter_riverpod)
- **Roteamento & Navegação**: [GoRouter](https://pub.dev/packages/go_router) com Route Guards RBAC
- **Persistência Local (Offline-First)**: [Sqflite](https://pub.dev/packages/sqflite) com Migrations Versionadas
- **Backend & Sincronização**: [Supabase](https://pub.dev/packages/supabase_flutter) com PostgreSQL 15+ e Row Level Security (RLS)
- **Captura de Código de Barras**: [Camera](https://pub.dev/packages/camera) + [Mobile Scanner](https://pub.dev/packages/mobile_scanner), com foto manual
- **Notificações**: [Flutter Local Notifications](https://pub.dev/packages/flutter_local_notifications)
- **Detecção de Rede**: [Connectivity Plus](https://pub.dev/packages/connectivity_plus)
- **Bases Externas de Produtos**: OSCBR (V4/V3) e API do [Open Food Facts](https://world.openfoodfacts.org/)
- **Padrão de Datas**: Padrão brasileiro `DD/MM/AAAA` via `intl`

---

## 📂 Estrutura do Projeto

```
lib/
├── core/                  # Constantes, tema, utilitários, tratamento de erros e rede
├── data/                  # Data sources (SQLite local, Supabase, Open Food Facts), modelos e repositórios
├── domain/                # Entidades de negócio puras, contratos de repositório e serviços
│   └── services/          # Regras de cálculo de validade, detecção de duplicidade e notificações
├── presentation/          # Provedores Riverpod, rotas GoRouter, telas e componentes reutilizáveis
├── data/services/         # Agendamento e dedupe de notificações
└── main.dart              # Inicialização do app, SQLite e plugin de notificações
```

---

## 🚀 Como Executar

### Pré-requisitos
- Flutter SDK (versão estável 3.47+)
- Android SDK instalado
- Emulador ou aparelho físico Android conectado

### Passos:
```bash
# 1. Instalar as dependências
flutter pub get

# 2. Executar análise estática de código
flutter analyze

# 3. Executar a suíte de testes
flutter test

# 4. Iniciar o aplicativo
flutter run
```

### Primeiro acesso

O master entra com e-mail e senha e abre diretamente o painel central. No painel, cadastre o primeiro administrador da filial. O administrador da filial pode cadastrar operadores e conceder ou revogar o acesso deles à própria filial.

### Configuração do Supabase

`flutter run` usa o projeto Supabase configurado no aplicativo. O SQLite continua disponível para operação offline. Para usar outra instância, substitua a URL e a chave pública:
```bash
flutter run --dart-define=SUPABASE_URL=https://seu-projeto.supabase.co \
            --dart-define=SUPABASE_PUBLISHABLE_KEY=sua-chave-publica
```

`SUPABASE_ANON_KEY` continua aceito para configurações existentes. Para iniciar em modo exclusivamente local, use `flutter run --dart-define=BRANCH_LOGIN_ENABLED=false --dart-define=SUPABASE_URL=`.

### Autenticação por filial

O login por filial vem habilitado no app. Para testá-lo em outra instância, informe a URL e a chave pública dessa instância. O usuário entra com e-mail e senha. Se a conta tiver um único vínculo, o app abre a filial diretamente. Com mais de um vínculo, mostra as filiais autorizadas após a autenticação. Cada filial usa seu próprio SQLite e cursor de sincronização. Depois de entrar, use **Menu → Trocar filial** para escolher outro vínculo sem informar a senha novamente.

O login usa o Supabase Auth e as funções autenticadas de consulta de vínculos e seleção de filial. Aplique as migrações do Supabase até `20261209080000_master_user_management.sql` no ambiente usado pelo app. Vínculos adicionais ficam em `user_branch_memberships`, com o papel de cada conta na filial.

A recuperação por filial fica desativada por padrão. Quando o envio estiver configurado, habilite a tela com `--dart-define=BRANCH_RECOVERY_ENABLED=true`. A função usa `BRANCH_AUTH_RESEND_API_KEY` e `BRANCH_AUTH_RECOVERY_FROM` no servidor. Use destinatários de teste controlados e configure o e-mail de contato no perfil independentemente do identificador de e-mail usado pelo Supabase Auth. Mantenha as credenciais do servidor fora do aplicativo.

### Cadastros da administração central

Use **Empresas e filiais** para cadastrar uma empresa com a primeira filial ou adicionar uma filial a uma empresa existente. Em **Usuários e vínculos**, crie um usuário na empresa e filial selecionadas. O papel **Administrador** se aplica à filial selecionada. O cadastro usa a senha inicial informada e não envia e-mail. Na aba **Vínculos**, busque uma conta pelo e-mail e salve seu papel em outra filial sem criar um novo login. O painel central também permite revogar vínculos e consultar produtos e validades em modo somente leitura. Enquanto o envio de e-mails estiver adiado, redefina a senha do master manualmente no Supabase.

### Identificação de produtos pelo GTIN

Ao ler um código, o aplicativo procura primeiro no cadastro local. Para produtos novos, consulta a OSCBR quando configurada, o catálogo público dos Supermercados Pague Menos e o Open Food Facts. As duas últimas fontes funcionam sem token. Quando há correspondência, o formulário abre com o nome para conferência. Produtos já salvos podem ser reconhecidos sem internet.

### Consulta de GTIN (Base Nacional OSCBR)
Para preencher nome/marca de produtos brasileiros, informe um token de leitura da API OSCBR via `--dart-define` (nunca credenciais fixas no código):
```bash
flutter run --dart-define=OSCBR_TOKEN=seu-token
```
Ou, para gerar o token no app a partir da conta OSCBR:
```bash
flutter run --dart-define=OSCBR_USERNAME=seu-usuario \
            --dart-define=OSCBR_PASSWORD=sua-senha
```
Sem essas variáveis, o app usa apenas a base local e o Open Food Facts como fallback.

---

## 📚 Documentação Técnica

- [Arquitetura do Sistema](docs/ARCHITECTURE.md)
- [Modelagem de Banco de Dados](docs/DATABASE.md)
- [Regras de Negócio Canônicas](docs/BUSINESS_RULES.md)
- [Estratégia Offline-First e Sincronização](docs/SYNC.md)
- [Guia de Desenvolvimento](docs/DEVELOPMENT.md)
- [Histórico de Alterações](docs/CHANGELOG.md)
- [Relatório Final](docs/FINAL_REPORT.md)
- [SQL inicial do Supabase](supabase/migrations/20261119000000_initial_schema.sql)
- [SQL de endurecimento](supabase/migrations/20261119010000_sync_hardening.sql)

Aplique os dois arquivos SQL do Supabase em ordem de nome antes de ativar a sincronização remota.

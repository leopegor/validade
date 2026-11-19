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
- Permitir operação 100% autônoma offline com sincronização bidirecional e tratamento de conflitos via Supabase.

---

## 🛠️ Tecnologias e Bibliotecas

- **Linguagem & Framework**: Flutter 3.47+ / Dart 3.13+
- **Gerenciamento de Estado**: [Flutter Riverpod](https://pub.dev/packages/flutter_riverpod)
- **Roteamento & Navegação**: [GoRouter](https://pub.dev/packages/go_router) com Route Guards RBAC
- **Persistência Local (Offline-First)**: [Sqflite](https://pub.dev/packages/sqflite) com Migrations Versionadas
- **Backend & Sincronização**: [Supabase](https://pub.dev/packages/supabase_flutter) com PostgreSQL 15+ e Row Level Security (RLS)
- **Leitura de Código de Barras**: [Mobile Scanner](https://pub.dev/packages/mobile_scanner) + Entrada Manual
- **Notificações**: [Flutter Local Notifications](https://pub.dev/packages/flutter_local_notifications)
- **Detecção de Rede**: [Connectivity Plus](https://pub.dev/packages/connectivity_plus)
- **Base Externa de Produtos**: API do [Open Food Facts](https://world.openfoodfacts.org/)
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
└── main.dart              # Inicialização do app, SQLite e injeção de dependências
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

### Configuração do Supabase (Opcional para Modo Online)
O aplicativo opera perfeitamente em modo **100% offline local**. Para conectar a uma instância do Supabase:
```bash
flutter run --dart-define=SUPABASE_URL=https://seu-projeto.supabase.co \
            --dart-define=SUPABASE_ANON_KEY=sua-anon-key-aqui
```

---

## 📚 Documentação Técnica

- [Arquitetura do Sistema](file:///home/lapegoraro/validade/projeto_validade/docs/ARCHITECTURE.md)
- [Modelagem de Banco de Dados](file:///home/lapegoraro/validade/projeto_validade/docs/DATABASE.md)
- [Regras de Negócio Canônicas](file:///home/lapegoraro/validade/projeto_validade/docs/BUSINESS_RULES.md)
- [Estratégia Offline-First e Sincronização](file:///home/lapegoraro/validade/projeto_validade/docs/SYNC.md)
- [Guia de Desenvolvimento](file:///home/lapegoraro/validade/projeto_validade/docs/DEVELOPMENT.md)
- [Histórico de Alterações](file:///home/lapegoraro/validade/projeto_validade/docs/CHANGELOG.md)
- [Script de Migração SQL Supabase](file:///home/lapegoraro/validade/projeto_validade/supabase/migrations/20261119000000_initial_schema.sql)

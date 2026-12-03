import 'package:sqflite/sqflite.dart';

Future<void> executeMigrationV1(Database db) async {
  await db.transaction((tx) async {
    await _createSchemaV1(tx);
    await _seedDefaultsV1(tx);
  });
}

Future<void> _createSchemaV1(DatabaseExecutor db) async {
  // 1. Tabela USERS
  await db.execute('''
    CREATE TABLE IF NOT EXISTS users (
      id TEXT PRIMARY KEY,
      email TEXT UNIQUE NOT NULL,
      full_name TEXT NOT NULL,
      role TEXT NOT NULL,
      password_hash TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');

  // 2. Tabela SECTORS
  await db.execute('''
    CREATE TABLE IF NOT EXISTS sectors (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      description TEXT,
      display_order INTEGER NOT NULL DEFAULT 0,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');

  // 3. Tabela PRODUCTS
  await db.execute('''
    CREATE TABLE IF NOT EXISTS products (
      id TEXT PRIMARY KEY,
      gtin TEXT UNIQUE NOT NULL,
      name TEXT NOT NULL,
      brand TEXT,
      category TEXT,
      description TEXT,
      unit TEXT NOT NULL DEFAULT 'UN',
      net_content TEXT,
      primary_sector_id TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      source TEXT NOT NULL DEFAULT 'manual',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      FOREIGN KEY (primary_sector_id) REFERENCES sectors (id) ON DELETE SET NULL
    )
  ''');

  // 4. Tabela EXPIRATION_RECORDS
  await db.execute('''
    CREATE TABLE IF NOT EXISTS expiration_records (
      id TEXT PRIMARY KEY,
      product_id TEXT NOT NULL,
      sector_id TEXT NOT NULL,
      user_id TEXT NOT NULL,
      batch_number TEXT,
      quantity REAL NOT NULL,
      is_approximate_qty INTEGER NOT NULL DEFAULT 0,
      expiration_date TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'active',
      notes TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      synced_at TEXT,
      FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE,
      FOREIGN KEY (sector_id) REFERENCES sectors (id) ON DELETE RESTRICT,
      FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE RESTRICT
    )
  ''');

  // 5. Tabela ALERT_CONFIGURATIONS
  await db.execute('''
    CREATE TABLE IF NOT EXISTS alert_configurations (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      days_threshold INTEGER NOT NULL,
      urgency_level TEXT NOT NULL,
      color_hex TEXT NOT NULL,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');

  // 6. Tabela NOTIFICATION_SETTINGS
  await db.execute('''
    CREATE TABLE IF NOT EXISTS notification_settings (
      id TEXT PRIMARY KEY,
      user_id TEXT UNIQUE NOT NULL,
      push_enabled INTEGER NOT NULL DEFAULT 1,
      daily_digest INTEGER NOT NULL DEFAULT 1,
      preferred_hour TEXT NOT NULL DEFAULT '08:00',
      notify_on_critical INTEGER NOT NULL DEFAULT 1,
      notify_on_warning INTEGER NOT NULL DEFAULT 1,
      updated_at TEXT NOT NULL,
      FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
    )
  ''');

  // 7. Tabela SYNC_QUEUE (Outbox Pattern)
  await db.execute('''
    CREATE TABLE IF NOT EXISTS sync_queue (
      id TEXT PRIMARY KEY,
      entity_name TEXT NOT NULL,
      entity_id TEXT NOT NULL,
      operation TEXT NOT NULL,
      payload_json TEXT NOT NULL,
      retry_count INTEGER NOT NULL DEFAULT 0,
      status TEXT NOT NULL DEFAULT 'pending',
      error_message TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');

  // ÍNDICES PARA ALTA PERFORMANCE
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_products_gtin ON products(gtin)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_products_sector ON products(primary_sector_id)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_expiration_records_date ON expiration_records(expiration_date)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_expiration_records_product ON expiration_records(product_id)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_expiration_records_sector ON expiration_records(sector_id)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_expiration_records_user ON expiration_records(user_id)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_expiration_records_updated ON expiration_records(updated_at)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_sync_queue_status ON sync_queue(status)',
  );
}

Future<void> _seedDefaultsV1(DatabaseExecutor db) async {
  // SEED DE DADOS INICIAIS
  final now = DateTime.now().toUtc().toIso8601String();

  // Setores do supermercado (IDs UUID alinhados ao backend PostgreSQL)
  final sectors = [
    {
      'id': '10000000-0000-0000-0000-000000000001',
      'name': 'Laticínios',
      'description': 'Leites, iogurtes e queijos',
      'display_order': 1,
    },
    {
      'id': '10000000-0000-0000-0000-000000000002',
      'name': 'Mercearia',
      'description': 'Alimentos secos, grãos e massas',
      'display_order': 2,
    },
    {
      'id': '10000000-0000-0000-0000-000000000003',
      'name': 'Padaria & Confeitaria',
      'description': 'Pães frescos e bolos',
      'display_order': 3,
    },
    {
      'id': '10000000-0000-0000-0000-000000000004',
      'name': 'Açougue & Carnes',
      'description': 'Carnes e aves',
      'display_order': 4,
    },
    {
      'id': '10000000-0000-0000-0000-000000000005',
      'name': 'Hortifrúti',
      'description': 'Frutas, legumes e verduras',
      'display_order': 5,
    },
    {
      'id': '10000000-0000-0000-0000-000000000006',
      'name': 'Bebidas',
      'description': 'Sucos, águas e refrigerantes',
      'display_order': 6,
    },
    {
      'id': '10000000-0000-0000-0000-000000000007',
      'name': 'Congelados',
      'description': 'Pratos prontos e sorvetes',
      'display_order': 7,
    },
    {
      'id': '10000000-0000-0000-0000-000000000008',
      'name': 'Higiene & Limpeza',
      'description': 'Produtos de limpeza e higiene',
      'display_order': 8,
    },
    {
      'id': '10000000-0000-0000-0000-000000000009',
      'name': 'Perfumaria',
      'description': 'Cosméticos e cuidados',
      'display_order': 9,
    },
    {
      'id': '10000000-0000-0000-0000-000000000010',
      'name': 'Outros',
      'description': 'Artigos diversos',
      'display_order': 10,
    },
  ];

  for (final s in sectors) {
    await db.insert('sectors', {
      ...s,
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  // Faixas de Alerta Iniciais
  final alertConfigs = [
    {
      'id': '20000000-0000-0000-0000-000000000001',
      'name': 'Atenção 30 dias',
      'days_threshold': 30,
      'urgency_level': 'near',
      'color_hex': '#3B82F6',
    },
    {
      'id': '20000000-0000-0000-0000-000000000002',
      'name': 'Alerta 15 dias',
      'days_threshold': 15,
      'urgency_level': 'warning',
      'color_hex': '#F59E0B',
    },
    {
      'id': '20000000-0000-0000-0000-000000000003',
      'name': 'Alerta 7 dias',
      'days_threshold': 7,
      'urgency_level': 'warning',
      'color_hex': '#F97316',
    },
    {
      'id': '20000000-0000-0000-0000-000000000004',
      'name': 'Urgente 3 dias',
      'days_threshold': 3,
      'urgency_level': 'critical',
      'color_hex': '#EF4444',
    },
    {
      'id': '20000000-0000-0000-0000-000000000005',
      'name': 'Vence Hoje',
      'days_threshold': 0,
      'urgency_level': 'critical',
      'color_hex': '#DC2626',
    },
  ];

  for (final a in alertConfigs) {
    await db.insert('alert_configurations', {
      ...a,
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  // Nenhuma conta é criada automaticamente: o primeiro administrador é
  // cadastrado pelo operador no primeiro launch (tela de bootstrap).
}

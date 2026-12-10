import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/presentation/providers/central_consultation_provider.dart';
import 'package:projeto_validade/presentation/screens/admin/central_consultation_screen.dart';

void main() {
  testWidgets('impede consulta sem permissão central', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          centralConsultationAccessProvider.overrideWith((ref) async => false),
          centralDirectoryProvider.overrideWith((ref) async {
            fail('O diretório não deve carregar sem permissão.');
          }),
        ],
        child: const MaterialApp(home: CentralConsultationScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Acesso exclusivo da administração central.'),
      findsOneWidget,
    );
    expect(find.text('Todas as empresas'), findsNothing);
  });

  testWidgets('filtra empresas e filiais e limpa a filial ao trocar empresa', (
    tester,
  ) async {
    final queries = <CentralQuery>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          centralConsultationAccessProvider.overrideWith((ref) async => true),
          centralDirectoryProvider.overrideWith(
            (ref) async => (
              companies: [
                {'id': 'm', 'name': 'Sacolão Minuano', 'code': 'minuano'},
                {'id': 'x', 'name': 'Outra empresa', 'code': 'outra'},
              ],
              branches: [
                {
                  'id': 't',
                  'company_id': 'm',
                  'name': 'Tronca',
                  'code': 'tronca',
                },
                {
                  'id': 'n',
                  'company_id': 'x',
                  'name': 'Norte',
                  'code': 'norte',
                },
              ],
            ),
          ),
          centralPageProvider.overrideWith((ref, filter) async {
            queries.add(filter);
            return (
              rows: [
                if (filter.dataset == CentralDataset.users &&
                    filter.search == 'ana')
                  {
                    'company_id': 'x',
                    'branch_id': 'n',
                    'full_name': 'Ana',
                    'email': 'ana@example.test',
                    'role': 'employee',
                    'is_active': true,
                  }
                else if (filter.companyId == null || filter.branchId == 't')
                  {
                    'company_id': 'm',
                    'branch_id': 't',
                    'name': 'Arroz',
                    'gtin': '123',
                    'is_active': true,
                  },
              ],
              hasNext: false,
            );
          }),
        ],
        child: const MaterialApp(home: CentralConsultationScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Somente leitura'), findsOneWidget);
    expect(queries.last.companyId, isNull);
    expect(queries.last.branchId, isNull);
    expect(find.text('Arroz'), findsOneWidget);
    expect(find.byIcon(Icons.edit), findsNothing);

    await tester.tap(find.text('Todas as empresas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sacolão Minuano (MINUANO)').last);
    await tester.pumpAndSettle();
    expect(queries.last.companyId, 'm');

    await tester.tap(find.text('Todas as filiais'));
    await tester.pumpAndSettle();
    expect(find.text('Norte (NORTE)'), findsNothing);
    await tester.tap(find.text('Tronca (TRONCA)').last);
    await tester.pumpAndSettle();
    expect(queries.last.branchId, 't');
    expect(find.text('Arroz'), findsOneWidget);

    await tester.tap(find.text('Sacolão Minuano (MINUANO)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Outra empresa (OUTRA)').last);
    await tester.pumpAndSettle();
    expect(queries.last.companyId, 'x');
    expect(queries.last.branchId, isNull);

    await tester.tap(find.text('Produtos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usuários').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Todas as filiais'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Norte (NORTE)').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ana');
    await tester.tap(find.byTooltip('Buscar usuários'));
    await tester.pumpAndSettle();
    expect(queries.last.search, 'ana');
    expect(queries.last.companyId, 'x');
    expect(queries.last.branchId, 'n');
    expect(find.text('Ana'), findsOneWidget);
    expect(find.textContaining('ana@example.test'), findsOneWidget);
  });
}

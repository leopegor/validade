import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/presentation/widgets/empty_state_widget.dart';

void main() {
  testWidgets(
    'permite tentar novamente em uma área pequena com texto ampliado',
    (tester) async {
      var retries = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 320,
                  height: 250,
                  child: EmptyStateWidget.retry(
                    title: 'Falha ao carregar',
                    message:
                        'Não foi possível carregar os lotes deste produto.',
                    onAction: () => retries++,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final retry = find.widgetWithText(FilledButton, 'Tentar novamente');
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      expect(retries, 1);
    },
  );
}

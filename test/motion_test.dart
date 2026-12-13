import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mymausbot/chat/message_row.dart';

void main() {
  testWidgets('live activity indicator animates and respects reduced motion', (
    tester,
  ) async {
    Widget app({bool reduceMotion = false, String streaming = ''}) =>
        MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(disableAnimations: reduceMotion),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 320,
                    child: LiveTail(
                      streaming: streaming,
                      status: 'Working…',
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

    await tester.pumpWidget(app());
    expect(find.byType(WorkingIndicator), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(app(reduceMotion: true, streaming: 'A reply'));
    await tester.pump();
    expect(find.byType(WorkingIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

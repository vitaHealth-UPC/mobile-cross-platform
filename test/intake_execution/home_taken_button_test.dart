import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tata/features/intake_execution/application/readmodels/daily_progress.dart';
import 'package:tata/features/intake_execution/domain/entities/intake.dart';
import 'package:tata/features/intake_execution/presentation/bloc/home/home_state.dart';
import 'package:tata/features/intake_execution/presentation/screens/adult_home_screen.dart';
import 'package:tata/l10n/generated/app_localizations.dart';
import 'package:tata/shared/presentation/theme/tata_theme.dart';

void main() {
  final next = Intake(
    id: 'd1',
    olderAdultId: 'adult-A',
    medicationName: 'Losartán',
    dose: '1 tableta',
    scheduledAt: DateTime(2026, 11, 3, 8).toUtc(),
    status: IntakeStatus.pending,
  );

  Future<List<String>> show(WidgetTester tester, DateTime now) async {
    tester.view
      ..physicalSize = const Size(1179, 2649)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final confirmed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: TataTheme.light,
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AdultHomeScreen(
          state: HomeState(
            status: HomeStatus.ready,
            next: next,
            progress: const DailyProgress(taken: 0, total: 1),
          ),
          adultName: 'Rosa Vargas',
          clock: () => now,
          onRefresh: () async {},
          onOpenMore: () {},
          onOpenDose: (_) {},
          onOpenVoice: (_) {},
          onConfirmDose: confirmed.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return confirmed;
  }

  testWidgets('inside the window the main button confirms the next dose', (
    tester,
  ) async {
    final confirmed = await show(tester, DateTime(2026, 11, 3, 7, 45));

    await tester.tap(find.byKey(const Key('home-taken')));
    expect(confirmed, ['d1']);
    expect(find.byKey(const Key('home-taken-from')), findsNothing);
  });

  testWidgets('earlier, the home says from when the dose can be marked', (
    tester,
  ) async {
    final confirmed = await show(tester, DateTime(2026, 11, 3, 6));

    expect(find.byKey(const Key('home-taken')), findsNothing);
    expect(find.byKey(const Key('home-taken-from')), findsOneWidget);
    expect(find.textContaining('7:30'), findsWidgets);
    await tester.tap(find.text('Confirmar con voz'));
    expect(confirmed, isEmpty);
  });
}

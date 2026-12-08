import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyplan_app/bloc/auth/auth_bloc.dart';
import 'package:studyplan_app/core/network/api_client.dart';
import 'package:studyplan_app/data/repositories/auth_repository.dart';
import 'package:studyplan_app/presentation/screens/auth/smartnation_login_screen.dart';

void main() {
  testWidgets('Экран входа SmartNation: поля и проверка пустой формы', (tester) async {
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => AuthBloc(authRepository: AuthRepository(apiClient: ApiClient())),
        child: const MaterialApp(home: SmartNationLoginScreen()),
      ),
    );

    expect(find.text('Вход через SmartNation'), findsOneWidget);
    expect(find.text('ИИН или логин'), findsOneWidget);
    expect(find.text('Пароль'), findsOneWidget);

    await tester.tap(find.text('Войти'));
    await tester.pump();

    expect(find.text('Введите ИИН или логин'), findsOneWidget);
    expect(find.text('Введите пароль'), findsOneWidget);
  });
}
